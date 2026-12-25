<h1 align="center">ORION</h1>

<p align="center">
  <b><ins>O</ins></b>ptical <b><ins>R</ins></b>elay for <b><ins>I</ins></b>nformation and <b><ins>O</ins></b>perational <b><ins>N</ins></b>avigation
</p>

<p align="center">
  <a href="https://github.com/msneloy/ORION/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/msneloy/ORION/actions/workflows/ci.yml/badge.svg"></a>
  <a href="https://github.com/msneloy/ORION/releases"><img alt="Latest release" src="https://img.shields.io/github/v/release/msneloy/ORION?include_prereleases"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-green.svg"></a>
</p>

<p align="center">
  <img src="docs/dashboard-transmit.png" width="100%" alt="ORION dashboard on a 1920×1080 screen, sending SOS: message and transmission settings on the left, telemetry, distress buttons, manual key and ESP8266 system stats in the middle, and the International Code of Signals list on the right">
</p>

ORION turns a cheap ESP-01S relay board into a signalling light you control from a
phone. Connect a light, join its Wi-Fi, type a message, and ORION flashes it in Morse
code or another signalling method. The light can be a ship's signal lamp, a string of
LED bulbs, a mast light, an emergency beacon or a lighthouse.

No app, no internet and no account needed. Free and open source.

## What you need

