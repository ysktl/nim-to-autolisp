"""Trusted in-namespace loopback-to-Unix relay. Contains no credentials."""

import os
import select
import socket
import socketserver
import subprocess
import sys
import threading


class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as upstream:
                upstream.connect("/runtime/subscription-egress.sock")
                while True:
                    ready, _, _ = select.select([self.request, upstream], [], [], 60)
                    if not ready:
                        return
                    for source in ready:
                        destination = (
                            upstream if source is self.request else self.request
                        )
                        raw = source.recv(65536)
                        if not raw:
                            return
                        destination.sendall(raw)
        except OSError:
            return


class Bridge(socketserver.ThreadingTCPServer):
    daemon_threads = True


def main():
    with Bridge(("127.0.0.1", 0), Handler) as server:
        port = server.server_address[1]
        env = dict(os.environ)
        for name in (
            "HTTPS_PROXY",
            "HTTP_PROXY",
            "https_proxy",
            "http_proxy",
            "ALL_PROXY",
            "all_proxy",
        ):
            env[name] = f"http://127.0.0.1:{port}"
        env["NO_PROXY"] = env["no_proxy"] = ""
        threading.Thread(target=server.serve_forever, daemon=True).start()
        # No preexec_fn in the threaded bridge: rlimits are inherited from the
        # single-threaded host executor before bubblewrap creates this namespace.
        result = subprocess.run(sys.argv[1:], env=env, check=False)
        server.shutdown()
        return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
