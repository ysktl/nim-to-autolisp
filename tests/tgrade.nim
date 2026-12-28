import std/[json, os, strutils, unittest]
import autolisp
import autolisp/grade

proc gradeFile(checks, spec: string): JsonNode =
  let s = parseJson(spec)
  grade(buildSpec(s), parseFile(checks), validateSpec(s), validated = true)

suite "eval tasks":
  test "there are fifty tasks, each with a prompt, checks and a reference":
    var n = 0
    for dir in walkDirs("evals/tasks/*"):
      inc n
      for f in ["prompt.md", "checks.json", "reference.json"]:
        checkpoint dir / f
        check fileExists(dir / f)
    check n == 50

  test "every reference spec passes every check of its task":
    for dir in walkDirs("evals/tasks/*"):
      let g = gradeFile(dir / "checks.json", readFile(dir / "reference.json"))
      checkpoint dir & ": " & $g
      check g["passed"].getBool

  test "moving one hole fails exactly the hole check":
    let dir = "evals/tasks/01-base-plate"
    let broken = readFile(dir / "reference.json").replace("[40, 20], \"radius\": 4.5",
                                                          "[40, 21], \"radius\": 4.5")
    let g = gradeFile(dir / "checks.json", broken)
    check not g["passed"].getBool
    var failed: seq[string]
    for r in g["results"]:
      if not r["passed"].getBool: failed.add r["id"].getStr
    check failed == @["holes"]

suite "grade checks":
  let spec = """{"specVersion": 1, "command": "T", "layers": [{"name": "A"}], "entities": [
    {"type": "line", "layer": "A", "from": [0, 0], "to": [10, 0]},
    {"type": "polyline", "closed": true, "vertices": [[0, 0], [1, 0], [1, 1]]}]}"""
  proc one(check: JsonNode): bool =
    grade(buildSpec(parseJson(spec)), %*{"checks": [check]})["passed"].getBool

  test "endpoints match in either direction":
    check one(%*{"type": "LINE", "endpoints": [[10, 0], [0, 0]]})
    check not one(%*{"type": "LINE", "endpoints": [[0, 0], [9, 0]]})

  test "vertices match in any order but not with a missing or extra vertex":
    check one(%*{"type": "LWPOLYLINE", "vertices": [[1, 1], [0, 0], [1, 0]]})
    check not one(%*{"type": "LWPOLYLINE", "vertices": [[0, 0], [1, 0]]})

  test "count is exact and filters narrow the match":
    check one(%*{"type": "LINE", "layer": "A", "count": 1})
    check not one(%*{"type": "LINE", "layer": "B"})
    check one(%*{"type": "LAYER", "name": "A"})
    check not one(%*{"type": "LWPOLYLINE", "closed": false})

  test "measures reads what a dimension shows, whatever its kind":
    let dims = """{"specVersion": 1, "command": "T", "entities": [
      {"type": "dim-linear", "from": [0, 0], "to": [30, 40], "at": [0, 50], "direction": "horizontal"},
      {"type": "dim-linear", "from": [0, 0], "to": [30, 40], "at": [-5, 5], "direction": "aligned"},
      {"type": "dim-diameter", "center": [0, 0], "radius": 6, "text": "M12"},
      {"type": "dim-radius", "center": [0, 0], "radius": 6}]}"""
    proc has(c: JsonNode): bool = grade(buildSpec(parseJson(dims)), %*{"checks": [c]})["passed"].getBool
    check has(%*{"type": "DIMENSION", "measures": 30})
    check has(%*{"type": "DIMENSION", "measures": 50})
    check has(%*{"type": "DIMENSION", "measures": 12, "text_contains": "M12"})
    check has(%*{"type": "DIMENSION", "measures": 6})
    check not has(%*{"type": "DIMENSION", "measures": 40})
    check not has(%*{"type": "LINE", "measures": 30})
