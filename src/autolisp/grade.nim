## Grades a built `Program` against a task's checks. It reads the program
## back (`readback`), so it judges what the `.lsp` draws, however the spec
## that produced it was written.
##
## A checks file is `{"tolerance": 0.01, "checks": [CHECK, ...]}`. A CHECK
## selects records by `type` (DXF name: "LINE", "CIRCLE", "ARC",
## "LWPOLYLINE", "TEXT", "MTEXT", "LAYER", "DIMENSION", "HATCH", "TOLERANCE",
## "INSERT") and optional filters, then asserts:
##
##   filters:  layer, radius, closed, text_contains (group 1: also a
##             dimension's override or a frame's codes), name (group 2: a
##             LAYER's name, a HATCH's pattern, an INSERT's block),
##             measures (DIMENSION: the value it shows, before any override)
##   asserts:  count (exact; default "at least one"),
##             centers   every listed point is the centre of a distinct match,
##             vertices  some match has exactly these vertices, in any order,
##             endpoints some LINE match runs between these two points, either way

import std/[json, math, strutils]
import ./[program, dxf, readback]

proc near(a, b, tol: float): bool = abs(a - b) <= tol
proc near(a, b: Pt, tol: float): bool = near(a[0], b[0], tol) and near(a[1], b[1], tol)

proc pt(n: JsonNode): Pt = (n[0].getFloat, n[1].getFloat)

proc measured(r: Record): float =
  ## What a DIMENSION measures: along its rotation, between its points, or
  ## across / out to its circle.
  case int(r.num(gcDimType)) and 0x0f
  of 0:
    let (a, b) = (r.point(gcDimExt1), r.point(gcDimExt2))
    let t = r.num(gcRotation)
    abs((b[0] - a[0]) * cos(t) + (b[1] - a[1]) * sin(t))
  of 1:
    let (a, b) = (r.point(gcDimExt1), r.point(gcDimExt2))
    hypot(b[0] - a[0], b[1] - a[1])
  else:
    let (a, b) = (r.point(gcPoint), r.point(gcDimArcPoint))
    hypot(b[0] - a[0], b[1] - a[1])

proc matches(r: Record, c: JsonNode, tol: float): bool =
  if r.str(gcType) != c["type"].getStr: return false
  if c.hasKey("layer") and r.str(gcLayer, "0") != c["layer"].getStr: return false
  if c.hasKey("name") and r.str(gcName) != c["name"].getStr: return false
  if c.hasKey("radius") and not near(r.num(gcRadius), c["radius"].getFloat, tol): return false
  if c.hasKey("closed") and (int(r.num(gcFlags)) == 1) != c["closed"].getBool: return false
  if c.hasKey("text_contains") and c["text_contains"].getStr notin r.str(gcText): return false
  if c.hasKey("measures") and
     (r.str(gcType) != "DIMENSION" or not near(measured(r), c["measures"].getFloat, tol)):
    return false
  true

proc sameVertices(have: seq[Pt], want: JsonNode, tol: float): bool =
  if have.len != want.len: return false
  var used = newSeq[bool](have.len)
  for w in want:
    var found = false
    for i, h in have:
      if not used[i] and near(h, pt(w), tol):
        used[i] = true
        found = true
        break
    if not found: return false
  true

proc gradeOne(records: seq[Record], c: JsonNode, tol: float): (bool, string) =
  var hits: seq[Record]
  for r in records:
    if matches(r, c, tol): hits.add r
  if c.hasKey("count"):
    if hits.len != c["count"].getInt:
      return (false, "expected " & $c["count"].getInt & " matching " & c["type"].getStr &
                     ", found " & $hits.len)
  elif hits.len == 0:
    return (false, "no matching " & c["type"].getStr)
  if c.hasKey("centers"):
    var used = newSeq[bool](hits.len)
    for w in c["centers"]:
      var found = false
      for i, h in hits:
        if not used[i] and near(h.point(gcPoint), pt(w), tol):
          used[i] = true
          found = true
          break
      if not found: return (false, "no matching " & c["type"].getStr & " centred at " & $w)
  if c.hasKey("vertices"):
    var ok = false
    for h in hits:
      if sameVertices(h.points(gcPoint), c["vertices"], tol): ok = true
    if not ok: return (false, "no matching " & c["type"].getStr & " has vertices " & $c["vertices"])
  if c.hasKey("endpoints"):
    let (a, b) = (pt(c["endpoints"][0]), pt(c["endpoints"][1]))
    var ok = false
    for h in hits:
      let (p, q) = (h.point(gcPoint), h.point(gcPoint2))
      if (near(p, a, tol) and near(q, b, tol)) or (near(p, b, tol) and near(q, a, tol)): ok = true
    if not ok: return (false, "no matching LINE runs between " & $c["endpoints"])
  (true, "")

proc grade*(p: Program, checks: JsonNode): JsonNode =
  ## `{"passed": bool, "score": "k/n", "results": [{id, what, passed, detail?}]}`.
  let tol = checks{"tolerance"}.getFloat(0.01)
  let records = records(p)
  var results = newJArray()
  var passed = 0
  for c in checks["checks"]:
    let (ok, detail) = gradeOne(records, c, tol)
    var r = %*{"id": c{"id"}.getStr, "what": c{"what"}.getStr, "passed": ok}
    if detail.len > 0: r["detail"] = %detail
    results.add r
    if ok: inc passed
  %*{"passed": passed == checks["checks"].len, "score": $passed & "/" & $checks["checks"].len,
     "results": results}
