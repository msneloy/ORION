"""Step 3: the JSON API accepts valid requests and rejects malformed ones.

New pytest idea here: @pytest.mark.parametrize runs one test function once
per set of arguments, and each run is reported as its own test, named by its
id: test_send_rejects[empty text], test_send_rejects[unknown mode], ...
One failing case doesn't hide the others.

Expected values come from the firmware source (src/job.lua, src/httpd.lua),
cited next to each case. Limits are read from the source with lua_const(),
so the tests follow when a limit there changes.

The valid sends click the relay for under a second each: every one repeats
until stopped, so the job is still running when its status is checked, and
the `stopped` fixture stops it after the test.
"""
from __future__ import annotations

import math

import pytest

from orion import lua_const

pytestmark = pytest.mark.wifi

MAX_TEXT = lua_const("job", "MAX_TEXT")            # longest message, bytes
LIGHT_UNIT_MS = lua_const("job", "LIGHT_UNIT_MS")  # light rhythms' unit
MAX_REQUEST = lua_const("httpd", "MAX")            # head + body, bytes


@pytest.fixture(scope="module")
def min_unit(api):
    """The board's shortest-segment setting (ms): job.lua raises any unit
    below it to it, so the expected units depend on it."""
    return api.get("/api/config").json()["min_unit"]


@pytest.fixture
def stopped(api):
    """Function scope (the default): runs around every test that asks for it.

    The code after `yield` runs even when the test fails, so the relay is
    never left keying, and the board is checked to still be answering.
    """
    yield
    r = api.post("/api/stop")
    assert r.status_code == 200
    assert api.get("/api/status").json()["state"] == "idle"


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


# (request, unit before the min_unit floor), following encode() in job.lua.
VALID = {
    "morse 8 wpm": ({"mode": "morse", "text": "E", "wpm": 8}, math.floor(1200 / 8)),
    "morse 20 wpm": ({"mode": "morse", "text": "E", "wpm": 20}, math.floor(1200 / 20)),
    "morse wpm above 40 is clamped": (
        {"mode": "morse", "text": "E", "wpm": 99}, math.floor(1200 / clamp(99, 1, 40))),
    "morse default wpm": ({"mode": "morse", "text": "E"}, math.floor(1200 / 8)),
    "tap code": ({"mode": "tap", "text": "E", "tap_ms": 150}, 150),
    "uart": ({"mode": "uart", "text": "E", "bit_ms": 100}, 100),
    "manchester halves the bit": (
        {"mode": "manchester", "text": "E", "bit_ms": 100}, math.floor(100 / 2)),
    "light rhythm": ({"mode": "light", "light": {"kind": "Fl", "n": 2}}, LIGHT_UNIT_MS),
}


@pytest.mark.parametrize("body, unit", VALID.values(), ids=VALID.keys())
def test_send_starts_a_job(api, stopped, min_unit, body, unit):
    expected = max(unit, min_unit)  # job.start: unit < cfg.min_unit -> min_unit
    r = api.post("/api/send", json={**body, "repeat": 0})
    assert r.status_code == 200, r.text
    assert r.json() == {"ok": True, "unit": expected}

    s = api.get("/api/status").json()
    assert s["state"] in ("sending", "gap")
    assert s["mode"] == body["mode"]
    assert s["unit"] == expected
    assert s["reps"] == 0  # until stopped


# (body, start of the error message). The body is sent as it is, so it can
# also be text that isn't JSON at all.
INVALID = {
    "empty text": ('{"mode":"morse","text":""}', "message is empty"),
    "no text": ('{"mode":"morse"}', "message is empty"),
    "text one byte too long": (
        '{"mode":"morse","text":"%s"}' % ("E" * (MAX_TEXT + 1)),
        f"message longer than {MAX_TEXT}"),
    "unknown mode": ('{"mode":"semaphore","text":"E"}', "unknown mode: semaphore"),
    "no mode": ('{"text":"E"}', "unknown mode: nil"),
    "nothing Morse can send": ('{"mode":"morse","text":"~~~"}',
                               "nothing encodable in message"),
    "unknown light kind": ('{"mode":"light","light":{"kind":"Strobe"}}',
                           "unknown light kind: Strobe"),
    "not JSON": ("{mode: morse", "body must be a JSON object"),
    "JSON but not an object": ('"E"', "body must be a JSON object"),
    "empty body": ("", "body must be a JSON object"),
}


@pytest.mark.parametrize("body, error", INVALID.values(), ids=INVALID.keys())
def test_send_rejects(api, body, error):
    r = api.post("/api/send", data=body,
                 headers={"Content-Type": "application/json"})
    assert r.status_code == 400
    # fail() in httpd.lua strips the Lua "file:line: " prefix from the error
    assert r.json()["error"].startswith(error)


def test_longest_message_is_accepted(api, stopped):
    r = api.post("/api/send", json={"mode": "morse", "text": "E" * MAX_TEXT,
                                    "repeat": 0})
    assert r.status_code == 200, r.text


# Settings that fail validation in apply_config() before anything changes,
# so the access point is not restarted and nothing is saved.
BAD_CONFIG = {
    "SSID over 32 characters": ({"ssid": "X" * 33}, "SSID is at most 32 characters"),
    "Wi-Fi password under 8": ({"wifi_pass": "short"},
                               "Wi-Fi password must be 8 to 63 characters"),
    "Wi-Fi password over 63": ({"wifi_pass": "p" * 64},
                               "Wi-Fi password must be 8 to 63 characters"),
}


@pytest.mark.parametrize("body, error", BAD_CONFIG.values(), ids=BAD_CONFIG.keys())
def test_config_rejects(api, body, error):
    before = api.get("/api/config").json()
    r = api.post("/api/config", json=body)
    assert r.status_code == 400
    assert r.json()["error"].startswith(error)
    assert api.get("/api/config").json() == before


def test_manual_rejects_a_bad_body(api):
    r = api.post("/api/manual", data="on")
    assert r.status_code == 400
    assert r.json()["error"].startswith("body must be a JSON object")


def test_unknown_post_is_not_found(api):
    assert api.post("/api/nothing", json={}).status_code == 404


# Requests over the size limit, sent as raw bytes: M.parse() in httpd.lua
# refuses them from their headers alone and the server answers 413.
TOO_LARGE = {
    # Says a body follows that won't fit; none is sent, the header decides.
    "declared body too large": (
        b"POST /api/send HTTP/1.1\r\nHost: x\r\n"
        b"Content-Length: %d\r\n\r\n" % MAX_REQUEST),
    # Headers that never end before the limit. A known firmware bug: the
    # board gives no reply and the software watchdog reboots it.
    # xfail marks the failure as expected, so it doesn't fail the run;
    # strict=True makes it fail once the bug is fixed (it "unexpectedly
    # passes"), so the marker can't be forgotten. Let the board come back
    # (about 15 s) before running more tests.
    "headers too long": pytest.param(
        b"GET / HTTP/1.1\r\nX-Pad: " + b"a" * (MAX_REQUEST + 1),
        marks=pytest.mark.xfail(
            strict=True,
            reason="board reboots: https://github.com/msneloy/ORION/issues/1")),
}


@pytest.mark.parametrize("data", TOO_LARGE.values(), ids=TOO_LARGE.keys())
def test_oversized_request_is_refused(api, data):
    reply = api.raw(data)
    assert reply.startswith(b"HTTP/1.1 413 "), reply[:80]
    assert api.get("/api/status").status_code == 200  # and the server lives on
