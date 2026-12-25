"""Bounded Linux/WSL runner for the repository synthetic evaluation tasks.

This is not a sandbox for agents or an approval service. It never starts a
model by default, resumes a run, or runs AutoCAD. Live backends are explicit opt-in.
"""

import argparse
import hashlib
import json
import os
import resource
import signal
import stat
import subprocess
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path

from .contracts import (
    MAX_INPUT,
    GateError,
    check_ids,
    grade,
    mcp_results,
    mcp_text,
    object_json,
    validation,
)

REPO = Path(__file__).resolve().parents[2]
TASKS = ("01-base-plate", "09-counterbore-plate", "16-datum-perpendicularity")
ALL_TASKS = tuple(
    sorted(p.name for p in (REPO / "evals/tasks").iterdir() if p.is_dir())
)
MAX_OUTPUT = 8 * 1024 * 1024
MAX_CORRECTIONS = 3


def now():
    return datetime.now(timezone.utc).isoformat()


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def encode(obj):
    return (json.dumps(obj, ensure_ascii=False, indent=2) + "\n").encode("utf-8")


def no_symlinks(path):
    path = Path(os.path.abspath(path))  # do not resolve away symlinks
    for part in (path, *path.parents):
        if part.is_symlink():
            raise GateError("symlink path refused: " + str(part))
    return path


def read_regular(path, limit=MAX_INPUT):
    path = no_symlinks(path)
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise GateError("not a regular file: " + str(path))
        raw = stream.read(limit + 1)
    if len(raw) > limit:
        raise GateError("file exceeds size limit: " + str(path))
    return raw


def create(path, raw):
    fd = os.open(
        no_symlinks(path), os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600
    )
    with os.fdopen(fd, "wb") as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())


def limits():
    resource.setrlimit(resource.RLIMIT_FSIZE, (MAX_OUTPUT, MAX_OUTPUT))
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    resource.setrlimit(resource.RLIMIT_CPU, (30, 30))


class CLI:
    """Only the trusted compiler and fixed argv. Never pass a shell or output_path."""

    def __init__(self, executable, timeout=15):
        self.executable = no_symlinks(executable)
        self.timeout = timeout

    def execute(self, argv, stdin, directory, label):
        allowed = (
            ["version"],
            ["validate", "-"],
            ["preview", "-"],
            ["build", "-"],
            ["grade", "checks.json", "candidate.json"],
            ["mcp"],
        )
        if argv not in allowed:
            raise GateError("command not allowed")
        return run_process(
            [str(self.executable), *argv], stdin, directory, label, self.timeout
        )


def run_process(command, stdin, directory, label, timeout=15):
    """Execute a caller-constructed argv with bounded, private output; never a shell."""
    env = {
        "PATH": "/usr/bin:/bin",
        "HOME": str(directory / "home"),
        "TMPDIR": str(directory / "tmp"),
        "LANG": "C.UTF-8",
        "LC_ALL": "C.UTF-8",
    }
    for name in ("home", "tmp"):
        (directory / name).mkdir(mode=0o700, exist_ok=True)
    record = {
        "argv": command,
        "startedAt": now(),
        "exitCode": None,
        "status": "running",
    }
    out_path = directory / (label + ".stdout")
    err_path = directory / (label + ".stderr")
    create(out_path, b"")
    create(err_path, b"")
    started = time.monotonic()
    with out_path.open("wb") as out, err_path.open("wb") as err:
        proc = subprocess.Popen(
            record["argv"],
            stdin=subprocess.PIPE,
            stdout=out,
            stderr=err,
            cwd=directory,
            env=env,
            start_new_session=True,
            preexec_fn=limits,  # noqa: PLW1509 -- single-threaded CLI only
        )
        try:
            proc.communicate(stdin, timeout=timeout)
            record["status"] = "complete"
        except (subprocess.TimeoutExpired, KeyboardInterrupt) as exc:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.communicate()
            record["status"] = (
                "interrupted" if isinstance(exc, KeyboardInterrupt) else "timeout"
            )
        finally:
            # Kill descendants too, including those holding stdout after parent exit.
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
    stdout = read_regular(out_path, MAX_OUTPUT)
    stderr = read_regular(err_path, MAX_OUTPUT)
    record.update(
        exitCode=proc.returncode,
        finishedAt=now(),
        elapsedMs=round((time.monotonic() - started) * 1000),
        stdout=out_path.name,
        stderr=err_path.name,
        stdoutSha256=sha(stdout),
        stderrSha256=sha(stderr),
    )
    if len(stdout) >= MAX_OUTPUT or len(stderr) >= MAX_OUTPUT:
        record["status"] = "output_limit"
    return record, stdout


