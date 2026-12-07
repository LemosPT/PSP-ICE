# Development Setup

This guide takes a developer from a fresh checkout to the current PC-side protocol tests and PSP audio prototype. It does not set up the future iPhone companion app.

## 1. What you need

### Gateway and protocol tests
- Git
- Python 3.10 or newer
- Linux, macOS or Windows
- Two devices on the same reachable local network for a two-device test (or one device for loopback)

The protocol tools and generated-tone sender use Python standard-library modules.

### PSP build and hardware tests
- Sony PSP-2000-family device (initial target PSP-2004)
- Custom firmware capable of running homebrew (project target: ARK-4/ARK-5)
- Linux development host with PSPDEV/PSPSDK
- USB connection or Memory Stick reader
- Wi-Fi access point or phone hotspot reachable by the PSP and development host

### File streaming (optional)
- FFmpeg installed on the computer running the audio sender.
- Supported input formats depend on the installed FFmpeg build (for example MP3, WAV and FLAC).

The final in-car installation is not intended to require the PC/Linux gateway.

## 2. Get the source

```bash
git clone https://github.com/LemosPT/PSP-ICE.git
cd PSP-ICE
```

Update an existing checkout:

```bash
git pull --rebase
```

## 3. Run the protocol self-test

From the repository root:

```bash
python3 tools/test_protocol.py
```

A successful run prints:

```text
PSP-ICE protocol tests: PASS
```

This tests the Python packet codec and selected shared protocol constants. It does not test PSP hardware, Wi-Fi behaviour or audio playback.

## 4. Run a PC-to-PC UDP test

On PC A:

```bash
python3 gateway/src/server.py --host 0.0.0.0 --port 39000
```

On PC B, replace `PC_A_IP` with PC A's LAN address:

```bash
python3 tools/test_client.py PC_A_IP --port 39000
```

The client sends HELLO, expects PONG, then performs five PING/PONG round trips by default and prints RTT.

For loopback, run the server in one terminal and this in another:

```bash
python3 tools/test_client.py 127.0.0.1
```

If the server receives nothing, check that both devices are on the same network, PC A's firewall permits inbound UDP port 39000, and the client address is correct. On Linux with UFW:

```bash
sudo ufw allow 39000/udp
```

## 5. Build the PSP client

The documented build environment is Linux with PSPDEV installed at `/usr/local/pspdev`. Set:

```bash
export PSPDEV=/usr/local/pspdev
export PSPSDK="$PSPDEV/psp/sdk"
export PATH="$PSPDEV/bin:$PATH"
```

Check the toolchain:

```bash
command -v psp-gcc
psp-config --pspsdk-path
```

Build:

```bash
cd psp
make clean
make
```

Copy `psp/EBOOT.PBP` to `PSP/GAME/PSP-ICE/EBOOT.PBP` on the Memory Stick, safely eject it and launch PSP-ICE from the PSP Game menu.

If the compiler or SDK tools cannot be be found, verify the PSPDEV installation and exported paths.

## 6. Test PSP networking and input

1. Connect the PSP and development host to the same local network.
2. Start the gateway:

   ```bash
   python3 gateway/src/server.py --host 0.0.0.0 --port 39000
   ```

3. Launch PSP-ICE and join the access point through the PSP network dialog.
4. Watch the gateway terminal for HELLO/input packets.

The PSP sends HELLO and INPUT_STATE to `255.255.255.255:39000` (limited broadcast). Broadcast forwarding varies by network and access point. This is not a completed discovery/pairing system, and the PSP UI does not currently provide a configurable gateway address.

## 7. Send a generated test tone

1. Connect the PSP and sender computer to the same local network.
2. Find the PSP's IPv4 address in its network connection details.
3. Keep PSP and car volume low.
4. From the repository root, run:

   ```bash
   python3 gateway/src/audio_sender.py PSP_IP
   ```

The default is a 440 Hz stereo tone for 15 seconds. Options:

```bash
python3 gateway/src/audio_sender.py --help
python3 gateway/src/audio_sender.py PSP_IP --frequency 440 --amplitude 5000 --seconds 15
```

The sender targets the supplied PSP IP at UDP port 39000. The PSP plays received PCM through its 3.5 mm headphone output. Connect that output to the car AUX input when testing the physical route. Start at low volume and increase gradually.

## 8. Stream an audio file (FFmpeg)

Install FFmpeg on the sender computer. On Debian/Ubuntu:

```bash
sudo apt install ffmpeg
```

Then run from the repository root:

```bash
python3 gateway/src/audio_sender.py PSP_IP --file music.mp3
```

Replace the filename with a local input supported by your FFmpeg build. The sender decodes to 44,100 Hz, stereo, signed 16-bit little-endian PCM and transmits the same fixed 1,024-byte audio payload used by the PSP receiver.

File mode runs until FFmpeg reaches the end of the input. The final partial packet is padded to the fixed packet size. The sender's file-decoding feature is implemented, but physical PSP playback of file mode still needs a recorded hardware test.

The recorded hotspot test used an iPhone Personal Hotspot as the access point, with the MacBook as sender and the PSP as receiver. The iPhone was not the audio sender.

## 9. Use the PSP Audio Diagnostics screen

From the PSP home screen, press **SELECT** to open Audio Diagnostics. Press **CIRCLE** or **SELECT** to return.

Useful fields:
- **UDP RX:** all datagrams read from the socket.
- **VALID / INVALID:** valid audio datagrams versus malformed/unexpected datagrams.
- **RX/QUEUE:** packets accepted by the audio queue; not raw UDP receives.
- **PLAYED / Q DROP / PLAY ERR / QUEUE:** playback and queue state.
- **LOSS / DUP / REORD:** sequence-gap estimate, duplicate arrivals and stale/out-of-order arrivals.
- **MAX BATCH / BATCH LIMIT HITS:** largest receive batch and how often the 32-packet drain limit was reached while more data was waiting.

Compare counters during a repeatable stream. These metrics help narrow down whether traffic reaches the socket, passes validation, enters the queue and plays. They do not prove where a missing packet was lost or identify a root cause by themselves. A dedicated playback-underrun counter is not currently exposed.

## 10. Current limitations and troubleshooting

- The iPhone companion app and iPhone-originated audio sender are not implemented.
- The Python sender is a development tool, not a Spotify integration or general iPhone audio capture path.
- PSP-side discovery, pairing, session management and reconnect behaviour are incomplete.
- The PSP uses limited broadcast for outbound HELLO/input; the audio sender requires a manually supplied PSP IP.
- The PSP display is a local scaffold; phone-driven UI transport is not implemented.
- Duplicate and stale/out-of-order audio packets are filtered; forward sequence gaps are counted, but missing audio is not retransmitted or recovered.
- The audio queue has 16 slots and a 4-packet prebuffer. Queue overflow drops the oldest queued packet.
- The latest receive-loop and UI changes still need a full PSP build and physical regression test. FFmpeg file-mode playback also needs hardware verification.
- If audio crackles, inspect Audio Diagnostics and compare UDP RX, VALID, RX/QUEUE, PLAYED, Q DROP, LOSS and BATCH LIMIT HITS. Test close to the access point before drawing conclusions.
- If the PSP cannot connect, confirm that the access point supports its Wi-Fi requirements and that it obtains an IP address.
- If the gateway receives no input, check host firewall rules and broadcast behaviour.
- If `make` cannot find the compiler, verify `PSPDEV`, `PSPSDK` and `PATH`.

For packet fields and implementation caveats, see [Protocol](protocol.md). For system roles and boundaries, see [Architecture](architecture.md).
