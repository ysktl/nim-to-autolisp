"""Session-owned immutable revisions, bounded compiler operations and approval."""

import difflib
import re
import secrets
import threading
import time
import uuid
import xml.etree.ElementTree as ET

from integrations.runner.contracts import (
    GateError,
    check_ids,
    grade,
    object_json,
    validation,
)
from integrations.runner.runner import (
    ALL_TASKS,
    CLI,
    REPO,
    create,
    encode,
    no_symlinks,
    now,
    read_regular,
    sha,
)


class WorkbenchError(Exception):
    def __init__(self, status, message):
        self.status, self.message = status, message
        super().__init__(message)


def safe_svg(raw):
    if b"<!doctype" in raw.lower() or b"<!entity" in raw.lower():
        raise GateError("SVG document types/entities are forbidden")
    try:
        root = ET.fromstring(raw)
    except ET.ParseError as exc:
        raise GateError("invalid SVG") from exc
    tags = {
        "svg",
        "g",
        "defs",
        "marker",
        "pattern",
        "line",
        "polyline",
        "polygon",
        "circle",
        "ellipse",
        "rect",
        "path",
        "text",
        "tspan",
    }
    attributes = {
        "xmlns",
        "dy",
        "fill-rule",
        "data-layer",
        "data-block",
        "vector-effect",
        "width",
        "height",
        "viewBox",
        "id",
        "x",
        "y",
        "x1",
        "y1",
        "x2",
        "y2",
        "cx",
        "cy",
        "r",
        "rx",
        "ry",
        "d",
        "points",
        "fill",
        "stroke",
        "stroke-width",
        "stroke-dasharray",
        "stroke-linecap",
        "stroke-linejoin",
        "font-family",
        "font-size",
        "text-anchor",
        "dominant-baseline",
        "transform",
        "opacity",
        "fill-opacity",
        "stroke-opacity",
        "marker-end",
        "marker-start",
        "markerWidth",
        "markerHeight",
        "refX",
        "refY",
        "orient",
        "markerUnits",
        "patternUnits",
        "patternTransform",
        "version",
        "preserveAspectRatio",
    }
    if root.tag != "{http://www.w3.org/2000/svg}svg":
        raise GateError("expected SVG namespace")
    for element in root.iter():
        tag = element.tag.removeprefix("{http://www.w3.org/2000/svg}")
        if tag not in tags:
            raise GateError("unsupported SVG element")
        for key, value in element.attrib.items():
            if key not in attributes or any(
                s in value.lower()
                for s in (
                    "javascript:",
                    "data:",
                    "http:",
                    "https:",
                    "expression(",
                    "@import",
                )
            ):
                raise GateError("unsupported SVG attribute/reference")
            if "url" in value.lower() and not re.fullmatch(
                r"url\(#[A-Za-z0-9_-]+\)", value
            ):
                raise GateError("external SVG reference")
    return raw  # inspect without rewriting: preserve the compiler's exact bytes


