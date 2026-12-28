## Checks a parsed spec against `model` and collects every problem it finds.
## A spec with no error diagnostics is safe to hand to `buildSpec`: no
## smart constructor will raise on it.

import std/[json, math, options, sets, strutils, editdistance]
import ../[diagnostics, entities, geom, jis]
import ./[model, attach, parts]
export sheetFrom                   # moved to parts; still reachable from here

const rootKeys = ["$schema", "specVersion", "command", "comment", "sheet", "layers", "views",
                  "blocks", "entities"]

type Checker = object
  diags: seq[Diagnostic]

proc err(c: var Checker, path: string, code: DiagCode, message, hint: string) =
  ## Every diagnostic says how to fix it: `hint` is required.
  c.diags.add Diagnostic(severity: sevError, path: path, code: code,
                         message: message, hint: hint)

proc warn(c: var Checker, path: string, code: DiagCode, message, hint: string) =
  c.diags.add Diagnostic(severity: sevWarning, path: path, code: code,
                         message: message, hint: hint)

proc join(path, key: string): string =
  if path.len == 0: key else: path & "." & key

proc at(path: string, i: int): string = path & "[" & $i & "]"

proc jsonKind(n: JsonNode): string =
  case n.kind
  of JNull: "null"
  of JBool: "a boolean"
  of JInt, JFloat: "a number"
  of JString: "a string"
  of JObject: "an object"
  of JArray: "an array"

proc closest(word: string, candidates: openArray[string]): string =
  ## The candidate within edit distance 2 of `word`, if any.
  var best = 3
  for c in candidates:
    let d = editDistance(word.toLowerAscii, c.toLowerAscii)
    if d < best: (best, result) = (d, c)

proc unknownKeys(c: var Checker, path: string, n: JsonNode, allowed: openArray[string]) =
  for key in n.keys:
    if key notin allowed:
      let guess = closest(key, allowed)
      c.err(join(path, key), schemaUnknownField, "unknown field \"" & key & "\"",
            (if guess.len > 0: "did you mean \"" & guess & "\"? " else: "") &
            "allowed fields: " & allowed.join(", "))

proc number(c: var Checker, path: string, n: JsonNode): bool =
  if n.kind notin {JInt, JFloat}:
    c.err(path, schemaType, "expected a number, got " & jsonKind(n),
          "write the number without quotes")
    return false
  if classify(n.getFloat) in {fcNan, fcInf, fcNegInf}:
    c.err(path, valueNotFinite, "the number must be finite", "use a finite number")
    return false
  true

proc point(c: var Checker, path: string, n: JsonNode, dims: Slice[int]) =
  let shape = if dims.b == 2: "[x, y]" else: "[x, y] or [x, y, z]"
  if n.kind != JArray or n.len notin dims:
    c.err(path, schemaType, "expected a point " & shape & ", got " &
          (if n.kind == JArray: "an array of " & $n.len else: jsonKind(n)),
          "write the point as " & shape & " in drawing units")
    return
  for i, v in n.elems: discard c.number(at(path, i), v)

proc checkFields(c: var Checker, path: string, n: JsonNode, fields: openArray[FieldDesc],
                 extraKeys: openArray[string] = [])

