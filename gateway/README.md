# Development Gateway

The gateway is an optional PC/Linux/macOS development tool. It is not part of the intended final in-car installation.

It provides:
- A UDP test server for receiving PSP control/input messages.
- A Python audio sender with generated-tone and FFmpeg-backed file modes.
- A shared Python implementation of the PSP-ICE v1 packet format.

## Requirements

- Python 3.10+.
- Mac/Linux/Windows host with Python and local network access to the PSP.
- PSP connected to the same LAN or phone hotspot as the host.
- FFmpeg installed on the sender host only when using `--file`.

The protocol/server/tone sender use Python standard-library modules. File decoding invokes the external FFmpeg executable.

## Run the UDP server

From the repository root:

```bash
python3 gateway/src/server.py --host 0.0.0.0 --port 39000
```

The server listens on UDP port 39000 by default. If using UFW on Linux:

```bash
sudo ufw allow 39000/udp
```

## Send a generated test tone

Find the PSP's IP address in its network connection details, then run from the repository root:

```bash
python3 gateway/src/audio_sender.py PSP_IP
```

The sender generates a 440 Hz stereo test tone for 15 seconds by default. Options:

```bash
python3 gateway/src/audio_sender.py --help
python3 gateway/src/audio_sender.py PSP_IP --frequency 440 --amplitude 5000 --seconds 15
```

## Stream an audio file

Install FFmpeg on the sender host. On Debian/Ubuntu:

```bash
sudo apt install ffmpeg
```

Then run:

```bash
python3 gateway/src/audio_sender.py PSP_IP --file music.mp3
```

The sender supports MP3, WAV, FLAC and other formats that the installed FFmpeg build can decode. FFmpeg converts the input to 44,100 Hz, stereo, signed 16-bit little-endian PCM before transmission. The final partial packet is padded to the fixed 256-frame packet size.

File-mode playback on physical PSP hardware still needs a test; do not treat successful decoding/transmission as a recorded hardware playback result.

Start with PSP/car volume low and increase gradually.

## Audio packet format

- 44,100 Hz, stereo, signed 16-bit little-endian PCM.
- 256 frames per packet.
- 1,024 PCM bytes plus 14-byte PSP-ICE header.
- UDP destination port 39000.
- One 32-bit sequence number per datagram.

The PSP filters duplicate and stale/out-of-order sequence numbers and counts forward gaps. The sender seeds its sequence from a monotonic clock to avoid restarting at zero when a PSP receiver remains running.

## Known limitations

- The Python sender is a development host tool, not the iPhone audio sender or music-service integration.
- It targets a manually supplied PSP IP; discovery/pairing is not implemented.
- PSP receive diagnostics help distinguish raw UDP traffic, valid audio, queue acceptance and playback, but do not by themselves identify the cause of missing packets.
- A dedicated playback-underrun counter is not exposed by the current audio module.
- The video channel is not a completed end-to-end UI streaming implementation.

## Development note

The recorded hotspot test used an iPhone Personal Hotspot with both PSP and MacBook connected. The MacBook ran the generated-tone sender; the iPhone provided the network, not the audio stream. The iPhone companion app and its audio sender remain future work.
