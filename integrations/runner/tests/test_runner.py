import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from integrations.runner.contracts import GateError
from integrations.runner.runner import (
    CLI,
    MAX_OUTPUT,
    REPO,
    TASKS,
    MockGeneration,
    MockReview,
    Runner,
    read_regular,
    sha,
)

FAKE_SOURCE = Path(__file__).with_name("fake_cli.py").read_text()


class OfflineRunner(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="autolisp-p1-")
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.candidate = self.base / "candidate.json"
        self.candidate.write_text(
            '{"specVersion": 1, "command": "TEST", "entities": []}'
        )

    def runner(self, mode="normal", timeout=2):
        executable = self.base / ("autolispc-" + mode)
        executable.write_text(
            "#!/usr/bin/python3\n"
            + FAKE_SOURCE.replace('MODE = "normal"', f"MODE = {mode!r}", 1)
        )
        executable.chmod(0o700)
        return Runner(TASKS[0], CLI(executable, timeout), self.base / "runs")

    def run_mode(self, mode="normal", candidates=None, reviewer=None, timeout=2):
        runner = self.runner(mode, timeout)
        result = runner.run(MockGeneration(candidates or [self.candidate]), reviewer)
        stored = json.loads((runner.directory / "manifest.json").read_text())
        self.assertEqual(stored, result)
        return runner, result

    def assert_unverified(self, mode):
        runner, result = self.run_mode(mode)
        self.assertEqual(result["outcome"], "unverified", result)
        self.assertFalse(list(runner.directory.glob("rev-*/fixture.lsp")))
        self.assertTrue(result["failedRequirements"])
        self.assertTrue(result["nextAction"])

    def test_V01_mock_pipeline_keeps_evidence_not_agent_claims(self):
        runner, result = self.run_mode()
        self.assertEqual(result["outcome"], "fixture_passed")
        rev = result["revisions"][0]
        self.assertEqual(result["humanApproval"]["status"], "not_approved")
        self.assertEqual(result["modelReview"]["status"], "not_run")
        self.assertTrue(rev["mcp"]["matched"])
        self.assertEqual(rev["specSha256"], sha(self.candidate.read_bytes()))
        for stage in ("validation", "preview", "independentReview", "build", "mcp"):
            self.assertEqual(rev[stage]["exitCode"], 0)
            self.assertIn("startedAt", rev[stage])
            self.assertIn("finishedAt", rev[stage])
        self.assertEqual(os.stat(runner.directory).st_mode & 0o777, 0o700)

    def test_V02_protocol_errors_never_publish_fixture(self):
        for mode in (
            "nonzero",
            "bad_json",
            "missing_id",
            "duplicate_id",
            "mcp_false",
            "mcp_missing",
            "mcp_mismatch",
        ):
            with self.subTest(mode=mode):
                self.assert_unverified(mode)

    def test_V02_timeout_and_output_limit(self):
        for mode in ("timeout", "output_limit"):
            with self.subTest(mode=mode):
                runner, result = self.run_mode(
                    mode, timeout=0.1 if mode == "timeout" else 2
                )
                self.assertEqual(result["outcome"], "unverified")
                self.assertFalse(list(runner.directory.glob("rev-*/fixture.lsp")))
                self.assertLessEqual(
                    (runner.directory / "rev-000/validate.stdout").stat().st_size,
                    MAX_OUTPUT,
                )

    def test_V04_changed_input_binary_checks_and_deleted_evidence_stop(self):
        for mode in ("change_spec", "change_cli", "change_checks", "delete_result"):
            with self.subTest(mode=mode):
                self.assert_unverified(mode)

    def test_V03_valid_but_wrong_intent_does_not_build(self):
        runner, result = self.run_mode("wrong_intent")
        self.assertEqual(result["outcome"], "stopped")
        self.assertFalse(
            result["revisions"][0]["independentReview"]["report"]["passed"]
        )
        self.assertEqual(result["revisions"][0]["build"]["status"], "not_run")
        self.assertFalse(list(runner.directory.glob("rev-*/fixture.lsp")))

    def test_V07_same_failure_stops_before_third_revision(self):
        _runner, result = self.run_mode("invalid", [self.candidate] * 4)
        self.assertEqual(len(result["revisions"]), 2)
        self.assertEqual(result["corrections"], 1)
        self.assertIn("same failure", result["reason"])

    def test_V04_V07_repair_creates_new_revision_and_receives_actual_feedback(self):
        first = self.base / "first.json"
        first.write_text('{"specVersion": 1, "bad": true}')

        class Delivery(MockGeneration):
            def __init__(self, candidates):
                super().__init__(candidates)
                self.feedback = []

            def generate(self, feedback):
                self.feedback.append(feedback)
                return super().generate(feedback)

        delivery = Delivery([first, self.candidate])
        runner = self.runner("repair")
        result = runner.run(delivery)
        self.assertEqual(result["outcome"], "fixture_passed")
        self.assertEqual(result["corrections"], 1)
        self.assertEqual(result["revisions"][1]["parentRevisionId"], "rev-000")
        self.assertNotEqual(
            result["revisions"][0]["specSha256"], result["revisions"][1]["specSha256"]
        )
        self.assertIsNone(delivery.feedback[0])
        self.assertEqual(delivery.feedback[1]["gate"], "validate")
        self.assertFalse(delivery.feedback[1]["report"]["ok"])
        self.assertFalse((runner.directory / "rev-000/fixture.lsp").exists())
        self.assertTrue((runner.directory / "rev-001/fixture.lsp").exists())

    def test_V07_initial_plus_three_corrections(self):
        candidates = []
        for i in range(5):
            path = self.base / f"candidate-{i}.json"
            path.write_text(json.dumps({"specVersion": 1, "failure": f"entities[{i}]"}))
            candidates.append(path)
        _runner, result = self.run_mode("varying_invalid", candidates)
        self.assertEqual(len(result["revisions"]), 4)
        self.assertEqual(result["corrections"], 3)
        self.assertIn("three corrections", result["reason"])
        self.assertEqual(result["revisions"][-1]["parentRevisionId"], "rev-002")
        self.assertNotEqual(
            result["revisions"][0]["specSha256"], result["revisions"][-1]["specSha256"]
        )

    def test_V07_backend_unavailable_review_missing_interrupt(self):
        runner = self.runner()
        result = runner.run(MockGeneration([]))
        self.assertEqual(result["outcome"], "stopped")

        class MissingReview(MockReview):
            def review(self, candidate, report):
                return None

        _, result = self.run_mode(reviewer=MissingReview())
        self.assertEqual(result["outcome"], "unverified")

        class RejectedReview(MockReview):
            def review(self, candidate, report):
                return {
                    "status": "fixture_only",
                    "findings": ["wrong intent"],
                    "humanApproval": False,
                }

        _, result = self.run_mode(reviewer=RejectedReview())
        self.assertEqual(result["outcome"], "unverified")

        class InterruptedBackend:
            def generate(self, feedback):
                raise KeyboardInterrupt()

        runner = Runner(
            TASKS[0], CLI(self.base / "autolispc-normal"), self.base / "runs"
        )
        result = runner.run(InterruptedBackend())
        self.assertEqual(result["outcome"], "unverified")
        self.assertEqual(
            json.loads((runner.directory / "manifest.json").read_text())["state"],
            "UNVERIFIED",
        )

    def test_V05_no_shell_and_environment_allowlist(self):
        with patch.dict(
            os.environ, {"P1_SECRET": "do-not-forward", "PYTHONPATH": "/untrusted"}
        ):
            _, result = self.run_mode("env")
        self.assertEqual(result["outcome"], "fixture_passed")
        cli = CLI(self.base / "autolispc-env")
        with self.assertRaises(GateError):
            cli.execute(
                ["build", "-", "-o", "../outside.lsp"], b"", self.base, "forbidden"
            )
        with self.assertRaises(GateError):
            Runner("../outside", cli, self.base / "runs")
        shell_name = self.base / "$(touch SHELL_EXECUTED); candidate.json"
        shell_name.write_bytes(self.candidate.read_bytes())
        _, result = self.run_mode(candidates=[shell_name])
        self.assertEqual(result["outcome"], "fixture_passed")
        self.assertFalse(list(self.base.rglob("SHELL_EXECUTED")))

    def test_V05_symlink_fifo_and_duplicate_json_refused(self):
        link = self.base / "linked.json"
        link.symlink_to(self.candidate)
        with self.assertRaises(GateError):
            read_regular(link)
        folder = self.base / "linked-folder"
        folder.symlink_to(self.base, target_is_directory=True)
        with self.assertRaises(GateError):
            read_regular(folder / "candidate.json")
        os.mkfifo(self.base / "pipe")
        with self.assertRaises(GateError):
            read_regular(self.base / "pipe")
        self.candidate.write_text('{"specVersion": 1, "specVersion": 1}')
        runner, result = self.run_mode()
        self.assertEqual(result["outcome"], "unverified")
        self.assertFalse(list(runner.directory.glob("rev-*/build.stdout")))

    def test_V04_new_runs_never_reuse_old_outputs(self):
        first, _ = self.run_mode()
        second = Runner(
            TASKS[0], CLI(self.base / "autolispc-normal"), self.base / "runs"
        )
        second.run(MockGeneration([self.candidate]))
        self.assertNotEqual(first.directory, second.directory)
        self.assertEqual(first.manifest["revisions"][0]["revisionId"], "rev-000")
        link = second.directory / "manifest.json"
        link.unlink()
        link.symlink_to(self.candidate)
        with self.assertRaises(GateError):
            second.save()
        self.assertIn("specVersion", self.candidate.read_text())


