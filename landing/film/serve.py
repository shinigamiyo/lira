"""Loopback-only preview and JPEG sink for the offline renderer."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import re

HOST = "127.0.0.1:5287"
OUTPUT = re.compile(r"/output/([a-z0-9-]{1,30})/([0-9]{4})\.jpg")
os.chdir(Path(__file__).resolve().parent)


class Local(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        super().end_headers()

    def send_head(self):
        if self.headers.get("Host") != HOST:
            self.send_error(403)
            return None
        return super().send_head()

    def do_POST(self):
        if (self.headers.get("Origin") != "http://" + HOST
                or self.headers.get("Host") != HOST):
            return self.send_error(403)
        request = OUTPUT.fullmatch(self.path)
        try:
            size = int(self.headers.get("Content-Length", 0))
        except ValueError:
            return self.send_error(400)
        if not request or not 1 <= size <= 3_000_000:
            return self.send_error(400)
        data = self.rfile.read(size)
        if len(data) != size or not data.startswith(b"\xff\xd8") or not data.endswith(b"\xff\xd9"):
            return self.send_error(415)
        name, num = request.groups()
        folder = Path("renders") / name
        if folder.is_symlink() or folder.parent.is_symlink():
            return self.send_error(403)
        folder.mkdir(parents=True, exist_ok=True)
        dest = folder / (num + ".jpg")
        if dest.is_symlink():
            return self.send_error(403)
        dest.write_bytes(data)
        self.send_response(204)
        self.end_headers()

    def log_message(self, fmt, *args):
        if self.command != "POST" or len(args) < 2 or str(args[1]) != "204":
            super().log_message(fmt, *args)


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", 5287), Local).serve_forever()