proc checkField(c: var Checker, path: string, f: FieldDesc, n: JsonNode) =
  case f.kind
  of fkPoint: c.point(path, n, 2 .. 3)
  of fkPoints2:
    if n.kind != JArray:
      c.err(path, schemaType, "expected an array of [x, y] vertices, got " & jsonKind(n),
            "write the vertices as [[x1, y1], [x2, y2], ...]")
      return
    let least = if f.lo > 0: f.lo else: 2
    if n.len < least:
      c.err(path, geomTooFewVertices, "needs at least " & $least & " points, got " & $n.len,
            "add points" & (if least == 2: ", or use a point entity for a single location" else: ""))
    for i, v in n.elems: c.point(at(path, i), v, 2 .. 2)
  of fkLoops:
    if n.kind != JArray or n.len == 0:
      c.err(path, schemaType, "expected an array of boundaries, got " &
            (if n.kind == JArray: "an empty array" else: jsonKind(n)),
            "write [[[x1, y1], [x2, y2], [x3, y3], ...]]: a list of closed vertex lists")
      return
    for i, loop in n.elems:
      let lp = at(path, i)
      if loop.kind != JArray:
        c.err(lp, schemaType, "expected a boundary (an array of [x, y]), got " & jsonKind(loop),
              "write the boundary as [[x1, y1], [x2, y2], [x3, y3], ...]")
        continue
      let before = c.diags.len
      for j, v in loop.elems: c.point(at(lp, j), v, 2 .. 2)
      if c.diags.len > before: continue
      if loop.len < 3:
        c.err(lp, geomTooFewVertices, "a boundary needs at least three vertices, got " & $loop.len,
              "list every corner of the closed outline")
        continue
      var area = 0.0
      for j in 0 ..< loop.len:
        let (p, q) = (loop[j], loop[(j + 1) mod loop.len])
        area += p[0].getFloat * q[1].getFloat - q[0].getFloat * p[1].getFloat
      if abs(area) <= 1e-9:
        c.err(lp, geomDegenerate, "the boundary encloses no area",
              "the vertices must go round a face, not along one line")
  of fkNumber:
    if not c.number(path, n): return
    let v = n.getFloat
    case f.rule
    of nrAny: discard
    of nrPositive:
      if not (v > 0.0):
        c.err(path, valueNotPositive, f.name & " must be greater than 0, got " & $v,
              "use a positive " & f.name)
    of nrNonNegative:
      if v < 0.0:
        c.err(path, valueNegative, f.name & " must not be negative, got " & $v,
              "use 0 or a positive " & f.name)
  of fkAngle:
    if n.kind != JObject or n.len != 1 or not (n.hasKey("deg") or n.hasKey("rad")):
      c.err(path, angleUnit, "an angle must be {\"deg\": n} or {\"rad\": n}",
            "write the unit explicitly, e.g. {\"deg\": 90}")
      return
    for key, v in n.pairs: discard c.number(join(path, key), v)
  of fkString:
    if n.kind != JString:
      c.err(path, schemaType, "expected a string, got " & jsonKind(n),
            "put the text in double quotes")
  of fkName:
    if n.kind != JString:
      c.err(path, schemaType, "expected a name string, got " & jsonKind(n),
            "put the name in double quotes")
    elif not isValidTableName(n.str):
      c.err(path, nameInvalid, "\"" & n.str & "\" is not a name AutoCAD accepts",
            "use a non-empty name without control characters or any of < > / \\ \" : ; ? * | = , `")
  of fkInt:
    if n.kind != JInt:
      c.err(path, schemaType, "expected an integer, got " &
            (if n.kind == JFloat: "the real " & $n.fnum else: jsonKind(n)),
            "write a whole number without a decimal point, in " & $f.lo & ".." & $f.hi)
    elif n.num notin f.lo .. f.hi:
      c.err(path, valueOutOfRange, f.name & " " & $n.num & " is outside " &
            $f.lo & ".." & $f.hi, "use a value in " & $f.lo & ".." & $f.hi)
  of fkBool:
    if n.kind != JBool:
      c.err(path, schemaType, "expected true or false, got " & jsonKind(n),
            "write true or false without quotes")
  of fkEnum:
    if n.kind != JString or n.str notin f.choices:
      c.err(path, schemaEnum, "expected one of " & f.choices.join(", "),
            if n.kind == JString and closest(n.str, f.choices).len > 0:
              "did you mean \"" & closest(n.str, f.choices) & "\"?"
            else: "write one of the listed values as a string")
  of fkScale:
    if n.kind != JString:
      c.err(path, schemaType, "expected a scale string, got " & jsonKind(n),
            "write the scale as \"1:2\" (drawn:actual)")
    elif parseScale(n.str).isNone:
      c.err(path, valueScale, "\"" & n.str & "\" is not a scale",
            "write drawn:actual with positive integers, one side 1: \"1:2\", \"2:1\"")
    elif n.str notin recommendedScales:
      c.warn(path, jisScaleNotRecommended, n.str & " is not a recommended scale (JIS Z 8314)",
             "prefer one of " & recommendedScales.join(", "))
  of fkLabels:
    if n.kind != JArray or n.len notin 1 .. 3:
      c.err(path, schemaType, "expected 1 to 3 strings, got " &
            (if n.kind == JArray: "an array of " & $n.len else: jsonKind(n)),
            "write the letters as [\"A\"] or [\"A\", \"B\"]")
      return
    for i, v in n.elems:
      if v.kind != JString or v.str.len == 0:
        c.err(at(path, i), schemaType, "expected a non-empty string", "write a letter such as \"A\"")
  of fkObject:
    if n.kind != JObject:
      c.err(path, schemaType, "expected an object, got " & jsonKind(n),
            "write it as {...} with the fields the schema lists")
    else:
      c.checkFields(path, n, f.fields)
  of fkStrings:
    if n.kind != JArray or n.len == 0:
      c.err(path, schemaType, "expected an array of strings, got " &
            (if n.kind == JArray: "an empty array" else: jsonKind(n)),
            "write [\"...\", \"...\"]")
      return
    for i, v in n.elems:
      if v.kind != JString or v.str.len == 0:
        c.err(at(path, i), schemaType, "expected a non-empty string", "write the text in double quotes")
  of fkObjects:
    let least = if f.lo > 0: f.lo else: 1
    if n.kind != JArray:
      c.err(path, schemaType, "expected an array of objects, got " & jsonKind(n),
            "write [{...}, {...}]")
      return
    if n.len < least:
      c.err(path, geomTooFewVertices, "needs at least " & $least & " entries, got " & $n.len,
            "add entries")
    for i, v in n.elems:
      if v.kind != JObject:
        c.err(at(path, i), schemaType, "expected an object, got " & jsonKind(v),
              "write it as {...} with the fields the schema lists")
      else:
        c.checkFields(at(path, i), v, f.fields)

