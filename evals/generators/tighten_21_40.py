"""Adds to tasks 21-40 the checks the gap list asks for (6-1, 6-4):
a check that validate reports no warning, and a `segment` check for each
line the mutation test found unchecked (mostly centre lines).

python3 tighten_21_40.py TASKS_DIR MUTATION_REPORT
"""
import json, os, sys

tasks, report = sys.argv[1], json.load(open(sys.argv[2]))
names = {"CENTER": "中心線", "OUTLINE": "外形線", "HIDDEN": "かくれ線", "THIN": "細線", "PHANTOM": "想像線"}
for row in report:
    d = os.path.join(tasks, row["task"])
    spec = json.load(open(os.path.join(d, "reference.json")))
    checks = json.load(open(os.path.join(d, "checks.json")))
    ids = {c["id"] for c in checks["checks"]}
    added = []
    for miss in row["removal_not_noticed"]:
        idx, kind, layer = miss.split(":")
        e = spec["entities"][int(idx)]
        if kind != "line" or e["type"] != "line":
            continue
        cid = f"line-{idx}"
        if cid in ids:
            continue
        added.append({"id": cid, "what": f"{names.get(layer, layer)} {e['from']}–{e['to']}",
                      "type": "LINE|LWPOLYLINE", "layer": layer, "segment": [e["from"], e["to"]]})
    if "no-warnings" not in ids:
        added.append({"id": "no-warnings", "what": "検証の警告が 0 件", "type": "WARNING", "count": 0})
    checks["checks"] += added
    with open(os.path.join(d, "checks.json"), "w") as f:
        f.write('{"tolerance": %s, "checks": [\n' % json.dumps(checks.get("tolerance", 0.01)))
        f.write(",\n".join("  " + json.dumps(c, ensure_ascii=False) for c in checks["checks"]))
        f.write("]}\n")
    print(row["task"], "+", len(added))
