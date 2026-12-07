# Documentation

PSP-ICE documentation is organized by topic:

| Page | What it covers |
|---|---|
| [Architecture](architecture.md) | System roles, data flow, current implementation boundary and development phases |
| [Hardware](hardware.md) | PSP/phone targets, car audio connection and installation considerations |
| [Protocol](protocol.md) | UDP header, audio/input payloads, sequence filtering and diagnostics |
| [Development setup](development-setup.md) | Python tests, PSP build, tone/file streaming and on-device diagnostics |
| [Development roadmap](roadmap.md) | Completed prototype work and outstanding product work |
| [Changelog](../CHANGELOG.md) | Notable project milestones |

## Project status at a glance

PSP-ICE is an early prototype. The PSP source implements UDP input transmission, buffered PCM reception/playback, sequence filtering and a local dashboard scaffold with an Audio Diagnostics screen. The Python development sender supports generated test tones and FFmpeg-decoded audio files.

The recorded end-to-end audio test is still the MacBook sender → iPhone Personal Hotspot → PSP receiver. The iPhone companion app and iPhone-originated audio sender are not implemented. Production pairing/reconnect and phone-driven display transport are also future work. FFmpeg file streaming has been added to the sender, but playback of file mode on physical PSP hardware still needs verification.

## Documentation conventions

- **Implemented** means code for the feature exists in the repository.
- **Tested** means the project has recorded a successful test on actual hardware or a reproducible development setup.
- **Proposed** means a design has been documented but is not an implemented feature.
- **Planned** means future work, not a current capability.
- **Unverified** means the implementation exists or is intended, but the relevant test has not been recorded.

When code and documentation disagree, treat the code as evidence of current behaviour and record the discrepancy rather than assuming the intended design is already implemented.
