import json
import os
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from integrations.runner.backends import Budget, HarnessBackend, HarnessReview
from integrations.runner.contracts import GateError
from integrations.runner.evaluate import aggregate, recover_summary, run_suite
from integrations.runner.events import completion, review_result
from integrations.runner.runner import (
    ALL_TASKS,
    CLI,
    REPO,
    TASKS,
    MockGeneration,
    Runner,
    create,
    encode,
)
from integrations.runner.sandbox import Sandbox


def json_line(obj):
    return json.dumps(obj).encode() + b"\n"


HARNESS_SOURCE = Path(__file__).with_name("fake_harness.py").read_text()
COMPILER_SOURCE = Path(__file__).with_name("fake_cli.py").read_text()


class EventsAndBudgets(unittest.TestCase):
    def test_versioned_events_require_terminal_completion_usage_and_model(self):
        obj = {"spec": {}, "questions": []}
        event = {
            "type": "result",
            "status": "done",
            "model": "fixture",
            "summary": json.dumps(obj),
            "usage": {"input_tokens": 1, "output_tokens": 2},
        }
        self.assertEqual(completion(json_line(event), "freehand", "fixture")[0], obj)
        for changed in (
            dict(event, model="other"),
            dict(event, status="error"),
            dict(event, usage={}),
        ):
            with self.assertRaises(GateError):
                completion(json_line(changed), "freehand", "fixture")
        with self.assertRaises(GateError):
            completion(json_line(event) * 2, "freehand", "fixture")
        messages = json_line(
            {
                "type": "item.completed",
                "item": {"type": "agent_message", "text": json.dumps(obj)},
            }
        )
        terminal = json_line({"type": "turn.completed", "usage": event["usage"]})
        self.assertEqual(completion(messages + terminal, "codex", "fixture")[0], obj)
        for raw in (
            messages,
            messages + messages + terminal,
            messages + terminal * 2,
            messages + terminal + json_line({"type": "turn.failed"}),
            b"not json",
        ):
            with self.assertRaises(GateError):
                completion(raw, "codex", "fixture")

    def test_review_is_bound_to_hash_and_rejects_inconsistent_acceptance(self):
        good = {
            "status": "accepted",
            "specSha256": "abc",
            "findings": [],
            "questions": [],
        }
        self.assertEqual(review_result(good, "abc"), good)
        for obj in (
            dict(good, specSha256="other"),
            dict(good, questions=["unknown"]),
            dict(good, status="rejected"),
            dict(good, status="needs_clarification"),
            dict(good, humanApproval=True),
        ):
            with self.assertRaises(GateError):
                review_result(obj, "abc")

    def test_budget_checks_time_and_invocations(self):
        budget = Budget(10, 1)
        budget.reserve()
        with self.assertRaises(GateError):
            budget.reserve()
        with (
            patch(
                "integrations.runner.backends.time.monotonic",
                return_value=budget.deadline + 1,
            ),
            self.assertRaises(GateError),
        ):
            budget.remaining()
        for args in ((0, 1), (3601, 1), (10, 0), (10, 9)):
            with self.assertRaises(GateError):
                Budget(*args)

    def test_aggregate_includes_failed_missing_and_no_fixture_gate(self):
        rows = [
            {"taskId": TASKS[0], "variant": "codex", "outcome": "eval_passed"},
            {"taskId": TASKS[1], "variant": "codex", "outcome": "unverified"},
        ]
        result = aggregate(rows, TASKS, ("codex",))
        self.assertEqual(result["plannedTrials"], 3)
        self.assertEqual(result["missingTrials"], 1)
        self.assertEqual(result["variants"]["codex"], {"passed": 1, "total": 3})
        self.assertEqual(result["gate"], "hold")
        with self.assertRaises(GateError):
            aggregate(rows + rows, TASKS, ("codex",))
        with self.assertRaises(GateError):
            aggregate([dict(rows[0], variant="mock")], TASKS, ("mock",))
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root)
            create(
                directory / "protocol.json",
                encode({"tasks": TASKS, "variants": ["codex"]}),
            )
            create(directory / "result-001.json", encode(rows[0]))
            self.assertEqual(recover_summary(directory)["missingTrials"], 2)

    def test_suite_classifies_startup_failure_and_interrupt_without_losing_denominator(
        self,
    ):
        calls = []

        def failing(variant, task):
            calls.append(task)
            if task == TASKS[0]:
                raise KeyboardInterrupt()
            raise GateError("not reachable")

        with tempfile.TemporaryDirectory() as root:
            directory, result = run_suite(TASKS, ("codex",), failing, root=Path(root))
            self.assertEqual(result["plannedTrials"], 3)
            self.assertEqual(result["recordedTrials"], 3)
            self.assertEqual(result["outcomes"], {"unverified": 1, "stopped": 2})
            self.assertEqual(len(calls), 1)
            self.assertTrue((directory / "summary.json").is_file())


