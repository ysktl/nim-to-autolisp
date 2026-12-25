"""All-task evaluation entry point; model invocation and network are opt-in."""

import argparse
import json
import uuid
from collections import Counter
from pathlib import Path
from statistics import median

from .backends import HarnessBackend, HarnessReview, live_sandboxes
from .contracts import GateError, object_json
from .runner import (
    ALL_TASKS,
    REPO,
    MockGeneration,
    Runner,
    create,
    encode,
    no_symlinks,
    now,
    read_regular,
    sha,
)


def aggregate(rows, tasks, variants):
    expected = {(task, variant) for task in tasks for variant in variants}
    actual = [(r["taskId"], r["variant"]) for r in rows]
    if len(actual) != len(set(actual)) or not set(actual) <= expected:
        raise GateError("duplicate/unexpected trial in comparison")
    for row in rows:
        if row["outcome"] not in {
            "fixture_passed",
            "eval_passed",
            "unverified",
            "stopped",
        }:
            raise GateError("unknown trial outcome")
        if row["variant"] == "mock" and row["outcome"] == "eval_passed":
            raise GateError("mock cannot count as a live model pass")
    counts = Counter(r["outcome"] for r in rows)
    missing = len(expected) - len(rows)
    live_pass = sum(r["outcome"] == "eval_passed" for r in rows)
    metrics = {}
    for variant in variants:
        group = [r for r in rows if r["variant"] == variant]
        elapsed = [r["elapsedMs"] for r in group if isinstance(r.get("elapsedMs"), int)]
        usage = [
            r["modelUsage"] for r in group if isinstance(r.get("modelUsage"), dict)
        ]
        metrics[variant] = {
            "observedTimingTrials": len(elapsed),
            "medianElapsedMsObserved": median(elapsed) if elapsed else None,
            "missingUsageTrials": len(tasks) - len(usage),
            "observedTokens": {
                key: sum(u[key] for u in usage)
                for key in ("input_tokens", "output_tokens")
            }
            if usage
            else None,
        }
    return {
        "metrics": metrics,
        "plannedTrials": len(expected),
        "recordedTrials": len(rows),
        "missingTrials": missing,
        "outcomes": dict(counts),
        "livePassed": live_pass,
        "fixturePassed": counts["fixture_passed"],
        "gate": "hold",
        "reason": "human comparison required; fixture success never opens live/UI adoption gate",
        "variants": {
            variant: {
                "passed": sum(
                    r["outcome"] == "eval_passed"
                    for r in rows
                    if r["variant"] == variant
                ),
                "total": len(tasks),
            }
            for variant in variants
        },
    }


def run_suite(tasks, variants, factory, *, root=None):
    if not tasks or len(set(tasks)) != len(tasks) or not set(tasks) <= set(ALL_TASKS):
        raise GateError("tasks must be unique repository synthetic tasks")
    if (
        not variants
        or len(set(variants)) != len(variants)
        or not set(variants) <= {"mock", "freehand", "codex", "dual"}
    ):
        raise GateError("unknown/duplicate variants")
    root = no_symlinks(root or REPO / "evals/runs/p2")
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory = root / ("suite-" + uuid.uuid4().hex)
    directory.mkdir(mode=0o700)
    rows = []
    protocol = {
        "tasks": list(tasks),
        "variants": list(variants),
        "maxCorrections": 3,
        "schemaSha256": sha(read_regular(REPO / "schema/drawing-spec.schema.json")),
        "guideSha256": sha(read_regular(REPO / "docs/agents/drawing-spec.md")),
        "diagnosticsGuideSha256": sha(
            read_regular(REPO / "docs/agents/error-codes.md")
        ),
    }
    create(directory / "protocol.json", encode(protocol))
    cancelled = False
    for variant in variants:
        for task in tasks:
            runner = Runner(task, root=directory)
            runner.manifest["variant"] = variant
            runner.save()
            try:
                if cancelled:
                    result = runner.stop(
                        "stopped",
                        "suite stopped by earlier interrupt or harness failure; not run",
                        ["FR-07"],
                    )
                else:
                    backend, reviewer = factory(variant, task)
                    result = runner.run(backend, reviewer)
                    cancelled = bool(
                        result.get("interrupted") or result.get("stopSuite")
                    )
            except (GateError, OSError, ValueError, KeyboardInterrupt) as exc:
                cancelled = cancelled or isinstance(exc, KeyboardInterrupt)
                result = runner.stop("unverified", str(exc), ["FR-02", "FR-07"])
            row = {
                "runId": result["runId"],
                "taskId": task,
                "variant": variant,
                "outcome": result["outcome"],
                "reason": result["reason"],
                "requirementsSha256": result.get("requirementsSha256"),
                "checksSha256": result.get("checksSha256"),
                "cliSha256": result.get("cliSha256"),
                "corrections": result["corrections"],
                "modelUsage": result["modelUsage"],
                "elapsedMs": result.get("elapsedMs"),
                "harnesses": result.get("harnesses"),
                "limits": result.get("limits"),
                "manifest": f"{result['runId']}/manifest.json",
            }
            rows.append(row)
            create(directory / f"result-{len(rows):03d}.json", encode(row))
    summary = {
        "summaryVersion": 1,
        "createdAt": now(),
        "protocol": protocol,
        "results": rows,
        **aggregate(rows, tasks, variants),
    }
    create(directory / "summary.json", encode(summary))
    return directory, summary