class MockGeneration:
    """Deterministic fixture delivery, not a model pass-rate measurement."""

    def __init__(self, candidates):
        self.candidates = iter(candidates)

    def generate(self, feedback):
        try:
            return read_regular(next(self.candidates))
        except StopIteration:
            return None


class MockReview:
    """Exercise review availability; cannot provide human approval or override grade."""

    def review(self, candidate, report):
        return {"status": "fixture_only", "findings": [], "humanApproval": False}


class Runner:
    def __init__(self, task, cli=None, root=None):
        if task not in ALL_TASKS:
            raise GateError("unknown repository synthetic task")
        self.cli = cli or CLI(REPO / "bin/autolispc")
        root = no_symlinks(root or REPO / "evals/runs/p2")
        root.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.directory = root / uuid.uuid4().hex
        self.directory.mkdir(mode=0o700)  # exclusive; no resume/overwrite
        self.manifest = {
            "manifestVersion": 1,
            "runId": self.directory.name,
            "taskId": task,
            "scope": "synthetic_fixture_only",
            "createdAt": now(),
            "outcome": "unverified",
            "state": "CREATED",
            "reason": "not started",
            "failedRequirements": [],
            "nextAction": "run fixed validation gates",
            "maxCorrections": MAX_CORRECTIONS,
            "corrections": 0,
            "revisions": [],
            "humanApproval": {"status": "not_approved"},
            "modelReview": {"status": "not_run"},
            "modelUsage": None,
        }
        self.deadline = None
        self.identity = {}
        self.save()

    def save(self):
        target = self.directory / "manifest.json"
        no_symlinks(target)
        temp = self.directory / ("manifest-" + uuid.uuid4().hex + ".tmp")
        create(temp, encode(self.manifest))
        os.replace(temp, target)

    def snapshot(self, filename, raw, directory=None):
        path = (directory or self.directory) / filename
        create(path, raw)
        self.identity[path] = sha(raw)
        return path

    def verify_identity(self):
        for path, digest in self.identity.items():
            limit = 128 * 1024 * 1024 if path == self.cli.executable else MAX_OUTPUT
            if sha(read_regular(path, limit)) != digest:
                raise GateError("stored input/artifact/compiler changed: " + str(path))

    def command(self, argv, raw, directory, label, record):
        self.verify_identity()
        if self.deadline is not None:
            remaining = self.deadline - time.monotonic()
            if remaining <= 0:
                raise GateError("trial wall-time budget exhausted")
            self.cli.timeout = min(self.cli.timeout, remaining)
        record.update(
            status="running",
            inputIdentity={str(p): h for p, h in self.identity.items()},
        )
        self.save()  # kill/restart leaves unverified, never a stale pass
        execution, stdout = self.cli.execute(argv, raw, directory, label)
        record.update(execution)
        for field in ("stdout", "stderr"):
            path = directory / record[field]
            self.identity[path] = record[field + "Sha256"]
        self.save()
        self.verify_identity()
        if record["status"] == "interrupted":
            self.manifest["interrupted"] = True
        if record["status"] != "complete":
            raise GateError(label + ": " + record["status"])
        return stdout, record["exitCode"]

    def stop(self, outcome, reason, requirements):
        self.manifest.update(
            outcome=outcome,
            state=outcome.upper(),
            reason=reason,
            failedRequirements=requirements,
            nextAction="inspect evidence; supply a new candidate in a new run",
            finishedAt=now(),
        )
        self.save()
        return self.manifest

    def run(self, backend, reviewer=None):
        reviewer = reviewer or MockReview()
        started = time.monotonic()
        self.live = getattr(backend, "is_live", False)
        self.manifest["scope"] = (
            "synthetic_model_eval" if self.live else "synthetic_fixture_only"
        )
        try:
            if hasattr(backend, "bind"):
                backend.bind(self)
            return self._run(backend, reviewer)
        except (GateError, OSError, ValueError, KeyboardInterrupt) as exc:
            if isinstance(exc, KeyboardInterrupt):
                self.manifest["interrupted"] = True
            return self.stop(
                "unverified", str(exc) or "interrupted", ["FR-02", "FR-04"]
            )
        finally:
            if hasattr(backend, "close"):
                backend.close()
            self.manifest["elapsedMs"] = round((time.monotonic() - started) * 1000)
            self.save()

    def _run(self, backend, reviewer):
        task_dir = REPO / "evals/tasks" / self.manifest["taskId"]
        requirements = read_regular(task_dir / "prompt.md")
        checks = read_regular(task_dir / "checks.json")
        expected = check_ids(object_json(checks))
        self.snapshot("requirements.md", requirements)
        self.snapshot("checks.json", checks)
        self.identity[self.cli.executable] = sha(
            read_regular(self.cli.executable, 128 * 1024 * 1024)
        )
        self.manifest.update(
            requirementsSha256=sha(requirements),
            checksSha256=sha(checks),
            cliSha256=self.identity[self.cli.executable],
            expectedCheckIds=expected,
        )
        version_record = self.manifest["versionEvidence"] = {}
        version, code = self.command(
            ["version"], b"", self.directory, "version", version_record
        )
        if code != 0 or not version.strip() or len(version) > 256:
            raise GateError("missing CLI version")
        self.manifest["cliVersion"] = version.decode("utf-8").strip()
        feedback = None
        last_failure = None
        for attempt in range(MAX_CORRECTIONS + 1):
            self.verify_identity()
            raw = backend.generate(feedback)
            self.verify_identity()
            if raw is None:
                return self.stop(
                    "stopped", "no candidate / backend unavailable", ["FR-07"]
                )
            directory = self.directory / f"rev-{attempt:03d}"
            directory.mkdir(mode=0o700)
            rev = {
                "revisionId": directory.name,
                "parentRevisionId": f"rev-{attempt - 1:03d}" if attempt else None,
                "specSha256": sha(raw),
                "requirementsSha256": sha(requirements),
                "cliSha256": self.manifest["cliSha256"],
                "state": "CANDIDATE",
                "validation": {},
                "preview": {},
                "independentReview": {},
                "build": {"status": "not_run"},
            }
            self.manifest["revisions"].append(rev)
            self.manifest.update(corrections=attempt, state="CANDIDATE")
            self.snapshot("candidate.json", raw, directory)
            self.snapshot("checks.json", checks, directory)
            self.save()
            spec = object_json(raw)
            if type(spec.get("specVersion")) is not int or spec["specVersion"] != 1:
                raise GateError("expected DrawingSpec v1")
            rev["specVersion"] = 1
            stdout, code = self.command(
                ["validate", "-"], raw, directory, "validate", rev["validation"]
            )
            report = validation(stdout, code)
            rev["validation"]["report"] = report
            if not report["ok"]:
                feedback = {"gate": "validate", "report": report}
                failure = (
                    "validate",
                    tuple(sorted((d["code"], d["path"]) for d in report["errors"])),
                )
            else:
                rev["state"] = "VALIDATED"
                svg, code = self.command(
                    ["preview", "-"], raw, directory, "preview", rev["preview"]
                )
                if code != 0 or not svg.startswith(b"<svg"):
                    raise GateError("missing/failed preview")
                self.snapshot("preview.svg", svg, directory)
                rev["preview"]["sha256"] = sha(svg)
                rev["state"] = "PREVIEWED"
                stdout, code = self.command(
                    ["grade", "checks.json", "candidate.json"],
                    b"",
                    directory,
                    "grade",
                    rev["independentReview"],
                )
                graded = grade(stdout, code, expected)
                rev["independentReview"]["report"] = graded
                if graded["passed"]:
                    review = reviewer.review(raw, report)
                    self.verify_identity()
                    if getattr(reviewer, "is_live", False):
                        rev["modelReview"] = review
                        self.manifest["modelReview"] = review
                        if review["status"] == "needs_clarification":
                            return self.stop(
                                "stopped", "review requires clarification", ["FR-03"]
                            )
                        accepted = review["status"] == "accepted"
                        if not accepted:
                            feedback = {"gate": "review", "report": review}
                            failure = (
                                "review",
                                tuple(sorted(f["path"] for f in review["findings"])),
                            )
                    else:
                        rev["mockReview"] = review
                        if review != {
                            "status": "fixture_only",
                            "findings": [],
                            "humanApproval": False,
                        }:
                            raise GateError("mock review missing/rejected")
                        accepted = True
                    if accepted:
                        rev["state"] = "REVIEWED"
                        lsp, code = self.command(
                            ["build", "-"], raw, directory, "build", rev["build"]
                        )
                        if code != 0 or not lsp.strip() or b"(defun c:" not in lsp:
                            raise GateError("missing/failed build")
                        rev["build"]["sha256"] = sha(lsp)
                        self.mcp_smoke(raw, report, svg, lsp, directory, rev)
                        self.verify_identity()
                        if (
                            self.deadline is not None
                            and time.monotonic() > self.deadline
                        ):
                            raise GateError("trial wall-time budget exhausted")
                        self.snapshot("fixture.lsp", lsp, directory)
                        rev["state"] = "BUILT"
                        self.manifest.update(
                            outcome="eval_passed" if self.live else "fixture_passed",
                            state="BUILT",
                            reason="all fixed synthetic task gates passed",
                            failedRequirements=[],
                            nextAction="human comparison; UI adoption remains a separate gate",
                            finishedAt=now(),
                        )
                        self.save()
                        return self.manifest
                else:
                    feedback = {"gate": "grade", "report": graded}
                    failure = (
                        "grade",
                        tuple(
                            sorted(
                                r["id"] for r in graded["results"] if not r["passed"]
                            )
                        ),
                    )
            rev["state"] = "REJECTED"
            rev["failure"] = feedback
            self.save()
            if failure == last_failure:
                return self.stop("stopped", "same failure repeated", ["FR-03", "FR-07"])
            last_failure = failure
        return self.stop("stopped", "maximum three corrections reached", ["FR-07"])

    def mcp_smoke(self, raw, report, svg, lsp, directory, rev):
        spec = object_json(raw)
        calls = [
            {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "initialize",
                "params": {
                    "protocolVersion": "2025-11-25",
                    "capabilities": {},
                    "clientInfo": {"name": "p1-offline-smoke", "version": "1"},
                },
            },
            {"jsonrpc": "2.0", "method": "notifications/initialized"},
        ]
        for ident, name in ((2, "validate_spec"), (3, "preview_svg"), (4, "build_lsp")):
            calls.append(
                {
                    "jsonrpc": "2.0",
                    "id": ident,
                    "method": "tools/call",
                    "params": {"name": name, "arguments": {"spec": spec}},
                }
            )
        request = b"".join(
            json.dumps(c, ensure_ascii=False).encode("utf-8") + b"\n" for c in calls
        )
        self.snapshot("mcp.requests.jsonl", request, directory)
        rec = rev["mcp"] = {}
        stdout, code = self.command(["mcp"], request, directory, "mcp", rec)
        if code != 0:
            raise GateError("MCP process failed")
        replies = mcp_results(stdout, {1, 2, 3, 4})
        if (
            replies[1].get("protocolVersion") != "2025-11-25"
            or replies[1].get("serverInfo", {}).get("version")
            != self.manifest["cliVersion"]
        ):
            raise GateError("MCP initialize/version mismatch")
        mcp_report = validation(mcp_text(replies[2]), 0)
        if mcp_report != report or not mcp_report["ok"]:
            raise GateError("CLI/MCP diagnostics mismatch")
        if mcp_text(replies[3]) != svg or mcp_text(replies[4]) != lsp:
            raise GateError("CLI/MCP artifact mismatch")
        rec["matched"] = True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--task", choices=ALL_TASKS, required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument(
        "--mock",
        action="store_true",
        help="deliver the reference as a synthetic fixture, not an agent eval",
    )
    source.add_argument(
        "--candidate",
        action="append",
        type=Path,
        help="initial candidate then up to three revisions (repeat)",
    )
    args = parser.parse_args()
    candidates = args.candidate or [REPO / "evals/tasks" / args.task / "reference.json"]
    if len(candidates) > MAX_CORRECTIONS + 1:
        parser.error("at most four candidates (initial + three corrections)")
    try:
        runner = Runner(args.task)
        result = runner.run(MockGeneration(candidates))
    except (GateError, OSError) as exc:
        parser.exit(2, str(exc) + "\n")
    print(
        json.dumps(
            {
                "outcome": result["outcome"],
                "reason": result["reason"],
                "manifest": str(runner.directory / "manifest.json"),
            },
            ensure_ascii=False,
        )
    )
    return 0 if result["outcome"] == "fixture_passed" else 1