class Store:
    def __init__(self, root, cli=None, approval_ttl=300):
        self.root = no_symlinks(root)
        self.root.mkdir(mode=0o700, parents=True, exist_ok=False)
        self.cli = cli or CLI(REPO / "bin/autolispc")
        self.binary_hash = sha(read_regular(self.cli.executable, 128 * 1024 * 1024))
        self.approval_ttl = approval_ttl
        self.lock = threading.RLock()
        self.current = None
        self.revisions = {}
        self.artifacts = {}
        self.hashes = {self.cli.executable: self.binary_hash}
        record, stdout = self.cli.execute(["version"], b"", self.root, "version")
        if (
            record["status"] != "complete"
            or record["exitCode"] != 0
            or not stdout.strip()
            or len(stdout) > 256
        ):
            raise WorkbenchError(502, "compiler version unavailable")
        self.cli_version = stdout.decode("utf-8").strip()
        for field in ("stdout", "stderr"):
            self.hashes[self.root / record[field]] = record[field + "Sha256"]
        create(
            self.root / "session.json",
            encode({"cliVersion": self.cli_version, "cliSha256": self.binary_hash}),
        )

    def verify(self):
        for path, digest in self.hashes.items():
            limit = (
                128 * 1024 * 1024 if path == self.cli.executable else 8 * 1024 * 1024
            )
            try:
                matches = sha(read_regular(path, limit)) == digest
            except (GateError, OSError):
                matches = False
            if not matches:
                for revision in self.revisions.values():
                    revision["approval"] = None
                    revision["humanApproval"] = "invalidated"
                    revision["state"] = "UNVERIFIED"
                raise WorkbenchError(
                    409,
                    "stored input, compiler or evidence changed; start a new session",
                )

    def put(self, path, raw):
        create(path, raw)
        self.hashes[path] = sha(raw)

    def persist(self, revision):
        # Approval secrets are memory-only; public state contains no bearer tokens.
        public = {
            k: v for k, v in revision.items() if k not in ("approval", "directory")
        }
        path = revision["directory"] / "manifest.json"
        temp = revision["directory"] / ("manifest-" + uuid.uuid4().hex + ".tmp")
        create(temp, encode(public))
        no_symlinks(path)
        temp.replace(path)

    def view(self, revision):
        return {k: v for k, v in revision.items() if k not in ("approval", "directory")}

    def create(
        self, spec_json, requirements, parent=None, unresolved=None, checks_task=None
    ):
        with self.lock:
            self.verify()
            if parent != self.current:
                raise WorkbenchError(409, "stale parent revision")
            if (
                not isinstance(spec_json, str)
                or not isinstance(requirements, str)
                or not requirements.strip()
            ):
                raise WorkbenchError(
                    422, "specJson and confirmed requirements are required"
                )
            if not isinstance(unresolved, list) or any(
                not isinstance(q, str) for q in unresolved
            ):
                raise WorkbenchError(422, "unresolved must be a list of questions")
            raw = spec_json.encode("utf-8")
            spec = object_json(raw)
            if type(spec.get("specVersion")) is not int or spec["specVersion"] != 1:
                raise WorkbenchError(422, "DrawingSpec v1 required")
            if checks_task is not None and (
                checks_task not in ALL_TASKS
                or requirements.encode("utf-8")
                != read_regular(REPO / "evals/tasks" / checks_task / "prompt.md")
            ):
                raise WorkbenchError(
                    422, "fixture requirements must match the server-owned task"
                )
            ident = uuid.uuid4().hex
            directory = self.root / ident
            directory.mkdir(mode=0o700)
            self.put(directory / "candidate.json", raw)
            self.put(directory / "requirements.md", requirements.encode("utf-8"))
            revision = {
                "manifestVersion": 1,
                "createdAt": now(),
                "revisionId": ident,
                "parentRevisionId": parent,
                "specSha256": sha(raw),
                "requirementsSha256": sha(requirements.encode("utf-8")),
                "cliSha256": self.binary_hash,
                "cliVersion": self.cli_version,
                "specVersion": 1,
                "unresolved": unresolved,
                "checksTask": checks_task,
                "state": "CANDIDATE",
                "validation": None,
                "preview": None,
                "independentReview": None,
                "humanApproval": "not_approved",
                "build": None,
                "approval": None,
                "directory": directory,
                "operations": [],
            }
            previous = (
                read_regular(
                    self.revisions[parent]["directory"] / "candidate.json"
                ).decode("utf-8")
                if parent
                else ""
            )
            revision["diff"] = "".join(
                difflib.unified_diff(
                    previous.splitlines(True),
                    spec_json.splitlines(True),
                    fromfile="parent",
                    tofile="candidate",
                )
            )[:65536]
            self.revisions[ident] = revision
            self.current = ident
            self.persist(revision)
            return self.view(revision)

    def revision(self, ident, digest):
        self.verify()
        if ident != self.current or ident not in self.revisions:
            raise WorkbenchError(409, "stale or unknown revision")
        revision = self.revisions[ident]
        if digest != revision["specSha256"]:
            raise WorkbenchError(409, "spec hash mismatch")
        if revision["approval"] and revision["approval"]["expires"] < time.monotonic():
            revision["approval"] = None
            revision["humanApproval"] = "expired"
            if not revision["build"]:
                revision["state"] = "REVIEWED"
            self.persist(revision)
        return revision

    def run(self, revision, command):
        operation = revision["directory"] / ("operation-" + uuid.uuid4().hex)
        operation.mkdir(mode=0o700)
        raw = read_regular(revision["directory"] / "candidate.json")
        if command == "grade":
            task = revision["checksTask"]
            checks = read_regular(REPO / "evals/tasks" / task / "checks.json")
            self.put(operation / "checks.json", checks)
            self.put(operation / "candidate.json", raw)
            args = ["grade", "checks.json", "candidate.json"]
            stdin = b""
        else:
            args, stdin = [command, "-"], raw
        # The runner's resource-limited subprocess helper is single-threaded.
        # The HTTP server is deliberately non-threaded and Store serializes actions.
        record, stdout = self.cli.execute(args, stdin, operation, command)
        revision["operations"].append({"directory": operation.name, **record})
        for field in ("stdout", "stderr"):
            self.hashes[operation / record[field]] = record[field + "Sha256"]
        self.persist(revision)
        self.verify()
        if record["status"] != "complete":
            raise WorkbenchError(504, "compiler timeout, interruption or output limit")
        return stdout, record["exitCode"]

    def validate(self, revision):
        stdout, code = self.run(revision, "validate")
        report = validation(stdout, code)
        revision["validation"] = report
        revision["state"] = "VALIDATED" if report["ok"] else "REJECTED"
        self.persist(revision)
        if not report["ok"]:
            raise WorkbenchError(422, "drawing validation failed; inspect diagnostics")

    def artifact(self, revision, raw, kind):
        ident = uuid.uuid4().hex
        path = revision["directory"] / (ident + "." + kind)
        self.put(path, raw)
        info = {
            "artifactId": ident,
            "sha256": sha(raw),
            "revisionId": revision["revisionId"],
            "kind": kind,
        }
        self.artifacts[ident] = (path, info)
        return info

    def action(self, action, data):
        fields = {
            "validate": set(),
            "preview": set(),
            "review": {"checks"},
            "approve": {"previewSha256", "confirmed"},
            "build": {"confirmationToken"},
        }
        if action not in fields or set(data) != {
            "revision",
            "expectedSpecHash",
            *fields[action],
        }:
            raise WorkbenchError(422, "unknown action or fields")
        with self.lock:
            revision = self.revision(data["revision"], data["expectedSpecHash"])
            if action == "validate":
                self.validate(revision)
            elif action == "preview":
                if not revision["preview"]:
                    self.validate(revision)
                    stdout, code = self.run(revision, "preview")
                    if code != 0:
                        raise WorkbenchError(502, "compiler preview failed")
                    revision["preview"] = self.artifact(
                        revision, safe_svg(stdout), "svg"
                    )
                    revision["state"] = "PREVIEWED"
            elif action == "review":
                if not revision["preview"] or revision["unresolved"]:
                    raise WorkbenchError(
                        422, "preview and resolved requirements are required"
                    )
                checks = data["checks"]
                expected = {"dimensions", "positions", "units", "warnings"}
                if (
                    not isinstance(checks, dict)
                    or set(checks) != expected
                    or any(checks[k] is not True for k in expected)
                ):
                    raise WorkbenchError(
                        403, "human requirement/warning review is incomplete"
                    )
                review = {
                    "kind": "human_requirements_review",
                    "checks": checks,
                    "specSha256": revision["specSha256"],
                    "reviewedAt": now(),
                }
                if revision["checksTask"]:
                    stdout, code = self.run(revision, "grade")
                    task_checks = object_json(
                        read_regular(
                            REPO
                            / "evals/tasks"
                            / revision["checksTask"]
                            / "checks.json"
                        )
                    )
                    report = grade(stdout, code, check_ids(task_checks))
                    review["grade"] = report
                    if not report["passed"]:
                        raise WorkbenchError(
                            422, "independent fixture requirements do not match"
                        )
                revision["independentReview"] = review
                revision["state"] = "REVIEWED"
            elif action == "approve":
                if (
                    not revision["preview"]
                    or not revision["independentReview"]
                    or revision["unresolved"]
                    or data["confirmed"] is not True
                    or data["previewSha256"] != revision["preview"]["sha256"]
                ):
                    raise WorkbenchError(
                        403, "same-revision preview and explicit human review required"
                    )
                if (
                    not revision["approval"]
                    or revision["approval"]["expires"] < time.monotonic()
                ):
                    revision["approval"] = {
                        "token": secrets.token_urlsafe(32),
                        "expires": time.monotonic() + self.approval_ttl,
                    }
                revision["humanApproval"] = "approved_same_revision"
                revision["approvedAt"] = now()
                revision["approvedScope"] = {
                    "specSha256": revision["specSha256"],
                    "requirementsSha256": revision["requirementsSha256"],
                    "cliSha256": self.binary_hash,
                    "previewSha256": revision["preview"]["sha256"],
                }
                revision["state"] = "APPROVED"
            elif action == "build":
                approval = revision["approval"]
                if (
                    not approval
                    or approval["expires"] < time.monotonic()
                    or not isinstance(data["confirmationToken"], str)
                    or not data["confirmationToken"].isascii()
                    or not secrets.compare_digest(
                        data["confirmationToken"], approval["token"]
                    )
                ):
                    raise WorkbenchError(
                        403, "missing, expired or invalid confirmation token"
                    )
                if revision["build"]:
                    # Repeat of the same completed action is idempotent, never a new file.
                    if not revision["approval"] or not secrets.compare_digest(
                        data["confirmationToken"], revision["approval"]["token"]
                    ):
                        raise WorkbenchError(403, "invalid confirmation token")
                else:
                    approval = revision["approval"]
                    if (
                        not approval
                        or approval["expires"] < time.monotonic()
                        or not isinstance(data["confirmationToken"], str)
                        or not secrets.compare_digest(
                            data["confirmationToken"], approval["token"]
                        )
                    ):
                        raise WorkbenchError(
                            403, "missing, expired or invalid confirmation token"
                        )
                    self.validate(revision)
                    stdout, code = self.run(revision, "build")
                    if code != 0 or b"(defun c:" not in stdout:
                        raise WorkbenchError(502, "compiler build failed")
                    self.verify()
                    revision["build"] = self.artifact(revision, stdout, "lsp")
                    revision["state"] = "BUILT"
            self.persist(revision)
            result = self.view(revision)
            if action == "approve":
                result["confirmationToken"] = revision["approval"]["token"]
            return result

    def get_artifact(self, ident):
        with self.lock:
            self.verify()
            if ident not in self.artifacts:
                raise WorkbenchError(404, "unknown session artifact")
            path, info = self.artifacts[ident]
            return read_regular(path, 8 * 1024 * 1024), info
