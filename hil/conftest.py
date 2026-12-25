"""Shared setup for the ORION hardware-in-the-loop (HIL) suite.

pytest loads a file named conftest.py automatically, before it collects the
tests in the same directory. Fixtures and hooks defined here are available to
every test file below it, with no import.

A *fixture* is a function that prepares something a test needs; a test asks
for it by naming it as a parameter (`def test_x(board): ...`). Code after a
fixture's `yield` is its teardown, run when the fixture goes out of scope.
The *scope* says how long one fixture value lives:
  function (default)  made fresh for each test
  module              shared by the tests in one file
  session             made once for the whole run
The serial connection is session-scoped: opening the port resets the board,
so it is opened once and shared.
"""
from __future__ import annotations

import pathlib
import subprocess

import pytest
import serial

from orion import Api, Board

ROOT = pathlib.Path(__file__).resolve().parent.parent
LOG = pathlib.Path(__file__).resolve().parent / "serial.log"


def pytest_addoption(parser):
    """Add command-line options. pytest calls this *hook* at start-up.

    Hooks are functions with special names that pytest calls at fixed points;
    this one lets the suite take options like `pytest hil --port /dev/ttyUSB1`.
    Tests and fixtures read them with request.config.getoption().
    """
    g = parser.getgroup("orion", "ORION hardware-in-the-loop")
    g.addoption("--port", default="/dev/ttyUSB0",
                help="serial port of the board (default: %(default)s)")
    g.addoption("--baud", type=int, default=115200,
                help="console baud rate (default: %(default)s)")
    g.addoption("--flash", action="store_true",
                help="run `make update` before testing: writes the current code "
                     "to the board and keeps its saved settings")
    g.addoption("--host", default="192.168.4.1",
                help="board address on its Wi-Fi network (default: %(default)s)")
    g.addoption("--ui-pass", default=None,
                help="web login password, if one is set in Settings")


@pytest.fixture(scope="session")
def port(request):
    """The serial port, or skip every test that needs it if nothing is there.

    pytest.skip() inside a fixture skips each test that uses the fixture,
    with the reason shown in the summary (thanks to -ra in pytest.ini).
    """
    path = request.config.getoption("--port")
    if not pathlib.Path(path).exists():
        pytest.skip(f"no board at {path} (plug it in, or pass --port)")
    return path


@pytest.fixture(scope="session")
def flashed(request, port):
    """With --flash, write the current code to the board once per session.

    `make update` writes only the Lua Flash Store (code and web page); the
    firmware and the saved settings stay as they are.
    """
    if not request.config.getoption("--flash"):
        return False
    r = subprocess.run(["make", "update", f"PORT={port}"], cwd=ROOT,
                       capture_output=True, text=True)
    if r.returncode:
        # pytest.exit stops the whole run: testing old code would mislead.
        pytest.exit(f"make update failed:\n{r.stdout[-1500:]}{r.stderr[-1500:]}",
                    returncode=1)
    return True


@pytest.fixture(scope="session")
def board(request, port, flashed):
    """The board's serial console, open for the whole session.

    Fixtures can use other fixtures: this one asks for `port` (so it skips
    with no board) and `flashed` (so flashing happens before the port opens;
    esptool needs the port to itself). At the end of the session the full
    captured log is written to hil/serial.log for inspection.
    """
    try:
        b = Board(port, request.config.getoption("--baud"))
    except serial.SerialException as e:
        pytest.skip(f"cannot open {port}: {e}")
    yield b
    LOG.write_text("\n".join(b.lines()) + "\n", encoding="utf-8")
    b.close()


@pytest.fixture(scope="session")
def api(request):
    """HTTP client for the board, or skip if this computer can't reach it.

    Independent of `board`: the Wi-Fi tests need the network, not the serial
    port, so they also run with the board on a plain USB power supply.
    """
    a = Api(request.config.getoption("--host"), request.config.getoption("--ui-pass"))
    # Long enough for this computer to rejoin after the boot test resets the
    # board (the access point disappears for a few seconds).
    if not a.wait_up(timeout=25):
        pytest.skip(f"no answer from {a.base}: join this computer to the "
                    "ORION Wi-Fi network (ORION-XXXX), or pass --host")
    if a.get("/api/status").status_code == 401:
        pytest.skip("the board has a web login: pass --ui-pass")
    return a
