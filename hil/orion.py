"""Talking to the ORION board over its serial console.

Plain Python, no pytest here: conftest.py wraps these classes in fixtures.
Patterns below are the lines the firmware prints (src/_init.lua,
src/wifi_ap.lua), so a change to those messages shows up here as a failure.
"""
from __future__ import annotations

import pathlib
import re
import socket
import threading
import time

import requests
import serial
import serial.threaded

SRC = pathlib.Path(__file__).resolve().parent.parent / "src"


def lua_const(module: str, name: str) -> int:
    """Read a numeric `local NAME = 123` from src/<module>.lua.

    The tests take limits from the firmware source instead of repeating
    the numbers, so changing a limit there cannot leave a test behind.
    """
    text = (SRC / f"{module}.lua").read_text(encoding="utf-8")
    m = re.search(rf"^local {name}\s*=\s*(\d+)", text, re.M)
    if not m:
        raise LookupError(f"no `local {name} = <number>` in src/{module}.lua")
    return int(m.group(1))

# Start-up lines, in the order the firmware prints them.
STARTING = r"ORION (?P<version>\S+): starting in 3 s"
AP_UP = r"ORION: AP '(?P<ssid>[^']+)' (?P<auth>OPEN|WPA2) at (?P<ip>[\d.]+)"
# Lines that mean the firmware hit trouble: a failed start, a Lua error, a
# crash dump or running out of memory.
ERROR = re.compile(
    r"start failed|PANIC|Exception \(|stack traceback|not enough memory|lua: "
)


class _Capture(serial.threaded.Packetizer):
    """Collects the serial output as (time, line) pairs, in a reader thread."""

    TERMINATOR = b"\n"

    def __init__(self):
        super().__init__()
        self.lines: list[tuple[float, str]] = []
        self.cond = threading.Condition()

    def handle_packet(self, packet: bytes) -> None:
        # The boot ROM prints at another baud rate, so the first bytes after a
        # reset are noise: decode leniently rather than fail on them.
        text = packet.decode("utf-8", "replace").rstrip("\r")
        with self.cond:
            self.lines.append((time.monotonic(), text))
            self.cond.notify_all()


class Board:
    """The board on its serial port: captured log, waiting for lines, reset."""

    def __init__(self, port: str, baud: int):
        ser = serial.Serial()
        ser.port, ser.baudrate = port, baud
        # On ESP-01 USB adapters DTR drives GPIO0 (boot mode) and RTS drives
        # RST. Keep both released, or opening the port could hold the chip in
        # reset or start it in the bootloader.
        ser.dtr = ser.rts = False
        ser.open()
        self._ser = ser
        self._cap = _Capture()
        self._reader = serial.threaded.ReaderThread(ser, lambda: self._cap)
        self._reader.start()

    def close(self) -> None:
        self._reader.close()  # also closes the port

    def mark(self) -> int:
        """A position in the log; pass it to wait_for() or lines() as since."""
        with self._cap.cond:
            return len(self._cap.lines)

    def lines(self, since: int = 0) -> list[str]:
        with self._cap.cond:
            return [text for _, text in self._cap.lines[since:]]

    def wait_for(self, pattern: str, timeout: float = 10.0, since: int | None = None):
        """Wait for a log line matching the regex pattern.

        Searches from `since` (a mark), or only new lines if None. Returns
        (match, time the line arrived). Raises TimeoutError with the last
        lines of the log if nothing matches in time.
        """
        rx = re.compile(pattern)
        i = self.mark() if since is None else since
        deadline = time.monotonic() + timeout
        with self._cap.cond:
            while True:
                while i < len(self._cap.lines):
                    t, text = self._cap.lines[i]
                    i += 1
                    m = rx.search(text)
                    if m:
                        return m, t
                left = deadline - time.monotonic()
                if left <= 0:
                    tail = "\n".join(text for _, text in self._cap.lines[-15:])
                    raise TimeoutError(
                        f"no line matching {pattern!r} within {timeout} s. "
                        f"Last lines:\n{tail}"
                    )
                self._cap.cond.wait(left)

    def reset(self) -> int:
        """Hardware reset by pulsing RST (RTS); returns a mark before it."""
        m = self.mark()
        self._ser.dtr = False
        self._ser.rts = True
        time.sleep(0.1)
        self._ser.rts = False
        return m


class Api:
    """HTTP client for the board's web server (src/httpd.lua).

    The board is its own access point at 192.168.4.1 (src/wifi_ap.lua), so
    this computer must be joined to the ORION Wi-Fi network to reach it.
    """

    def __init__(self, host: str = "192.168.4.1", password: str | None = None):
        self.host = host
        self.base = f"http://{host}"
        self.http = requests.Session()
        if password:  # web login set in Settings; the user name is fixed
            self.http.auth = ("orion", password)

    def get(self, path: str, **kw) -> requests.Response:
        kw.setdefault("timeout", 5)
        return self.http.get(self.base + path, **kw)

    def post(self, path: str, **kw) -> requests.Response:
        kw.setdefault("timeout", 5)
        return self.http.post(self.base + path, **kw)

    def raw(self, data: bytes, timeout: float = 5.0) -> bytes:
        """Send bytes as they are over TCP and return everything the board
        answers until it closes the connection.

        For requests that requests itself would refuse to send or would fix
        up, such as a Content-Length that doesn't match the body.
        """
        out = b""
        with socket.create_connection((self.host, 80), timeout=timeout) as s:
            s.sendall(data)
            try:
                while chunk := s.recv(4096):
                    out += chunk
            except ConnectionResetError:
                pass  # the board may close before reading what is left
        return out

    def wait_up(self, timeout: float = 30.0) -> bool:
        """Poll /api/status until the board answers, e.g. after a reboot while
        this computer reconnects to the access point. True if it answered."""
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            try:
                if self.get("/api/status", timeout=2).status_code in (200, 401):
                    return True
            except requests.RequestException:
                pass
            time.sleep(0.5)
        return False
