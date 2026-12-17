# PSP-ICE Architecture

## Product direction

PSP-ICE is a phone-powered, music-first infotainment system. The iPhone is the intended host and audio source; a Sony PSP provides the in-car display, physical controls and audio playback.

The defining requirement is that the PSP remains in the audio path: digital audio is sent to the PSP over local Wi-Fi, played by the PSP, and output through its 3.5 mm headphone jack to the car stereo's AUX input.

The final installation does not require a PC, Raspberry Pi or Linux gateway. The current Python gateway is an optional development and protocol-testing tool.

PSP-ICE is CarPlay-inspired; it is not an Apple CarPlay implementation or certification.

## Current implementation boundary

| Component/path | Current status |
|---|---|
| PSP UDP networking and controller-state sender | Implemented prototype |
| Python PC/Linux/macOS development gateway and protocol tools | Implemented |
| Python generated-tone sender → PSP audio playback | Implemented; recorded hardware test |
| Python FFmpeg file decoder/sender | Implemented; PSP file-mode playback not yet verified |
| PSP audio sequence filtering | Duplicate and stale/out-of-order packets rejected; forward gaps counted |
| PSP audio queue | 16 slots, 4-packet prebuffer, semaphore mutex and queue/playback counters |
| PSP local dashboard and Audio Diagnostics page | Implemented in source; physical regression test after recent changes still required |
| iPhone Personal Hotspot as access point for PSP + MacBook test | Recorded test setup |
| iPhone companion app and iPhone-originated audio sender | Not implemented |
| Pairing, discovery, session ownership and reconnect | Not implemented as a complete flow |
| Phone-driven UI data and end-to-end display transport | Not implemented |
| Vehicle installation | Future work |

For build and test steps, see [Development Setup](development-setup.md). Packet fields and implementation details are in [Protocol](protocol.md).

## High-level architecture

```text
                    iPhone
       ┌────────────────────────────────┐
       │ Planned PSP-ICE companion app  │
       │ • App/session logic            │
       │ • Intended audio source        │
       │ • Metadata and media controls  │
       │ • UI and display data          │
       └───────────────┬────────────────┘
                       ⇅
              Local Wi-Fi / UDP
          iPhone Personal Hotspot
             audio + UI + input
                       ⇅
       ┌───────────────┴────────────────┐
       │ Sony PSP                       │
       │ PSP-ICE homebrew client        │
       │ • Receive and play PCM audio   │
       │ • Local dashboard scaffold    │
       │ • Read physical controls       │
       │ • Send input to host           │
       └───────────────┬────────────────┘
                       │ 3.5 mm headphone output
                    AUX cable
                       │
                 Car stereo
```

The iPhone and PSP have distinct intended responsibilities:
- The iPhone owns future application logic, media-service integration, metadata, session management and upstream audio source.
- The PSP receives and plays audio, provides a local UI scaffold and returns physical input.
- The car receives sound from the PSP's 3.5 mm output.

## 1. iPhone companion app (planned)

The companion app is the intended primary host for the end-user system. It is not implemented.

Planned responsibilities:
- Manage PSP pairing, connection status and reconnect attempts.
- Supply audio to the PSP over local Wi-Fi.
- Provide track metadata, artwork and playback state.
- Receive PSP button/analog events and map them to interface and media actions.
- Provide UI data designed for the PSP's native 480×272 display.
- Integrate with music providers within their SDK/API, account, authentication and iOS restrictions.

### Audio-source constraint

The iPhone-to-PSP audio sender is not implemented. The current sender is a Python development tool. It can generate a test tone or decode a local audio file through FFmpeg and transmit PCM to a manually supplied PSP address.

Spotify integration remains an open technical constraint. Do not assume Spotify App Remote exposes decoded PCM audio for arbitrary forwarding; identify and test a legitimate, technically viable source path first.

### iOS networking constraints to validate

The user enables Personal Hotspot in iOS settings, then connects the PSP and companion host to it. Do not assume an ordinary third-party iOS app can silently enable Personal Hotspot.