proc checkFields(c: var Checker, path: string, n: JsonNode, fields: openArray[FieldDesc],
                 extraKeys: openArray[string]) =
  var allowed = @extraKeys
  for f in fields: allowed.add f.name
  c.unknownKeys(path, n, allowed)
  for f in fields:
    if n.hasKey(f.name): c.checkField(join(path, f.name), f, n[f.name])
    elif f.required:
      c.err(join(path, f.name), schemaRequired, "missing required field \"" & f.name & "\"",
            f.doc)

proc pointsEqual(a, b: JsonNode): bool =
  ## Both already checked as points; a missing z is 0.
  for i in 0 .. 2:
    let x = if i < a.len: a[i].getFloat else: 0.0
    let y = if i < b.len: b[i].getFloat else: 0.0
    if x != y: return false
  true

proc extent(n: JsonNode, k: float): seq[(float, float)] =
  ## The points that bound a validated entity, for the outside-the-border check.
  proc p(j: JsonNode): (float, float) = (j[0].getFloat, j[1].getFloat)
  if isPart(n["type"].str):
    var fields: seq[string]
    for e in expandEntity(n, k, fields): result.add extent(e, k)
    return
  case n["type"].str
  of "line": @[p(n["from"]), p(n["to"])]
  of "circle", "arc":
    let (x, y) = p(n["center"])
    let r = n["radius"].getFloat
    @[(x - r, y - r), (x + r, y + r)]
  of "polyline":
    var ps: seq[(float, float)]
    for v in n["vertices"]: ps.add p(v)
    ps
  of "dim-linear": @[p(n["from"]), p(n["to"]), p(n["at"])]
  of "dim-angular": @[p(n["center"]), p(n["from"]), p(n["to"]), p(n["at"])]
  of "dim-diameter", "dim-radius":
    let (x, y) = p(n["center"])
    let r = n["radius"].getFloat
    @[(x - r, y - r), (x + r, y + r)]
  of "hatch":
    var ps: seq[(float, float)]
    for loop in n["boundaries"]:
      for v in loop: ps.add p(v)
    ps
  of "gtol":
    var ps = @[p(n["at"])]
    for v in n{"leader"}.getElems: ps.add p(v)
    ps
  else: @[p(n["at"])]

proc segmentHitsBox(a, b: (float, float), box: Box): bool =
  ## Liang-Barsky: does the segment a-b reach into the box?
  var (t0, t1) = (0.0, 1.0)
  let (dx, dy) = (b[0] - a[0], b[1] - a[1])
  for (q, r) in [(-dx, a[0] - box.lo[0]), (dx, box.hi[0] - a[0]),
                 (-dy, a[1] - box.lo[1]), (dy, box.hi[1] - a[1])]:
    if q == 0:
      if r < 0: return false
    else:
      let t = r / q
      if q < 0: t0 = max(t0, t)
      else: t1 = min(t1, t)
      if t0 > t1: return false
  true

