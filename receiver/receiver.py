#!/usr/bin/env python3
"""Minimal receiver for the watch app: joins audio pieces into one .ogg per note.

Standard library only. Optional: transcription with faster-whisper
(`pip install faster-whisper`), and forwarding the text as JSON to another URL
(Home Assistant webhook, n8n, ntfy, your own script).

    RECEIVER_TOKEN=yourtoken python3 receiver.py

Environment:
    RECEIVER_TOKEN    required; the same letters-and-digits token as in the watch app,
                      at least 16 characters (make one: openssl rand -hex 16)
    RECEIVER_HOST     address to listen on (default 127.0.0.1: only the tunnel on this
                      computer can reach it; the Docker image uses 0.0.0.0)
    RECEIVER_DIR      where notes go (default ./notes)
    RECEIVER_PORT     default 8787
    RECEIVER_WHISPER  a faster-whisper model ("base", "small", ...) to transcribe; empty = off
    RECEIVER_FORWARD  a URL to POST {"note", "recorded_at", "text", "file"} to after each note

The watch needs a public https:// address: put a tunnel in front (see README).
Protocol: PROTOCOL.md.
"""

from __future__ import annotations

import hmac
import json
import os
import re
import shutil
import sys
import threading
import urllib.request
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

NOTE_ID = re.compile(r"^\d{9,11}-\d{1,4}$")   # "<unix seconds>-<random>"
MAX_PIECE = 64 * 1024
MAX_SEQ = 9999
MIN_TOKEN = 16

TOKEN = os.environ.get("RECEIVER_TOKEN", "")
DIR = Path(os.environ.get("RECEIVER_DIR", "notes")).resolve()
PORT = int(os.environ.get("RECEIVER_PORT", "8787"))
HOST = os.environ.get("RECEIVER_HOST", "127.0.0.1")
WHISPER = os.environ.get("RECEIVER_WHISPER", "")
FORWARD = os.environ.get("RECEIVER_FORWARD", "")

_model = None
_model_lock = threading.Lock()


def recorded_at(note: str, offset_min: int) -> str:
    """Local recording time from the note id (start time in Unix seconds)."""
    secs = int(note.split("-")[0])
    tz = timezone(timedelta(minutes=offset_min))
    return datetime.fromtimestamp(secs, tz).isoformat()


def transcribe(path: Path) -> str:
    global _model
    with _model_lock:
        if _model is None:
            from faster_whisper import WhisperModel   # optional dependency

            _model = WhisperModel(WHISPER, device="cpu", compute_type="int8")
        segments, _ = _model.transcribe(str(path), vad_filter=True)
        return " ".join(s.text.strip() for s in segments).strip()


def after_note(note: str, path: Path, when: str) -> None:
    """Runs in the background so the watch gets its answer at once."""
    text = ""
    if WHISPER:
        try:
            text = transcribe(path)
            path.with_suffix(".txt").write_text(text + "\n")
        except Exception as e:   # keep the audio whatever happens
            print(f"transcription failed for {note}: {e}", file=sys.stderr)
    if FORWARD:
        body = json.dumps({"note": note, "recorded_at": when, "text": text, "file": path.name}).encode()
        req = urllib.request.Request(FORWARD, data=body, headers={"Content-Type": "application/json"})
        try:
            urllib.request.urlopen(req, timeout=15).close()
        except Exception as e:
            print(f"forward failed for {note}: {e}", file=sys.stderr)
    print(f"note {note} saved as {path.name}" + (f": {text[:60]}" if text else ""))


class Handler(BaseHTTPRequestHandler):
    server_version = "voice-receiver"
    sys_version = ""   # don't announce the Python version
    timeout = 30       # drop connections that stall, so idle ones can't pile up

    def reply(self, code: int, data: dict) -> None:
        body = json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def authorised(self) -> bool:
        given = self.headers.get("Authorization", "")
        return hmac.compare_digest(given.encode(), f"Bearer {TOKEN}".encode())

    def params(self) -> tuple[str, dict[str, str]]:
        u = urlparse(self.path)
        return u.path.rstrip("/"), {k: v[0] for k, v in parse_qs(u.query).items()}

    def do_GET(self) -> None:
        path, _ = self.params()
        if path.endswith("/ping"):
            if not self.authorised():
                return self.reply(401, {"error": "token"})
            return self.reply(200, {"ok": True})
        self.reply(404, {"error": "not found"})

    def do_POST(self) -> None:
        if not self.authorised():
            return self.reply(401, {"error": "token"})
        path, q = self.params()
        note = q.get("note", "")
        if not NOTE_ID.match(note):
            return self.reply(400, {"error": "bad note id"})
        try:
            length = int(self.headers.get("Content-Length", "0") or 0)
        except ValueError:
            return self.reply(400, {"error": "bad length"})
        if length < 0:
            return self.reply(400, {"error": "bad length"})
        if length > MAX_PIECE:
            return self.reply(413, {"error": "piece too large"})
        body = self.rfile.read(length) if length else b""
        parts = DIR / ".parts" / note

        if path.endswith("/chunk"):
            try:
                seq = int(q.get("seq", ""))
            except ValueError:
                return self.reply(400, {"error": "bad seq"})
            if not 0 <= seq <= MAX_SEQ or not body:
                return self.reply(400, {"error": "bad seq or empty body"})
            parts.mkdir(parents=True, exist_ok=True)
            tmp = parts / f"{seq:05d}.tmp"
            tmp.write_bytes(body)
            tmp.replace(parts / f"{seq:05d}.part")   # a resent piece replaces the earlier copy
            return self.reply(200, {"seq": seq})

        if path.endswith("/done"):
            final = DIR / f"{note}.ogg"
            if final.exists() and not parts.exists():
                return self.reply(200, {"line": "Saved", "duplicate": True})
            try:
                count = int(q.get("count", ""))
            except ValueError:
                return self.reply(400, {"error": "bad count"})
            if not 1 <= count <= MAX_SEQ + 1:
                return self.reply(400, {"error": "bad count"})
            missing = [i for i in range(count) if not (parts / f"{i:05d}.part").exists()]
            if missing:
                return self.reply(409, {"error": "missing pieces", "missing": missing[:20]})
            tmp = DIR / f".{note}.ogg.tmp"
            with tmp.open("wb") as out:
                for i in range(count):
                    out.write((parts / f"{i:05d}.part").read_bytes())
            tmp.replace(final)
            shutil.rmtree(parts, ignore_errors=True)
            try:
                offset = int(self.headers.get("X-Utc-Offset", "0"))
            except ValueError:
                offset = 0
            if not -1439 <= offset <= 1439:
                offset = 0
            when = recorded_at(note, offset)
            threading.Thread(target=after_note, args=(note, final, when), daemon=True).start()
            return self.reply(200, {"line": "Saved", "recorded_at": when})

        self.reply(404, {"error": "not found"})

    def log_message(self, fmt: str, *args) -> None:   # quieter than the default
        if os.environ.get("RECEIVER_VERBOSE"):
            super().log_message(fmt, *args)


def main() -> None:
    if not TOKEN or not TOKEN.isalnum() or len(TOKEN) < MIN_TOKEN:
        sys.exit(f"Set RECEIVER_TOKEN to at least {MIN_TOKEN} letters and digits, the same as in the "
                 "watch app. Make one with: openssl rand -hex 16")
    os.umask(0o077)   # notes and transcripts readable by this user only
    DIR.mkdir(parents=True, exist_ok=True)
    print(f"Receiving on {HOST}:{PORT}, saving to {DIR}" + (f", transcribing with {WHISPER}" if WHISPER else ""))
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()
