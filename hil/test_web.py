"""Step 2: the access point is up and the board serves its page and API.

Needs this computer joined to the ORION Wi-Fi network; the tests skip if the
board can't be reached (see the `api` fixture in conftest.py).
"""
from __future__ import annotations

import pytest

pytestmark = pytest.mark.wifi


def test_status_answers_with_json(api):
    r = api.get("/api/status")
    assert r.status_code == 200
    s = r.json()
    assert s["state"] in ("idle", "sending", "gap")  # src/player.lua states
    assert s["version"]


def test_page_is_served_gzipped(api):
    # stream=True keeps the raw (still gzipped) body, so its size can be
    # compared with Content-Length: the board streams the page in chunks
    # (serve_ui in src/httpd.lua) and a lost chunk would show up here.
    r = api.get("/", stream=True)
    raw = r.raw.read(decode_content=False)
    assert r.status_code == 200
    assert r.headers["Content-Type"].startswith("text/html")
    assert r.headers["Content-Encoding"] == "gzip"
    assert len(raw) == int(r.headers["Content-Length"])


def test_page_is_the_orion_control_page(api):
    r = api.get("/")  # requests un-gzips the body itself
    assert "<title>ORION</title>" in r.text
    assert 'id="keypad"' in r.text  # the manual key is on every version


def test_unknown_pages_redirect_to_the_ui(api):
    # Phones check a known URL when they join a network; the redirect makes
    # them open the ORION page by itself (captive portal).
    r = api.get("/generate_204", allow_redirects=False)
    assert r.status_code == 302
    assert r.headers["Location"] == "http://192.168.4.1/"


def test_config_never_returns_passwords(api):
    c = api.get("/api/config").json()
    assert c["ssid"].startswith("ORION-") or c["ssid_set"]
    assert not {"wifi_pass", "ui_auth", "ui_pass"} & c.keys()
