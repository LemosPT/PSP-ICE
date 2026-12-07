# PSP-ICE Development Roadmap

This roadmap separates implemented prototype work, recorded tests and intended product work. It is a planning document, not a promise that every item is scheduled.

## Current milestone

**Early prototype — PSP audio reception, sequence filtering, local dashboard/diagnostics and a PC-side audio sender are implemented; end-user phone integration remains future work.**

Implemented in the current source:
- PSP UDP networking and controller input sent to a development host.
- Python PC-side gateway, protocol test client and packet-codec self-test.
- Python sender for a generated 440 Hz tone and FFmpeg-decoded audio files.
- 44.1 kHz stereo signed 16-bit PCM playback through the PSP headphone output.
- Duplicate and stale/out-of-order audio packet rejection before queueing.
- Forward sequence-gap accounting with unsigned 32-bit wraparound handling.
- Audio queue semaphore mutex, 16 packet slots, 4-packet prebuffer and queue/playback counters.
- Local PSP GU dashboard scaffold with six selectable tiles, D-pad navigation, Cross to open and Circle to return.
- Audio Diagnostics screen, opened with SELECT from the home screen.
- UDP receive-loop counters for raw datagrams, valid audio datagrams, invalid datagrams, queue errors, maximum batch size and batch-limit hits. The receive batch limit is 32.

Recorded test setup:
- iPhone Personal Hotspot used as the access point while a MacBook runs the Python sender and the PSP receives audio.
- Clean playback of the generated PCM test tone has been recorded in this setup.
- Source-level changes for the later receiver/UI/sender work were reviewed, but the PR descriptions explicitly leave PSP build and/or hardware validation outstanding. In particular, FFmpeg file-mode playback still needs a physical PSP test.

The dashboard is a local UI scaffold, not the completed phone-driven infotainment interface. Its app pages are placeholders; the Wi-Fi/Bluetooth indicators are decorative, and the media strip is static. Do not treat diagnostics counters as proof that every source of packet loss has been identified.

The iPhone is not yet the audio sender. The companion app and end-to-end PSP display transport are not implemented.

## Prioritized next phases

### P0 — Validate and stabilize the existing prototype

- [ ] Build the current PSP source with the documented PSPSDK toolchain and record the result.
- [ ] Run a repeatable physical-PSP smoke test after the recent receive-loop, diagnostics and graphics changes.
- [ ] Test generated-tone and FFmpeg file streaming on PSP hardware; record duration, audible quality and diagnostic-counter results.
- [ ] Run longer playback sessions under varied Wi-Fi conditions and investigate sequence gaps, queue drops and receive-batch-limit hits.
- [ ] Add a dedicated playback-underrun counter if it can be measured reliably; the current code does not expose one.
- [ ] Add automated CI for Python protocol tests.
- [ ] Validate the canonical button-bit mapping with PSP hardware and gateway diagnostics.

### P1 — Make the phone-to-PSP connection viable

- [ ] Define a connection lifecycle: startup, HELLO, peer selection, timeout, disconnect and reconnect.
- [ ] Replace or supplement limited-broadcast assumptions with a robust pairing/manual-address path.
- [ ] Validate iOS local-network permission and Personal Hotspot behaviour on target devices.
- [ ] Define capability/version negotiation before companion-app integration.

### P2 — Implement the iPhone host

- [ ] Create the native iPhone companion-app project.
- [ ] Implement session/network handling for protocol v1.
- [ ] Select a technically and legally viable audio source path.
- [ ] Implement the iPhone-originated PCM sender.
- [ ] Add metadata and playback controls within provider/platform API limits.

### P3 — Complete the PSP infotainment experience

- [ ] Implement the phone-driven PSP-native 480×272 dashboard and Now Playing screen.
- [ ] Define and implement a display-update format.
- [ ] Benchmark throughput, frame size, latency and memory use on PSP hardware.
- [ ] Integrate PSP input with the companion app.

### P4 — Vehicle integration and release readiness

- [ ] Test PSP headphone output → AUX → car stereo in the vehicle.
- [ ] Design a secure mount and safe cable/power routing.
- [ ] Test heat, charging and longer sessions.
- [ ] Document installation, setup, recovery and known limitations.
- [ ] Prepare screenshots/demo and a user manual.

## Out of scope for the first usable milestone

Navigation, phone calls, broad multi-provider support and deeper vehicle integration are later possibilities. They should not block a reliable music-first prototype.

## Status terminology

- **Done / implemented:** code exists in the current source.
- **Tested:** verified by a recorded hardware or reproducible development test.
- **Planned:** intended future work.
- **Unverified:** not enough evidence to claim support.
