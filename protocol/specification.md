# PSP-ICE Transport Specification

## Goals

- Low latency on PSP-class Wi-Fi hardware.
- Small UDP datagrams.
- Audio packets are played in sequence order and buffered to absorb short network jitter.
- Input remains responsive while audio is received.
- Display frames may tolerate packet loss and be superseded by newer frames.
- Keep the protocol simple enough to implement in PSP homebrew and an iOS companion app.

## Transport

PSP-ICE uses UDP for the prototype transport.

Default port:

```text
39000/UDP
```

UDP does not guarantee delivery, ordering or retransmission. The PSP audio receiver rejects duplicate and stale/out-of-order sequence numbers and counts forward sequence gaps. It does not retransmit missing packets or recover missing audio.

## Logical channels

| Channel | Value | Direction | Purpose |
|---|---:|---|---|
| CONTROL | 0 | Bidirectional | Session setup, capabilities, keepalive |
| VIDEO | 1 | Host → PSP | Display frames |
| INPUT | 2 | PSP → Host | Buttons and analog input |
| AUDIO | 3 | Host → PSP | Digital PCM audio |

## Message header

Every message begins with a fixed 14-byte header in network byte order (big endian):

| Field | Size | Description |
|---|---:|---|
| Magic | 4 bytes | ASCII `ICE1` |
| Version | 1 byte | Protocol version, currently `1` |
| Channel | 1 byte | Logical channel |
| Type | 1 byte | Message type |
| Flags | 1 byte | Message-specific flags; `0` unless defined otherwise |
| Sequence | 4 bytes | Transport message sequence number |
| Payload length | 2 bytes | Number of payload bytes following the header |

Total header size: **14 bytes**. The Python reference codec accepts payloads up to 60,000 bytes. This is not a proven end-to-end PSP payload limit: the PSP implementation uses smaller fixed receive/send buffers and validates the current audio datagram size separately.

## Message types

| Type | Value | Channel | Purpose |
|---|---:|---|---|
| HELLO | 1 | CONTROL | Announce a PSP-ICE endpoint |
| PING | 2 | CONTROL | Keepalive / connectivity test |
| PONG | 3 | CONTROL | Response to HELLO/PING |
| INPUT_STATE | 10 | INPUT | Current PSP button and analog state |
| VIDEO_FRAME | 20 | VIDEO | Video/display fragment (specified; implementation status must be checked) |
| AUDIO_DATA | 30 | AUDIO | Raw PCM audio packet |

## Audio transport (implemented prototype)

### PCM format

| Property | Value |
|---|---|
| Encoding | Signed linear PCM |
| Sample width | 16-bit |
| Sample byte order | Little-endian |
| Channels | 2 (stereo) |
| Sample rate | 44,100 Hz |
| Frames per packet | 256 |
| Bytes per stereo frame | 4 |
| PCM payload size | 1,024 bytes |
| PSP-ICE header | 14 bytes |
| UDP datagram size | 1,038 bytes |
| Audio duration per packet | Approximately 5.805 ms |

Each AUDIO_DATA message payload is exactly 1,024 bytes. Samples are interleaved left/right signed 16-bit values. There is no additional audio-specific payload header.

The Python sender supports a generated test tone and FFmpeg-backed file decoding. Both produce the same PCM format and packet structure. File mode requires FFmpeg on the sender host; the existence of this mode does not establish PSP hardware playback validation.

### Sequence handling

The sender increments the outer 32-bit sequence number for each audio datagram. It seeds the initial sequence from the sender host's monotonic clock so separate sender process runs are less likely to restart below the last sequence already accepted by a running PSP receiver.

The PSP receiver:
- Accepts the first valid audio sequence.
- Rejects duplicate sequence values.
- Accepts forward sequence progress and counts missing sequence values as estimated loss.
- Rejects stale/out-of-order values.
- Uses unsigned half-range subtraction to handle 32-bit wraparound.

This is receiver-side filtering, not retransmission or recovery. A sequence gap does not identify where a packet was lost.

### PSP buffering and playback

