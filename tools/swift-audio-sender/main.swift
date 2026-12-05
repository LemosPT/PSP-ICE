#!/usr/bin/env swift
import Foundation
import Darwin

// PSP-ICE v1 audio sender.
// Decodes with FFmpeg to match gateway/src/audio_sender.py exactly.

private let sampleRate = 44_100
private let channels = 2
private let framesPerPacket = 256
private let bytesPerSample = 2
private let bytesPerFrame = channels * bytesPerSample
private let payloadBytes = framesPerPacket * bytesPerFrame
private let packetDuration = Double(framesPerPacket) / Double(sampleRate)
private let destinationPort: UInt16 = 39000

private enum SenderError: Error, CustomStringConvertible {
    case usage
    case ffmpegMissing
    case decoder(String)
    case socket(String)
    case send(String)

    var description: String {
        switch self {
        case .usage:
            return "Usage: swift main.swift <PSP_IP> --file <audio-file> [--port 39000]"
        case .ffmpegMissing:
            return "ffmpeg was not found in PATH. Install it with: brew install ffmpeg"
        case .decoder(let message):
            return "FFmpeg: \(message)"
        case .socket(let message):
            return "Socket: \(message)"
        case .send(let message):
            return "UDP send: \(message)"
        }
    }
}

private func parseArguments() throws -> (host: String, port: UInt16, file: String) {
    let args = Array(CommandLine.arguments.dropFirst())
    guard args.count >= 3 else { throw SenderError.usage }

    let host = args[0]
    var port = destinationPort
    var file: String?

    var index = 1
    while index < args.count {
        switch args[index] {
        case "--file":
            guard index + 1 < args.count else { throw SenderError.usage }
            file = args[index + 1]
            index += 2
        case "--port":
            guard index + 1 < args.count, let parsed = UInt16(args[index + 1]) else {
                throw SenderError.usage
            }
            port = parsed
            index += 2
        default:
            throw SenderError.usage
        }
    }

    guard let file, !file.isEmpty else { throw SenderError.usage }
    return (host, port, NSString(string: file).expandingTildeInPath)
}

private func makeDecoder(inputPath: String) throws -> (Process, Pipe) {
    guard let ffmpeg = ProcessInfo.processInfo.environment["PATH"]?
        .split(separator: ":")
        .map({ String($0) + "/ffmpeg" })
        .first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
        throw SenderError.ffmpegMissing
    }

    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: ffmpeg)
    process.arguments = [
        "-nostdin", "-v", "error",
        "-i", inputPath,
        "-f", "s16le",
        "-acodec", "pcm_s16le",
        "-ar", String(sampleRate),
        "-ac", String(channels),
        "pipe:1"
    ]
    process.standardOutput = output
    process.standardError = FileHandle.standardError

    do {
        try process.run()
    } catch {
        throw SenderError.decoder("could not start FFmpeg: \(error)")
    }

    return (process, output)
}

// FileHandle reads may return fewer bytes than requested; assemble one full
// 256-frame PCM packet, or return the final partial packet at EOF.
private func readPacket(from handle: FileHandle) throws -> Data? {
    var packet = Data()
    packet.reserveCapacity(payloadBytes)

    while packet.count < payloadBytes {
        let remaining = payloadBytes - packet.count
        guard let chunk = try handle.read(upToCount: remaining), !chunk.isEmpty else {
            break
        }
        packet.append(chunk)
    }

    if packet.isEmpty { return nil }
    if packet.count < payloadBytes {
        packet.append(contentsOf: repeatElement(UInt8(0), count: payloadBytes - packet.count))
    }
    return packet
}

// Header layout is identical to Python struct.Struct("!4sBBBBIH"):
// magic, version, channel, type, flags, sequence, payload length.
private func makeDatagram(sequence: UInt32, pcm: Data) -> Data {
    var packet = Data([0x49, 0x43, 0x45, 0x31,  // "ICE1"
                       0x01,                    // version
                       0x03,                    // audio channel
                       0x1E,                    // audio data message (30)
                       0x00])                   // flags

    var networkSequence = sequence.bigEndian
    withUnsafeBytes(of: &networkSequence) { packet.append(contentsOf: $0) }

    var networkLength = UInt16(pcm.count).bigEndian
    withUnsafeBytes(of: &networkLength) { packet.append(contentsOf: $0) }

    packet.append(pcm)
    return packet
}

