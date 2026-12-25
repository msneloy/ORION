"""Step 1: after a reset the board starts ORION and reports its access point.

pytest collects files named test_*.py and, in them, functions named test_*.
A plain `assert` is enough: when it fails, pytest shows the values involved.
"""
from __future__ import annotations

import time
from dataclasses import dataclass

import pytest

import orion

# A *marker* labels tests. Assigning to `pytestmark` marks every test in this
# file. Run only these with `-m board`, or leave them out with `-m "not board"`.
pytestmark = pytest.mark.board


@dataclass
class Boot:
    lines: list[str]
    version: str
    ssid: str
    auth: str
    ip: str
    delay: float  # seconds from "starting in 3 s" to the access point line


@pytest.fixture(scope="module")
def boot(board):
    """One fresh boot, shared by every test in this file (module scope).

    Resetting once and checking several things about the same boot keeps the
    file fast and makes each test check one thing.
    """
    start = board.reset()
    started, t1 = board.wait_for(orion.STARTING, timeout=10, since=start)
    ap, t2 = board.wait_for(orion.AP_UP, timeout=15, since=start)
    time.sleep(1)  # collect anything printed right after start-up
    return Boot(board.lines(start), started["version"], ap["ssid"], ap["auth"],
                ap["ip"], t2 - t1)


def test_reports_firmware_version(boot, record_testsuite_property):
    # record_testsuite_property is a built-in fixture: it writes a <property>
    # for the whole run into the JUnit XML report, so the report records which
    # firmware was tested. (record_property would attach it to one test, but
    # the xunit2 format set in pytest.ini has no per-test properties.)
    record_testsuite_property("firmware_version", boot.version)
    assert boot.version


def test_waits_for_abort_window_then_starts(boot):
    # _init.lua waits 3 s (the window for ORION_ABORT) before starting main.
    assert 2.5 <= boot.delay <= 6.0


def test_access_point_comes_up(boot, record_testsuite_property):
    record_testsuite_property("ssid", boot.ssid)
    assert boot.ip == "192.168.4.1"  # wifi_ap.lua
    assert boot.auth in ("OPEN", "WPA2")


def test_no_errors_in_boot_log(boot):
    errors = [line for line in boot.lines if orion.ERROR.search(line)]
    assert errors == []