@unittest.skipUnless(
    os.environ.get("AUTOLISP_CLI"), "set AUTOLISP_CLI for real CLI/MCP smoke"
)
class RealCompiler(unittest.TestCase):
    def test_V01_V08_three_representative_tasks_cli_mcp_hashes(self):
        with tempfile.TemporaryDirectory(prefix="autolisp-p1-real-") as root:
            for task in TASKS:
                with self.subTest(task=task):
                    runner = Runner(
                        task, CLI(Path(os.environ["AUTOLISP_CLI"])), Path(root)
                    )
                    result = runner.run(
                        MockGeneration([REPO / "evals/tasks" / task / "reference.json"])
                    )
                    self.assertEqual(
                        result["outcome"], "fixture_passed", result["reason"]
                    )
                    rev = result["revisions"][0]
                    self.assertTrue(rev["mcp"]["matched"])
                    self.assertEqual(
                        rev["independentReview"]["report"]["score"],
                        f"{len(result['expectedCheckIds'])}/{len(result['expectedCheckIds'])}",
                    )

    def test_V02_real_mcp_false_report_has_isError_false(self):
        from integrations.runner.contracts import mcp_results, mcp_text, validation

        with tempfile.TemporaryDirectory(prefix="autolisp-p1-real-") as root:
            directory = Path(root)
            req = {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "tools/call",
                "params": {
                    "name": "validate_spec",
                    "arguments": {
                        "spec": {
                            "specVersion": 1,
                            "command": "T",
                            "entities": [
                                {"type": "circle", "center": [0, 0], "radius": 0}
                            ],
                        }
                    },
                },
            }
            rec, stdout = CLI(Path(os.environ["AUTOLISP_CLI"])).execute(
                ["mcp"], json.dumps(req).encode() + b"\n", directory, "invalid-mcp"
            )
            result = mcp_results(stdout, {1})[1]
            self.assertEqual(rec["exitCode"], 0)
            self.assertIs(result["isError"], False)
            mcp_report = validation(mcp_text(result), 1)
            self.assertFalse(mcp_report["ok"])
            cli_rec, cli_stdout = CLI(Path(os.environ["AUTOLISP_CLI"])).execute(
                ["validate", "-"],
                json.dumps(req["params"]["arguments"]["spec"]).encode(),
                directory,
                "invalid-cli",
            )
            self.assertEqual(validation(cli_stdout, cli_rec["exitCode"]), mcp_report)
            with self.assertRaises(GateError):
                validation(mcp_text(result), 0)

    def test_V03_real_valid_wrong_hole_position_is_rejected(self):
        with tempfile.TemporaryDirectory(prefix="autolisp-p1-real-") as root:
            directory = Path(root)
            spec = json.loads(
                (REPO / "evals/tasks" / TASKS[0] / "reference.json").read_text()
            )
            circles = [
                entity for entity in spec["entities"] if entity["type"] == "circle"
            ]
            circles[0]["center"][0] += 1
            candidate = directory / "wrong.json"
            candidate.write_text(json.dumps(spec))
            runner = Runner(
                TASKS[0], CLI(Path(os.environ["AUTOLISP_CLI"])), directory / "runs"
            )
            result = runner.run(MockGeneration([candidate]))
            self.assertNotEqual(result["outcome"], "fixture_passed")
            self.assertTrue(result["revisions"][0]["validation"]["report"]["ok"])
            self.assertFalse(
                result["revisions"][0]["independentReview"]["report"]["passed"]
            )
            self.assertFalse(list(runner.directory.glob("rev-*/fixture.lsp")))
