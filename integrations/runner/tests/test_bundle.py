"""Synthetic archives only: verification must never extract or run bundle code."""

import gzip
import hashlib
import io
import json
import tempfile
import unittest
from pathlib import Path, PurePosixPath
from unittest.mock import patch

from integrations.runner.contracts import GateError
from integrations.runner.runner import REPO
from integrations.workbench import verify_bundle as bundle


class BundleVerification(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="autolisp-bundle-test-")
        self.addCleanup(temp.cleanup)
        self.archive = Path(temp.name) / "bundle.tar.gz"
        self.files = dict.fromkeys(bundle.REQUIRED_FILES, b"synthetic fixture\n")
        self.files["integrations/openui/dist/assets/index.js"] = b"// fixture\n"
        self.files["integrations/openui/dist/assets/index.css"] = b"/* fixture */\n"

    def write(self, files=None, manifest=None, extra=(), mutate=None):
        import tarfile

        files = dict(self.files if files is None else files)
        if manifest is None:
            manifest = json.dumps(
                {
                    "packageVersion": 1,
                    "platform": "linux-x64",
                    "files": {
                        name: hashlib.sha256(raw).hexdigest()
                        for name, raw in files.items()
                    },
                }
            ).encode()
        files["manifest.json"] = manifest
        parents = {"."}
        for name in files:
            parents.update(p.as_posix() for p in PurePosixPath(name).parents)
        raw = io.BytesIO()
        with tarfile.open(fileobj=raw, mode="w") as archive:
            for name in sorted(parents):
                full = bundle.PACKAGE_NAME + ("/" + name if name != "." else "")
                info = tarfile.TarInfo(full)
                info.type, info.mode = tarfile.DIRTYPE, 0o700
                if mutate:
                    mutate(info)
                archive.addfile(info)
            for name, contents in sorted(files.items()):
                info = tarfile.TarInfo(bundle.PACKAGE_NAME + "/" + name)
                info.size = len(contents)
                info.mode = 0o700 if name in bundle.EXECUTABLES else 0o600
                if mutate:
                    mutate(info)
                archive.addfile(info, io.BytesIO(contents))
            for info, contents in extra:
                archive.addfile(info, io.BytesIO(contents))
        self.archive.write_bytes(gzip.compress(raw.getvalue(), mtime=0))
        return bundle.verify_bundle(self.archive)

    def test_valid_bundle_is_read_only_and_reports_consistency(self):
        result = self.write()
        self.assertTrue(result["ok"])
        self.assertEqual(result["fileCount"], len(self.files))
        self.assertEqual(
            result["archiveSha256"],
            hashlib.sha256(self.archive.read_bytes()).hexdigest(),
        )
        self.assertEqual(list(self.archive.parent.iterdir()), [self.archive])

    def test_changed_missing_extra_and_false_manifest_hashes_are_rejected(self):
        for files, manifest in (
            (self.files, b'{"packageVersion":1,"platform":"linux-x64","files":{}}'),
            ({k: v for k, v in self.files.items() if k != "bin/autolispc"}, None),
            (
                {
                    k: v
                    for k, v in self.files.items()
                    if not k.startswith("THIRD_PARTY_LICENSES/react/")
                },
                None,
            ),
            ({**self.files, "auth.json": b"not a credential"}, None),
            ({**self.files, "evals/runs/private.json": b"private fixture"}, None),
            (
                {**self.files, "integrations/openui/node_modules/extra.js": b"fixture"},
                None,
            ),
        ):
            with (
                self.subTest(files=len(files), manifest=manifest),
                self.assertRaises(GateError),
            ):
                self.write(files=files, manifest=manifest)
        with self.assertRaises(GateError):
            self.write(
                manifest=b'{"packageVersion":1,"platform":"linux-x64","files":{"LICENSE":"wrong"}}'
            )

    def test_strict_manifest_version_duplicate_keys_and_json(self):
        for manifest in (
            b"[]",
            b"{",
            b'{"files":{},"files":{}}',
            b'{"packageVersion":true,"platform":"linux-x64","files":{}}',
            b'{"packageVersion":1,"platform":"windows-x64","files":{}}',
            b'{"packageVersion":1,"platform":"linux-x64","files":NaN}',
        ):
            with self.subTest(manifest=manifest), self.assertRaises(GateError):
                self.write(manifest=manifest)

    def test_noncanonical_duplicate_absolute_and_traversal_members(self):
        import tarfile

        for name in (
            ".",
            "/outside",
            bundle.PACKAGE_NAME + "/../outside",
            bundle.PACKAGE_NAME + "/docs//extra.md",
            bundle.PACKAGE_NAME + "/./LICENSE",
            bundle.PACKAGE_NAME + "/docs\\extra.md",
            bundle.PACKAGE_NAME + "/docs/extra\n.md",
            bundle.PACKAGE_NAME + "/LICENSE",
            "other-package/LICENSE",
        ):
            info = tarfile.TarInfo(name)
            info.mode, info.size = 0o600, 1
            with self.subTest(name=name), self.assertRaises(GateError):
                self.write(extra=[(info, b"x")])

    def test_links_special_files_and_unexpected_directories(self):
        import tarfile

        for kind in (
            tarfile.SYMTYPE,
            tarfile.LNKTYPE,
            tarfile.FIFOTYPE,
            tarfile.CHRTYPE,
            tarfile.DIRTYPE,
        ):
            info = tarfile.TarInfo(bundle.PACKAGE_NAME + "/out")
            info.type, info.mode, info.linkname = kind, 0o700, "../../outside"
            with self.subTest(kind=kind), self.assertRaises(GateError):
                self.write(extra=[(info, b"")])

    def test_wrong_permissions_ownership_and_empty_files(self):
        for attribute, value in (
            ("mode", 0o777),
            ("mode", 0o4700),
            ("uid", 1),
            ("gid", 1),
            ("size", 1),
        ):
            with (
                self.subTest(attribute=attribute, value=value),
                self.assertRaises(GateError),
            ):
                self.write(
                    mutate=lambda info, a=attribute, v=value: setattr(info, a, v)
                )
        with self.assertRaises(GateError):
            self.write(files={**self.files, "LICENSE": b""})

    def test_archive_expansion_member_and_file_limits(self):
        for name, value in (
            ("MAX_MEMBERS", 1),
            ("MAX_EXPANDED", 32),
            ("MAX_ARCHIVE", 32),
        ):
            with (
                self.subTest(name=name),
                patch.object(bundle, name, value),
                self.assertRaises(GateError),
            ):
                self.write()

    def test_corrupt_archive_and_symlink_inputs(self):
        self.write()
        raw = self.archive.read_bytes()
        for contents in (b"not gzip", raw[:30], gzip.compress(b"not a tar archive")):
            self.archive.write_bytes(contents)
            with self.subTest(contents=contents[:10]), self.assertRaises(GateError):
                bundle.verify_bundle(self.archive)
        self.archive.write_bytes(raw)
        link = self.archive.with_suffix(".link")
        link.symlink_to(self.archive)
        with self.assertRaises(GateError):
            bundle.verify_bundle(link)

    def test_packager_missing_license_preserves_existing_distribution(self):
        import subprocess

        root = self.archive.parent / "repo"
        files = set(self.files) - {
            name for name in self.files if name.startswith("THIRD_PARTY_LICENSES/")
        }
        files |= {
            "docs/agents/agent-workflow.md",
            "evals/results/20261226-subscription-comparison.json",
            "scripts/package-workbench.sh",
        }
        for name in files:
            destination = root / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            source = REPO / name
            destination.write_bytes(
                source.read_bytes() if source.is_file() else b"fixture\n"
            )
        (root / "bin/autolispc").chmod(0o700)
        previous = root / "dist" / (bundle.PACKAGE_NAME + ".tar.gz")
        previous.parent.mkdir()
        previous.write_bytes(b"previous verified archive")
        result = subprocess.run(
            ["bash", "scripts/package-workbench.sh", "--no-build"],
            cwd=root,
            env={"PATH": "/usr/bin:/bin", "LANG": "C.UTF-8"},
            capture_output=True,
            check=False,
            timeout=15,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"required dependency LICENSE missing", result.stderr)
        self.assertEqual(previous.read_bytes(), b"previous verified archive")
