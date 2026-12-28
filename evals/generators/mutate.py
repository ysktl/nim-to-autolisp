"""How sharp are the checks? For each task: grade a spec with no entities, and
grade the reference with each entity removed in turn. Lists the entities whose
removal no check notices (so the task does not judge them).

usage: python3 mutate.py AUTOLISPC TASKSDIR > report.json
"""
import json
import os
import subprocess
import sys
import tempfile


def grade(cli, checks, spec):
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
        json.dump(spec, f, ensure_ascii=False)
        path = f.name
    p = subprocess.run([cli, "grade", checks, path], capture_output=True, text=True)
    os.remove(path)
    return json.loads(p.stdout)


def main():
    cli, root = sys.argv[1], sys.argv[2]
    report = []
    for slug in sorted(os.listdir(root)):
        d = os.path.join(root, slug)
        checks = os.path.join(d, "checks.json")
        ref = json.load(open(os.path.join(d, "reference.json")))
        empty = dict(ref, entities=[])
        empty.pop("blocks", None)
        g = grade(cli, checks, empty)
        still = [r["id"] for r in g["results"] if r["passed"]]
        unnoticed = []
        for i, e in enumerate(ref["entities"]):
            m = dict(ref, entities=ref["entities"][:i] + ref["entities"][i + 1:])
            if grade(cli, checks, m)["passed"]:
                unnoticed.append(f"{i}:{e['type']}:{e.get('layer', '')}")
        report.append({"task": slug, "empty_spec_passes": still, "entities": len(ref["entities"]),
                       "removal_not_noticed": unnoticed})
        print(slug, "empty passes:", still, "| unnoticed", len(unnoticed), "/", len(ref["entities"]),
              file=sys.stderr)
    json.dump(report, sys.stdout, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
