#!/usr/bin/env python3
"""
Local HTTP server for scripts/soundboard.html.
Serves mastered .m4a cues as cached PCM WAV at /preview/<cue_id>.wav so Chromium-based
webviews without proprietary AAC decoders play every sound cleanly.
"""

from __future__ import annotations

import functools
import http.server
import re
import shutil
import socketserver
import subprocess
import threading
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = REPO_ROOT / "rpg-tracker" / "rpg-tracker" / "Resources" / "Audio"
PORT = 8765
CUE_RE = re.compile(r"^/preview/([a-z0-9_]+)\.wav(?:\?.*)?$")

_WAV_CACHE: dict[str, bytes] = {}
_CACHE_LOCK = threading.Lock()


def resolve_ffmpeg() -> str:
    if found := shutil.which("ffmpeg"):
        return found
    hb = Path("/opt/homebrew/bin/ffmpeg")
    if hb.exists():
        return str(hb)
    raise RuntimeError("ffmpeg not found")


FFMPEG = resolve_ffmpeg()


def decode_to_wav(cue_id: str) -> bytes | None:
    with _CACHE_LOCK:
        if cue_id in _WAV_CACHE:
            return _WAV_CACHE[cue_id]

    src = AUDIO_DIR / f"{cue_id}.m4a"
    if not src.exists():
        return None

    res = subprocess.run(
        [FFMPEG, "-hide_banner", "-loglevel", "error", "-i", str(src), "-f", "wav", "-"],
        capture_output=True,
        check=True,
    )
    wav_bytes = res.stdout
    with _CACHE_LOCK:
        _WAV_CACHE[cue_id] = wav_bytes
    return wav_bytes


class SoundboardHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".m4a": "audio/mp4",
        ".wav": "audio/wav",
        ".html": "text/html; charset=utf-8",
    }

    def do_GET(self) -> None:  # noqa: N802
        if m := CUE_RE.match(self.path):
            cue_id = m.group(1)
            wav_bytes = decode_to_wav(cue_id)
            if wav_bytes is None:
                self.send_error(404, f"Unknown cue: {cue_id}")
                return
            self._send_wav_bytes(wav_bytes)
            return
        super().do_GET()

    def _send_wav_bytes(self, data: bytes) -> None:
        total = len(data)
        range_hdr = self.headers.get("Range")
        if range_hdr and range_hdr.startswith("bytes="):
            spec = range_hdr[len("bytes=") :].split(",", 1)[0].strip()
            parts = spec.split("-", 1)
            start = int(parts[0]) if parts[0] else 0
            end = int(parts[1]) if len(parts) > 1 and parts[1] else total - 1
            start = max(0, min(start, total - 1))
            end = max(start, min(end, total - 1))
            chunk = data[start : end + 1]
            self.send_response(206)
            self.send_header("Content-Type", "audio/wav")
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Content-Range", f"bytes {start}-{end}/{total}")
            self.send_header("Content-Length", str(len(chunk)))
            self.send_header("Cache-Control", "public, max-age=3600")
            self.end_headers()
            self.wfile.write(chunk)
            return

        self.send_response(200)
        self.send_header("Content-Type", "audio/wav")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(total))
        self.send_header("Cache-Control", "public, max-age=3600")
        self.end_headers()
        self.wfile.write(data)


class ReusableThreadingHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    allow_reuse_address = True
    daemon_threads = True


def main() -> int:
    handler = functools.partial(SoundboardHandler, directory=str(REPO_ROOT))
    server = ReusableThreadingHTTPServer(("127.0.0.1", PORT), handler)
    print(f"Soundboard server listening on http://127.0.0.1:{PORT}/scripts/soundboard.html", flush=True)
    server.serve_forever()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
