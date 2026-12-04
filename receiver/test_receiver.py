"""End-to-end check of receiver.py: send a real Ogg/Opus clip in pieces, as the watch does.

    python3 test_receiver.py path/to/clip.ogg

To test a receiver that is already running (for example in Docker), set
RECEIVER_TEST_URL (e.g. http://127.0.0.1:8787) and RECEIVER_TEST_TOKEN. The
joined file then stays on that server; compare it yourself.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).parent
PORT = 18787
EXTERNAL = os.environ.get("RECEIVER_TEST_URL", "").rstrip("/")
TOKEN = os.environ.get("RECEIVER_TEST_TOKEN", "testtoken1234567890")
BASE = EXTERNAL or f"http://127.0.0.1:{PORT}"


def call(method: str, path: str, body: bytes | None = None, token: str = TOKEN) -> tuple[int, dict]:
    req = urllib.request.Request(BASE + path, data=body, method=method,
                                 headers={"Authorization": f"Bearer {token}", "X-Utc-Offset": "60",
                                          "Content-Type": "application/octet-stream"})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read())


def main(clip: Path) -> None:
    audio = clip.read_bytes()
    with tempfile.TemporaryDirectory() as d:
        env = dict(os.environ, RECEIVER_TOKEN=TOKEN, RECEIVER_DIR=d, RECEIVER_PORT=str(PORT))
        proc = None if EXTERNAL else subprocess.Popen([sys.executable, str(HERE / "receiver.py")], env=env)
        try:
            for _ in range(50):
                try:
                    if call("GET", "/ping")[0] == 200:
                        break
                except OSError:
                    time.sleep(0.1)
            assert call("GET", "/ping", token="wrong")[0] == 401, "wrong token must be refused"
            note = f"{int(time.time())}-42"
            pieces = [audio[i:i + 1500] for i in range(0, len(audio), 1500)]
            # done before all pieces: 409 with the missing ones
            code, data = call("POST", f"/done?note={note}&count={len(pieces)}", b"{}")
            assert code == 409 and data["missing"][0] == 0, (code, data)
            for seq, p in enumerate(pieces):
                code, data = call("POST", f"/chunk?note={note}&seq={seq}", p)
                assert code == 200 and data["seq"] == seq, (code, data)
            call("POST", f"/chunk?note={note}&seq=0", pieces[0])   # a resent piece is harmless
            code, data = call("POST", f"/done?note={note}&count={len(pieces)}", b"{}")
            assert code == 200 and data["line"] == "Saved", (code, data)
            assert data["recorded_at"].endswith("+01:00"), data
            out = Path(d) / f"{note}.ogg"
            if not EXTERNAL:
                assert out.read_bytes() == audio, "joined file must equal the original"
            code, data = call("POST", f"/done?note={note}&count={len(pieces)}", b"{}")
            assert code == 200 and data.get("duplicate"), "a repeated done is answered once more"
            assert call("POST", "/chunk?note=../etc&seq=0", b"x")[0] == 400, "bad note id refused"
            if EXTERNAL:
                print(f"OK: {len(pieces)} pieces accepted as {out.name} ({len(audio)} bytes) by {BASE}")
            else:
                print(f"OK: {len(pieces)} pieces joined into {out.name} ({len(audio)} bytes), identical to the input")
        finally:
            if proc:
                proc.terminate()
                proc.wait()


if __name__ == "__main__":
    main(Path(sys.argv[1]))
