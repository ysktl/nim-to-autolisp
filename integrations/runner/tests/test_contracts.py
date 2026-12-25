import json
import unittest

from integrations.runner.contracts import (
    GateError,
    check_ids,
    grade,
    mcp_results,
    mcp_text,
    object_json,
    strict_json,
    validation,
)


def raw(obj):
    return json.dumps(obj).encode()


class Contracts(unittest.TestCase):
    def test_V02_reject_malformed_inputs(self):
        cases = [
            b"{",
            b'{"a":1,"a":2}',
            b'{"x": NaN}',
            b'{"x": Infinity}',
            b'{"x": 1e999}',
            b'"\\ud800"',
            b"\xff",
            b"\xef\xbb\xbf{}",
            b"[" * 70 + b"0" + b"]" * 70,
            b" " * (1024 * 1024 + 1),
        ]
        for case in cases:
            with self.subTest(case=case[:25]), self.assertRaises(GateError):
                strict_json(case)
        with self.assertRaises(GateError):
            object_json(b"[]")

    def test_V02_validation_requires_all_evidence(self):
        self.assertTrue(
            validation(raw({"ok": True, "errors": [], "warnings": []}), 0)["ok"]
        )
        for obj, code in [
            ({"ok": True, "errors": [], "warnings": []}, 1),
            ({"ok": True, "errors": []}, 0),
            ({"ok": False, "errors": [], "warnings": []}, 0),
            ({"ok": 1, "errors": [], "warnings": []}, 0),
            ({"ok": True, "errors": [{}], "warnings": []}, 0),
        ]:
            with self.subTest(obj=obj), self.assertRaises(GateError):
                validation(raw(obj), code)

    def test_V03_grade_checks_top_level_and_complete_ids(self):
        obj = {
            "valid": True,
            "passed": True,
            "score": "2/2",
            "results": [{"id": "a", "passed": True}, {"id": "b", "passed": True}],
        }
        self.assertTrue(grade(raw(obj), 0, ["a", "b"])["passed"])
        variants = [
            dict(obj, passed=False),
            dict(obj, valid=False),
            dict(obj, score="1/2"),
            dict(obj, results=[]),
            dict(obj, results=[obj["results"][0]]),
            dict(obj, results=[obj["results"][0], obj["results"][0]]),
        ]
        for changed in variants:
            with self.subTest(changed=changed), self.assertRaises(GateError):
                grade(raw(changed), 0, ["a", "b"])
        del obj["passed"]  # nested passed=true must never suffice
        with self.assertRaises(GateError):
            grade(raw(obj), 0, ["a", "b"])
        obj["passed"] = False
        obj["results"][-1]["passed"] = False
        obj["score"] = "1/2"
        self.assertFalse(grade(raw(obj), 1, ["a", "b"])["passed"])
        with self.assertRaises(GateError):
            grade(raw(obj), 0, ["a", "b"])

    def test_V03_independent_checks_must_exist_and_be_unique(self):
        for checks in (
            {},
            {"checks": []},
            {"checks": [{"id": "x"}, {"id": "x"}]},
            {"checks": [{}]},
        ):
            with self.assertRaises(GateError):
                check_ids(checks)

    def test_V02_mcp_success_is_not_validation_success(self):
        report = {
            "ok": False,
            "errors": [
                {
                    "path": "x",
                    "code": "schema.required",
                    "message": "missing",
                    "hint": "provide x",
                }
            ],
            "warnings": [],
        }
        result = {
            "isError": False,
            "resultType": "complete",
            "content": [{"type": "text", "text": json.dumps(report)}],
        }
        self.assertFalse(validation(mcp_text(result), 1)["ok"])
        with self.assertRaises(GateError):
            validation(mcp_text(result), 0)
        for changed in (
            dict(result, isError=True),
            dict(result, content=[]),
            dict(result, resultType="partial"),
        ):
            with self.assertRaises(GateError):
                mcp_text(changed)

    def test_V02_mcp_responses_require_exact_request_ids(self):
        msg = {"jsonrpc": "2.0", "id": 1, "result": {}}
        self.assertEqual(mcp_results(raw(msg), {1}), {1: {}})
        for data in (
            b"",
            raw(msg) + b"\n" + raw(msg),
            raw(dict(msg, id=2)),
            raw(dict(msg, error={})),
            raw(dict(msg, id=True)),
        ):
            with self.assertRaises(GateError):
                mcp_results(data, {1})