proc touches(n: JsonNode, k: float, box: Box): bool =
  ## Whether a validated entity runs into `box` (a little inside its edge).
  proc p(j: JsonNode): (float, float) = (j[0].getFloat, j[1].getFloat)
  let box: Box = ((box.lo[0] + 1e-6, box.lo[1] + 1e-6), (box.hi[0] - 1e-6, box.hi[1] - 1e-6))
  if isPart(n["type"].str):
    var fields: seq[string]
    for e in expandEntity(n, k, fields):
      if touches(e, k, box): return true
    return false
  proc path(vs: seq[(float, float)], closed: bool): bool =
    for i in 0 ..< vs.len - (if closed: 0 else: 1):
      if segmentHitsBox(vs[i], vs[(i + 1) mod vs.len], box): return true
    vs.len == 1 and box.inside(vs[0])
  case n["type"].str
  of "line": path(@[p(n["from"]), p(n["to"])], false)
  of "polyline":
    var vs: seq[(float, float)]
    for v in n["vertices"]: vs.add p(v)
    path(vs, n{"closed"}.getBool)
  of "hatch":
    var hit = false
    for loop in n["boundaries"]:
      var vs: seq[(float, float)]
      for v in loop: vs.add p(v)
      if path(vs, true): hit = true
    hit
  of "arc":
    # Only the arc's own sweep, as a fine polyline: its full circle may reach
    # the box where the arc does not.
    proc angle(j: JsonNode): float =
      if j.hasKey("deg"): degToRad(j["deg"].getFloat) else: j["rad"].getFloat
    let c = p(n["center"])
    let r = n["radius"].getFloat
    let a0 = angle(n["start"])
    var sweep = floorMod(angle(n["end"]) - a0, 2 * PI)
    if sweep <= 1e-12: sweep = 2 * PI
    let steps = max(8, int(ceil(sweep / (PI / 64))))
    var vs: seq[(float, float)]
    for i in 0 .. steps:
      let t = a0 + sweep * float(i) / float(steps)
      vs.add (c[0] + r * cos(t), c[1] + r * sin(t))
    path(vs, false)
  of "circle", "dim-diameter", "dim-radius":
    let (cx, cy) = p(n["center"])
    let r = n["radius"].getFloat
    let (qx, qy) = (clamp(cx, box.lo[0], box.hi[0]), clamp(cy, box.lo[1], box.hi[1]))
    let near = hypot(qx - cx, qy - cy) <= r
    let far = max(hypot(box.lo[0] - cx, box.lo[1] - cy), max(hypot(box.hi[0] - cx, box.lo[1] - cy),
              max(hypot(box.lo[0] - cx, box.hi[1] - cy), hypot(box.hi[0] - cx, box.hi[1] - cy))))
    near and far >= r      # not when the box lies wholly inside the circle
  else:
    for q in extent(n, k):
      if box.inside(q): return true
    false

proc checkJis(c: var Checker, path: string, n: JsonNode, sheet: Sheet,
              reserved: seq[Box] = @[]) =
  ## Warnings for a well-formed entity on a JIS sheet.
  let k = factor(sheet.scale)
  let kind = n["type"].str
  if not isPart(kind) and not n.hasKey("layer"):
    c.warn(path, jisNoLayer, "the entity has no layer, so it lands on the current layer",
           "put it on a standard layer: OUTLINE for outlines, THIN, HIDDEN, CENTER or PHANTOM")
  if n.hasKey("layer") and n["layer"].str != "THIN" and
     (kind.startsWith("dim-") or kind in ["hatch", "gtol"]):
    c.warn(join(path, "layer"), jisLayerUse,
           (case kind
            of "hatch": "hatching"
            of "gtol": "a tolerance frame"
            else: "a dimension") & " belongs on a thin line, not on " &
           n["layer"].str, "put it on the THIN layer")
  if kind in ["text", "mtext"]:
    let paper = n["height"].getFloat / k
    if not isJisTextHeight(paper):
      var best = textHeights[0]
      for h in textHeights:
        if abs(h - paper) < abs(best - paper): best = h
      c.warn(join(path, "height"), jisTextHeight,
             "text height " & $n["height"].getFloat & " is " & $paper &
             " mm on paper, not a JIS lettering height",
             "use " & $(best * k) & " (" & $best & " mm on paper at " & $sheet.scale &
             "); heights are 2.5, 3.5, 5, 7, 10, 14, 20 mm on paper")
  let (lo, hi) = interior(sheet)
  for (x, y) in extent(n, k):
    if x < lo.x or x > hi.x or y < lo.y or y > hi.y:
      c.warn(path, jisOutsideFrame, "the entity reaches outside the sheet border",
             "keep x within " & $lo.x & ".." & $hi.x & " and y within " & $lo.y & ".." & $hi.y &
             ", or choose a larger sheet or a smaller scale")
      break
  for b in reserved:
    if touches(n, k, b):
      c.warn(path, jisOverlapsTitle, "the entity runs into the title block or the notes " &
             "the sheet writes above it",
             "keep it out of x " & $b.lo[0] & ".." & $b.hi[0] & ", y " & $b.lo[1] & ".." &
             $b.hi[1] & ": move the part, or move the sheet's `center`")
      break

type Scope = object
  ## What an entity may refer to, and where it sits.
  layers, blocks: HashSet[string]
  sheet: Option[Sheet]           ## set for top-level entities on a JIS sheet
  reserved: seq[Box]             ## the title block and the notes the sheet writes
  types: seq[string]             ## the entity types allowed here
  standard: bool                 ## the sheet's standard layers exist

