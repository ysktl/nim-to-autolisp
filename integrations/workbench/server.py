"""Loopback-only authenticated static/API host. No arbitrary command or model route."""

import argparse
import json
import mimetypes
import secrets
import uuid
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path, PurePosixPath
from urllib.parse import unquote, urlsplit

from integrations.runner.contracts import GateError, object_json
from integrations.runner.runner import REPO, no_symlinks, read_regular

from .store import Store, WorkbenchError

CSP = "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob:; connect-src 'self'; font-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'; object-src 'none'"


class Server(HTTPServer):
    def __init__(self, store, assets, port=0):
        self.store, self.assets = store, no_symlinks(assets)
        self.token = secrets.token_urlsafe(32)
        super().__init__(("127.0.0.1", port), Handler)
        self.origin = f"http://127.0.0.1:{self.server_port}"


class Handler(BaseHTTPRequestHandler):
    server: Server

    def log_message(self, *_):
        pass  # do not log bearer tokens, request bodies, query strings or customer names

    def setup(self):
        super().setup()
        self.connection.settimeout(10)

    def send(self, status, raw, content_type="application/json", attachment=False):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Content-Security-Policy", CSP)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        if attachment:
            self.send_header(
                "Content-Disposition", 'attachment; filename="drawing.lsp"'
            )
        self.end_headers()
        self.wfile.write(raw)

    def guard(self, api=False, mutation=False):
        if self.headers.get("Host") != urlsplit(self.server.origin).netloc:
            raise WorkbenchError(403, "invalid Host")
        origin = self.headers.get("Origin")
        if (origin is not None and origin != self.server.origin) or (
            mutation and origin != self.server.origin
        ):
            raise WorkbenchError(403, "invalid Origin")
        if self.headers.get("Sec-Fetch-Site") not in (None, "same-origin", "none"):
            raise WorkbenchError(403, "cross-site request forbidden")
        if api:
            given = self.headers.get("Authorization", "")
            if not given.isascii() or not secrets.compare_digest(
                given, "Bearer " + self.server.token
            ):
                raise WorkbenchError(403, "invalid session token")
            self.authenticated = True

    def error(self, exc):
        status = exc.status if isinstance(exc, WorkbenchError) else 422
        result = {"error": str(exc)}
        if getattr(self, "authenticated", False) and self.server.store.current:
            result["revision"] = self.server.store.view(
                self.server.store.revisions[self.server.store.current]
            )
        self.send(status, json.dumps(result, ensure_ascii=False).encode())

    def do_GET(self):
        self.authenticated = False
        try:
            self.guard()
            parsed = urlsplit(self.path)
            path = unquote(parsed.path)
            if parsed.query or ".." in PurePosixPath(path).parts or "\\" in path:
                raise WorkbenchError(404, "unknown path")
            if path.startswith("/api/artifacts/"):
                self.guard(api=True)
                raw, info = self.server.store.get_artifact(
                    path.removeprefix("/api/artifacts/")
                )
                kind = info["kind"]
                self.send(
                    200,
                    raw,
                    "image/svg+xml" if kind == "svg" else "application/octet-stream",
                    kind == "lsp",
                )
            else:
                relative = "index.html" if path == "/" else path.lstrip("/")
                if relative != "index.html" and not relative.startswith("assets/"):
                    raise WorkbenchError(404, "unknown static asset")
                file = no_symlinks(self.server.assets / relative)
                if file.suffix not in (".html", ".js", ".css", ".svg"):
                    raise WorkbenchError(404, "unknown asset type")
                self.send(
                    200,
                    read_regular(file, 8 * 1024 * 1024),
                    mimetypes.guess_type(file)[0] or "application/octet-stream",
                )
        except FileNotFoundError:
            self.error(WorkbenchError(404, "not found"))
        except (WorkbenchError, GateError, ValueError, OSError) as exc:
            self.error(exc)

    def do_POST(self):
        self.authenticated = False
        try:
            self.guard(api=True, mutation=True)
            if self.path != "/api/action" or self.headers.get("Transfer-Encoding"):
                raise WorkbenchError(404, "unknown route or transfer encoding")
            if self.headers.get_content_type() != "application/json":
                raise WorkbenchError(415, "application/json required")
            length = int(self.headers.get("Content-Length", "-1"))
            if not 0 < length <= 1024 * 1024:
                raise WorkbenchError(413, "request size limit")
            obj = object_json(self.rfile.read(length))
            action = obj.pop("action", None)
            if action == "create":
                if set(obj) != {
                    "specJson",
                    "requirements",
                    "parentRevision",
                    "unresolved",
                    "checksTask",
                }:
                    raise WorkbenchError(422, "unknown create fields")
                result = self.server.store.create(
                    obj["specJson"],
                    obj["requirements"],
                    obj["parentRevision"],
                    obj["unresolved"],
                    obj["checksTask"],
                )
            else:
                result = self.server.store.action(action, obj)
            self.send(200, json.dumps(result, ensure_ascii=False).encode())
        except (WorkbenchError, GateError, ValueError, TypeError, OSError) as exc:
            self.error(exc)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=0)
    parser.add_argument(
        "--assets", type=Path, default=REPO / "integrations/openui/dist"
    )
    args = parser.parse_args()
    assets = no_symlinks(args.assets)
    if not (assets / "index.html").is_file():
        parser.error(
            "build the optional frontend first: cd integrations/openui && npm ci && npm run build"
        )
    root = REPO / "out/workbench" / uuid.uuid4().hex
    store = Store(root)
    with Server(store, assets, args.port) as server:
        print(server.origin + "/#session=" + server.token, flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
