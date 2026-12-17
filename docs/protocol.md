# PSP-ICE Protocol Notes

## Purpose and status

The PSP-ICE protocol is the platform-independent UDP wire format intended for communication between the future iPhone companion app (host) and the PSP client. The PC/Linux gateway is currently a development and test peer.

- **Implemented:** v1 packet header, HELLO/PING/PONG test messages, PSP input-state transmission, PCM audio reception/playback, sequence filtering and receiver diagnostics.
- **Recorded test:** MacBook Python tone sender → iPhone Personal Hotspot → PSP audio receiver/playback.
- **Implemented but hardware validation outstanding:** FFmpeg-backed file streaming, recent PSP diagnostics/receive-loop changes and related UI changes.
- **Not implemented:** production discovery/pairing, authentication, session ownership, reconnect state machine, iPhone audio sender and end-to-end display transport.
- **Proposed:** video fragment payload described in [the transport specification](../protocol/specification.md).

Default development port: `39000/UDP`.

## Existing wire header

The header is defined in `psp/src/main.c` and `gateway/src/protocol.py`; constants are in `psp/include/protocol.h`.

- Magic: ASCII `ICE1`
- Version: `1`
- Header size: 14 bytes
- Fields: magic, version, channel, type, flags, sequence, payload length
- Multi-byte header numeric fields use network byte order (big endian).

| Field | Size |
|---|---:|
| Magic | 4 bytes |
| Version | 1 byte |
| Channel | 1 byte |
| Type | 1 byte |
| Flags | 1 byte |
| Sequence | 4 bytes |
| Payload length | 2 bytes |

The payload length describes only bytes following the 14-byte header. The Python codec accepts payloads up to 60,000 bytes; this is a Python codec limit, not a proven end-to-end PSP payload limit. The PSP uses smaller fixed receive/send buffers and validates the current audio datagram size separately.

## Channels

| Channel | Value | Direction | Purpose |
|---|---:|---|---|
| CONTROL | 0 | Bidirectional | Basic endpoint announcement and keepalive |
| VIDEO | 1 | Host → PSP | Proposed display-frame transport |
| INPUT | 2 | PSP → host | Buttons and analog state |
| AUDIO | 3 | Host → PSP | Digital PCM audio |

## Message identifiers

| Message | Value | Channel | Status |
|---|---:|---|---|
| HELLO | 1 | CONTROL | Implemented for basic endpoint test |
| PING | 2 | CONTROL | Implemented in Python gateway/client |
| PONG | 3 | CONTROL | Implemented in Python gateway/client |
| INPUT_STATE | 10 | INPUT | Implemented by PSP sender and Python decoder |
| VIDEO_FRAME | 20 | VIDEO | Identifier exists; end-to-end display transport is not implemented |
| AUDIO_DATA | 30 | AUDIO | Implemented for PCM sender/receiver |

## Audio data format

The PSP receiver and Python sender use:
- Signed 16-bit PCM samples.
- Little-endian sample byte order.
- Stereo (2 channels).
- 44,100 samples/second.
- 256 sample frames per packet.
- 4 bytes per stereo frame.
- 1,024-byte audio payload per packet.
- 14-byte PSP-ICE header, making a 1,038-byte UDP datagram.
- Approximately 5.805 ms of audio per packet.

The audio payload is raw interleaved PCM only; it has no separate audio-specific header. The outer 32-bit sequence number increments once per datagram.

The PSP receiver accepts AUDIO_DATA packets with exactly 1,024 payload bytes and validates the full datagram length before sequence handling.

### Sequence filtering and loss accounting

The receiver:
1. Accepts the first valid audio sequence number.
2. Rejects a packet whose sequence equals the last accepted sequence (duplicate).
3. Accepts a newer sequence and adds any forward gap to the estimated lost-packet count.
4. Rejects older/stale or out-of-order packets.
5. Uses unsigned half-range sequence arithmetic so forward progress remains valid across 32-bit wraparound.

The loss counter is inferred from sequence gaps. It cannot establish whether a missing datagram was lost over Wi-Fi, before reaching the PSP socket, or elsewhere. There is no retransmission or missing-audio recovery.

### PSP buffering and playback