proc measured(n: JsonNode): float =
  ## How far a well-formed dim-linear measures.
  let (a, b) = (n["from"], n["to"])
  let (dx, dy) = (b[0].getFloat - a[0].getFloat, b[1].getFloat - a[1].getFloat)
  case n["direction"].str
  of "horizontal": abs(dx)
  of "vertical": abs(dy)
  else: sqrt(dx * dx + dy * dy)

proc checkEntity(c: var Checker, path: string, n: JsonNode, scope: Scope) =
  if n.kind != JObject:
    c.err(path, schemaType, "expected an entity object, got " & jsonKind(n),
          "write the entity as {\"type\": ..., ...}")
    return
  let types = scope.types
  if not n.hasKey("type") or n["type"].kind != JString:
    c.err(join(path, "type"), schemaRequired, "every entity needs a \"type\" string",
          "one of " & types.join(", "))
    return
  let idx = entityDesc(n["type"].str)
  if idx >= 0 and n["type"].str notin types:
    c.err(join(path, "type"), blockUnsupportedEntity,
          "a block cannot hold a \"" & n["type"].str & "\" entity",
          "inside a block use one of " & types.join(", ") &
          "; put dimensions and inserts in the top-level `entities`")
    return
  if idx < 0:
    let guess = closest(n["type"].str, types)
    c.err(join(path, "type"), schemaEnum, "unknown entity type \"" & n["type"].str & "\"",
          (if guess.len > 0: "did you mean \"" & guess & "\"? " else: "") &
          "one of " & types.join(", "))
    return
  let desc = entityDescs[idx]
  if desc.needsSheet and scope.sheet.isNone:
    c.err(join(path, "type"), partNeedsSheet,
          "a \"" & desc.typeName & "\" is sized for a JIS sheet, and the spec has no `sheet`",
          "add \"sheet\": {\"size\": \"A3\"} (with the scale you draw at)")
    return
  let errorsBefore = c.diags.len
  c.checkFields(path, n, (if desc.part: desc.fields else: commonFields & desc.fields), ["type"])
  let fieldsOk = c.diags.len == errorsBefore
  if n.hasKey("layer") and n["layer"].kind == JString:
    let layer = n["layer"].str
    if layer != "0" and layer notin scope.layers and isValidTableName(layer):
      c.err(join(path, "layer"), refUnknownLayer, "layer \"" & layer & "\" is not declared",
            "add {\"name\": \"" & layer & "\"} to `layers`, or draw on layer \"0\"" &
            (if scope.standard: ", or use a standard layer (OUTLINE, THIN, HIDDEN, CENTER, PHANTOM)" else: ""))
  if not fieldsOk: return
  for q in partProblems(n):
    if q.warning: c.warn(join(path, q.field), q.code, q.message, q.hint)
    else: c.err(join(path, q.field), q.code, q.message, q.hint)
  if c.diags[errorsBefore .. ^1].hasErrors: return
  case n["type"].str
  of "line":
    if pointsEqual(n["from"], n["to"]):
      c.err(join(path, "to"), geomDegenerate, "a line needs two distinct points",
            "move `to` away from `from`, or use a point entity")
  of "dim-linear":
    if measured(n) <= 1e-9:
      c.err(join(path, "to"), geomDegenerate,
            "`from` and `to` are 0 apart " & (if n["direction"].str == "aligned": "" else:
            "in the " & n["direction"].str & " direction"),
            "measure two different points, or pick the direction they differ in")
  of "insert":
    let b = n["block"].str
    if b notin scope.blocks:
      c.warn(join(path, "block"), refUnknownBlock, "block \"" & b & "\" is not defined in `blocks`",
             "define it in `blocks`, unless the drawing that runs the command already has it")
  else: discard
  if scope.sheet.isSome: c.checkJis(path, n, scope.sheet.get, scope.reserved)