The current PSP implementation:
- Receives UDP datagrams on port 39000.
- Drains up to 32 queued datagrams per main-loop iteration.
- Queues accepted PCM for a separate audio worker thread.
- Uses 16 packet slots (nominal capacity approximately 92.9 ms).
- Waits for 4 packets before starting playback (nominal prebuffer approximately 23.2 ms).
- Plays 256-frame stereo blocks through the PSP audio API.
- Protects queue state and packet copies with a PSP kernel semaphore mutex.
- Drops the oldest queued packet when full and increments a drop counter.

The audio module exposes queue-accepted, played and dropped packet counts, playback errors and queue depth. It does not currently expose a dedicated playback-underrun counter.

### Receiver diagnostics

Press SELECT on the PSP home screen to open Audio Diagnostics. The display reports raw UDP receives, valid audio datagrams, invalid datagrams, queue insertion errors, queue-accepted packets, played packets, queue drops, playback errors, queue depth, sequence-gap loss, duplicates, out-of-order arrivals, maximum receive batch and receive-batch limit hits.

The counters help localize the stage at which traffic is not progressing. They do not prove the cause of packet loss or guarantee that the receive batch change has fixed a backlog.

### Recorded end-to-end development test

The recorded test used:
1. PSP connected to the iPhone Personal Hotspot.
2. MacBook connected to the same hotspot.
3. MacBook running the Python generated-tone sender.
4. PSP receiving and playing PCM.

Clean generated-tone playback was recorded in this setup. The iPhone served as the Wi-Fi access point; the MacBook was the audio sender. This does not mean the iPhone companion app or iPhone-originated sender exists.

The PSP's 3.5 mm headphone output is the intended physical audio connection to the car AUX input.

## Local PSP dashboard status

The PSP source includes a local GU dashboard scaffold with six tiles, D-pad navigation, Cross-to-open and Circle-to-return behaviour. Pressing SELECT from home opens Audio Diagnostics; CIRCLE or SELECT returns home. App pages remain placeholders, the media strip is static, and Wi-Fi/Bluetooth graphics are decorative. The dashboard does not receive UI data from the phone; end-to-end display transport remains unimplemented.

## Video transport

### Display target

```text
Width:  480 pixels
Height: 272 pixels
```

### Proposed initial prototype format

The video design below is a transport proposal, not a completed receiver implementation. The first proposed prototype uses uncompressed RGB565 frames.

```text
RGB565
16 bits/pixel
5 bits red
6 bits green
5 bits blue
```

A complete 480×272 RGB565 frame contains 480 × 272 × 2 = 261,120 bytes and would need fragmentation across UDP datagrams.

### Proposed VIDEO_FRAME payload

Each VIDEO_FRAME message may contain one fragment. The proposed payload begins with a 14-byte video fragment header in network byte order:

| Field | Size | Description |
|---|---:|---|
| Frame ID | 4 bytes | Identifies the complete video frame |
| Fragment ID | 2 bytes | Zero-based fragment index |
| Fragment count | 2 bytes | Total number of fragments |
| Width | 2 bytes | Frame width |
| Height | 2 bytes | Frame height |
| Pixel format | 1 byte | Pixel format identifier |
| Reserved | 1 byte | Must be zero in protocol version 1 |

Proposed pixel format identifier: `1 = RGB565`.

The receiver design should validate fragments, reconstruct complete frames, discard incomplete/obsolete frames and display the newest complete frame. Validate against PSP Wi-Fi throughput before finalizing implementation choices.

## Input strategy

INPUT_STATE contains the current PSP button/analog state. Its payload is exactly 4 bytes:

| Field | Size | Description |
|---|---:|---|
| Buttons | 2 bytes | Button bitmask, network byte order |
| Analog X | 1 byte | Horizontal analog value, 0–255 |
| Analog Y | 1 byte | Vertical analog value, 0–255 |

The analog stick is normally centered around 128 on each axis. Newer input state supersedes older state.

## Control/session strategy

HELLO, PING and PONG support basic endpoint announcement and connectivity testing. The current prototype does not define authentication or encryption. Pairing, session ownership, reconnect and capability negotiation remain future work.

## Compatibility

Protocol versioning is mandatory. Changes that alter an existing binary structure or message interpretation should increment the protocol version rather than silently changing version 1 packets.
