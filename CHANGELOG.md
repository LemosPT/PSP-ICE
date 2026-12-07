# Changelog

Notable project-level changes. This is a concise milestone log, not an exhaustive list of every commit.

## 2026-12-05

- Reject duplicate and stale/out-of-order audio packets before queueing, using unsigned half-range sequence arithmetic for 32-bit wraparound.
- Fix PSP dashboard frame setup, sprite vertex layout, color definitions and text-buffer capacity.
- Initialize the audio queue semaphore unlocked so its first lock can succeed.
- Seed sender sequence numbers from a monotonic clock so restarting the Python sender does not make a running PSP receiver reject the new stream as stale.
- Add a native Audio Diagnostics screen, opened with SELECT from the home screen.
- Increase the bounded UDP receive-drain batch from 8 to 32 datagrams and add socket/validation/queue/batch counters.
- Add FFmpeg-backed file streaming to the Python sender, decoding supported inputs to the existing PSP PCM format. PSP hardware playback of file mode remains to be verified.

## 2026-11-13

- Aligned Python gateway controller button-bit constants with the PSP C v1 mapping and added regression assertions.
- Updated protocol, architecture, setup, PSP and roadmap documentation for the local dashboard scaffold and audio queue synchronization.
- Clarified that the 60,000-byte limit belongs to the Python codec, not a proven end-to-end PSP payload limit.

## 2026-11-05

- Clarified in the README that PSP-ICE is CarPlay-inspired and is not an Apple CarPlay implementation or certification.

## 2026-11-04

- Added a PDF documentation/user-manual item to the project status checklist.

## 2026-10-31

- Shifted the architecture toward an audio-first design in which the PSP remains the audio playback endpoint.
- Added/updated the PCM packet format and development audio sender/receiver work.
- Recorded the PSP audio receiver and hardware audio-routing prototype milestones.

Earlier history can be explored in the [GitHub commit history](https://github.com/LemosPT/PSP-ICE/commits/main/).
