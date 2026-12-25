import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import patch

from integrations.runner.egress import Handler, Relay
from integrations.runner.runner import REPO, create, encode, run_process
from integrations.runner.sandbox import Sandbox


class EgressPolicy(unittest.TestCase):
    def test_connect_allowlist_rejects_other_hosts_methods_and_ports(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / "relay.sock"
            with Relay(str(path), Handler) as server:
                thread = threading.Thread(target=server.serve_forever, daemon=True)
                thread.start()
                try:
                    for line in (
                        "CONNECT attacker.invalid:443 HTTP/1.1",
                        "CONNECT chatgpt.com:80 HTTP/1.1",
                        "CONNECT chatgpt.com.evil.invalid:443 HTTP/1.1",
                        "GET https://chatgpt.com HTTP/1.1",
                        "CONNECT 127.0.0.1:443 HTTP/1.1",
                        "CONNECT user@chatgpt.com:443 HTTP/1.1",
                    ):
                        with (
                            self.subTest(line=line),
                            patch(
                                "integrations.runner.egress.socket.create_connection"
                            ) as connect,
                        ):
                            with socket.socket(
                                socket.AF_UNIX, socket.SOCK_STREAM
                            ) as client:
                                client.connect(str(path))
                                client.sendall((line + "\r\n\r\n").encode())
                                self.assertTrue(
                                    client.recv(4096).startswith(b"HTTP/1.1 403")
                                )
                            connect.assert_not_called()
                finally:
                    server.shutdown()
                    thread.join(2)

    def test_allowed_connect_relays_opaque_bytes_without_tls_interception(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / "relay.sock"
            upstream, endpoint = socket.socketpair()
            with Relay(str(path), Handler) as server:
                thread = threading.Thread(target=server.serve_forever, daemon=True)
                thread.start()
                try:
                    with patch(
                        "integrations.runner.egress.socket.create_connection",
                        return_value=upstream,
                    ) as connect:
                        with socket.socket(
                            socket.AF_UNIX, socket.SOCK_STREAM
                        ) as client:
                            client.settimeout(2)
                            endpoint.settimeout(2)
                            client.connect(str(path))
                            client.sendall(b"CONNECT chatgpt.com:443 HTTP/1.1\r\n\r\n")
                            self.assertTrue(
                                client.recv(4096).startswith(b"HTTP/1.1 200")
                            )
                            client.sendall(b"opaque-client-bytes")
                            self.assertEqual(endpoint.recv(100), b"opaque-client-bytes")
                            endpoint.sendall(b"opaque-server-bytes")
                            self.assertEqual(client.recv(100), b"opaque-server-bytes")
                        connect.assert_called_once_with(
                            ("chatgpt.com", 443), timeout=15
                        )
                finally:
                    endpoint.close()
                    upstream.close()
                    server.shutdown()
                    thread.join(2)

    def test_relay_worker_capacity_is_bounded(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / "relay.sock"
            with Relay(str(path), Handler) as server:
                server.capacity = threading.BoundedSemaphore(1)
                thread = threading.Thread(target=server.serve_forever, daemon=True)
                thread.start()
                try:
                    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as first:
                        first.connect(str(path))
                        first.sendall(b"C")
                        deadline = time.monotonic() + 2
                        while server.capacity._value and time.monotonic() < deadline:
                            time.sleep(0.01)
                        with socket.socket(
                            socket.AF_UNIX, socket.SOCK_STREAM
                        ) as second:
                            second.settimeout(2)
                            second.connect(str(path))
                            second.sendall(
                                b"CONNECT attacker.invalid:443 HTTP/1.1\r\n\r\n"
                            )
                            self.assertTrue(
                                second.recv(4096).startswith(b"HTTP/1.1 503")
                            )
                finally:
                    server.shutdown()
                    thread.join(2)

    def test_parent_exit_stops_relay_and_removes_its_socket(self):
        command = "from integrations.runner.egress import Egress; import os; p=Egress(); print(p.socket,flush=True); os._exit(0)"
        result = subprocess.run(
            [sys.executable, "-c", command],
            cwd=REPO,
            capture_output=True,
            timeout=10,
            check=True,
        )
        path = Path(result.stdout.decode().strip())
        deadline = time.monotonic() + 5
        while path.exists() and time.monotonic() < deadline:
            time.sleep(0.02)
        self.assertFalse(path.exists(), "orphan relay socket should be removed")

    @unittest.skipUnless(shutil.which("bwrap"), "bubblewrap required")
    def test_namespace_blocks_host_loopback_and_exposes_only_guarded_proxy(self):
        with tempfile.TemporaryDirectory() as root, socket.socket() as listener:
            directory = Path(root)
            for port in range(19081, 19101):
                try:
                    listener.bind(("127.0.0.1", port))
                    break
                except OSError:
                    continue
            else:
                self.skipTest("local fixture ports unavailable")
            listener.listen()
            auth = directory / "auth.json"
            create(
                auth,
                encode(
                    {
                        "auth_mode": "chatgpt",
                        "tokens": {
                            "access_token": "fixture",
                            "refresh_token": "fixture",
                        },
                    }
                ),
            )
            executable = directory / "codex"
            script = """#!/usr/bin/python3
import os,socket,sys,urllib.parse
if sys.argv[1:]==['--version']:
 print('codex-cli 0.179.0');raise SystemExit(0)
try:
 connection=socket.create_connection(('127.0.0.1',HOST_PORT),timeout=.2)
except OSError:pass
else:
 connection.close();raise RuntimeError('host loopback visible')
proxy=urllib.parse.urlsplit(os.environ['HTTPS_PROXY'])
with socket.create_connection((proxy.hostname,proxy.port),timeout=2) as connection:
 connection.sendall(b'CONNECT attacker.invalid:443 HTTP/1.1\\r\\n\\r\\n')
 assert connection.recv(4096).startswith(b'HTTP/1.1 403')
print('isolated-and-denied')
""".replace("HOST_PORT", str(port))
            create(executable, script.encode())
            executable.chmod(0o700)
            public = directory / "public"
            public.mkdir()
            sandbox = Sandbox("codex", executable=executable, auth=auth, network=True)
            try:
                argv = sandbox.command(public, ["probe"])
                self.assertNotIn("--share-net", argv)
                record, stdout = run_process(argv, b"", directory, "probe", 10)
                self.assertEqual(
                    record["exitCode"], 0, (directory / "probe.stderr").read_text()
                )
                self.assertEqual(stdout, b"isolated-and-denied\n")
            finally:
                sandbox.close()
