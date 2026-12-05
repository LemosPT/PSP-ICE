#!/usr/bin/env swift
import Foundation
import Darwin

// PSP-ICE v1 audio sender. FFmpeg performs the same decode as audio_sender.py.

private let sampleRate = 44_100
private let channelCount = 2
private let framesPerPacket = 256
private let payloadSize = framesPerPacket * channelCount * MemoryLayout<Int16>.size
private let packetDuration = Double(framesPerPacket) / Double(sampleRate)
private let defaultPort: UInt16 = 39000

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
        case .decoder(let message): return "FFmpeg: \(message)"
        case .socket(let message): return "Socket: \(message)"
        case .send(let message): return "UDP send: \(message)"
        }
    }
}

private func parseArguments() throws -> (host: String, port: UInt16, file: String) {
    let args = Array(CommandLine.arguments.dropFirst())
    guard args.count >= 3 else { throw SenderError.usage }

    let host = args[0]
    var port = defaultPort
    var file: String?
    var index = 1

    while index < args.count {
        switch args[index] {
        case "--file":
            guard index + 1 < args.count else { throw SenderError.usage }
            file = args[index + 1]
            index += 2
        case "--port":
            guard index + 1 < args.count, let value = UInt16(args[index + 1]), value > 0 else {
                throw SenderError.usage
            }
            port = value
            index += 2
        default:
            throw SenderError.usage
        }
    }

    guard let file, !file.isEmpty else { throw SenderError.usage }
    return (host, port, NSString(string: file).expandingTildeInPath)
}

private func findFFmpeg() throws -> String {
    let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "")
        .split(separator: ":")
        .map { String($0) + "/ffmpeg" }
    guard let path = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
        throw SenderError.ffmpegMissing
    }
    return path
}

private func startDecoder(path: String) throws -> (Process, Pipe) {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: try findFFmpeg())
    process.arguments = [
        "-nostdin", "-v", "error",
        "-i", path,
        "-f", "s16le",
        "-acodec", "pcm_s16le",
        "-ar", String(sampleRate),
        "-ac", String(channelCount),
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

// FileHandle may return a short read; fill a complete packet where possible.
// The final partial packet is zero-padded exactly like the Python sender.
private func readPCMPacket(_ handle: FileHandle) throws -> Data? {
    var data = Data()
    data.reserveCapacity(payloadSize)

    while data.count < payloadSize {
        guard let chunk = try handle.read(upToCount: payloadSize - data.count),
              !chunk.isEmpty else { break }
        data.append(chunk)
    }

    guard !data.isEmpty else { return nil }
    if data.count < payloadSize {
        data.append(contentsOf: repeatElement(UInt8(0), count: payloadSize - data.count))
    }
    return data
}

// Python: struct.Struct("!4sBBBBIH")
// magic, version, channel, type, flags, sequence, payload length.
private func makeDatagram(sequence: UInt32, pcm: Data) -> Data {
    var packet = Data([
        0x49, 0x43, 0x45, 0x31, // ICE1
        0x01,                   // protocol version
        0x03,                   // audio channel
        0x1E,                   // audio data message (30)
        0x00                    // flags
    ])

    var sequenceBE = sequence.bigEndian
    withUnsafeBytes(of: &sequenceBE) { packet.append(contentsOf: $0) }

    var lengthBE = UInt16(pcm.count).bigEndian
    withUnsafeBytes(of: &lengthBE) { packet.append(contentsOf: $0) }

    packet.append(pcm)
    return packet
}

private func makeSocket(host: String, port: UInt16) throws -> (Int32, sockaddr_in) {
    var destination = sockaddr_in()
    destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    destination.sin_family = sa_family_t(AF_INET)
    destination.sin_port = port.bigEndian

    let parseResult = host.withCString { inet_pton(AF_INET, $0, &destination.sin_addr) }
    guard parseResult == 1 else {
        throw SenderError.socket("'(host)' is not a valid IPv4 address")
    }

    let fd = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
    guard fd >= 0 else {
        throw SenderError.socket(String(cString: strerror(errno)))
    }
    return (fd, destination)
}

private func sendDatagram(_ data: Data, socket fd: Int32, destination: inout sockaddr_in) throws {
    let sent = data.withUnsafeBytes { bytes in
        withUnsafePointer(to: &destination) { address in
            address.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.sendto(fd, bytes.baseAddress, bytes.count, 0,
                              $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }

    guard sent == data.count else {
        throw SenderError.send(sent < 0
            ? String(cString: strerror(errno))
            : "short UDP datagram write ((sent)/(data.count))")
    }
}

private func monotonicSeconds() -> Double {
    Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0
}

private func stream(host: String, port: UInt16, file: String) throws {
    let (decoder, pipe) = try startDecoder(path: file)
    let input = pipe.fileHandleForReading
    var decoderFinished = false

    defer {
        if decoder.isRunning { decoder.terminate() }
        if !decoderFinished { decoder.waitUntilExit() }
        try? input.close()
    }

    let (fd, initialDestination) = try makeSocket(host: host, port: port)
    defer { Darwin.close(fd) }
    var destination = initialDestination

    // Start the packet clock after FFmpeg startup, matching audio_sender.py.
    var deadline = monotonicSeconds()
    var sequence = UInt32(truncatingIfNeeded: UInt64(deadline / packetDuration))
    var sentPackets = 0

    print("Streaming (file) to (host):(port)")
    print("44,100 Hz · stereo · signed 16-bit little-endian · 256 frames/packet")
    print("Start with PSP/car volume low.")

    while let pcm = try readPCMPacket(input) {
        try sendDatagram(makeDatagram(sequence: sequence, pcm: pcm),
                         socket: fd, destination: &destination)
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
        throw SenderError.decoder("exited with status (decoder.terminationStatus)")
    }

    print("Finished: sent (sentPackets) audio packets.")
}

do {
    let options = try parseArguments()
    try stream(host: options.host, port: options.port, file: options.file)
} catch {
    fputs("Error: (error)\n", stderr)
    exit(EXIT_FAILURE)
}
