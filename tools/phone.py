"""Optional, manually started phone preview. Only a fixed allowlist of demo files
is available. No uploads, directory listing, persistent sessions or external API.
"""

import argparse
import html
import re
import secrets
import socket
import subprocess
import sys
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from ipaddress import ip_address, ip_network
from pathlib import Path
from threading import Lock
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools" / "vendor"))
import segno

PRIVATE = [ip_network(n) for n in ("10.0.0.0/8", "192.168.0.0/16", "172.16.0.0/12")]


def localIP():
    for iface in ["en0", "en1", "en2"]:
        try:
            ip = subprocess.check_output(
                ["/usr/sbin/ipconfig", "getifaddr", iface], stderr=subprocess.DEVNULL, text=True
            ).strip()
            if any(ip_address(ip) in r for r in PRIVATE):
                return ip
        except (FileNotFoundError, subprocess.CalledProcessError, ValueError):
            pass
    for item in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
        if any(ip_address(item[4][0]) in r for r in PRIVATE):
            return item[4][0]
    raise ValueError(
        "No private Wi-Fi address detected. Use --host with your private LAN IPv4 address."
    )


class Morning:
    def __init__(self, anytime=False):
        self.lock = Lock()
        self.seen = None
        self.anytime = anytime

    def claim(self, now):
        with self.lock:
            if not self.anytime and not 5 <= now.hour < 11:
                return "PASS"
            if now.date() == self.seen:
                return "PASS"
            self.seen = now.date()
            return "PLAY"


def serve(host, port, anytime):
    if host != "127.0.0.1" and not any(ip_address(host) in r for r in PRIVATE):
        raise ValueError("Choose loopback or a private LAN IPv4 address")
    prefix = "/" + secrets.token_urlsafe(18) + "/"
    gate = Morning(anytime)
    routes = {
        "inbox": (ROOT / "ios/App/Reels.html", "text/html; charset=UTF-8"),
        "studio": (ROOT / "index.html", "text/html; charset=UTF-8"),
        "amazon.mp4": (ROOT / "media/amazon.mp4", "video/mp4"),
        "broad.mp4": (ROOT / "media/broad.mp4", "video/mp4"),
        "quick.mp4": (ROOT / "media/quick.mp4", "video/mp4"),
        "tuesday.mp4": (ROOT / "media/tuesday.mp4", "video/mp4"),
        "watch": (ROOT / "tools/watch.html", "text/html; charset=UTF-8"),
    }
    for path, _ in routes.values():
        if not path.is_file():
            raise ValueError(
                "Missing " + path.name + ". Run python3 build.py from the kit directory."
            )

    class Preview(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def emit(self, body, mime="text/plain; charset=UTF-8", code=200):
            if isinstance(body, str):
                body = body.encode()
            total = len(body)
            extra = None
            if mime == "video/mp4" and self.headers.get("Range"):
                m = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers["Range"])
                if not m:
                    return self.emit("Invalid range", code=416)
                a = int(m[1])
                b = min(int(m[2]) if m[2] else total - 1, total - 1)
                if a > b:
                    return self.emit("Out of bounds", code=416)
                body = body[a : b + 1]
                code = 206
                extra = f"bytes {a}-{b}/{total}"
            self.send_response(code)
            self.send_header("Content-Type", mime)
            self.send_header("Cache-Control", "private, no-store")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Content-Length", str(len(body)))
            if mime == "video/mp4":
                self.send_header("Accept-Ranges", "bytes")
            if extra:
                self.send_header("Content-Range", extra)
            self.end_headers()
            if self.command != "HEAD":
                try:
                    self.wfile.write(body)
                except (ConnectionResetError, BrokenPipeError):
                    pass

        def allowed(self):
            return self.headers.get("Host", "") == address and self.path.startswith(prefix)

        def do_HEAD(self):
            self.do_GET()

        def do_GET(self):
            if not self.allowed():
                return self.emit("Not found", code=404)
            route = urlparse(self.path).path[len(prefix) :]
            if route == "":
                data = (
                    (ROOT / "tools/phone.html")
                    .read_text()
                    .replace("%%BASE%%", html.escape(base))
                    .replace(
                        "%%WHEN%%",
                        "any hour, once per date" if anytime else "5 AM to 11 AM, once per date",
                    )
                )
                return self.emit(data, "text/html; charset=UTF-8")
            if route not in routes:
                return self.emit("Not found", code=404)
            path, mime = routes[route]
            self.emit(path.read_bytes(), mime)

        def do_POST(self):
            if not self.allowed() or self.path != prefix + "claim":
                return self.emit("Not found", code=404)
            if self.headers.get("Origin") not in (None, "http://" + address):
                return self.emit("Blocked", code=403)
            self.emit(gate.claim(datetime.now()))

    srv = ThreadingHTTPServer((host, port), Preview)
    address = f"{host}:{srv.server_port}"
    base = "http://" + address + prefix
    print("\nCASTLE AM    •    Phone preview\n")
    if host != "127.0.0.1":
        print("Use the same trusted Wi-Fi and scan with Camera.\n")
        # The compact renderer uses block characters for the light cells.
        # Make the quiet border white on light and dark terminal themes.
        if sys.stdout.isatty():
            print("\033[97;40m", end="")
        try:
            segno.make(base, error="m").terminal(compact=True)
        finally:
            if sys.stdout.isatty():
                print("\033[0m", end="")
    print(
        "\n"
        + base
        + "\n\nClosing this session stops access and resets the morning gate.\nPress Control-C to stop.",
        flush=True,
    )
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()


if __name__ == "__main__":
    ap = argparse.ArgumentParser(
        description="Serve a temporary Castle AM demo. No portfolio data is saved."
    )
    ap.add_argument(
        "--host", default="127.0.0.1", help='A private IPv4 address, or "wifi" to select one.'
    )
    ap.add_argument("--port", type=int, default=0)
    ap.add_argument(
        "--anytime", action="store_true", help="Test one eligible open outside morning hours"
    )
    opt = ap.parse_args()
    serve(localIP() if opt.host == "wifi" else opt.host, opt.port, opt.anytime)
