import json
import os
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from pathlib import Path

from integrations.runner.contracts import GateError
from integrations.runner.runner import ALL_TASKS, CLI, REPO
from integrations.workbench.server import Server
from integrations.workbench.store import Store, WorkbenchError, safe_svg


@unittest.skipUnless(
    os.environ.get("AUTOLISP_CLI"), "set AUTOLISP_CLI for workbench CLI tests"
)
class Workbench(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="autolisp-workbench-")
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.store = Store(self.base / "session", CLI(Path(os.environ["AUTOLISP_CLI"])))
        task = REPO / "evals/tasks/01-base-plate"
        self.spec = (task / "reference.json").read_text()
        self.requirements = (task / "prompt.md").read_text()
        self.checks = dict.fromkeys(
            ("dimensions", "positions", "units", "warnings"), True
        )

    def create(self, **kwargs):
        return self.store.create(
            kwargs.pop("spec", self.spec),
            self.requirements,
            kwargs.pop("parent", None),
            kwargs.pop("unresolved", []),
            "01-base-plate",
            **kwargs,
        )

    def data(self, revision):
        return {
            "revision": revision["revisionId"],
            "expectedSpecHash": revision["specSha256"],
        }

    def approved(self):
        revision = self.create()
        data = self.data(revision)
        revision = self.store.action("preview", data)
        revision = self.store.action("review", {**data, "checks": self.checks})
        return self.store.action(
            "approve",
            {**data, "confirmed": True, "previewSha256": revision["preview"]["sha256"]},
        )

    def test_V01_V04_same_revision_cli_build_and_idempotent_retry(self):
        revision = self.approved()
        data = {
            **self.data(revision),
            "confirmationToken": revision["confirmationToken"],
        }
        built = self.store.action("build", data)
        self.assertEqual(built["state"], "BUILT")
        again = self.store.action("build", data)
        self.assertEqual(built["build"]["artifactId"], again["build"]["artifactId"])
        raw, _ = self.store.get_artifact(built["build"]["artifactId"])
        from subprocess import check_output

        expected = check_output(
            [os.environ["AUTOLISP_CLI"], "build", "-"],
            input=self.spec.encode(),
            timeout=10,
        )
        self.assertEqual(raw, expected)
        manifest = (
            self.store.revisions[revision["revisionId"]]["directory"] / "manifest.json"
        ).read_text()
        self.assertNotIn(revision["confirmationToken"], manifest)

    def test_V03_unresolved_and_unchecked_requirements_never_approve(self):
        revision = self.create(unresolved=["material not confirmed"])
        data = self.data(revision)
        revision = self.store.action("preview", data)
        with self.assertRaises(WorkbenchError):
            self.store.action("review", {**data, "checks": self.checks})
        with self.assertRaises(WorkbenchError):
            self.store.action(
                "approve",
                {
                    **data,
                    "confirmed": True,
                    "previewSha256": revision["preview"]["sha256"],
                },
            )
        revision = self.create(parent=revision["revisionId"])
        data = self.data(revision)
        self.store.action("preview", data)
        with self.assertRaises(WorkbenchError):
            self.store.action(
                "review", {**data, "checks": {**self.checks, "positions": False}}
            )

    def test_V03_valid_but_wrong_hole_center_fails_independent_grade(self):
        obj = json.loads(self.spec)
        next(e for e in obj["entities"] if e["type"] == "circle")["center"][0] += 1
        revision = self.create(spec=json.dumps(obj))
        data = self.data(revision)
        self.store.action("preview", data)
        with self.assertRaises(WorkbenchError) as failure:
            self.store.action("review", {**data, "checks": self.checks})
        self.assertEqual(failure.exception.status, 422)
        self.assertIsNone(self.store.revisions[revision["revisionId"]]["approval"])

    def test_V04_old_revision_wrong_hash_preview_and_expired_tokens(self):
        revision = self.approved()
        data = self.data(revision)
        with self.assertRaises(WorkbenchError):
            self.store.action("validate", {**data, "expectedSpecHash": "wrong"})
        with self.assertRaises(WorkbenchError):
            self.store.action(
                "approve", {**data, "confirmed": True, "previewSha256": "old-preview"}
            )
        self.store.revisions[revision["revisionId"]]["approval"]["expires"] = 0
        with self.assertRaises(WorkbenchError):
            self.store.action(
                "build", {**data, "confirmationToken": revision["confirmationToken"]}
            )
        self.create(parent=revision["revisionId"])
        with self.assertRaises(WorkbenchError) as failure:
            self.store.action(
                "build", {**data, "confirmationToken": revision["confirmationToken"]}
            )
        self.assertEqual(failure.exception.status, 409)
        with self.assertRaises(WorkbenchError):
            self.create(parent=revision["revisionId"])

    def test_V04_missing_or_changed_evidence_revokes_approval(self):
        revision = self.approved()
        (
            self.store.revisions[revision["revisionId"]]["directory"] / "candidate.json"
        ).unlink()
        with self.assertRaises(WorkbenchError) as failure:
            self.store.action(
                "build",
                {
                    **self.data(revision),
                    "confirmationToken": revision["confirmationToken"],
                },
            )
        self.assertEqual(failure.exception.status, 409)
        self.assertIsNone(self.store.revisions[revision["revisionId"]]["approval"])

    def test_V05_unknown_actions_paths_and_cross_session_artifacts(self):
        revision = self.create()
        for action, data in (
            ("shell", {}),
            (
                "build",
                {
                    **self.data(revision),
                    "confirmationToken": "none",
                    "output_path": "../out.lsp",
                },
            ),
        ):
            with self.assertRaises(WorkbenchError):
                self.store.action(action, data)
        self.store.action("preview", self.data(revision))
        ident = self.store.revisions[revision["revisionId"]]["preview"]["artifactId"]
        other = Store(self.base / "other", CLI(Path(os.environ["AUTOLISP_CLI"])))
        with self.assertRaises(WorkbenchError):
            other.get_artifact(ident)

    def test_V02_bad_json_and_invalid_spec_fail_closed(self):
        with self.assertRaises(GateError):
            self.create(spec='{"specVersion":1,"specVersion":1}')
        obj = json.loads(self.spec)
        next(e for e in obj["entities"] if e["type"] == "circle")["radius"] = 0
        revision = self.create(spec=json.dumps(obj))
        with self.assertRaises(WorkbenchError):
            self.store.action("preview", self.data(revision))
        self.assertFalse(
            self.store.revisions[revision["revisionId"]]["validation"]["ok"]
        )
        self.assertIsNone(self.store.revisions[revision["revisionId"]]["preview"])

    def test_V06_all_twenty_compiler_svgs_pass_allowlist(self):
        from subprocess import check_output

        for task in ALL_TASKS:
            with self.subTest(task=task):
                raw = check_output(
                    [
                        os.environ["AUTOLISP_CLI"],
                        "preview",
                        str(REPO / "evals/tasks" / task / "reference.json"),
                    ],
                    timeout=10,
                )
                self.assertEqual(safe_svg(raw), raw)

    def test_V05_http_origin_host_token_and_traversal(self):
        assets = self.base / "assets"
        assets.mkdir()
        (assets / "index.html").write_text("<!doctype html><title>fixture</title>")
        server = Server(self.store, assets)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join, 2)
        self.addCleanup(server.shutdown)

        def request(path, obj=None, headers=None):
            standard = {
                "Origin": server.origin,
                "Authorization": "Bearer " + server.token,
                "Content-Type": "application/json",
            }
            standard.update(headers or {})
            data = json.dumps(obj).encode() if obj is not None else None
            return urllib.request.urlopen(
                urllib.request.Request(
                    server.origin + path, data=data, headers=standard
                ),
                timeout=5,
            )

        create_body = {
            "action": "create",
            "specJson": self.spec,
            "requirements": self.requirements,
            "parentRevision": None,
            "unresolved": [],
            "checksTask": "01-base-plate",
        }
        for headers in (
            {"Origin": "https://attacker.invalid"},
            {"Host": "attacker.invalid"},
            {"Authorization": "Bearer wrong"},
        ):
            with (
                self.subTest(headers=headers),
                self.assertRaises(urllib.error.HTTPError) as failure,
            ):
                request("/api/action", create_body, headers)
            self.assertEqual(failure.exception.code, 403)
            self.assertNotIn("revision", json.loads(failure.exception.read()))
        with request("/api/action", create_body) as response:
            self.assertEqual(response.status, 200)
            self.assertIn(
                "script-src 'self'", response.headers["Content-Security-Policy"]
            )
            self.assertEqual(response.headers["Referrer-Policy"], "no-referrer")
        with self.assertRaises(urllib.error.HTTPError) as failure:
            request("/%2e%2e/LICENSE")
        self.assertEqual(failure.exception.code, 404)


class MaliciousSVG(unittest.TestCase):
    def test_V06_scripts_events_css_urls_and_external_namespaces_rejected(self):
        for element in (
            "<script>alert(1)</script>",
            "<foreignObject/>",
            '<use href="https://attacker.invalid"/>',
            '<circle onload="alert(1)"/>',
            '<path fill="url(https://attacker.invalid/x)"/>',
            '<text style="background:url(https://attacker.invalid)">x</text>',
            '<g xmlns="https://attacker.invalid"/>',
        ):
            with self.subTest(element=element), self.assertRaises(GateError):
                safe_svg(
                    (
                        '<svg xmlns="http://www.w3.org/2000/svg">' + element + "</svg>"
                    ).encode()
                )
        with self.assertRaises(GateError):
            safe_svg(b'<!DOCTYPE svg [<!ENTITY x SYSTEM "file:///etc/passwd">]><svg/>')
