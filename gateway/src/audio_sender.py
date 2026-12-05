#!/usr/bin/env python3
"""Stream PCM audio or an audio file to a PSP-ICE receiver over UDP."""

import argparse
import math
from pathlib import Path
import shutil
import socket
import struct
import subprocess
import sys
import time

from protocol import CHANNEL_AUDIO, MSG_AUDIO_DATA, pack_message

SAMPLE_RATE = 44_100
CHANNELS = 2
FRAMES_PER_PACKET = 256
SAMPLE_FORMAT = struct.Struct("<h")
PCM_BYTES_PER_FRAME = CHANNELS * SAMPLE_FORMAT.size
PCM_BYTES_PER_PACKET = FRAMES_PER_PACKET * PCM_BYTES_PER_FRAME
PACKET_DURATION = FRAMES_PER_PACKET / SAMPLE_RATE


def make_pcm_packet(phase: float, frequency: float, amplitude: float) -> tuple[bytes, float]:
    """Generate one little-endian signed 16-bit stereo PCM packet."""
    samples = bytearray(PCM_BYTES_PER_PACKET)
    phase_step = 2.0 * math.pi * frequency / SAMPLE_RATE

    for frame in range(FRAMES_PER_PACKET):
        sample = int(math.sin(phase) * amplitude)
        struct.pack_into("<hh", samples, frame * PCM_BYTES_PER_FRAME, sample, sample)
        phase += phase_step
        if phase >= 2.0 * math.pi:
            phase -= 2.0 * math.pi

    return bytes(samples), phase


def start_ffmpeg(path: str) -> subprocess.Popen:
    """Decode an input file to the exact PCM format expected by the PSP."""
    if shutil.which("ffmpeg") is None:
        raise RuntimeError("ffmpeg was not found; install it with: sudo apt install ffmpeg")

    input_path = str(Path(path).expanduser())
    command = [
        "ffmpeg",
        "-nostdin",
        "-v", "error",
        "-i", input_path,
        "-f", "s16le",
        "-acodec", "pcm_s16le",
        "-ar", str(SAMPLE_RATE),
        "-ac", str(CHANNELS),
        "pipe:1",
    ]
    return subprocess.Popen(command, stdout=subprocess.PIPE)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", help="PSP's IPv4 address, e.g. 192.168.1.84")
    parser.add_argument("--port", type=int, default=39000)
    parser.add_argument("--file", help="audio file to decode with FFmpeg (MP3, WAV, FLAC, etc.)")
    parser.add_argument("--frequency", type=float, default=440.0,
                        help="test-tone frequency in Hz (default: 440)")
    parser.add_argument("--amplitude", type=int, default=5000,
                        help="test-tone PCM amplitude (default: 5000; keep volume low)")
    parser.add_argument("--seconds", type=float, default=15.0,
                        help="test-tone duration in seconds (default: 15)")
    args = parser.parse_args()

    if not args.file:
        if not 0 < args.frequency < SAMPLE_RATE / 2:
            parser.error("frequency must be between 0 and the Nyquist frequency")
        if not 0 < args.amplitude <= 12000:
            parser.error("amplitude must be between 1 and 12000")
        if args.seconds <= 0:
            parser.error("seconds must be positive")

    phase = 0.0
    sent_packets = 0
    decoder = None

    try:
        if args.file:
            decoder = start_ffmpeg(args.file)
            assert decoder.stdout is not None
            source = "file " + args.file
        else:
            source = f"{args.frequency:g} Hz test tone"

        # Start the packet clock after FFmpeg startup so initialization time
        # cannot cause the first packets to be sent in a burst.
        deadline = time.monotonic()
        sequence = int(deadline / PACKET_DURATION) & 0xFFFFFFFF

        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            destination = (args.host, args.port)
            print(
                f"Streaming {source} to {args.host}:{args.port} "
                f"({SAMPLE_RATE} Hz, stereo, 16-bit PCM)"
            )
            print("Start with the PSP/car volume low.")

            while True:
                if decoder is not None:
                    pcm = decoder.stdout.read(PCM_BYTES_PER_PACKET)
                    if not pcm:
                        break
                    # The final packet must still contain 256 complete frames.
                    if len(pcm) < PCM_BYTES_PER_PACKET:
                        pcm += bytes(PCM_BYTES_PER_PACKET - len(pcm))
                else:
                    if sent_packets >= math.ceil(args.seconds / PACKET_DURATION):
                        break
                    pcm, phase = make_pcm_packet(phase, args.frequency, args.amplitude)

                datagram = pack_message(
                    CHANNEL_AUDIO, MSG_AUDIO_DATA, sequence, pcm
                )
                sock.sendto(datagram, destination)
                sequence = (sequence + 1) & 0xFFFFFFFF
                sent_packets += 1

                deadline += PACKET_DURATION
                delay = deadline - time.monotonic()
                if delay > 0:
                    time.sleep(delay)

        if decoder is not None:
            return_code = decoder.wait()
            if return_code != 0:
                raise RuntimeError(f"ffmpeg exited with status {return_code}")

        print(f"Finished: sent {sent_packets} audio packets.")

    except (OSError, RuntimeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        raise SystemExit(1)
    finally:
        if decoder is not None and decoder.poll() is None:
            decoder.terminate()
            decoder.wait()


if __name__ == "__main__":
    main()