| Part | Notes |
| --- | --- |
| **ESP-01S** module | The "S" version, 1 MB flash. Its blue LED is on GPIO2. |
| **ESP-01S Relay v1.0** board | 5 V, single relay on GPIO0, often sold together with the ESP-01S |
| **USB adapter for ESP-01** (CH340) | Only needed for flashing. One with a PROG/UART switch is easiest. |
| 5 V power supply and your lamp | The relay switches up to 10 A; see [Lamps and relay wear](#lamps-and-relay-wear) |

## Install

**Easiest: the web flasher.** Open **<https://msneloy.github.io/ORION/>** in Chrome or
Edge, plug in the ESP-01S on its USB adapter, and press **Connect**. Tick *Erase device*
for a first install. Leave it unticked when updating, to keep your settings.

**Command line:** download `orion.bin` from the
[latest release](https://github.com/msneloy/ORION/releases/latest) and run:

```sh
pip install esptool
esptool --chip esp8266 erase-flash                # first install only
esptool --chip esp8266 write-flash 0x0 orion.bin
```

## First use

1. Put the ESP-01S on the relay board and power it with 5 V.
2. Join the open Wi-Fi network **ORION-XXXX**. The control page opens by itself;
   otherwise go to <http://192.168.4.1/>.
3. In **Settings**, set a **Wi-Fi password**, and optionally a web login (user `orion`).
   Until you do, anyone within Wi-Fi range can control the light.
4. Press and hold the round **key pad** at the bottom of the page. The relay should click
   on only while it is held. **If the relay is on while idle, untick *Active low*.**
   Batches of this board differ, so check every new board.
5. Type a message and press **TRANSMIT**. Tick *Repeat until stopped* to loop it.

The blue LED on the ESP-01S flashes whatever the lamp is sending, so you can check a
transmission without looking at the lamp.

## The control page

A full-screen dashboard that fills any 16:9 display, from 1366×768 to 4K, with no
scrolling. It is served by the module itself, so it works with no internet. The
**Transmit** tab is shown at the top of this page; the other two tabs are below.

**Crypto** tab:

<p align="center">
  <img src="docs/dashboard-crypto.png" width="100%" alt="Crypto tab: one-time pad generator on the left, decryption of received text on the right">
</p>

**Settings** tab:

<p align="center">
  <img src="docs/dashboard-settings.png" width="100%" alt="Settings tab: network, web login, station call sign and output options">
</p>

The top bar holds the tabs, the live output lamp, the job state, the network name, a
UTC clock and **STOP**, which is always visible.

- **Message:** type, tick *Repeat until stopped*, press **TRANSMIT**. **STOP** is always
  at the top.
- **Telemetry:** a lamp that lights with the output, the job's state, mode, pass, unit
  and progress, the measured switch rate and a relay-wear estimate.
- **Distress:** SOS in Morse, or the ICS signal NC, repeated until stopped.
- **Ship signals:** every International Code of Signals letter with its meaning. Search
  ("fire", "pilot", "tug"), then tap a letter to send it.
- **Manual key:** the output is on while you hold it.
- **System:** live facts from the ESP8266: CPU clock, uptime, free RAM, code and
  settings storage, flash, Wi-Fi clients and channel, relay cycles, the reason for the
  last reset, chip ID and NodeMCU version. (The ESP8266 has no temperature sensor and
  NodeMCU reports no CPU load, so neither is shown.)
- **Crypto** and **Settings** tabs: one-time pads and decryption; Wi-Fi, login, call
  sign and output options.
- The UTC clock comes from your phone or computer: the module has no clock of its own.

## Transmission modes

| Mode | What it is | Use |
| --- | --- | --- |
| Morse (ITU) | International Morse, 1–40 WPM (default 8), prosigns `<AR> <BT> <KN> <SK> <AS> <SOS>` | Signal lamp, distress |
| Flashing-light procedure | Morse wrapped as `AA AA AA DE <callsign> <BT> … <AR>` (International Code of Signals) | Calling another ship |
| ICS single-letter signals | Every letter listed with its meaning, searchable; tap one to send it: O man overboard, U running into danger, V/W assistance… | Standard short signals |
| Tap code | 5×5 square as flash groups (row, then column; K = C) | Simple, low-rate signalling |
| Light rhythm (IALA) | F, Fl, Fl(n), LFl, Q, VQ, UQ, Iso, Oc, Mo(X) with period; cardinal, isolated-danger and safe-water presets | Lighthouses and buoys |
| Optical serial 8N1 | UART framing: a phototransistor on any UART RX pin decodes it | Machine to machine |
| Manchester | Self-clocking IEEE 802.3 coding | Machine to machine |

**Resume after power loss** stores the current job on the module, so a beacon restarts
by itself after a power cut. STOP clears it.

### Ciphers

Encryption runs **in your browser**: the key never crosses the Wi-Fi, and only cipher
text reaches the device.

| Cipher | Strength |
| --- | --- |
| One-time pad | Unbreakable **if** the pad is random, at least as long as the message, and never reused. The Crypto tab generates pads; print two copies, one per station. |
| Vigenère, Caesar, Atbash | Hides text from casual readers only. Not secure against a real adversary. |

Ciphers work on letters A–Z. Digits are spelled out (`0600` becomes `ZEROSIXZEROZERO`)
and the text is sent in 5-letter groups. The Crypto tab also decrypts.

## Lamps and relay wear

- **Relays wear out by switch count.** The board's SRD-05VDC-SL-C relay is rated for about
  100,000 switches at full load. A looping SOS is about 4,000 switches an hour, roughly a day
  at full load. While a message loops, the page shows the measured rate and the
  estimated relay life. For a permanent beacon, replace the relay with a MOSFET (DC
  lamps) or solid-state relay (AC lamps), and lower *Shortest segment* to 10 ms.
- **Mains LED bulbs with built-in drivers** can take 100–500 ms to light, which swallows
  Morse dots. Incandescent, halogen and directly driven DC LEDs work best.
- **Mains wiring:** the relay can switch 250 V AC. Wire it only when unplugged, and enclose it.

## Responsible use

Sending a false distress signal (SOS, NC, Mayday) is illegal in nearly every country and
puts rescuers at risk. A light that imitates a charted aid to navigation can wreck ships,
so do not show IALA rhythms where they could be mistaken for a real one.

## How it works

ORION is written in Lua and runs on the [NodeMCU](https://github.com/nodemcu/nodemcu-firmware)
firmware, built with only the modules it needs and a 64 KB **Lua Flash Store (LFS)**.
The Lua code, the gzipped web page and the version string are compiled into the LFS
image and run straight from flash. They take almost no RAM and leave the file system
for settings only.

| Measured on an ESP-01S | Result |
| --- | --- |
| Free heap, ORION running and idle | ~35 KB |
| 512-character message, any mode | Starts in 130–240 ms with 28–30 KB free |
| `PARIS` at 12 WPM (5,000 ms) | 4,985 ms after the first segment |
| 100-byte serial frame at 40 ms/bit (42,800 ms) | 42,762 ms: no drift over 1,070 segments |

Encoders stream one character at a time while the player runs, so message length never
affects RAM. The player schedules every segment against an absolute deadline, so timer
latency never adds up.

**Flash layout** (1 MB): NodeMCU firmware at `0x0`, then the LFS image (`0x72000` for the
current firmware, read from the firmware's partition table by `tools/lfs_offset.lua`),
then the SPIFFS file system with `config.json` and `job.json`. `orion.bin` covers the first
two, so flashing it never touches your settings.

### Receiver frame format (serial and Manchester)

```text
0x55 0x55 | 0x02 | payload bytes | 0x03 | XOR of payload bytes
```

- **Serial 8N1:** LSB first. Light ON = logic 0 (start bit), OFF = logic 1 (idle, stop bit).
- **Manchester:** LSB first. Bit 0 = ON→OFF, bit 1 = OFF→ON.

### HTTP API

| Request | Body / result |
| --- | --- |
| `GET /api/status` | `{state, mode, pos, len, rep, reps, unit, out, heap, rate, version}`; `rate` is measured switches per hour |
| `GET /api/sys` | Chip facts as NodeMCU reports them: `{hw, lfs, sw, fs, boot, cpu, up, heap, clients, ch, switches}` |
| `POST /api/send` | `{mode, text, wpm, tap_ms, bit_ms, light:{kind,n,period,letter,lfl}, repeat, gap, persist}` |
| `POST /api/stop` | Stops and clears resume |
| `POST /api/manual` | `{on: true\|false}`. An "on" switches itself off after 10 s. |
| `GET` / `POST /api/config` | Settings. Passwords are never returned. |
| `POST /api/factory` | Erases settings and restarts |

## Development

**Tools:** Lua 5.1 with [busted](https://lunarmodules.github.io/busted/),
[luacheck](https://github.com/lunarmodules/luacheck) and
[luacov](https://github.com/lunarmodules/luacov) from LuaRocks; esptool; make; and podman
or docker for the firmware build.

```sh
sudo dnf install compat-lua luarocks make podman     # Fedora; adapt for your OS
luarocks --lua-version 5.1 --local install busted
luarocks --lua-version 5.1 --local install luacheck
luarocks --lua-version 5.1 --local install luacov
pip install -r requirements.txt
```

```text
make check        lint and unit tests (what CI runs)
make coverage     unit tests with a coverage report
make hil          hardware-in-the-loop tests on a real board (see hil/README.md)
make firmware     build NodeMCU at the pinned commit, in a container
make image        build/orion.bin: firmware + LFS image
make update       flash only the ORION code (fast; settings kept)
make flash        flash firmware + ORION (settings kept)
make flash-clean  erase the chip, then flash (factory state)
```

`PORT=/dev/ttyUSB0` is the default. The NodeMCU commit and the build container are
pinned in the `Makefile`. Our NodeMCU configuration (module list, LFS size, LFS boot) is
in `firmware/config/`.

The unit tests run the real `src/` modules under Lua 5.1, the version NodeMCU uses, with
the NodeMCU modules mocked in `spec/helpers/nodemcu.lua`. The hardware-in-the-loop tests
in [`hil/`](hil/README.md) run against a real board; their README lists what is done and
the next steps, if you would like to help.

**On the chip:** after reset the output is forced off, then ORION waits 3 s. Type
`ORION_ABORT = true` at the serial console (115200 baud) during the wait to stay at the
Lua prompt.

| Path | Role |
| --- | --- |
| `src/_init.lua` | Boot from LFS: output off, 3 s abort window |
| `src/main.lua` | Starts the access point, DNS, output, HTTP server and resumed job |
| `src/kstr.lua` | On/off timing strings and the streaming-encoder contract |
| `src/enc_*.lua` | Morse, tap code, light rhythms, serial/Manchester |
| `src/player.lua` | Deadline-based playback |
| `src/relay.lua` | Output on GPIO0, LED mirror on GPIO2, switch counter |
| `src/job.lua` | Validates requests, picks the encoder, resume, switch-rate estimate |
| `src/httpd.lua`, `src/dns.lua`, `src/wifi_ap.lua` | Web server, captive portal, access point |
| `www/index.html` | Web UI, including the browser-side ciphers |
| `site/` | Web flasher page (ESP Web Tools), published to GitHub Pages |
| `tools/` | Build helpers: page embedding, LFS offset |

### Releasing

1. Move the *Unreleased* notes in `CHANGELOG.md` under a new version heading.
2. Commit, then `git tag vX.Y.Z && git push origin main vX.Y.Z`.
3. CI builds `orion.bin` from the tagged source, publishes a GitHub Release with
   checksums and the changelog section as notes, and updates the web flasher.
   `v0.x` and `-rc` tags are marked as pre-releases.

## License

MIT. See [LICENSE](LICENSE). The release image also contains NodeMCU, the Espressif
SDK and lwIP; see [THIRD_PARTY.md](THIRD_PARTY.md).
