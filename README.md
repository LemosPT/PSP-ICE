[![Playstation fonts](https://see.fontimg.com/api/rf5/M3zx/NTIwYWY0MzA3ZTEwNGJkZjkzZTVmNmQ3ZTI1NzIxNGMub3Rm/UFNQLUlDRQ/phatboyslim.png?r=fs&h=130&w=2000&fg=0096FF&bg=FFFFFF&tb=1&s=65)](https://www.fontspace.com/category/playstation)

<p align="center"><a href="https://lemospt.github.io/PSP-ICE/">🌐 Visit the PSP-ICE website</a> · <a href="docs/README.md">Documentation</a></p>

**PSP In-Car Entertainment** — a phone-powered, CarPlay-inspired infotainment system that turns a Sony PSP into an in-car display, physical controller, and **audio playback device**.

> [!IMPORTANT]
> PSP-ICE is CarPlay-inspired; it is not an Apple CarPlay implementation or certification.

## Core architecture

The PSP is deliberately part of the audio path. The iPhone is the intended end-user host and audio source; it is planned to send digital audio and interface/control data to the PSP over local Wi-Fi. The PSP plays received audio through its 3.5 mm headphone output, which connects to the car stereo's AUX input.

```text
                 iPhone
       (planned companion app + audio source)
                    ⇅
             Local Wi-Fi / UDP
          (audio, UI data, controls)
                    ⇅
              Sony PSP
       (display + physical controls
            + audio playback)
                    │
             3.5 mm output
                    │
                 AUX cable
                    │
               Car stereo
```

The PC/Linux gateway is an optional development and test tool. It is not required in the intended final car installation.

## Responsibilities

### iPhone (intended host; companion app not implemented)
- Planned companion app, application logic, pairing, metadata and media controls.
- Intended to supply audio to the PSP over the local Wi-Fi link.
- Planned UI data for the PSP's native 480×272 display.
- Receives PSP input and maps it to app/media actions.
- Spotify is an integration target, but the permitted and technically viable way to obtain audio for forwarding must be established. Spotify App Remote should not be assumed to expose decoded audio.

### PSP
- Runs the PSP-ICE homebrew client under custom firmware.
- Connects to a local Wi-Fi access point.
- Receives audio packets and plays PCM through its own audio hardware.
- Displays the intended infotainment UI at 480×272 (phone-driven UI transport/rendering remains future work).
- Sends physical button/analog input to the host.

### Car
- Receives sound from the PSP's 3.5 mm headphone output through AUX.

## Connectivity

- **Intended end-user link:** iPhone Personal Hotspot ↔ PSP over local Wi-Fi.
- **Transport prototype:** UDP on port `39000`.
- **Recorded development setup:** iPhone Personal Hotspot with both PSP and MacBook connected; the MacBook ran the Python sender and the PSP played the received PCM audio.
- The MacBook/Linux gateway is a temporary development audio/test host; the iPhone companion-app sender is not implemented yet.
- The PSP sends HELLO and input packets to limited broadcast address `255.255.255.255`; the Python audio sender targets a manually supplied PSP IP.
- Discovery, pairing, iOS local-network permissions, reconnect behaviour and hotspot compatibility still need implementation/testing.

## Audio

The current PSP audio transport uses:
- Signed 16-bit little-endian PCM
- Stereo
- 44,100 samples/second
- 256 audio frames per UDP packet
- 1,024-byte PCM payload plus the 14-byte PSP-ICE header
- About 5.8 ms of audio per packet

The PSP buffers incoming PCM and plays it using the PSP audio API. Its 3.5 mm output connects to the car AUX input.

The Python development sender supports two sources:
- A generated 440 Hz test tone (default).
- Audio files decoded by FFmpeg to the PSP's fixed PCM format (MP3, WAV, FLAC and other FFmpeg-decodable inputs).

File streaming is a sender capability, not evidence that the iPhone app exists or that file-mode playback has been validated on PSP hardware.

**Recorded test:** MacBook test sender → iPhone Personal Hotspot → PSP UDP receiver → PSP audio output. Clean generated-tone playback was confirmed in this setup. The iPhone provided the network; it was not the audio sender.

## Interface direction

A dedicated music-first automotive dashboard inspired by BMW iDrive and Apple CarPlay, without copying proprietary assets or claiming official affiliation.

Design goals:
- Dark, high-contrast interface with restrained accents.
- Large, readable tiles and playback controls.
- Designed specifically for 480×272; do not shrink a phone UI onto the PSP.
- Physical PSP controls for navigation, selection, back and media actions.
- Now Playing view with album artwork, track title, artist, progress and controls.
- Clear connection and playback status.

The PSP source includes a local 480×272 dashboard scaffold with six selectable tiles and D-pad navigation. Its app pages are placeholders, the media strip is static, and Wi-Fi/Bluetooth graphics are not live telemetry. Phone-driven UI data and end-to-end display transport are not implemented.

The home screen shows estimated sequence-gap loss. Press **SELECT** to open the Audio Diagnostics screen; press **CIRCLE** or **SELECT** to return home. The diagnostics page distinguishes raw UDP receives, valid audio datagrams, queue acceptance, playback, drops/errors, sequence gaps/duplicates/reordering and receive-batch statistics. These counters help localize problems but do not by themselves identify where network loss occurred.

## Development status

**Early prototype — PSP controller input and networked PSP audio playback have been demonstrated using a PC development sender/gateway.**

- [x] PSP ↔ development host UDP networking
- [x] PSP controller input sent to development host
- [x] PSP UDP PCM audio receiver and buffered playback
- [x] Python generated-tone sender
- [x] Python FFmpeg-backed audio-file sender (PSP file-mode playback still unverified)
- [x] Duplicate and stale/out-of-order audio packet rejection
- [x] Local dashboard scaffold and Audio Diagnostics screen in source
- [x] UDP receive-loop instrumentation and bounded 32-datagram receive batch
- [x] Clean generated-tone playback over the iPhone Personal Hotspot network (MacBook used as sender)
- [ ] Current PSP source build and full hardware regression test after recent changes
- [ ] Native iPhone companion app
- [ ] iPhone-originated audio sender
- [ ] Validate a viable/legal audio source and Spotify integration constraints
- [ ] Phone-driven PSP infotainment UI and display transport
- [ ] Pairing, discovery and reconnect state machine
- [ ] Car installation and mounting
- [ ] PDF documentation and user manual

## Repository layout

- `psp/` — PSP homebrew client
- `gateway/` — optional PC/Linux/macOS development and test tools
- `protocol/` — transport specification
- `docs/` — project documentation and developer setup
- `tools/` — development/testing utilities
- `hardware/` — hardware notes and schematics (see documentation)
- `companion/` — planned iPhone companion app (not implemented yet)

## Documentation

Start with the [documentation index](docs/README.md), or go directly to the [development setup guide](docs/development-setup.md) and [development roadmap](docs/roadmap.md). See the [changelog](CHANGELOG.md) for notable milestones.

## Community

[PSP-ICE | Official Community ❄️](https://discord.gg/fgsxAYRT6K)
