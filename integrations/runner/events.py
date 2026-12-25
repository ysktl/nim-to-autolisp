"""Version-specific headless result contracts. Events are evidence, not grades."""

from .contracts import GateError, object_json


def usage_fields(obj):
    if not isinstance(obj, dict):
        raise GateError("missing model usage")
    for key in ("input_tokens", "output_tokens"):
        if type(obj.get(key)) is not int or obj[key] < 0:
            raise GateError("missing/invalid token usage")
    return {
        k: obj[k]
        for k in (
            "input_tokens",
            "output_tokens",
            "cached_input_tokens",
            "cached_tokens",
            "model_calls",
        )
        if k in obj
    }


def completion(raw, harness, model):
    events = [object_json(line) for line in raw.splitlines() if line.strip()]
    if harness == "freehand":
        results = [e for e in events if e.get("type") == "result"]
        if len(results) != 1 or events[-1] != results[0]:
            raise GateError("missing/duplicate/nonterminal Freehand result")
        final = results[0]
        if final.get("status") != "done" or final.get("model") != model:
            raise GateError("Freehand failed or model mismatch")
        text = final.get("summary")
        usage = usage_fields(final.get("usage"))
    elif harness == "codex":
        turns = [e for e in events if e.get("type") == "turn.completed"]
        if (
            len(turns) != 1
            or events[-1] != turns[0]
            or any(e.get("type") in ("error", "turn.failed") for e in events)
        ):
            raise GateError("missing/failed/duplicate Codex turn")
        messages = [
            e["item"].get("text")
            for e in events
            if e.get("type") == "item.completed"
            and isinstance(e.get("item"), dict)
            and e["item"].get("type") == "agent_message"
        ]
        if len(messages) != 1:
            raise GateError("expected one final Codex message")
        text, usage = messages[0], usage_fields(turns[0].get("usage"))
    else:
        raise GateError("unknown harness events")
    if not isinstance(text, str) or not text.strip():
        raise GateError("missing final model message")
    return object_json(text.encode("utf-8")), usage


def review_result(obj, spec_hash):
    if (
        set(obj) != {"status", "specSha256", "findings", "questions"}
        or obj["specSha256"] != spec_hash
    ):
        raise GateError("review schema/spec hash mismatch")
    if obj["status"] not in ("accepted", "rejected", "needs_clarification"):
        raise GateError("unknown review status")
    if not isinstance(obj["findings"], list) or not isinstance(obj["questions"], list):
        raise GateError("missing review findings/questions")
    for finding in obj["findings"]:
        if (
            not isinstance(finding, dict)
            or set(finding) != {"path", "counterexample", "suggestion"}
            or any(not isinstance(v, str) or not v for v in finding.values())
        ):
            raise GateError("malformed review finding")
    if any(not isinstance(q, str) or not q for q in obj["questions"]):
        raise GateError("malformed review question")
    if (
        (obj["status"] == "accepted" and (obj["findings"] or obj["questions"]))
        or (obj["status"] == "rejected" and not obj["findings"])
        or (obj["status"] == "needs_clarification" and not obj["questions"])
    ):
        raise GateError("inconsistent review decision")
    return obj