@unittest.skipUnless(
    shutil.which("bwrap"), "bubblewrap required for OS isolation tests"
)
class IsolatedBackends(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="autolisp-p2-sandbox-")
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.secret = self.base / "host-secret.txt"
        self.secret.write_text("must not be visible")
        self.compiler = self.base / "autolispc"
        self.compiler.write_text("#!/usr/bin/python3\n" + COMPILER_SOURCE)
        self.compiler.chmod(0o700)

    def sandbox(self, name, mode):
        directory = Path(
            tempfile.mkdtemp(prefix=name + "-" + mode + "-", dir=self.base)
        )
        (directory / "bin").mkdir(parents=True)
        (directory / "pyvenv.cfg").write_text("home = /usr/bin\n")
        (directory / "bin/python").symlink_to("/usr/bin/python3")
        executable = directory / "bin" / name
        executable.write_text(
            "#!/usr/bin/python3\n"
            + HARNESS_SOURCE.replace('HARNESS = "codex"', f"HARNESS = {name!r}")
            .replace('MODE = "normal"', f"MODE = {mode!r}")
            .replace('HIDDEN = "/no-host-path"', f"HIDDEN = {str(self.secret)!r}")
        )
        executable.chmod(0o700)
        return Sandbox(name, executable=executable)

    def run_backend(self, variant="codex", mode="normal", invocations=8, seconds=10):
        names = ("freehand", "codex") if variant == "dual" else (variant,)
        sandboxes = {name: self.sandbox(name, mode) for name in names}
        backend = HarnessBackend(
            variant,
            sandboxes,
            {name: "fixture-model" for name in names},
            seconds=seconds,
            invocations=invocations,
        )
        runner = Runner(TASKS[0], CLI(self.compiler), self.base / "runs")
        with patch.dict(os.environ, {"P2_SECRET": "do-not-forward"}):
            result = runner.run(
                backend, HarnessReview(backend) if variant == "dual" else None
            )
        return runner, result

    def test_all_three_variants_use_isolated_public_context_and_observed_usage(self):
        for variant in ("freehand", "codex", "dual"):
            with self.subTest(variant=variant):
                runner, result = self.run_backend(variant)
                self.assertEqual(result["outcome"], "eval_passed", result["reason"])
                expected = 2 if variant == "dual" else 1
                self.assertEqual(len(result["modelCalls"]), expected)
                self.assertEqual(result["modelUsage"]["input_tokens"], expected * 20)
                for public in runner.directory.glob("agent-*/public"):
                    self.assertEqual(
                        {p.name for p in public.iterdir()},
                        {
                            "request.json",
                            "requirements.md",
                            "schema.json",
                            "drawing-spec.md",
                            "error-codes.md",
                        },
                    )
                self.assertIsNone(result["billing"]["actualCost"])
                self.assertEqual(result["humanApproval"]["status"], "not_approved")

    def test_review_rejection_repairs_or_stops_without_build(self):
        runner, result = self.run_backend("dual", "reject")
        self.assertEqual(result["outcome"], "stopped", result["reason"])
        self.assertEqual(len(result["revisions"]), 2)
        self.assertFalse(list(runner.directory.glob("rev-*/fixture.lsp")))
        runner, result = self.run_backend("dual", "reject_once")
        self.assertEqual(result["outcome"], "eval_passed", result["reason"])
        self.assertEqual(result["corrections"], 1)
        self.assertEqual(len(result["modelCalls"]), 4)
        self.assertFalse((runner.directory / "rev-000/fixture.lsp").exists())

    def test_failed_events_missing_usage_questions_and_wrong_review_hash_fail_closed(
        self,
    ):
        for mode in ("failed", "no_usage", "questions", "wrong_hash"):
            with self.subTest(mode=mode):
                runner, result = self.run_backend("dual", mode)
                self.assertEqual(result["outcome"], "unverified", result["reason"])
                self.assertFalse(list(runner.directory.glob("rev-*/fixture.lsp")))

    def test_budget_stops_model_calls_and_timeout_does_not_build(self):
        for mode, invocations, seconds in (("normal", 1, 10), ("timeout", 8, 1)):
            with self.subTest(mode=mode):
                runner, result = self.run_backend("dual", mode, invocations, seconds)
                self.assertEqual(result["outcome"], "unverified", result["reason"])
                self.assertEqual(len(result["modelCalls"]), 1)
                self.assertFalse(list(runner.directory.glob("rev-*/fixture.lsp")))

    def test_auth_and_missing_isolation_are_not_silently_bypassed(self):
        auth = self.base / "auth.json"
        auth.write_text("{}")
        auth.chmod(0o644)
        with self.assertRaises(GateError):
            Sandbox("codex", executable=self.compiler, auth=auth)
        auth.chmod(0o600)
        link = self.base / "linked-auth.json"
        link.symlink_to(auth)
        with self.assertRaises(GateError):
            Sandbox("codex", executable=self.compiler, auth=link)
        with (
            patch("integrations.runner.sandbox.shutil.which", return_value=None),
            self.assertRaises(GateError),
        ):
            Sandbox("codex", executable=self.compiler)


@unittest.skipUnless(
    os.environ.get("AUTOLISP_CLI"), "set AUTOLISP_CLI for all-task real CLI/MCP smoke"
)
class AllTaskCompiler(unittest.TestCase):
    def test_all_twenty_references_pass_but_do_not_open_live_gate(self):
        self.assertEqual(len(ALL_TASKS), 20)
        with tempfile.TemporaryDirectory(prefix="autolisp-p2-all-") as root:

            def factory(variant, task):
                return MockGeneration(
                    [REPO / "evals/tasks" / task / "reference.json"]
                ), None

            directory, summary = run_suite(
                ALL_TASKS, ("mock",), factory, root=Path(root)
            )
            self.assertEqual(summary["fixturePassed"], 20)
            self.assertEqual(summary["livePassed"], 0)
            self.assertEqual(summary["gate"], "hold")
            for row in summary["results"]:
                manifest = json.loads((directory / row["manifest"]).read_text())
                self.assertEqual(
                    manifest["outcome"], "fixture_passed", manifest["reason"]
                )
                self.assertTrue(manifest["revisions"][-1]["mcp"]["matched"])
