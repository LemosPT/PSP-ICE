# PSP Client

The PSP client is the in-car display, physical controller and audio playback endpoint for PSP-ICE.

## Build requirements

The project is built for the PlayStation Portable using the PSP SDK and included Makefile.

Requirements:
- PSP SDK / PSPSDK installed.
- `psp-gcc`, `make` and the PSP toolchain available in `PATH`.

The documented build environment is Linux with PSPDEV installed at `/usr/local/pspdev`. Set:

```bash
export PSPDEV=/usr/local/pspdev
export PSPSDK="$PSPDEV/psp/sdk"
export PATH="$PSPDEV/bin:$PATH"
```

From the repository root:

```bash
cd psp
make clean
make
```

The build produces `EBOOT.PBP`. Copy it to `PSP/GAME/PSP-ICE/EBOOT.PBP` on the Memory Stick and launch it from the PSP home screen.

For the complete host setup, PC protocol tests and hardware audio test, see [Development Setup](../docs/development-setup.md).

## Current client functionality

- Connects to Wi-Fi using the PSP network APIs.
- Opens and binds a UDP socket on port 39000.
- Sends PSP controller state over the PSP-ICE input channel and sends an initial HELLO.
- Receives AUDIO_DATA UDP packets and validates the expected 1,024-byte PCM payload.
- Rejects duplicate and stale/out-of-order audio sequence numbers; counts forward gaps using wrap-safe unsigned arithmetic.
- Queues accepted audio for a separate playback thread.
- Plays 44.1 kHz, stereo, signed 16-bit PCM through PSP audio hardware.

The receiver uses a 16-packet queue and a 4-packet prebuffer. Queue access is protected by a PSP kernel semaphore mutex. The audio module exposes queue-accepted/played/dropped packet counts, playback errors and queue depth. A dedicated playback-underrun counter is not currently exposed.

## Local dashboard and diagnostics

The local 480×272 dashboard has six selectable tiles, D-pad navigation, Cross to open a section and Circle to return home. The Music page and other app pages are placeholders; the media strip is static. Wi-Fi/Bluetooth labels and icons are decorative, not live radio telemetry.

Press **SELECT** from the home screen to open **Audio Diagnostics**. Press **CIRCLE** or **SELECT** to return home. The screen reports:
- UDP RX, VALID and INVALID datagrams.
- Queue insertion errors and packets accepted by the queue.
- Packets played, queue drops, playback errors and current queue depth.
- Estimated sequence-gap loss, duplicate and out-of-order arrivals.
- Maximum receive batch and receive-batch limit hits.

UDP RX is not the same as queue-accepted RX/QUEUE. Sequence-gap loss does not identify where a packet disappeared. The phone-driven infotainment UI and end-to-end display transport are not implemented.

## Audio output and sender

The PSP remains in the audio path:

```text
Future iPhone audio sender
       │ Wi-Fi / UDP
       ▼
PSP audio playback
       │ 3.5 mm headphone output
       ▼
AUX → car stereo
```

The iPhone-originated sender is not implemented. For development, `gateway/src/audio_sender.py` supports:
- A generated 440 Hz test tone (default).
- Audio-file streaming via FFmpeg (`--file`), decoded to the PSP's fixed PCM format.

File mode requires FFmpeg on the development host. Physical PSP playback of file mode remains to be verified.

## Current networking limitation

The PSP sends HELLO and controller-state datagrams to `255.255.255.255:39000`. This is limited IPv4 broadcast, not a completed discovery or pairing protocol. The Python audio sender requires the PSP's IP address as an argument.

## Troubleshooting

- If the PSP cannot connect, verify that the access point supports the PSP's Wi-Fi requirements and that the PSP obtains an IP address.
- If the gateway receives no input packets, check host firewall rules and whether the local network forwards broadcast traffic.
- If no audio is heard, verify the PSP IP, UDP port 39000, host firewall and sender destination.
- Start with low PSP and car volume, then increase gradually.
- If audio crackles, inspect Audio Diagnostics: compare UDP RX, VALID, RX/QUEUE, PLAYED, Q DROP, LOSS and BATCH LIMIT HITS. These counters help narrow down the stage; they do not prove a specific root cause.
- If `make` cannot find the compiler, verify `PSPDEV`, `PSPSDK` and `PATH`.

For packet definitions and the canonical Python/PSP button-bit mapping, see [Protocol](../docs/protocol.md).