The app will need appropriate iOS local-network permission. Test hotspot routing, UDP behaviour, app lifecycle and reconnect behaviour on real iPhones. If automatic discovery is unreliable, provide a manual pairing/address fallback.

## 2. PSP client

Initial target: Sony PSP-2000 family (PSP-2004) running custom firmware.

Current implemented responsibilities:
- Join a Wi-Fi access point using PSP network APIs.
- Bind a UDP socket on port 39000.
- Send HELLO and controller-state updates to limited broadcast address `255.255.255.255`.
- Receive AUDIO_DATA datagrams and validate the ICE1 header and 1,024-byte PCM payload.
- Reject duplicate and stale/out-of-order audio sequence numbers; count forward sequence gaps using wrap-safe unsigned arithmetic.
- Queue PCM for a separate audio worker and play it through PSP audio hardware.
- Display a local 480×272 dashboard scaffold and an Audio Diagnostics page.

The audio queue has 16 packet slots and a 4-packet prebuffer. A PSP kernel semaphore protects queue state, packet copies and audio counters. The audio worker counts playback-underrun episodes after startup when it needs a packet and the queue is empty; it counts once until audio resumes, rather than incrementing on every empty-queue poll. The receive loop drains up to 32 datagrams per iteration while retaining a bounded batch so input/UI processing can run.

### Audio diagnostics

From the home screen, press SELECT to open Audio Diagnostics. The screen distinguishes:
- UDP RX: all datagrams read from the socket.
- VALID: structurally valid audio datagrams.
- INVALID: malformed or unexpected datagrams.
- Q ERR: failures inserting accepted audio into the queue.
- RX/QUEUE: packets accepted by the audio queue (not raw socket receives).
- PLAYED, Q DROP, PLAY ERR and QUEUE: playback and queue statistics.
- LOSS: estimated forward sequence gaps.
- DUP and REORD: duplicate and stale/out-of-order sequence arrivals.
- MAX BATCH and BATCH LIMIT HITS: receive-drain batch observations.

Sequence-gap loss is inferred at the receiver; it does not identify whether a packet was lost over Wi-Fi or elsewhere. Batch-limit hits are a diagnostic signal, not proof of a root cause. UNDERRUN counts queue-starvation episodes observed by the audio worker after playback has started. One continuous empty-queue period counts once; the counter rearms when a packet is dequeued. It is not a count of missing network packets and does not by itself identify the cause of an audible gap.

The local dashboard's app pages remain placeholders, the media strip is static, and Wi-Fi/Bluetooth graphics are decorative rather than live telemetry. The phone-driven display transport is not implemented.

## 3. Python development gateway

The optional gateway provides:
- UDP server for HELLO/PING/PONG and input diagnostics.
- Shared Python implementation of the v1 packet format.
- Audio sender with generated-tone mode.
- FFmpeg-backed file mode that converts supported source files to 44.1 kHz, stereo, signed 16-bit little-endian PCM and sends the existing AUDIO_DATA packet format.

File mode requires FFmpeg installed on the sender host. It does not turn the gateway into the intended iPhone host, nor does source-level support prove file playback on PSP hardware.

The sender seeds its sequence from a monotonic clock so a restarted sender is less likely to restart below the sequence number already accepted by a running PSP receiver.

## 4. Network and protocol boundary

The prototype uses UDP port 39000 and a 14-byte ICE1 header. UDP does not guarantee delivery or ordering. The PSP rejects duplicate/stale audio packets and counts forward sequence gaps, but does not retransmit missing audio or recover lost packets.

The PSP sends HELLO and INPUT_STATE to limited broadcast. The Python audio sender targets a manually supplied PSP IP. Discovery, pairing, authentication, session ownership, capability negotiation and a complete reconnect state machine remain future work.

## 5. Vehicle audio path

```text
Future iPhone audio source
          │
       Wi-Fi/UDP
          │
     PSP PCM playback
          │
  3.5 mm headphone output
          │
         AUX
          │
     Car stereo
```

The PSP must remain in the path. Vehicle installation, secure mounting, safe cable routing, charging and heat testing remain future work.