private func makeUDPSocket(host: String, port: UInt16) throws -> (Int32, addrinfo) {
    var hints = addrinfo(
        ai_flags: AI_NUMERICSERV,
        ai_family: AF_INET,
        ai_socktype: SOCK_DGRAM,
        ai_protocol: IPPROTO_UDP,
        ai_addrlen: 0,
        ai_canonname: nil,
        ai_addr: nil,
        ai_next: nil
    )

    var result: UnsafeMutablePointer<addrinfo>?
    let status = getaddrinfo(host, String(port), &hints, &result)
    guard status == 0, let address = result else {
        let message = String(cString: gai_strerror(status))
        throw SenderError.socket("could not resolve \(host): \(message)")
    }

    let info = address.pointee
    let fd = socket(info.ai_family, info.ai_socktype, info.ai_protocol)
    guard fd >= 0 else {
        freeaddrinfo(result)
        throw SenderError.socket(String(cString: strerror(errno)))
    }

    // Copy the resolved sockaddr before freeing getaddrinfo's allocation.
    let copiedAddress = addrinfo(
        ai_flags: info.ai_flags,
        ai_family: info.ai_family,
        ai_socktype: info.ai_socktype,
        ai_protocol: info.ai_protocol,
        ai_addrlen: info.ai_addrlen,
        ai_canonname: nil,
        ai_addr: nil,
        ai_next: nil
    )
    _ = copiedAddress // The caller uses the sockaddr bytes copied below.
    let addressData = Data(bytes: info.ai_addr, count: Int(info.ai_addrlen))
    freeaddrinfo(result)

    // Keep the address bytes in a sockaddr_storage-sized allocation.
    let storage = UnsafeMutableRawPointer.allocate(
        byteCount: MemoryLayout<sockaddr_storage>.size,
        alignment: MemoryLayout<sockaddr_storage>.alignment
    )
    storage.initializeMemory(as: UInt8.self, repeating: 0,
                             count: MemoryLayout<sockaddr_storage>.size)
    addressData.copyBytes(to: storage.assumingMemoryBound(to: UInt8.self),
                          count: addressData.count)

    // Return the address allocation through a small process-lifetime registry.
    resolvedAddress = storage
    resolvedAddressLength = socklen_t(addressData.count)
    return (fd, info)
}

private var resolvedAddress: UnsafeMutableRawPointer?
private var resolvedAddressLength: socklen_t = 0

private func monotonicSeconds() -> Double {
    return Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0
}

private func send(_ datagram: Data, socket fd: Int32) throws {
    guard let address = resolvedAddress else {
        throw SenderError.socket("destination address is unavailable")
    }

    let sent = datagram.withUnsafeBytes { bytes in
        sendto(fd, bytes.baseAddress, bytes.count, 0,
               address.assumingMemoryBound(to: sockaddr.self),
               resolvedAddressLength)
    }

    guard sent == datagram.count else {
        throw SenderError.send(sent < 0
            ? String(cString: strerror(errno))
            : "short UDP datagram write (\(sent)/\(datagram.count))")
    }
}

private func stream(host: String, port: UInt16, file: String) throws {
    let (decoder, output) = try makeDecoder(inputPath: file)
    let input = output.fileHandleForReading
    var decoderFinished = false

    defer {
        if decoder.isRunning { decoder.terminate() }
        if !decoderFinished { decoder.waitUntilExit() }
        try? input.close()
        resolvedAddress?.deallocate()
        resolvedAddress = nil
    }

    let (fd, _) = try makeUDPSocket(host: host, port: port)
    defer { Darwin.close(fd) }

    // Start timing only after FFmpeg has launched, matching the Python sender.
    var deadline = monotonicSeconds()
    var sequence = UInt32(truncatingIfNeeded: UInt64(deadline / packetDuration))

    print("Streaming \(file) to \(host):\(port)")
    print("44,100 Hz · stereo · signed 16-bit LE · 256 frames/packet")
    print("Start with PSP/car volume low.")

    var sentPackets = 0

    while let pcm = try readPacket(from: input) {
        let datagram = makeDatagram(sequence: sequence, pcm: pcm)
        try send(datagram, socket: fd)

        sequence &+= 1
        sentPackets += 1

        deadline += packetDuration
        let delay = deadline - monotonicSeconds()
        if delay > 0 {
            Thread.sleep(forTimeInterval: delay)
        }
    }

    decoder.waitUntilExit()
    decoderFinished = true

    guard decoder.terminationStatus == 0 else {
        throw SenderError.decoder("exited with status \(decoder.terminationStatus)")
    }

    print("Finished: sent \(sentPackets) audio packets.")
}

do {
    let options = try parseArguments()
    try stream(host: options.host, port: options.port, file: options.file)
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(EXIT_FAILURE)
}
