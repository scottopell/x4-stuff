#!/usr/bin/env python3
"""Mock X4 server to inspect iOS Shortcut requests."""

from http.server import HTTPServer, BaseHTTPRequestHandler
from datetime import datetime
from pathlib import Path
import sys

SCRIPT_DIR = Path(__file__).parent
LOG = SCRIPT_DIR / "server.log"

def log(msg):
    with open(LOG, "a") as f:
        f.write(msg + "\n")
    print(msg)

class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        log(f"\n{'='*60}")
        log(f"[{datetime.now().strftime('%H:%M:%S')}] POST {self.path}")
        log(f"{'='*60}")

        # Headers
        log("\n📋 HEADERS:")
        for k, v in self.headers.items():
            log(f"  {k}: {v}")

        content_type = self.headers.get('Content-Type', '')
        content_length = int(self.headers.get('Content-Length', 0))

        # Read raw body
        body = self.rfile.read(content_length)
        log(f"\n📦 RAW BODY ({len(body)} bytes):")

        # Try to decode as text, show first 1000 chars
        try:
            text = body.decode('utf-8', errors='replace')
            log(text[:2000])
        except:
            log(f"  (binary data, hex): {body[:200].hex()}")

        # Save raw body
        filename = SCRIPT_DIR / f"received_body_{datetime.now().strftime('%H%M%S')}.bin"
        with open(filename, "wb") as f:
            f.write(body)
        log(f"\n✅ Saved raw body to: {filename.name}")

        # Send response
        self.send_response(200)
        self.send_header('Content-Type', 'text/plain')
        self.end_headers()
        self.wfile.write(b"OK")

        log(f"\n{'='*60}\n")

    def do_GET(self):
        self.send_response(200)
        self.send_header('Content-Type', 'text/html')
        self.end_headers()
        self.wfile.write(b"<h1>Test server running</h1>")

if __name__ == "__main__":
    # Clear log
    open(LOG, "w").close()
    port = 8080
    log(f"🚀 Mock X4 server on http://0.0.0.0:{port}/edit")
    log(f"   Point iOS Shortcut here to test uploads")
    sys.stdout.flush()
    HTTPServer(('0.0.0.0', port), Handler).serve_forever()
