"""Writes tasks/<slug>/{prompt.md,checks.json,reference.json} and checks each
reference with the real autolispc: validate (no errors, no warnings), grade
(every check passes), build twice (same bytes), preview SVG.

usage: python3 build_tasks.py AUTOLISPC OUTDIR
"""
import hashlib
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib import dumps_checks  # noqa: E402
from extra_checks import EXTRA  # noqa: E402
import tasks_a  # noqa: E402

MODULES = [tasks_a]
for extra in ("tasks_b", "tasks_c", "tasks_d"):
    try:
        MODULES.append(__import__(extra))
    except ModuleNotFoundError:
        pass


def run(cli, *args):
    p = subprocess.run([cli, *args], capture_output=True, text=True)
    try:
        return p.returncode, json.loads(p.stdout)
    except json.JSONDecodeError:
        return p.returncode, {"raw": p.stdout, "stderr": p.stderr}


def extent_points(e):
    for k in ("from", "to", "at", "center"):
        if k in e:
            yield e[k][0], e[k][1]
    for v in e.get("vertices", []):
        yield v[0], v[1]
    for v in e.get("points", []):
        yield v[0], v[1]
    for v in e.get("leader", []):
        yield v[0], v[1]
    for loop in e.get("boundaries", []):
        for v in loop:
            yield v[0], v[1]
    if e["type"] in ("circle", "arc") or (e["type"] == "hole"):
        pass


def title_overlap(spec_obj, s):
    (x0, y0), (x1, y1) = s.title_block()
    bad = []
    for i, e in enumerate(spec_obj["entities"]):
        for (x, y) in extent_points(e):
            if x0 - 1e-9 < x < x1 + 1e-9 and y0 - 1e-9 < y < y1 + 1e-9:
                bad.append(f"entities[{i}] ({e['type']}) at {x},{y}")
                break
    return bad


def main():
    cli, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    only = set(sys.argv[3:])
    summary = []
    for mod in MODULES:
        for fn in mod.TASKS:
            slug, prompt, s, checks = fn()
            checks = checks[:-2] + EXTRA.get(slug, []) + checks[-2:]
            if only and slug[:2] not in only:
                continue
            d = os.path.join(out, "tasks", slug)
            os.makedirs(d, exist_ok=True)
            spec = s.spec()
            with open(os.path.join(d, "prompt.md"), "w") as f:
                f.write(prompt)
            with open(os.path.join(d, "checks.json"), "w") as f:
                f.write(dumps_checks(checks))
            ref = os.path.join(d, "reference.json")
            with open(ref, "w") as f:
                json.dump(spec, f, ensure_ascii=False, indent=1)
                f.write("\n")
            exp = os.path.join(out, "expected", slug)
            os.makedirs(exp, exist_ok=True)
            _, v = run(cli, "validate", ref)
            _, g = run(cli, "grade", os.path.join(d, "checks.json"), ref)
            lsp = os.path.join(exp, "reference.lsp")
            _, b = run(cli, "build", ref, "-o", lsp)
            h1 = hashlib.sha256(open(lsp, "rb").read()).hexdigest() if os.path.exists(lsp) else None
            _, b2 = run(cli, "build", ref, "-o", lsp + ".2")
            h2 = hashlib.sha256(open(lsp + ".2", "rb").read()).hexdigest() if os.path.exists(lsp + ".2") else None
            if os.path.exists(lsp + ".2"):
                os.remove(lsp + ".2")
            _, pv = run(cli, "preview", ref, "-o", os.path.join(exp, "reference.svg"))
            overlap = title_overlap(spec, s)
            failed = [r["id"] for r in g.get("results", []) if not r.get("passed")]
            rec = {
                "task": slug,
                "validate": {"ok": v.get("ok"), "errors": v.get("errors"), "warnings": v.get("warnings")},
                "grade": {"passed": g.get("passed"), "score": g.get("score"), "failed": failed},
                "lsp_sha256": h1,
                "deterministic": h1 is not None and h1 == h2,
                "preview": pv.get("ok"),
                "title_block_overlap": overlap,
            }
            with open(os.path.join(exp, "expected.json"), "w") as f:
                json.dump(rec, f, ensure_ascii=False, indent=1)
                f.write("\n")
            good = (v.get("ok") and not v.get("warnings") and g.get("passed") and rec["deterministic"]
                    and pv.get("ok") and not overlap)
            summary.append((slug, good, rec))
            flag = "OK " if good else "BAD"
            print(flag, slug, g.get("score"),
                  "" if good else json.dumps({k: rec[k] for k in ("validate", "grade", "title_block_overlap")},
                                             ensure_ascii=False)[:1500])
    print(sum(1 for s in summary if s[1]), "/", len(summary), "good")


if __name__ == "__main__":
    main()