def recover_summary(directory):
    directory = no_symlinks(directory)
    protocol = object_json(read_regular(directory / "protocol.json"))
    rows = [
        object_json(read_regular(path))
        for path in sorted(directory.glob("result-*.json"))
    ]
    return {
        "summaryVersion": 1,
        "protocol": protocol,
        "results": rows,
        **aggregate(rows, protocol["tasks"], protocol["variants"]),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--summarize",
        type=Path,
        help="read an interrupted suite without resuming or invoking models",
    )
    parser.add_argument(
        "--backend", choices=("mock", "freehand", "codex", "dual"), default="mock"
    )
    parser.add_argument(
        "--compare",
        action="store_true",
        help="run single Freehand, single Codex and dual with identical limits",
    )
    parser.add_argument("--task", choices=ALL_TASKS, action="append")
    parser.add_argument("--allow-live", action="store_true")
    parser.add_argument(
        "--allow-network",
        action="store_true",
        help="permit subscription HTTPS through the isolated fixed-destination relay",
    )
    parser.add_argument(
        "--ack-subscription-quota",
        action="store_true",
        help="confirm Plus-or-higher subscription entitlement and usage allowance",
    )
    parser.add_argument("--freehand-model")
    parser.add_argument("--codex-model")
    parser.add_argument("--freehand-auth", type=Path)
    parser.add_argument("--codex-auth", type=Path)
    parser.add_argument("--trial-seconds", type=int, default=180)
    parser.add_argument("--max-invocations", type=int, default=8)
    args = parser.parse_args()
    if args.summarize:
        try:
            summary = recover_summary(args.summarize)
        except (GateError, OSError, ValueError, KeyError) as exc:
            parser.exit(2, str(exc) + "\n")
        print(json.dumps(summary))
        return 1 if summary["missingTrials"] else 0
    variants = ("freehand", "codex", "dual") if args.compare else (args.backend,)
    if variants != ("mock",) and not (
        args.allow_live and args.allow_network and args.ack_subscription_quota
    ):
        parser.error(
            "live runs require --allow-live --allow-network --ack-subscription-quota; Plus-or-higher ChatGPT OAuth login only; API-key billing is forbidden"
        )
    models = {"freehand": args.freehand_model, "codex": args.codex_model}
    auth = {"freehand": args.freehand_auth, "codex": args.codex_auth}

    def factory(variant, task):
        if variant == "mock":
            return MockGeneration(
                [REPO / "evals/tasks" / task / "reference.json"]
            ), None
        backend = HarnessBackend(
            variant,
            live_sandboxes(variant, auth, args.allow_network),
            models,
            seconds=args.trial_seconds,
            invocations=args.max_invocations,
        )
        return backend, HarnessReview(backend) if variant == "dual" else None

    try:
        directory, summary = run_suite(args.task or ALL_TASKS, variants, factory)
    except (GateError, OSError, ValueError) as exc:
        parser.exit(2, str(exc) + "\n")
    print(
        json.dumps(
            {
                k: summary[k]
                for k in (
                    "plannedTrials",
                    "livePassed",
                    "fixturePassed",
                    "outcomes",
                    "gate",
                )
            }
            | {"summary": str(directory / "summary.json")}
        )
    )
    passed = summary["livePassed"] + summary["fixturePassed"]
    return 0 if passed == summary["plannedTrials"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
