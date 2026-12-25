# This source is copied into a private, executable test script with MODE injected.
# It is never a production backend or a substitute for the real compiler smoke.
import json
import os
import sys
import time
from pathlib import Path

MODE = "normal"  # replaced in the private test copy, not inherited from environment

argv = sys.argv[1:]
raw = sys.stdin.buffer.read()
report = {"ok": True, "errors": [], "warnings": []}
svg = '<svg xmlns="http://www.w3.org/2000/svg"></svg>'
lsp = "(defun c:FIXTURE () (princ))\n"
if MODE == "timeout" and argv[0] == "validate":
    time.sleep(5)
if MODE == "output_limit" and argv[0] == "validate":
    sys.stdout.buffer.write(b"x" * (9 * 1024 * 1024))
    sys.exit(0)
if MODE == "env" and argv[0] == "version":
    assert "P1_SECRET" not in os.environ
    assert "PYTHONPATH" not in os.environ
if MODE == "nonzero" and argv[0] == "validate":
    print(json.dumps(report))
    sys.exit(2)
if MODE == "bad_json" and argv[0] == "validate":
    print("not JSON")
    sys.exit(0)
if argv == ["version"]:
    print("test-1")
elif argv == ["validate", "-"]:
    if MODE in ("invalid", "varying_invalid") or (
        MODE == "repair" and json.loads(raw).get("bad")
    ):
        data = json.loads(raw)
        report = {
            "ok": False,
            "errors": [
                {
                    "path": data.get("failure", "entities[0].radius"),
                    "code": "geom.range",
                    "message": "bad radius",
                    "hint": "use a positive radius",
                }
            ],
            "warnings": [],
        }
    print(json.dumps(report))
    sys.exit(0 if report["ok"] else 1)
elif argv == ["preview", "-"]:
    if MODE == "change_spec":
        Path("candidate.json").write_text("{}")
    if MODE == "change_cli":
        with open(sys.argv[0], "a") as stream:
            stream.write("\n# changed\n")
    if MODE == "delete_result":
        Path("validate.stdout").unlink()
    if MODE == "change_checks":
        Path("checks.json").write_text('{"checks": []}')
    print(svg, end="")
elif argv == ["grade", "checks.json", "candidate.json"]:
    checks = json.loads(Path("checks.json").read_text())["checks"]
    results = [{"id": c["id"], "passed": True} for c in checks]
    passed = MODE != "wrong_intent"
    if not passed:
        results[-1]["passed"] = False
    if MODE == "missing_id":
        results.pop()
    if MODE == "duplicate_id":
        results[-1]["id"] = results[0]["id"]
    print(
        json.dumps(
            {
                "valid": True,
                "passed": passed,
                "score": f"{sum(r['passed'] for r in results)}/{len(results)}",
                "results": results,
            }
        )
    )
    sys.exit(0 if passed else 1)
elif argv == ["build", "-"]:
    print(lsp, end="")
elif argv == ["mcp"]:
    for line in raw.splitlines():
        call = json.loads(line)
        if "id" not in call:
            continue
        if call["method"] == "initialize":
            result = {
                "protocolVersion": "2025-11-25",
                "serverInfo": {"version": "test-1"},
            }
        else:
            tool = call["params"]["name"]
            assert "output_path" not in call["params"]["arguments"]
            if tool == "validate_spec" and MODE == "mcp_false":
                report = {
                    "ok": False,
                    "errors": [
                        {
                            "path": "entities",
                            "code": "schema.required",
                            "message": "missing",
                            "hint": "supply entities",
                        }
                    ],
                    "warnings": [],
                }
            text = (
                json.dumps(report)
                if tool == "validate_spec"
                else (svg if tool == "preview_svg" else lsp)
            )
            if MODE == "mcp_mismatch" and tool == "build_lsp":
                text += "; different"
            result = {
                "resultType": "complete",
                "isError": False,
                "content": [{"type": "text", "text": text}],
            }
        if MODE == "mcp_missing" and call["id"] == 4:
            continue
        print(json.dumps({"jsonrpc": "2.0", "id": call["id"], "result": result}))
else:
    sys.exit(2)