The current PSP implementation:
- Receives UDP datagrams on port 39000.
- Drains up to 32 datagrams per main-loop iteration (bounded receive batch).
- Queues accepted PCM for a separate audio worker thread.
- Uses 16 packet slots (nominal capacity approximately 92.9 ms).
- Waits for 4 packets before starting playback (nominal prebuffer approximately 23.2 ms).
- Plays 256-frame stereo blocks through the PSP audio API.
- Protects queue state and packet copies with a PSP kernel semaphore mutex.
- Drops the oldest queued packet when full and increments a drop counter.

The audio module exposes queue-accepted packets, played packets, queue drops, playback errors, playback-underrun episodes and current queue depth. UNDERRUN increments once when the audio worker reaches an empty queue after startup; it does not increment repeatedly while the worker polls the same empty period. The counter rearms after a packet is dequeued. This measures local queue starvation, not network packet loss.

### On-device Audio Diagnostics

Press **SELECT** on the home screen to open the Audio Diagnostics screen. Press **CIRCLE** or **SELECT** to return home.

| Display label | Meaning |
|---|---|
| UDP RX | All datagrams read from the UDP socket |
| VALID | Valid audio datagrams (correct ICE1/audio fields and payload length) |
| INVALID | Malformed or unexpected datagrams |
| Q ERR | Accepted packet failed to enter the audio queue |
| RX/QUEUE | Packets successfully accepted by the audio queue; not raw UDP receives |
| PLAYED | Packets successfully played |
| Q DROP | Oldest queued packets discarded because the queue was full |
| PLAY ERR | Audio output errors |
| QUEUE | Current queued packets out of 16 |
| LOSS | Estimated missing sequence numbers from forward gaps |
| DUP / REORD | Duplicate and stale/out-of-order sequence arrivals |
| MAX BATCH | Largest receive batch observed in one loop iteration |
| BATCH LIMIT HITS | Iterations where the 32-packet receive limit was reached while more data was waiting |
| UNDERRUN | Playback queue-starvation episodes after startup; one count per continuous empty-queue period |

These counters help separate socket traffic, valid audio, queue acceptance and playback. They do not prove where network loss occurred or establish that a receive backlog is the root cause.

## Input-state payload

INPUT_STATE is exactly 4 bytes:

| Field | Size | Description |
|---|---:|---|
| Buttons | 2 bytes | Button bitmask, network byte order |
| Analog X | 1 byte | Horizontal analog value, 0–255 |
| Analog Y | 1 byte | Vertical analog value, 0–255 |

The analog stick is normally centered around 128 on each axis.

### Canonical v1 button mapping

The Python gateway constants are aligned with the PSP C assignments:

| Bit | Button |
|---:|---|
| 0 | SELECT |
| 1 | START |
| 2 | UP |
| 3 | RIGHT |
| 4 | DOWN |
| 5 | LEFT |
| 6 | L |
| 7 | R |
| 8 | TRIANGLE |
| 9 | CIRCLE |
| 10 | CROSS |
| 11 | SQUARE |
| 12 | HOME |
| 13 | HOLD |

A Python regression test checks key shared assignments and diagnostic names. Keep `gateway/src/protocol.py` and `psp/include/protocol.h` synchronized when changing this mapping.

## Display transport

The UI target is the PSP's native 480×272 display. The companion app is intended to own UI state and provide display data to the PSP. The exact representation (full frames, dirty rectangles, tiles or another compact update format) remains to be benchmarked on real PSP hardware.

The detailed RGB565 video-fragment design in [the transport specification](../protocol/specification.md) is a proposal, not a completed receiver implementation.

## Current network behaviour

- The PSP client binds UDP port 39000.
- The PSP sends HELLO and INPUT_STATE packets to `255.255.255.255:39000` (limited IPv4 broadcast).
- The Python gateway listens on the configured address (default `0.0.0.0:39000`) and can receive those packets when the local network forwards broadcast traffic.
- The Python audio sender sends AUDIO_DATA directly to a manually supplied PSP IP address.
- No completed discovery, pairing, capability negotiation, authentication or reconnect state machine exists.

Broadcast behaviour varies across access points and phone hotspots. A manual-address/pairing fallback and a defined connection lifecycle remain required.

## Compatibility and future work

UDP does not guarantee delivery, ordering or retransmission. Keep display updates, input events, session traffic and audio logically separate. Measure real PSP Wi-Fi throughput and latency before choosing display encoding, bitrate or refresh rate.

The wire protocol must remain implementable in PSP homebrew C and iOS companion-app code. Serialize fields explicitly and define byte order and lengths. Changes that alter an existing binary structure or message interpretation should increment the protocol version rather than silently changing v1.
