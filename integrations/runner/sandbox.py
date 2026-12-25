"""Minimal Linux bubblewrap view: no repository, host home, checks or reference.

Network is disabled unless explicitly enabled by the opt-in live caller.
Only approved subscription HTTPS destinations can use the explicit relay.
Provider subscription quotas remain enforced by the official service.
"""

import os
import shutil
import tempfile
from pathlib import Path

from .contracts import GateError
from .egress import Egress
from .runner import create, encode, no_symlinks, read_regular
from .subscription import subscription_auth

SUPPORTED = {"freehand": "freehand 0.1.3", "codex": "codex-cli 0.179.0"}


class Sandbox:
    def __init__(self, harness, *, executable=None, auth=None, network=False):
        if harness not in SUPPORTED:
            raise GateError("unsupported harness")
        self.harness = harness
        found = executable or shutil.which(harness)
        self.bwrap = shutil.which("bwrap")
        if not found or not self.bwrap:
            raise GateError(
                "harness and bubblewrap are required; no unisolated fallback"
            )
        self.executable = Path(found).resolve(strict=True)
        self.auth = no_symlinks(auth) if auth else None
        if network and self.auth is None:
            raise GateError(
                "subscription-only live runs require an explicit ChatGPT OAuth auth file"
            )
        self.auth_policy = None
        if self.auth:
            self.auth_policy = subscription_auth(read_regular(self.auth), harness)
            info = self.auth.stat()
            if info.st_uid != os.getuid() or info.st_mode & 0o077:
                raise GateError(
                    "explicit auth file must be owned by the user and mode 0600"
                )
        self.network = network
        self._egress = None
        self._configuration = None
        if harness == "freehand" and self.auth:
            self._configuration = tempfile.TemporaryDirectory(
                prefix="autolisp-subscription-config-"
            )
            create(
                Path(self._configuration.name) / "config.json",
                encode(
                    {
                        "provider": "openai-responses",
                        "auth": "chatgpt",
                        "api_base": "https://api.openai.com/v1",
                    }
                ),
            )

    def command(self, public, args):
        public = no_symlinks(public)
        if self.auth:
            subscription_auth(read_regular(self.auth), self.harness)
        command = [
            self.bwrap,
            "--unshare-all",
            "--die-with-parent",
            "--new-session",
            "--cap-drop",
            "ALL",
            "--clearenv",
        ]
        # Always keep --unshare-all's isolated network. Approved HTTPS CONNECT
        # traffic alone crosses a mounted Unix socket; no shared host network.
        if self.network and self._egress is None:
            self._egress = Egress()
        for name in ("/usr", "/bin", "/lib", "/lib64"):
            if Path(name).exists():
                command += ["--ro-bind", name, name]
        command += [
            "--proc",
            "/proc",
            "--dev",
            "/dev",
            "--tmpfs",
            "/tmp",
            "--dir",
            "/home",
            "--tmpfs",
            "/home/agent",
            "--ro-bind",
            str(public),
            "/work",
            "--chdir",
            "/work",
            "--setenv",
            "HOME",
            "/home/agent",
            "--setenv",
            "PATH",
            "/usr/bin:/bin",
            "--setenv",
            "LANG",
            "C.UTF-8",
            "--setenv",
            "LC_ALL",
            "C.UTF-8",
        ]
        if self.network:
            for name in ("/etc/ssl/certs",):
                if Path(name).exists():
                    command += ["--ro-bind", name, name]
        if self.harness == "codex":
            runtime = "/runtime/codex"
            command += [
                "--ro-bind",
                str(self.executable),
                runtime,
                "--dir",
                "/home/agent/.codex",
                "--setenv",
                "CODEX_HOME",
                "/home/agent/.codex",
            ]
            auth_target = "/home/agent/.codex/auth.json"
        else:
            # Supported uv/pip venv installation: expose the venv and its Python
            # runtime only, never the whole ~/.local, home or user configuration.
            venv = self.executable.parent.parent
            python = venv / "bin/python"
            if not (venv / "pyvenv.cfg").is_file() or not python.exists():
                raise GateError("Freehand requires an isolated venv installation")
            runtime_root = python.resolve().parent.parent
            for path in {venv, runtime_root}:
                if path != Path("/usr"):
                    command += ["--ro-bind", str(path), str(path)]
            runtime = str(self.executable)
            command += [
                "--dir",
                "/home/agent/.freehand",
                "--setenv",
                "FREEHAND_HOME",
                "/home/agent/.freehand",
            ]
            auth_target = "/home/agent/.freehand/auth.json"
        if self.auth:
            command += ["--ro-bind", str(self.auth), auth_target]
        if self._configuration:
            command += [
                "--ro-bind",
                str(Path(self._configuration.name) / "config.json"),
                "/home/agent/.freehand/config.json",
            ]
        if self.network:
            command += [
                "--ro-bind",
                str(self._egress.socket),
                "/runtime/subscription-egress.sock",
                "--ro-bind",
                str(Path(__file__).with_name("network_bridge.py")),
                "/runtime/network_bridge.py",
            ]
            return [
                *command,
                "--",
                "/usr/bin/python3",
                "/runtime/network_bridge.py",
                runtime,
                *args,
            ]
        return [*command, "--", runtime, *args]

    def close(self):
        if self._egress:
            self._egress.close()
            self._egress = None
        if self._configuration:
            self._configuration.cleanup()
