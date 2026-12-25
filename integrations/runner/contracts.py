"""Fail-closed parsers shared by the CLI gate and MCP smoke tests."""

import json
import math

MAX_INPUT = 1024 * 1024
MAX_DEPTH = 64


class GateError(Exception):
    """Missing, malformed or inconsistent evidence (never a pass)."""


def strict_json(raw: bytes):
    if len(raw) > MAX_INPUT:
        raise GateError("JSON exceeds 1 MiB")

    def pairs(items):
        obj = {}
        for key, value in items:
            if key in obj:
                raise GateError("duplicate JSON key: " + key)
            obj[key] = value
        return obj

    def constant(value):
        raise GateError("non-finite JSON number: " + value)

    try:
        value = json.loads(
            raw.decode("utf-8"), object_pairs_hook=pairs, parse_constant=constant
        )
        stack = [(value, 0)]
        while stack:
            item, depth = stack.pop()
            if depth > MAX_DEPTH:
                raise GateError("JSON exceeds depth 64")
            if isinstance(item, str):
                item.encode("utf-8", errors="strict")
            elif isinstance(item, float) and not math.isfinite(item):
                raise GateError("non-finite JSON number")
            elif isinstance(item, dict):
                stack.extend((v, depth + 1) for v in item.values())
                stack.extend((k, depth + 1) for k in item)
            elif isinstance(item, list):
                stack.extend((v, depth + 1) for v in item)
        return value
    except (ValueError, UnicodeError, RecursionError) as exc:
        raise GateError("invalid UTF-8 JSON: " + str(exc)) from exc


def object_json(raw):
    obj = strict_json(raw)
    if not isinstance(obj, dict):
        raise GateError("expected JSON object")
    return obj


def validation(raw, exit_code):
    report = object_json(raw)
    if type(report.get("ok")) is not bool:
        raise GateError("missing validation ok")
    for field in ("errors", "warnings"):
        if not isinstance(report.get(field), list):
            raise GateError("missing diagnostics: " + field)
        for diag in report[field]:
            if not isinstance(diag, dict) or any(
                not isinstance(diag.get(k), str)
                for k in ("path", "code", "message", "hint")
            ):
                raise GateError("malformed diagnostic")
    accepted = report["ok"] is True and report["errors"] == []
    if exit_code != (0 if accepted else 1) or report["ok"] != (report["errors"] == []):
        raise GateError("validation exit/report mismatch")
    return report


def check_ids(checks):
    rows = checks.get("checks")
    if not isinstance(rows, list) or not rows:
        raise GateError("checks must not be empty")
    ids = [row.get("id") if isinstance(row, dict) else None for row in rows]
    if any(not isinstance(i, str) or not i for i in ids) or len(set(ids)) != len(ids):
        raise GateError("missing/duplicate check IDs")
    return ids


def grade(raw, exit_code, expected_ids):
    report = object_json(raw)
    if report.get("valid") is not True or type(report.get("passed")) is not bool:
        raise GateError("missing/invalid top-level grade valid/passed")
    rows = report.get("results")
    if not isinstance(rows, list) or len(rows) != len(expected_ids) or not rows:
        raise GateError("missing grade results")
    if any(not isinstance(r, dict) or type(r.get("passed")) is not bool for r in rows):
        raise GateError("malformed grade result")
    ids = [r.get("id") for r in rows]
    if any(not isinstance(i, str) for i in ids) or sorted(ids) != sorted(expected_ids):
        raise GateError("missing/duplicate/unexpected grade IDs")
    count = sum(r["passed"] for r in rows)
    passed = count == len(rows)
    if (
        report["passed"] != passed
        or exit_code != (0 if passed else 1)
        or report.get("score") != f"{count}/{len(rows)}"
    ):
        raise GateError("grade exit/score/top-level mismatch")
    return report


def mcp_results(raw, expected_ids):
    replies = {}
    for line in raw.splitlines():
        msg = object_json(line)
        ident = msg.get("id")
        if (
            msg.get("jsonrpc") != "2.0"
            or type(ident) is not int
            or ident not in expected_ids
            or ident in replies
            or "error" in msg
            or not isinstance(msg.get("result"), dict)
        ):
            raise GateError("invalid/duplicate/unexpected MCP response")
        replies[ident] = msg["result"]
    if set(replies) != set(expected_ids):
        raise GateError("missing MCP response")
    return replies


def mcp_text(result):
    content = result.get("content")
    if (
        result.get("isError") is not False
        or result.get("resultType") != "complete"
        or not isinstance(content, list)
        or len(content) != 1
        or not isinstance(content[0], dict)
        or content[0].get("type") != "text"
        or not isinstance(content[0].get("text"), str)
    ):
        raise GateError("MCP tool failed or incomplete text result")
    return content[0]["text"].encode("utf-8")