proc checkViews(c: var Checker, spec: JsonNode, ex: Expanded) =
  ## Warnings for views of a valid spec: the projection lines them up, and
  ## a section view shows its cut faces.
  let k = scaleFactor(spec)
  let views = spec["views"]
  let first = spec{"sheet"}{"projection"}.getStr == "first"
  type Range = object
    lo, hi: (float, float)
    empty: bool
  proc members(v: JsonNode, outlines = false): seq[JsonNode] =
    ## The expanded entities inside the view; with `outlines` only the part's
    ## outlines and hidden lines, not a cutting line's thick ends.
    let b = viewBox(v)
    for i, e in ex.spec["entities"].elems:
      if outlines:
        if e{"layer"}.getStr notin ["OUTLINE", "HIDDEN"]: continue
        let o = ex.origin[i]
        if o.index < 0 or spec["entities"][o.index]["type"].str == "section-line": continue
      var all = true
      for q in extent(e, k):
        if not b.inside(q): all = false
      if all: result.add e
  proc outlineRange(v: JsonNode): Range =
    result.empty = true
    for e in members(v, outlines = true):
      for q in extent(e, k):
        if result.empty: result = Range(lo: q, hi: q)
        else:
          result.lo = (min(result.lo[0], q[0]), min(result.lo[1], q[1]))
          result.hi = (max(result.hi[0], q[0]), max(result.hi[1], q[1]))
  proc find(name: string): JsonNode =
    for v in views:
      if v["name"].str == name: return v
  const tol = 0.01
  for i, v in views.elems:
    let path = at("views", i)
    let kind = v["kind"].str
    if v.hasKey("projectedFrom") and kind in ["top", "bottom", "left", "right", "rear"]:
      let base = find(v["projectedFrom"].str)
      let (bb, vb) = (viewBox(base), viewBox(v))
      let (bc, vc) = (((bb.lo[0] + bb.hi[0]) / 2, (bb.lo[1] + bb.hi[1]) / 2),
                      ((vb.lo[0] + vb.hi[0]) / 2, (vb.lo[1] + vb.hi[1]) / 2))
      let projName = if first: "first angle" else: "third angle"
      # Where the view goes: +1 above / right of the base view, -1 below / left.
      let want = case kind
                 of "top", "right": (if first: -1.0 else: 1.0)
                 of "bottom", "left": (if first: 1.0 else: -1.0)
                 else: 0.0
      let vertical = kind in ["top", "bottom"]
      let offset = if vertical: vc[1] - bc[1] else: vc[0] - bc[0]
      if want != 0 and offset * want <= 0:
        c.warn(join(path, "box"), jisViewProjection,
               "in " & projName & " projection the " & kind & " view goes " &
               (if vertical: (if want > 0: "above" else: "below")
                else: (if want > 0: "to the right of" else: "to the left of")) &
               " the " & base["name"].str & " view",
               "move the view, or set the sheet's `projection`" &
               (if first: "" else: " to \"first\" if the drawing uses first angle"))
      else:
        let (r1, r2) = (outlineRange(base), outlineRange(v))
        if not r1.empty and not r2.empty:
          let axis = if vertical: 0 else: 1
          let (a1, a2) = if axis == 0: ((r1.lo[0], r1.hi[0]), (r2.lo[0], r2.hi[0]))
                         else: ((r1.lo[1], r1.hi[1]), (r2.lo[1], r2.hi[1]))
          if abs(a1[0] - a2[0]) > tol or abs(a1[1] - a2[1]) > tol:
            let xy = if axis == 0: "x" else: "y"
            c.warn(path, jisViewProjection,
                   "the " & kind & " view's outlines span " & xy & " " & $a2[0] & ".." & $a2[1] &
                   ", the " & base["name"].str & " view's " & $a1[0] & ".." & $a1[1] &
                   ": a projected view lines up with the view it is projected from",
                   "draw the " & kind & " view's edges at the same " & xy &
                   " as the matching edges of the " & base["name"].str & " view")
    if kind == "section" or v.hasKey("section"):
      let typ = v{"section"}{"type"}.getStr("full")
      let es = members(v)
      var hidden, hatched = false
      for e in es:
        if e{"layer"}.getStr == "HIDDEN": hidden = true
        if e["type"].str == "hatch": hatched = true
      if not hatched:
        c.warn(path, jisViewSection, "the section view has no hatching",
               "hatch the cut faces with a `hatch` on THIN")
      if hidden and typ in ["full", "half"]:
        c.warn(path, jisViewSection, "a " & typ & " section usually leaves out hidden lines",
               "remove the hidden lines unless they are needed to read the part")
      if typ == "partial":
        var broken = false
        let b = viewBox(v)
        for e in spec["entities"]:
          if e{"type"}.getStr == "break-line":
            let (a, z) = ((e["from"][0].getFloat, e["from"][1].getFloat),
                          (e["to"][0].getFloat, e["to"][1].getFloat))
            if b.inside(a) and b.inside(z): broken = true
        if not broken:
          c.warn(path, jisViewSection, "a partial section is bounded by a break line",
                 "add a `break-line` round the cut part")

proc isCommandName*(s: string): bool =
  ## A letter, then letters, digits, `_` or `-`: what `specSchema` allows.
  s.len > 0 and s[0] in Letters and s.allCharsInSet(Letters + Digits + {'_', '-'})

