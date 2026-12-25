# Changelog

All notable changes to ORION are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow
[Semantic Versioning](https://semver.org/). Each release's notes on GitHub are
taken from its section below.

## [Unreleased]

### Added

- System panel with live ESP8266 facts (CPU clock, uptime, free RAM, code and
  settings storage, flash, Wi-Fi clients and channel, relay cycles, last reset
  reason, chip ID, NodeMCU version), served by the new `GET /api/sys`.
- The ICS signal R ("Received"), missing from the list before.
- README: the full name and screenshots of the dashboard's three tabs. `make social`
  renders the GitHub social preview image.
- Hardware-in-the-loop tests (`make hil`) with pytest: boot, access point, web page
  and captive portal, run against a board on a serial port.

### Changed

- The control page is redesigned as a ship's console. On a 16:9 desktop screen, from
  1366×768 to 4K, it is a full-screen dashboard in three columns that scales with the
  screen and never scrolls, with the tabs in the top bar; on a phone it is one column.
  Status messages appear briefly and then hide.
- The header spells out "Optical Relay for Information and Operational Navigation",
  with the ORION initials highlighted, animated, and lit while the output is on.
- Ship signals are listed with their meanings and a search box; tap a letter to send.
- Telemetry shows the job's state, mode, pass, unit, switch rate and progress.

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
