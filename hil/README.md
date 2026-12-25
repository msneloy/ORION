# Hardware-in-the-loop tests

The unit tests (`make check`) run ORION's Lua code on a PC, with the NodeMCU modules
mocked. The tests in this folder run against a **real board**. They talk to it over its
serial console and its Wi-Fi, and check what the firmware actually does on the chip.

They are written with [pytest](https://docs.pytest.org/). They are **not** part of CI,
because CI has no board attached (see [Running in CI](#running-in-ci)).

## What you need

- An ESP-01S on the "ESP-01S Relay v1.0" board, flashed with ORION.
- A USB adapter for the ESP-01, the same CH340 one used for flashing.
- A computer with Wi-Fi, for the `wifi` tests.
- Python 3.10 or later.

## Setup

From the repository root:

```sh
python3 -m venv .venv
.venv/bin/pip install -r hil/requirements.txt
```

Versions are pinned in `hil/requirements.txt`. `make hil` uses `.venv` when it exists.

## Running

| Command | What it runs |
| --- | --- |
| `make hil` | Everything. Tests skip themselves when their hardware isn't there. |
| `make hil HIL_ARGS="-m board"` | Only the serial-port tests. This resets the board. |
| `make hil HIL_ARGS="-m wifi"` | Only the network tests. |
| `make hil HIL_ARGS="--flash -v"` | Write the current code first (`make update`: settings are kept), then test. |
| `make hil HIL_ARGS="-v -k 'send'"` | Tests whose name matches `send`. |
| `make hil PORT=/dev/ttyUSB1` | Another serial port. |

Options: `--port`, `--baud`, `--flash`, `--host` (default `192.168.4.1`) and
`--ui-pass` (needed if a web login is set). Run `.venv/bin/python -m pytest hil --help`
to see them.

Results go to `hil/report.xml` (JUnit format). The serial console captured during the
run goes to `hil/serial.log`. Both are git-ignored.

**Wi-Fi tests:** the computer must be joined to the board's access point (`ORION-XXXX`).
That network has no internet, so:

- join it just before the run and switch back afterwards;
- some systems switch back to a network with internet on their own. If several tests
  fail with "No route to host", check which network you are on.

**Ground rules for the suite:**

- Never erase the chip or call `/api/factory`. That wipes the saved settings.
- A test that changes a setting puts the original back in its teardown.
- Don't change firmware behaviour to make a test pass. A failure on real hardware is a
  finding: open an issue, and mark the test `xfail(strict=True)` with the issue link.

## Layout

| File | Role |
| --- | --- |
| `conftest.py` | Command-line options and shared fixtures: `port`, `flashed`, `board`, `api` |
| `orion.py` | Plain Python helpers: `Board` (serial log, `wait_for`, `reset`), `Api` (HTTP, `raw`), `lua_const` |
| `pytest.ini` | Markers (`board`, `wifi`, `timing`), `--strict-markers`, JUnit format |
| `test_boot.py` | Step 1 |
| `test_web.py` | Step 2 |
| `test_api.py` | Step 3 |

Expected values come from the firmware source, not from numbers typed into the test.
`lua_const("job", "MAX_TEXT")` reads `local MAX_TEXT = 512` from `src/job.lua`. Formulas,
such as the Morse unit `floor(1200 / wpm)`, mirror `src/` and cite the function they
follow.

## Status

| Step | Test file | Checks | State |
| --- | --- | --- | --- |
| 1. Boot | `test_boot.py` | After a reset: version line, 3 s start delay, access point at 192.168.4.1, no Lua errors | Done |
| 2. Access point and page | `test_web.py` | Status JSON, page served gzipped and whole, captive-portal redirect, no passwords in `/api/config` | Done |
| 3. API, valid and malformed | `test_api.py` | Every mode's unit, 400s with the firmware's error text, bad settings refused, 413 for oversized requests | Done; one known failure: [#1](https://github.com/msneloy/ORION/issues/1) |
| 4. Settings survive a reboot | `test_settings.py` | | To do |
| 5. Stop and replace a job | `test_job.py` | | To do |
| 6. Relay timing | `test_timing.py` | | To do |
| 7. CI on a self-hosted runner | | | Proposal only |

## Known issues

- [#1](https://github.com/msneloy/ORION/issues/1): a request with headers over 4 KB makes
  the board reboot (software watchdog) instead of answering 413. The test is
  `test_oversized_request_is_refused[headers too long]`, marked `xfail`. The board takes
  about 15 s to come back, so tests that run right after it may fail to connect.
- A second software-watchdog reset was seen with no test running. Its trigger is not
  known. If you see `Last reset: sw watchdog` in the dashboard's System panel, note what
  happened just before and add it to #1.

## Next steps

Help is welcome. Each step is one test file and one small pull request. Run it on a
board before opening the PR, and paste the pytest summary line into it.

### 4. Settings survive a reboot: `test_settings.py`

Settings live in `config.json` in SPIFFS ([src/config.lua](../src/config.lua)).
`POST /api/config` saves them ([src/httpd.lua](../src/httpd.lua), `apply_config`).

- Read `/api/config` and keep the originals.
- Post new values for settings that do **not** restart the access point: `callsign`,
  `min_unit`, `led_mirror`.
- Reset the board with `board.reset()`, wait for the access-point line, then wait for the
  API with `api.wait_up()`.
- Check that the new values are back. Note that `callsign` is upper-cased and stripped
  to `[A-Z0-9/]`, and `min_unit` is clamped to 10–1000.
- In a fixture teardown, post the originals back and check them.
- Also check that what `apply_config` normalises is what gets saved, e.g. a `callsign`
  of `"de-ab1"` becomes `"DEAB1"`, and a `min_unit` of 5 becomes 10.
- Don't touch `ssid`, `channel` or `wifi_pass`: they restart the access point.
- Needs both markers: `board` (reset) and `wifi` (API).

### 5. Stop and replace a job: `test_job.py`

See `job.start` and `job.stop` in [src/job.lua](../src/job.lua) and the player states in
[src/player.lua](../src/player.lua).

- Start a job that repeats until stopped. `POST /api/stop` gives `state: "idle"` and
  `out: false`.
- Start job A, then start job B. Status shows B's mode and unit, and only one job runs.
- With *Resume after power loss* (`persist: true`): after `board.reset()` the job is
  running again. After `/api/stop` and a reset it is not.
- **Open question to settle:** `job.start` stops the running job *before* it validates
  the new request. A bad send probably stops whatever was transmitting, and if that job
  was persisted, `job.json` stays behind and it resumes on the next boot. Write a test
  that shows what happens, then decide whether it is intended. If it is a bug, open an
  issue and mark the test `xfail`, as with #1.
- Manual key: `{"on": true}` turns the output on, and it turns off by itself after 10 s
  (`manual_off` in httpd.lua).

### 6. Relay timing: `test_timing.py`

The most important step: does the relay actually key what the encoders produce?

- **Expected timings from the code, not typed in.** Add a small Lua tool, for example
  `tools/keying.lua`, that runs the real encoder from `src/` under Lua 5.1 and prints the
  on/off segments in units, with a busted spec. The Python test multiplies by the unit
  the board reports. Reference: Morse dot 1, dash 3, gap inside a letter 1, between
  letters 3, between words 7, a 7-unit gap at the end of each pass
  ([src/enc_morse.lua](../src/enc_morse.lua), [src/kstr.lua](../src/kstr.lua)).
- **A checker with a pluggable edge source.** A function that takes a list of
  `(time, level)` edges and the expected segments, and reports each segment's error.
  Test it first on synthetic edges, including jitter, a missing edge and an extra one,
  with no hardware.
- **Something that watches GPIO0.** Not decided yet. Options:
  - a logic analyser with `sigrok-cli`;
  - a second microcontroller timestamping edges;
  - reading the relay's coil drive another way.

  Only the edge source needs hardware, so the rest can be written and tested without it.
  Tests that need it get the `timing` marker.
- Tolerance: the player schedules against absolute deadlines, so error should not grow
  over a long message. Check that the total duration stays close, not only each segment.

### 7. Running in CI

GitHub Actions can run this suite on a **self-hosted runner**: a computer next to the
board, with the board on USB and the computer on the board's Wi-Fi. A separate workflow
would:

- run `make hil HIL_ARGS="--flash"` on that runner, by hand (`workflow_dispatch`) or on a
  schedule;
- upload `hil/report.xml` and `hil/serial.log` as artifacts.

This is not set up. A self-hosted runner on a public repository can run code from pull
requests from strangers, so it must not run on `pull_request` events. Needs a decision
from the maintainer first.

## pytest ideas used here

Explained in the code where they are first used:

| Idea | Where |
| --- | --- |
| Fixtures, scopes and `yield` teardown | `conftest.py` |
| `conftest.py` and hooks (`pytest_addoption`) | `conftest.py` |
| Skipping from a fixture | `conftest.py`: `port`, `api` |
| Markers and `--strict-markers` | `pytest.ini`, `test_boot.py` |
| `record_testsuite_property` in the JUnit report | `test_boot.py` |
| `parametrize` and test ids | `test_api.py` |
| `xfail(strict=True)` for a known bug | `test_api.py` |