proc validateSpec*(spec: JsonNode): seq[Diagnostic] =
  ## Every problem with `spec`, in document order. No error means `buildSpec`
  ## will succeed.
  var c: Checker
  if spec.kind != JObject:
    c.err("", schemaType, "a spec must be a JSON object, got " & jsonKind(spec),
          "wrap the spec in {...}; see `autolispc schema`")
    return c.diags
  c.unknownKeys("", spec, rootKeys)

  if not spec.hasKey("specVersion"):
    c.err("specVersion", schemaRequired, "missing required field \"specVersion\"",
          "add \"specVersion\": " & $currentSpecVersion)
  elif spec["specVersion"].kind != JInt or spec["specVersion"].num != currentSpecVersion:
    c.err("specVersion", specUnsupported, "unsupported specVersion " & $spec["specVersion"],
          "this tool reads specVersion " & $currentSpecVersion)

  if not spec.hasKey("command"):
    c.err("command", schemaRequired, "missing required field \"command\"",
          "the AutoCAD command that draws the spec, e.g. \"PARTDRAW\"")
  elif spec["command"].kind != JString:
    c.err("command", schemaType, "expected a string, got " & jsonKind(spec["command"]),
          "write the command name in double quotes, e.g. \"PARTDRAW\"")
  elif not isCommandName(spec["command"].str):
    c.err("command", nameInvalid, "\"" & spec["command"].str & "\" cannot be an AutoCAD command name",
          "use letters, digits, - and _ only, starting with a letter")

  if spec.hasKey("comment") and spec["comment"].kind != JString:
    c.err("comment", schemaType, "expected a string, got " & jsonKind(spec["comment"]),
          "write the comment as one string, or leave it out")

  var sheet: Option[Sheet]
  var layers, blocks: HashSet[string]
  if spec.hasKey("sheet"):
    let before = c.diags.len
    c.checkField("sheet", FieldDesc(name: "sheet", kind: fkObject, fields: sheetDesc.fields), spec["sheet"])
    if not c.diags[before .. ^1].hasErrors:
      sheet = some(sheetFrom(spec["sheet"]))
      for l in standardLayers: layers.incl l.name

  if spec.hasKey("layers"):
    let ls = spec["layers"]
    if ls.kind != JArray:
      c.err("layers", schemaType, "expected an array of layers, got " & jsonKind(ls),
            "write [{\"name\": \"...\"}, ...]")
    else:
      for i, l in ls.elems:
        let path = at("layers", i)
        if l.kind != JObject:
          c.err(path, schemaType, "expected a layer object, got " & jsonKind(l),
                "write the layer as {\"name\": \"...\", \"color\": 7}")
          continue
        c.checkFields(path, l, layerDesc.fields)
        if l.hasKey("name") and l["name"].kind == JString:
          if sheet.isSome and isStandardLayer(l["name"].str):
            c.err(join(path, "name"), refDuplicateLayer,
                  "layer \"" & l["name"].str & "\" is a standard layer the sheet already provides",
                  "remove it from `layers`, or give your layer another name")
          elif l["name"].str in layers:
            c.err(join(path, "name"), refDuplicateLayer,
                  "layer \"" & l["name"].str & "\" is declared twice", "remove one of them")
          layers.incl l["name"].str

  if sheet.isSome: layers.incl specialLayer.name   # created when used, unless declared
  var reserved: seq[Box]
  if sheet.isSome: discard sheetNotes(spec["sheet"], reserved)

  if spec.hasKey("blocks"):
    let bs = spec["blocks"]
    if bs.kind != JArray:
      c.err("blocks", schemaType, "expected an array of blocks, got " & jsonKind(bs),
            "write [{\"name\": \"...\", \"entities\": [...]}, ...]")
    else:
      let inner = Scope(layers: layers, types: @blockEntityTypes,
                        standard: sheet.isSome)
      for i, b in bs.elems:
        let path = at("blocks", i)
        if b.kind != JObject:
          c.err(path, schemaType, "expected a block object, got " & jsonKind(b),
                "write the block as {\"name\": \"...\", \"entities\": [...]}")
          continue
        c.checkFields(path, b, blockDesc.fields, ["entities"])
        if b.hasKey("name") and b["name"].kind == JString:
          if b["name"].str in blocks:
            c.err(join(path, "name"), refDuplicateBlock,
                  "block \"" & b["name"].str & "\" is defined twice", "remove one of them")
          blocks.incl b["name"].str
        let es = b{"entities"}
        if es.isNil or es.kind != JArray or es.len == 0:
          c.err(join(path, "entities"), schemaRequired, "a block needs a non-empty \"entities\" array",
                "list what the block draws, in block coordinates")
        else:
          for j, e in es.elems: c.checkEntity(at(join(path, "entities"), j), e, inner)

  var viewNames: seq[string]
  if spec.hasKey("views"):
    let vs = spec["views"]
    if vs.kind != JArray:
      c.err("views", schemaType, "expected an array of views, got " & jsonKind(vs),
            "write [{\"name\": \"front\", \"kind\": \"front\", \"box\": [[x0, y0], [x1, y1]]}, ...]")
    else:
      for i, v in vs.elems:
        let path = at("views", i)
        if v.kind != JObject:
          c.err(path, schemaType, "expected a view object, got " & jsonKind(v),
                "write the view as {\"name\": ..., \"kind\": ..., \"box\": ...}")
          continue
        let before = c.diags.len
        c.checkFields(path, v, viewDesc.fields)
        let wellFormed = not c.diags[before .. ^1].hasErrors
        # Keep the name even when another field is wrong, so the views that
        # refer to it are not also reported as naming an unknown view.
        let name = v{"name"}.getStr
        if name.len > 0:
          if name in viewNames:
            c.err(join(path, "name"), refDuplicateView, "view \"" & name & "\" is defined twice",
                  "give each view its own name")
          viewNames.add name
        if not wellFormed: continue
        if v["box"].len != 2:
          c.err(join(path, "box"), geomTooFewVertices, "a box is two opposite corners",
                "write [[x0, y0], [x1, y1]]")
        else:
          let b = viewBox(v)
          if b.hi[0] - b.lo[0] <= 1e-9 or b.hi[1] - b.lo[1] <= 1e-9:
            c.err(join(path, "box"), geomDegenerate, "the box has no area",
                  "give two opposite corners that differ in x and in y")
        if v.hasKey("detail") and v["detail"]["letter"].str.len == 0:
          c.err(join(path, "detail.letter"), valueEmpty, "the detail needs a letter", "e.g. \"B\"")
      for i, v in vs.elems:
        if v.kind != JObject: continue
        for (f, name) in [("projectedFrom", v{"projectedFrom"}.getStr),
                          ("detail.of", v{"detail"}{"of"}.getStr)]:
          if name.len > 0 and (name notin viewNames or name == v{"name"}.getStr):
            c.err(join(at("views", i), f), refUnknownView,
                  "\"" & name & "\" is not the name of another view",
                  "use one of " & viewNames.join(", "))

  if not spec.hasKey("entities"):
    c.err("entities", schemaRequired, "missing required field \"entities\"",
          "an array of entities to draw")
  elif spec["entities"].kind != JArray:
    c.err("entities", schemaType, "expected an array of entities, got " &
          jsonKind(spec["entities"]), "write [{\"type\": \"line\", ...}, ...]")
  else:
    let top = Scope(layers: layers, blocks: blocks, sheet: sheet, types: entityTypeNames(),
                    standard: sheet.isSome, reserved: reserved)
    for i, e in spec["entities"].elems:
      c.checkEntity(at("entities", i), e, top)
  if not c.diags.hasErrors:
    let ex = expandParts(spec)
    if spec.hasKey("views"): c.checkViews(spec, ex)
    for a in dimAttachments(ex.spec):
      let o = ex.origin[a.index]
      if o.index < 0: continue
      for f0 in a.loose:
        var f = f0
        for (x, y) in o.rename:
          if x == f0: f = y
        let base = at("entities", o.index)
        let path = join(if o.field.len > 0: join(base, o.field) else: base, f)
        if f == "center":
          c.warn(path, dimUnattached,
                 "the spec draws no circle or arc with this centre and radius, so the " &
                 "dimension will not follow the geometry",
                 "give the centre and radius of a circle or arc the spec draws, at the top " &
                 "level or in an inserted block")
        else:
          c.warn(path, dimUnattached,
                 "no line end, polyline vertex, arc end or circle centre the spec draws is " &
                 "here, so the dimension will not follow the geometry",
                 "measure from a corner or centre of the drawn part, with exactly its coordinates")
  # A point two dimensions of a series share is reported once.
  var seen: seq[(string, DiagCode)]
  var kept: seq[Diagnostic]
  for d in c.diags:
    if d.code == dimUnattached:
      if (d.path, d.code) in seen: continue
      seen.add (d.path, d.code)
    kept.add d
  kept

proc parseSpec*(text: string, diags: var seq[Diagnostic]): JsonNode =
  ## Parses JSON text; a syntax error becomes a `json.syntax` diagnostic and
  ## the result is nil.
  try:
    result = parseJson(text)
  except JsonParsingError as e:
    diags.add Diagnostic(severity: sevError, path: "", code: jsonSyntax,
                         message: e.msg, hint: "the spec must be one valid JSON object")
