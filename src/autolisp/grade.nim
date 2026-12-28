## Grades a built `Program` against a task's checks. It reads the program
## back (`readback`), so it judges what the `.lsp` draws, however the spec
## that produced it was written.
##
## A checks file is `{"tolerance": 0.01, "checks": [CHECK, ...]}`. A CHECK
## selects records by `type` (DXF name: "LINE", "CIRCLE", "ARC",
## "LWPOLYLINE", "TEXT", "MTEXT", "LAYER", "DIMENSION", "HATCH", "TOLERANCE",
## "INSERT"; several joined by |, e.g. "LINE|LWPOLYLINE") and optional
## filters, then asserts:
##
##   filters:  layer, radius, closed, text_contains (group 1: also a
##             dimension's override or a frame's codes), name (group 2: a
##             LAYER's name, a HATCH's pattern, an INSERT's block),
##             measures (DIMENSION: the value it shows, before any override
##             of the text; an angle in degrees; a scaled view's length
##             factor applied), height (TEXT, MTEXT: on paper, in mm, by
##             the JIS dimension style's scale), lineweight (1/100 mm, the
##             layer's when the entity says ByLayer)
##   asserts:  count (exact; default "at least one"),
##             centers   every listed point is the centre of a distinct match,
##             vertices  some match has exactly these vertices, in any order,
##             endpoints some LINE match runs between these two points, either way,
##             segment   some LINE match runs between these two points, or some
##                       LWPOLYLINE match has them as neighbouring vertices
##
## The type "WARNING" selects the validator's warnings instead, filtered by
## `code`: {"type": "WARNING", "count": 0} passes only when `validate`
## reported none. It needs the diagnostics, so `grade` is given them.

import std/[json, math, strutils, tables]
import ./[program, dxf, readback, diagnostics, entities]

proc near(a, b, tol: float): bool = abs(a - b) <= tol
proc near(a, b: Pt, tol: float): bool = near(a[0], b[0], tol) and near(a[1], b[1], tol)

proc pt(n: JsonNode): Pt = (n[0].getFloat, n[1].getFloat)

proc angleOf(a, b: Pt): float = arctan2(b[1] - a[1], b[0] - a[0])

proc measured*(r: Record): float =
  ## What a DIMENSION measures: along its rotation, between its points,
  ## across / out to its circle, or the angle in degrees at its vertex on
  ## the side of its arc; times a length factor override (DIMLFAC).
  let lfac = r.override(dimOverrideLfac)
  let k = if lfac == lfac: lfac else: 1.0
  case int(r.num(gcDimType)) and 0x0f
  of 0:
    let (a, b) = (r.point(gcDimExt1), r.point(gcDimExt2))
    let t = r.num(gcRotation)
    abs((b[0] - a[0]) * cos(t) + (b[1] - a[1]) * sin(t)) * k
  of 1:
    let (a, b) = (r.point(gcDimExt1), r.point(gcDimExt2))
    hypot(b[0] - a[0], b[1] - a[1]) * k
  of 5:
    let v = r.point(gcDimArcPoint)
    let (a1, a2, at) = (angleOf(v, r.point(gcDimExt1)), angleOf(v, r.point(gcDimExt2)),
                        angleOf(v, r.point(gcPoint)))
    let sweep = floorMod(a2 - a1, 2 * PI)
    let inside = floorMod(at - a1, 2 * PI) <= sweep
    radToDeg(if inside: sweep else: 2 * PI - sweep)
  else:
    let (a, b) = (r.point(gcPoint), r.point(gcDimArcPoint))
    hypot(b[0] - a[0], b[1] - a[1]) * k

type Context = object
  paper: float                     ## model units per paper mm (the JIS DIMSCALE), or 1
  layerWeight: Table[string, float]

proc typeMatches(kind, want: string): bool = kind in want.split('|')

proc matches(r: Record, c: JsonNode, tol: float, ctx: Context): bool =
  if not typeMatches(r.str(gcType), c["type"].getStr): return false
  if c.hasKey("height") and not near(r.num(gcTextHeight) / ctx.paper, c["height"].getFloat, tol):
    return false
  if c.hasKey("lineweight"):
    var lw = r.num(gcLineweight, -1.0)
    if lw < 0: lw = ctx.layerWeight.getOrDefault(r.str(gcLayer, "0"), -3.0)
    if not near(lw, c["lineweight"].getFloat, 0.5): return false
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

proc gradeOne(records: seq[Record], c: JsonNode, tol: float, ctx: Context): (bool, string) =
  var hits: seq[Record]
  for r in records:
    if matches(r, c, tol, ctx): hits.add r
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
  if c.hasKey("segment"):
    let (a, b) = (pt(c["segment"][0]), pt(c["segment"][1]))
    proc same(p, q: Pt): bool =
      (near(p, a, tol) and near(q, b, tol)) or (near(p, b, tol) and near(q, a, tol))
    var ok = false
    for h in hits:
      case h.str(gcType)
      of "LINE": ok = ok or same(h.point(gcPoint), h.point(gcPoint2))
      of "LWPOLYLINE":
        let vs = h.points(gcPoint)
        let closed = int(h.num(gcFlags)) == 1
        for i in 0 ..< vs.len - (if closed: 0 else: 1):
          ok = ok or same(vs[i], vs[(i + 1) mod vs.len])
      else: discard
    if not ok: return (false, "no matching line or polyline edge runs between " & $c["segment"])
  (true, "")

proc gradeWarnings(c: JsonNode, diags: seq[Diagnostic], known: bool): (bool, string) =
  if not known: return (false, "the validator's warnings are not known here: grade the spec")
  var n = 0
  for d in diags:
    if d.severity == sevWarning and (not c.hasKey("code") or $d.code == c["code"].getStr): inc n
  if c.hasKey("count"):
    if n != c["count"].getInt:
      return (false, "expected " & $c["count"].getInt & " warnings" &
                     (if c.hasKey("code"): " " & c["code"].getStr else: "") & ", found " & $n)
  elif n == 0: return (false, "no matching warning")
  (true, "")

proc grade*(p: Program, checks: JsonNode, diags: seq[Diagnostic] = @[],
            validated = false): JsonNode =
  ## `{"passed": bool, "score": "k/n", "results": [{id, what, passed, detail?}]}`.
  ## `diags` are what `validateSpec` reported for the spec that built `p`
  ## (`validated` says they are known), for the "WARNING" checks.
  let tol = checks{"tolerance"}.getFloat(0.01)
  let records = records(p)
  var ctx = Context(paper: 1.0)
  for r in records:
    if r.str(gcType) == "DIMSTYLE" and r.str(gcName) == "JIS": ctx.paper = r.num(40, 1.0)
    if r.str(gcType) == "LAYER": ctx.layerWeight[r.str(gcName)] = r.num(gcLineweight, -3.0)
  var results = newJArray()
  var passed = 0
  for c in checks["checks"]:
    let (ok, detail) =
      if c["type"].getStr == "WARNING": gradeWarnings(c, diags, validated)
      else: gradeOne(records, c, tol, ctx)
    var r = %*{"id": c{"id"}.getStr, "what": c{"what"}.getStr, "passed": ok}
    if detail.len > 0: r["detail"] = %detail
    results.add r
    if ok: inc passed
  %*{"passed": passed == checks["checks"].len, "score": $passed & "/" & $checks["checks"].len,
     "results": results}
