"""CONNECT-only relay for the two official subscription destinations.

No TLS interception, token logging, general HTTP forwarding or arbitrary ports.
The model process has no host network; it reaches this relay via a Unix socket.
"""

import argparse
import os
import select
import socket
import socketserver
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

from .contracts import GateError
from .runner import REPO

ALLOWED = frozenset({"chatgpt.com:443", "auth.openai.com:443"})


def pump(left, right):
    while True:
        ready, _, _ = select.select([left, right], [], [], 60)
        if not ready:
            return
        for source in ready:
            target = right if source is left else left
            data = source.recv(65536)
            if not data:
                return
            target.sendall(data)


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.settimeout(15)
        header = b""
        try:
            while b"\r\n\r\n" not in header and len(header) <= 16384:
                chunk = self.request.recv(1)
                if not chunk:
                    return
                header += chunk
            line = header.split(b"\r\n", 1)[0].decode("ascii")
            parts = line.split(" ")
            if (
                len(header) > 16384
                or len(parts) != 3
                or parts[0] != "CONNECT"
                or parts[2] not in ("HTTP/1.0", "HTTP/1.1")
                or parts[1].lower() not in ALLOWED
            ):
                self.request.sendall(
                    b"HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n"
                )
                return
            host, port = parts[1].lower().split(":")
            with socket.create_connection((host, int(port)), timeout=15) as upstream:
                self.request.sendall(b"HTTP/1.1 200 Connection Established\r\n\r\n")
                pump(self.request, upstream)
        except (OSError, UnicodeError, ValueError):
            try:
                self.request.sendall(
                    b"HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n"
                )
            except OSError:
                pass


class Relay(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True
    request_queue_size = 16

    def __init__(self, *args, **kwargs):
        self.capacity = threading.BoundedSemaphore(16)
        super().__init__(*args, **kwargs)

    def process_request(self, request, client_address):
        if not self.capacity.acquire(blocking=False):
            try:
                request.sendall(b"HTTP/1.1 503 Busy\r\nContent-Length: 0\r\n\r\n")
            finally:
                self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except BaseException:
            self.capacity.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.capacity.release()


class Egress:
    def __init__(self):
        self.directory = tempfile.TemporaryDirectory(prefix="autolisp-egress-")
        self.socket = Path(self.directory.name) / "relay.sock"
        self.process = subprocess.Popen(
            [
                sys.executable,
                "-m",
                "integrations.runner.egress",
                "--socket",
                str(self.socket),
                "--parent-pid",
                str(os.getpid()),
            ],
            cwd=REPO,
            env={"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8"},
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        deadline = time.monotonic() + 5
        while not self.socket.exists():
            if self.process.poll() is not None or time.monotonic() > deadline:
                self.close()
                raise GateError(
                    "subscription egress relay unavailable; no host-network fallback"
                )
            time.sleep(0.01)

    def close(self):
        if getattr(self, "process", None) and self.process.poll() is None:
            self.process.terminate()
            try:
                self.process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait()
        self.directory.cleanup()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--socket", required=True)
    parser.add_argument("--parent-pid", required=True, type=int)
    args = parser.parse_args()
    os.umask(0o077)
    path = Path(args.socket)
    try:
        with Relay(args.socket, Handler) as server:
            server.timeout = 1
            while os.getppid() == args.parent_pid:
                server.handle_request()
    finally:
        path.unlink(missing_ok=True)
        if path.parent.name.startswith("autolisp-egress-"):
            try:
                path.parent.rmdir()
            except OSError:
                pass


if __name__ == "__main__":
    main()
