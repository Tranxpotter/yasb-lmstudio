#!/usr/bin/env python3
"""Drive the Wine desktop for UI tests: mock state, clicks, screenshots.

Usage:
  drive.py state '{"statuses": {"solstice/solstice-8b": {"status": "generating"}}}'
  drive.py reset
  drive.py shot NAME
  drive.py click X Y
  drive.py rclick X Y
  drive.py wheel X Y N        (N>0 scrolls down)
  drive.py move X Y
  drive.py key KEYS
  drive.py mock up|down       (start/stop the mock server)
"""

from __future__ import annotations

import json
import os
import signal
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SHOTS = ROOT / "test" / "shots"
MOCK = "http://127.0.0.1:1234"
DISPLAY = os.environ.get("DISPLAY", ":99")


def post_state(payload: dict) -> None:
    req = urllib.request.Request(
        MOCK + "/_test/state", data=json.dumps(payload).encode(), headers={"Content-Type": "application/json"}
    )
    print(urllib.request.urlopen(req, timeout=5).read().decode()[:200])


def env() -> dict:
    e = dict(os.environ)
    e["DISPLAY"] = DISPLAY
    return e


def xdo(*args: str) -> None:
    subprocess.run(["xdotool", *args], env=env(), check=True)


def shot(name: str) -> None:
    SHOTS.mkdir(parents=True, exist_ok=True)
    path = SHOTS / f"{name}.png"
    if path.exists():
        path.unlink()
    subprocess.run(["scrot", "-o", str(path)], env=env(), check=True)
    print(path)


def mock_down() -> None:
    out = subprocess.run(["pgrep", "-f", "mock_lmstudio.py"], capture_output=True, text=True).stdout.split()
    for pid in out:
        os.kill(int(pid), signal.SIGTERM)
    time.sleep(0.5)
    print("mock stopped", out)


def mock_up() -> None:
    subprocess.run(["pgrep", "-f", "mock_lmstudio.py"], capture_output=True)
    if subprocess.run(["pgrep", "-f", "mock_lmstudio.py"], capture_output=True).stdout.strip():
        print("mock already running")
        return
    log = open(ROOT / "test" / "mock.log", "ab")
    subprocess.Popen([sys.executable, str(ROOT / "test" / "mock_lmstudio.py")], stdout=log, stderr=log, start_new_session=True)
    time.sleep(1.0)
    print("mock started")


def main() -> None:
    cmd = sys.argv[1]
    if cmd == "state":
        post_state(json.loads(sys.argv[2]))
    elif cmd == "reset":
        post_state({"reset": True, "statuses": {}, "failLoad": "", "failUnload": "", "psBroken": False, "requireAuth": True, "token": "test-token", "loadSeconds": 1.5, "unloadSeconds": 0.0})
    elif cmd == "shot":
        shot(sys.argv[2])
    elif cmd == "click":
        xdo("mousemove", sys.argv[2], sys.argv[3], "click", "1")
    elif cmd == "rclick":
        xdo("mousemove", sys.argv[2], sys.argv[3], "click", "3")
    elif cmd == "move":
        xdo("mousemove", sys.argv[2], sys.argv[3])
    elif cmd == "wheel":
        n = int(sys.argv[4])
        xdo("mousemove", sys.argv[2], sys.argv[3])
        for _ in range(abs(n)):
            xdo("click", "5" if n > 0 else "4")
    elif cmd == "key":
        xdo("key", *sys.argv[2:])
    elif cmd == "mock":
        mock_up() if sys.argv[2] == "up" else mock_down()
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
