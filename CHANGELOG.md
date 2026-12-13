# Changelog

All notable changes to ORION are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow
[Semantic Versioning](https://semver.org/). Each release's notes on GitHub are
taken from its section below.

## [Unreleased]

## [0.1.0] - 2026-12-13

First public pre-release. Runs on an ESP-01S plugged into the off-the-shelf
"ESP-01S Relay v1.0" board.

**Flash it:** use the web flasher at <https://msneloy.github.io/ORION/> (Chrome or
Edge), or `esptool --chip esp8266 write-flash 0x0 orion.bin`. Erase the chip first
for a clean install. Updating without erasing keeps your settings.

### Added

- Transmission modes: International Morse (1–40 WPM, prosigns), the International
  Code of Signals flashing-light procedure and single-letter signals, tap code,
  IALA light rhythms (F, Fl, LFl, Q, VQ, UQ, Iso, Oc, Mo, cardinal presets),
  optical serial 8N1 and Manchester framing.
- Browser-side ciphers (one-time pad, Vigenère, Caesar, Atbash), a pad
  generator and a decoder. Keys never leave the browser.
- Open Wi-Fi access point with captive portal, optional WPA2 password and web
  login, set from the web UI.
- Simple first screen (message, repeat until stopped, transmit, SOS) with all
  other options below.
- The ESP-01S blue LED mirrors the output. Settings for output polarity and LED mirroring.
- Manual key pad that works on touchscreens, with a 10 s safety cut-off.
- Measured switches per hour and estimated relay life while looping.
- Resume after power loss for unattended beacons.
- Code, web page and version run from the Lua Flash Store. Messages of any length are
  encoded while they play, with drift-free timing.

### Known limitations

- Relay polarity differs between batches of the relay board. Check it with the key pad
  and untick *Active low* if the relay is on while idle.
- A mechanical relay wears out after roughly 100,000 switches at full load. Use a
  MOSFET or solid-state relay for permanent beacons and the serial and Manchester modes.

[Unreleased]: https://github.com/msneloy/ORION/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/msneloy/ORION/releases/tag/v0.1.0
