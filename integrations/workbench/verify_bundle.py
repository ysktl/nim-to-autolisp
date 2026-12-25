"""Inspect a Linux/WSL bundle without extracting or executing its contents.

Hashes establish consistency, not provenance. Use a trusted copy of this verifier;
this is not a signature check or protection against a malicious same-OS user.
"""

import argparse
import gzip
import hashlib
import io
import json
import re
import tarfile
from pathlib import Path, PurePosixPath

from integrations.runner.contracts import GateError, object_json
from integrations.runner.runner import ALL_TASKS, read_regular

PACKAGE_NAME = "autolisp-workbench-0.1.0-linux-x64"
MAX_ARCHIVE = 128 * 1024 * 1024
MAX_EXPANDED = 256 * 1024 * 1024
MAX_MEMBERS = 4096
EXECUTABLES = {"start.sh", "bin/autolispc"}
REQUIRED_FILES = (
    {
        "LICENSE",
        "README.txt",
        "start.sh",
        "bin/autolispc",
        "schema/drawing-spec.schema.json",
        "docs/agents/workbench.md",
        "docs/agents/drawing-spec.md",
        "docs/agents/error-codes.md",
        "integrations/openui/package.json",
        "integrations/openui/package-lock.json",
        "integrations/openui/dist/index.html",
        "integrations/workbench/__init__.py",
        "integrations/workbench/__main__.py",
        "integrations/workbench/server.py",
        "integrations/workbench/store.py",
        "integrations/workbench/verify_bundle.py",
        "integrations/runner/__init__.py",
        "integrations/runner/contracts.py",
        "integrations/runner/runner.py",
    }
    | {
        f"evals/tasks/{task}/{leaf}"
        for task in ALL_TASKS
        for leaf in ("prompt.md", "checks.json", "reference.json")
    }
    | {
        f"THIRD_PARTY_LICENSES/{package}/LICENSE"
        for package in ("@openuidev/react-lang", "react", "react-dom", "zod")
    }
)


def allowed_file(name):
    path = PurePosixPath(name)
    parts = path.parts
    if name in REQUIRED_FILES or name == "manifest.json":
        return True
    if len(parts) >= 2 and parts[0] == "docs" and path.suffix == ".md":
        return True
    if len(parts) == 3 and parts[:2] == ("evals", "backends"):
        return path.suffix == ".md"
    if name == "evals/results/20261226-subscription-comparison.json":
        return True
    if len(parts) == 3 and parts[:2] in (
        ("integrations", "runner"),
        ("integrations", "workbench"),
    ):
        return path.suffix == ".py"
    if len(parts) == 5 and parts[:4] == ("integrations", "openui", "dist", "assets"):
        return path.suffix in {".js", ".css", ".svg", ".woff", ".woff2"}
    if len(parts) >= 3 and parts[0] == "THIRD_PARTY_LICENSES":
        return path.name.lower().startswith(("license", "notice", "copying"))
    return False


def verify_bundle(path):
    raw = read_regular(path, MAX_ARCHIVE)
    try:
        with gzip.GzipFile(fileobj=io.BytesIO(raw)) as stream:
            expanded = stream.read(MAX_EXPANDED + 1)
        if len(expanded) > MAX_EXPANDED:
            raise GateError("expanded archive exceeds size limit")
        with tarfile.open(fileobj=io.BytesIO(expanded), mode="r:") as archive:
            names, files, directories = set(), {}, set()
            manifest = None
            for index, member in enumerate(archive):
                if index >= MAX_MEMBERS:
                    raise GateError("archive member limit exceeded")
                name = member.name
                path = PurePosixPath(name)
                if (
                    not name
                    or not path.parts
                    or any(ord(c) < 32 or ord(c) == 127 for c in name)
                    or "\\" in name
                    or "\0" in name
                    or path.is_absolute()
                    or path.as_posix() != name
                    or ".." in path.parts
                    or path.parts[0] != PACKAGE_NAME
                    or name in names
                ):
                    raise GateError("non-canonical, duplicate or outside package path")
                names.add(name)
                relative = path.relative_to(PACKAGE_NAME).as_posix()
                if not (member.isfile() or member.isdir()):
                    raise GateError("archive links and special files are forbidden")
                expected_mode = (
                    0o700 if member.isdir() or relative in EXECUTABLES else 0o600
                )
                if member.mode != expected_mode or member.uid != 0 or member.gid != 0:
                    raise GateError("archive permissions or ownership mismatch")
                if member.isdir():
                    if member.size != 0:
                        raise GateError("archive directories must not contain data")
                    directories.add(relative)
                    continue
                if not allowed_file(relative):
                    raise GateError("file outside bundle allowlist: " + relative)
                if member.size <= 0 or member.size > MAX_ARCHIVE:
                    raise GateError("empty or oversized bundle file")
                stream = archive.extractfile(member)
                digest = hashlib.sha256()
                if relative == "manifest.json":
                    manifest = object_json(stream.read(1024 * 1024 + 1))
                else:
                    while chunk := stream.read(64 * 1024):
                        digest.update(chunk)
                    files[relative] = digest.hexdigest()
            if manifest is None or set(manifest) != {
                "packageVersion",
                "platform",
                "files",
            }:
                raise GateError("missing or malformed bundle manifest")
            if (
                type(manifest["packageVersion"]) is not int
                or manifest["packageVersion"] != 1
                or manifest["platform"] != "linux-x64"
            ):
                raise GateError("unsupported bundle manifest version/platform")
            expected = manifest["files"]
            if (
                not isinstance(expected, dict)
                or any(
                    not isinstance(digest, str)
                    or not re.fullmatch(r"[0-9a-f]{64}", digest)
                    for digest in expected.values()
                )
                or files != expected
            ):
                raise GateError("manifest file set or hash mismatch")
            if not REQUIRED_FILES <= files.keys():
                raise GateError("required runtime, task or license files missing")
            if not any(
                name.startswith("integrations/openui/dist/assets/")
                and name.endswith(".js")
                for name in files
            ):
                raise GateError("frontend JavaScript asset missing")
            parents = {"."}
            for name in {*files, "manifest.json"}:
                parents.update(p.as_posix() for p in PurePosixPath(name).parents)
            if directories != parents:
                raise GateError("missing or unexpected bundle directories")
    except (OSError, EOFError, tarfile.TarError, ValueError) as exc:
        raise GateError("invalid gzip/tar bundle") from exc
    return {
        "ok": True,
        "package": PACKAGE_NAME,
        "fileCount": len(files),
        "archiveSha256": hashlib.sha256(raw).hexdigest(),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    try:
        result = verify_bundle(args.archive)
    except (GateError, OSError) as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
