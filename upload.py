#!/usr/bin/env python3
"""Upload a file to XTEINK X4 via same-network mode."""

import argparse
import socket
import sys
import time
import http.client

def upload(host: str, filepath: str, title: str, directory: str = "/", timeout: int = 60) -> bool:
    # Read file content
    with open(filepath, "rb") as f:
        content = f.read()

    # Build destination path
    dest = f"{directory.rstrip('/')}/{title}"
    if not dest.startswith("/"):
        dest = "/" + dest

    # Build multipart form data
    boundary = "----XteinkUpload"
    body = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="data"; filename="{dest}"\r\n'
        f"Content-Type: application/octet-stream\r\n\r\n"
    ).encode() + content + f"\r\n--{boundary}--\r\n".encode()

    print(f"Upload: {filepath} -> {dest}")
    print(f"  Payload: {len(content)} bytes (body: {len(body)} bytes)")
    print(f"  Host: {host}")
    print(f"  Timeout: {timeout}s")
    print()

    # Step 1: Test connectivity
    print("[1/4] Testing TCP connection to port 80...")
    t0 = time.time()
    try:
        sock = socket.create_connection((host, 80), timeout=5)
        sock.close()
        print(f"      Connected in {(time.time() - t0)*1000:.0f}ms")
    except socket.timeout:
        print(f"      TIMEOUT after 5s - device may be asleep or unreachable")
        return False
    except Exception as e:
        print(f"      FAILED: {e}")
        return False

    # Step 2: Open HTTP connection
    print("[2/4] Opening HTTP connection...")
    t0 = time.time()
    try:
        conn = http.client.HTTPConnection(host, 80, timeout=timeout)
        print(f"      HTTP client ready in {(time.time() - t0)*1000:.0f}ms")
    except Exception as e:
        print(f"      FAILED: {e}")
        return False

    # Step 3: Send request
    print("[3/4] Sending POST /edit...")
    headers = {
        "Content-Type": f"multipart/form-data; boundary={boundary}",
        "Content-Length": str(len(body)),
    }
    t0 = time.time()
    try:
        conn.request("POST", "/edit", body=body, headers=headers)
        send_time = time.time() - t0
        print(f"      Request sent in {send_time*1000:.0f}ms ({len(body)/send_time/1024:.1f} KB/s)")
    except socket.timeout:
        print(f"      TIMEOUT sending request after {timeout}s")
        return False
    except Exception as e:
        print(f"      FAILED: {e}")
        return False

    # Step 4: Wait for response
    print(f"[4/4] Waiting for response (timeout: {timeout}s)...")
    t0 = time.time()
    try:
        resp = conn.getresponse()
        resp_time = time.time() - t0
        resp_body = resp.read().decode("utf-8", errors="replace")
        print(f"      Response: {resp.status} {resp.reason} in {resp_time*1000:.0f}ms")
        if resp_body.strip():
            print(f"      Body: {resp_body[:200]}")
        return resp.status == 200
    except socket.timeout:
        elapsed = time.time() - t0
        print(f"      TIMEOUT waiting for response after {elapsed:.1f}s")
        print(f"      (device may still be processing - check file manager)")
        return False
    except Exception as e:
        print(f"      FAILED: {e}")
        return False
    finally:
        conn.close()

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Upload file to XTEINK X4")
    parser.add_argument("filepath", help="Path to local file")
    parser.add_argument("--title", "-t", help="Filename on device (default: same as local)")
    parser.add_argument("--dir", "-d", default="/", help="Directory on device (default: /)")
    parser.add_argument("--host", default="192.168.0.176", help="Device IP")
    parser.add_argument("--timeout", default=60, type=int, help="Timeout in seconds (default: 60)")

    args = parser.parse_args()
    title = args.title or args.filepath.split("/")[-1]

    print("=" * 50)
    start = time.time()
    success = upload(args.host, args.filepath, title, args.dir, args.timeout)
    total = time.time() - start
    print("=" * 50)
    print(f"Total time: {total:.2f}s")
    print(f"Result: {'SUCCESS' if success else 'FAILED'}")
    sys.exit(0 if success else 1)
