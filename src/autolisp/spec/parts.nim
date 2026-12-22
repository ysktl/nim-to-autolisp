## JIS parts and symbols, expanded into the spec's own entities: a `hole`
## becomes circles, centre lines and a callout dimension; a `surface` becomes
## lines and text. Everything after expansion (building, preview, attaching
## dimensions, grading) sees only ordinary entities, so a part needs no code
## of its own there.
##
## Sizes on paper (text, arrows, symbols) are multiplied by the sheet's scale
## factor, which is why a part needs a `sheet`. The tables are in `jisparts`.

import std/[algorithm, json, math, options, strutils, unicode]
import ../[jis, jisparts]
import ./model

type
  Problem* = object
    ## Something wrong with a part that the field table cannot say.
    field*, code*, message*, hint*: string
    warning*: bool
  Origin* = object
    index*: int                  ## the entity in the original `entities`
    field*: string               ## the field that made it ("callout", "leader"), or ""
  Expanded* = object
    spec*: JsonNode              ## the spec with every part replaced by its entities
    origin*: seq[Origin]         ## one per entity of `spec`
  Frame = object
    ## Local coordinates: v points along `dir` (out of the surface), u is v
    ## turned a quarter clockwise.
    o: (float, float)
    dir: float

const textHeight = 3.5           ## mm on paper: notes and symbols

proc r6(x: float): float = round(x * 1e6) / 1e6

proc p(x, y: float): JsonNode = %*[r6(x), r6(y)]
proc p(q: (float, float)): JsonNode = p(q[0], q[1])
proc xy(n: JsonNode): (float, float) = (n[0].getFloat, n[1].getFloat)
proc deg(r: float): JsonNode = %*{"deg": r6(radToDeg(r))}

proc radians(n: JsonNode): float =
  if n.hasKey("deg"): degToRad(n["deg"].getFloat) else: n["rad"].getFloat

proc world(f: Frame, u, v: float): (float, float) =
  let (c, s) = (cos(f.dir), sin(f.dir))
  (f.o[0] + u * s + v * c, f.o[1] - u * c + v * s)

proc line(a, b: (float, float), layer: string): JsonNode =
  %*{"type": "line", "layer": layer, "from": p(a), "to": p(b)}

proc circle(c: (float, float), r: float, layer: string): JsonNode =
  %*{"type": "circle", "layer": layer, "center": p(c), "radius": r6(r)}

proc arc(c: (float, float), r, start, stop: float, layer: string): JsonNode =
  %*{"type": "arc", "layer": layer, "center": p(c), "radius": r6(r),
     "start": deg(start), "end": deg(stop)}

proc polyline(vs: openArray[(float, float)], closed: bool, layer: string): JsonNode =
  var a = newJArray()
  for v in vs: a.add p(v)
  %*{"type": "polyline", "layer": layer, "vertices": a, "closed": closed}

proc fill(vs: openArray[(float, float)]): JsonNode =
  var a = newJArray()
  for v in vs: a.add p(v)
  %*{"type": "hatch", "layer": "THIN", "pattern": "SOLID", "boundaries": [a]}

proc polygon(c: (float, float), r: float, sides = 16): seq[(float, float)] =
  for i in 0 ..< sides:
    let t = 2 * PI * float(i) / float(sides)
    result.add (c[0] + r * cos(t), c[1] + r * sin(t))

proc textWidth(s: string, h: float): float =
  ## MS Gothic is monospaced: half-width characters are h/2 wide, others h.
  for r in s.runes: result += (if int32(r) < 0x80: h / 2 else: h)

proc centreLines(c: (float, float), reach: float, dir = PI / 2): seq[JsonNode] =
  let f = Frame(o: c, dir: dir)
  @[line(f.world(-reach, 0), f.world(reach, 0), "CENTER"),
    line(f.world(0, -reach), f.world(0, reach), "CENTER")]

proc sub(n: JsonNode, obj, key: string, desc: ItemDesc): JsonNode =
  ## `n[obj][key]`, or that nested field's default from the table.
  if n[obj].hasKey(key): return n[obj][key]
  for f in desc.fields:
    if f.name == obj:
      for g in f.fields:
        if g.name == key: return parseJson(g.default)
  raise newException(KeyError, obj & "." & key & " has no default")

# --- leader ------------------------------------------------------------------

proc leaderEntities(pts: seq[(float, float)], arrow, text: string, k: float): seq[JsonNode] =
  ## `pts[0]` is the tip on the feature.
  result.add polyline(pts, false, "THIN")
  let (tip, next) = (pts[0], pts[1])
  let length = hypot(tip[0] - next[0], tip[1] - next[1])
  let u = ((tip[0] - next[0]) / length, (tip[1] - next[1]) / length)
  case arrow
  of "filled":
    let l = dimArrowSize * k
    let base = (tip[0] - u[0] * l, tip[1] - u[1] * l)
    let w = (-u[1] * l / 6, u[0] * l / 6)
    result.add fill([tip, (base[0] + w[0], base[1] + w[1]), (base[0] - w[0], base[1] - w[1])])
  of "dot":
    result.add fill(polygon(tip, 0.5 * k))
  else: discard
  if text.len > 0:
    let (last, before) = (pts[^1], pts[^2])
    let right = last[0] >= before[0]
    let gap = (if right: 1.0 else: -1.0) * k
    result.add %*{"type": "mtext", "layer": "THIN", "text": text,
                  "at": p(last[0] + gap, last[1]), "height": r6(textHeight * k),
                  "attachment": if right: "middle-left" else: "middle-right"}

proc points(n: JsonNode): seq[(float, float)] =
  for v in n: result.add xy(v)

# --- hole --------------------------------------------------------------------

type HoleSize = object
  drill: float                   ## the circle the callout measures: drill, or thread major
  minor: float                   ## thread minor diameter, 0 if not tapped
  cbore, cboreDepth, csink: float

proc holeSize(n: JsonNode): HoleSize =
  if n.hasKey("thread"):
    let t = metricThread(n["thread"].str).get
    result = HoleSize(drill: t.major, minor: t.minor)
  elif n.hasKey("bolt"):
    let b = boltHole(n["bolt"].str).get
    result.drill = b.clearance
    if n.hasKey("counterbore"):
      result.cbore = n["counterbore"]{"dia"}.getFloat(b.cboreDia)
      result.cboreDepth = n["counterbore"]{"depth"}.getFloat(b.cboreDepth)
  else:
    result.drill = n["dia"].getFloat
    if n.hasKey("counterbore"):
      result.cbore = n["counterbore"]["dia"].getFloat
      result.cboreDepth = n["counterbore"]["depth"].getFloat
  if n.hasKey("countersink"): result.csink = n["countersink"]["dia"].getFloat

proc calloutText(n: JsonNode, s: HoleSize, count: int): string =
  ## The JIS hole note [to verify against JIS B 0001]: 4×⌀9キリ, ⌀14深ザグリ深さ8.6.
  result = if count > 1: $count & "×" else: ""
  if n.hasKey("thread"): result.add n["thread"].str
  else: result.add "<>キリ"
  if n.hasKey("depth"): result.add "深さ" & short(n["depth"].getFloat)
  if s.cbore > 0: result.add " %%c" & short(s.cbore) & "深ザグリ深さ" & short(s.cboreDepth)
  if s.csink > 0: result.add " %%c" & short(s.csink) & "皿ザグリ"

proc holeEntities(n: JsonNode, k: float): seq[JsonNode] =
  ## The circles, the centre lines, then the callout dimension if asked for.
  let d = entityDescs[entityDesc("hole")]
  let c = xy(n["center"])
  let s = holeSize(n)
  if s.minor > 0:
    result.add circle(c, s.minor / 2, "OUTLINE")
    result.add arc(c, s.drill / 2, PI / 2, 0.0, "THIN")   # 3/4 circle, open top right
  else:
    result.add circle(c, s.drill / 2, "OUTLINE")
  if s.cbore > 0: result.add circle(c, s.cbore / 2, "OUTLINE")
  if s.csink > 0: result.add circle(c, s.csink / 2, "OUTLINE")
  if field(n, d, "centerLines").getBool:
    let reach = max([s.drill, s.cbore, s.csink]) / 2 + centreLineOverrun * k
    result.add centreLines(c, reach)
  if n.hasKey("callout"):
    let count = sub(n, "callout", "count", d).getInt
    result.add %*{"type": "dim-diameter", "layer": "THIN", "center": p(c),
                  "radius": r6(s.drill / 2), "angle": sub(n, "callout", "angle", d),
                  "text": calloutText(n, s, count)}

# --- thread, keyway ------------------------------------------------------------

proc threadEntities(n: JsonNode): seq[JsonNode] =
  let t = metricThread(n["size"].str).get
  let (a, b) = (xy(n["from"]), xy(n["to"]))
  let f = Frame(o: a, dir: arctan2(b[1] - a[1], b[0] - a[0]))
  let length = hypot(b[0] - a[0], b[1] - a[1])
  let (r1, r) = (t.minor / 2, t.major / 2)
  @[line(f.world(-r1, 0), f.world(-r1, length), "THIN"),
    line(f.world(r1, 0), f.world(r1, length), "THIN"),
    line(f.world(-r, length), f.world(r, length), "OUTLINE")]

proc keywayEntities(n: JsonNode, k: float): seq[JsonNode] =
  let d = entityDescs[entityDesc("keyway")]
  let c = xy(n["center"])
  let dia = n["dia"].getFloat
  let key = keyFor(dia).get
  let shaft = n["on"].str == "shaft"
  let dir = radians(field(n, d, "angle"))
  let f = Frame(o: c, dir: dir)
  let (r, w) = (dia / 2, key.width / 2)
  let yc = sqrt(r * r - w * w)
  let bottom = if shaft: r - key.shaftDepth else: r + key.hubDepth
  # Local angle φ of the frame is world angle φ + dir - 90°.
  let turn = dir - PI / 2
  let (a0, a1) = (arctan2(yc, -w), arctan2(yc, w) + 2 * PI)
  result.add arc(c, r, a0 + turn, a1 + turn, "OUTLINE")
  let notch = [f.world(-w, yc), f.world(-w, bottom), f.world(w, bottom), f.world(w, yc)]
  result.add polyline(notch, false, "OUTLINE")
  if shaft and field(n, d, "hatch").getBool:
    var loop: seq[(float, float)]
    const steps = 48
    for i in 0 .. steps:
      let t = a0 + (a1 - a0) * float(i) / float(steps) + turn
      loop.add (c[0] + r * cos(t), c[1] + r * sin(t))
    loop.add notch[2]
    loop.add notch[1]
    var a = newJArray()
    for v in loop: a.add p(v)
    result.add %*{"type": "hatch", "layer": "THIN", "boundaries": [a]}
  if field(n, d, "centerLines").getBool:
    result.add centreLines(c, max(r, bottom) + centreLineOverrun * k, dir)

# --- surface, datum ------------------------------------------------------------

proc surfaceEntities(n: JsonNode, k: float): seq[JsonNode] =
  let d = entityDescs[entityDesc("surface")]
  let f = Frame(o: xy(n["at"]), dir: radians(field(n, d, "angle")))
  let h = textHeight * k
  let (h1, h2) = (surfaceShortLeg * h, surfaceLongLeg * h)
  let t = tan(PI / 6)
  result.add polyline([f.world(-h1 * t, h1), f.world(0, 0), f.world(h2 * t, h2)], false, "THIN")
  case field(n, d, "process").str
  of "removal": result.add line(f.world(-h1 * t, h1), f.world(h1 * t, h1), "THIN")
  of "no-removal": result.add circle(f.world(0, 2 * h1 / 3), h1 / 3, "THIN")
  else: discard
  let value = n{"value"}.getStr
  if value.len > 0:
    let x0 = (h2 - 0.3 * h) * t + 0.3 * h
    result.add line(f.world(h2 * t, h2), f.world(x0 + textWidth(value, h) + 0.3 * h, h2), "THIN")
    result.add %*{"type": "text", "layer": "THIN", "text": value,
                  "at": p(f.world(x0, h2 - 1.3 * h)), "height": r6(h),
                  "rotation": deg(f.dir - PI / 2)}

proc datumEntities(n: JsonNode, k: float): seq[JsonNode] =
  let d = entityDescs[entityDesc("datum")]
  let f = Frame(o: xy(n["at"]), dir: radians(field(n, d, "angle")))
  let h = textHeight * k
  let s = datumTriangle * h
  let apex = s * sqrt(3.0) / 2
  let tri = [f.world(-s / 2, 0), f.world(s / 2, 0), f.world(0, apex)]
  result.add fill(tri)
  result.add polyline(tri, true, "THIN")
  let (y0, side) = (apex + datumStem * h, datumFrame * h)
  result.add line(f.world(0, apex), f.world(0, y0), "THIN")
  result.add polyline([f.world(-side / 2, y0), f.world(side / 2, y0),
                       f.world(side / 2, y0 + side), f.world(-side / 2, y0 + side)], true, "THIN")
  result.add %*{"type": "mtext", "layer": "THIN", "text": n["letter"].str,
                "at": p(f.world(0, y0 + side / 2)), "height": r6(h),
                "attachment": "middle-center"}

# --- expansion -------------------------------------------------------------------

proc scaleFactor*(spec: JsonNode): float =
  ## The scale factor of a valid spec's sheet, or 1 without one.
  if not spec.hasKey("sheet"): return 1.0
  factor(parseScale(field(spec["sheet"], sheetDesc, "scale").str).get)

proc expandEntity*(n: JsonNode, k: float, fields: var seq[string]): seq[JsonNode] =
  ## The entities a valid entity becomes at scale factor `k`, and for each the
  ## field of `n` that made it ("" for the part itself). A non-part is itself,
  ## except that a `gtol`'s `leader` becomes its own entities.
  case n["type"].str
  of "hole":
    result = holeEntities(n, k)
    for i in 0 ..< result.len:
      fields.add(if n.hasKey("callout") and i == result.high: "callout" else: "")
    return
  of "thread": result = threadEntities(n)
  of "keyway": result = keywayEntities(n, k)
  of "surface": result = surfaceEntities(n, k)
  of "datum": result = datumEntities(n, k)
  of "leader":
    let d = entityDescs[entityDesc("leader")]
    result = leaderEntities(points(n["points"]), field(n, d, "arrow").str, n{"text"}.getStr, k)
  of "gtol":
    var frame = n.copy
    if frame.hasKey("leader"): frame.delete("leader")
    fields.add ""
    result.add frame
    if n.hasKey("leader"):
      var pts = xy(n["at"]) & points(n["leader"])
      pts.reverse
      for e in leaderEntities(pts, "filled", "", k):
        result.add e
        fields.add "leader"
    return
  else: result = @[n]
  for _ in result: fields.add ""

proc expandParts*(spec: JsonNode): Expanded =
  ## `spec` (valid) with every part expanded, and where each entity came from.
  let k = scaleFactor(spec)
  result.spec = spec.copy
  var entities = newJArray()
  for i, n in spec["entities"].elems:
    var fields: seq[string]
    for e in expandEntity(n, k, fields): entities.add e
    for f in fields: result.origin.add Origin(index: i, field: f)
  result.spec["entities"] = entities

# --- checks --------------------------------------------------------------------

proc problem(field, code, message, hint: string, warning = false): Problem =
  Problem(field: field, code: code, message: message, hint: hint, warning: warning)

proc isFitClass(s: string): bool =
  ## One or two letters, then a grade of one or two digits: H7, g6, js6.
  var i = 0
  while i < s.len and s[i] in Letters: inc i
  i in 1 .. 2 and s.len - i in 1 .. 2 and s[i .. ^1].allCharsInSet(Digits)

proc toleranceProblems(t: JsonNode): seq[Problem] =
  let forms = ord(t.hasKey("upper") or t.hasKey("lower")) + ord(t.hasKey("plusMinus")) +
              ord(t.hasKey("fit"))
  if forms != 1:
    result.add problem("tolerance", "tolerance.form",
      "give exactly one kind of tolerance", "write {\"upper\": 0.1, \"lower\": 0}, " &
      "or {\"plusMinus\": 0.05}, or {\"fit\": \"H7\"}")
  elif t.hasKey("upper") != t.hasKey("lower"):
    result.add problem("tolerance", "schema.required", "`upper` and `lower` go together",
      "give both deviations; write 0 for the one that is zero")
  elif t.hasKey("upper") and t["upper"].getFloat < t["lower"].getFloat:
    result.add problem("tolerance.lower", "value.out_of_range",
      "the lower deviation is above the upper one", "swap them: `upper` is the larger")
  elif t.hasKey("fit") and not isFitClass(t["fit"].str):
    result.add problem("tolerance.fit", "value.fit",
      "\"" & t["fit"].str & "\" is not a fit class", "write a letter and a grade: \"H7\", \"g6\", \"js6\"")

proc toleranceText*(n: JsonNode): string =
  ## A dimension's text override with its tolerance written after the value.
  let base = n{"text"}.getStr
  let t = n{"tolerance"}
  if t.isNil: return base
  let value = if base.len == 0: "<>" else: base
  if t.hasKey("fit"): value & t["fit"].str
  elif t.hasKey("plusMinus"): value & "%%p" & short(t["plusMinus"].getFloat)
  else: value & "{\\H0.7x;\\S" & signed(t["upper"].getFloat) & "^" &
              signed(t["lower"].getFloat) & ";}"

proc holeProblems(n: JsonNode): seq[Problem] =
  let given = ord(n.hasKey("dia")) + ord(n.hasKey("bolt")) + ord(n.hasKey("thread"))
  if given != 1:
    return @[problem("dia", "part.size", "give exactly one of `dia`, `bolt` and `thread`",
      "`dia` for a drilled hole, `bolt: \"M8\"` for a clearance hole, `thread: \"M8\"` " &
      "for a tapped hole")]
  if n.hasKey("thread") and (n.hasKey("counterbore") or n.hasKey("countersink")):
    return @[problem("thread", "part.invalid", "a tapped hole has no counterbore or countersink",
      "remove `counterbore` / `countersink`, or use `bolt` for a clearance hole")]
  if n.hasKey("counterbore") and n.hasKey("countersink"):
    return @[problem("countersink", "part.invalid", "a hole has a counterbore or a countersink, not both",
      "remove one of them")]
  if n.hasKey("dia") and n.hasKey("counterbore"):
    for f in ["dia", "depth"]:
      if not n["counterbore"].hasKey(f):
        result.add problem("counterbore." & f, "schema.required",
          "with `dia`, the counterbore needs its " & f,
          "give it, or use `bolt` to take the cap-screw sizes from the JIS table")
    if result.len > 0: return
  let s = holeSize(n)
  if s.cbore > 0 and s.cbore <= s.drill:
    result.add problem("counterbore.dia", "geom.out_of_range",
      "the counterbore (⌀" & short(s.cbore) & ") is not larger than the hole (⌀" & short(s.drill) & ")",
      "make the counterbore diameter larger than the hole")
  if s.csink > 0 and s.csink <= s.drill:
    result.add problem("countersink.dia", "geom.out_of_range",
      "the countersink (⌀" & short(s.csink) & ") is not larger than the hole (⌀" & short(s.drill) & ")",
      "make the countersink diameter larger than the hole")

proc partProblems*(n: JsonNode): seq[Problem] =
  ## Problems with an entity whose fields are each well formed.
  let kind = n["type"].str
  case kind
  of "dim-linear", "dim-diameter", "dim-radius":
    if n.hasKey("tolerance"): result = toleranceProblems(n["tolerance"])
  of "hole": result = holeProblems(n)
  of "keyway":
    let dia = n["dia"].getFloat
    if keyFor(dia).isNone:
      result.add problem("dia", "part.out_of_range",
        "no JIS B 1301 key for a shaft of ⌀" & short(dia),
        "the table covers shafts over 6 up to 130 mm")
    if n["on"].str == "hub" and n{"hatch"}.getBool:
      result.add problem("hatch", "part.invalid", "only a shaft section is hatched here",
        "remove `hatch`, and hatch the hub with a `hatch` entity")
  of "thread":
    if xy(n["from"]) == xy(n["to"]):
      result.add problem("to", "geom.degenerate", "the thread has no length",
        "`to` is where the full thread ends, away from `from` along the axis")
  of "leader":
    let pts = points(n["points"])
    if pts[0] == pts[1]:
      result.add problem("points", "geom.degenerate", "the first two points coincide",
        "the leader's first segment gives the arrow its direction")
  of "datum":
    if n["letter"].str.len == 0:
      result.add problem("letter", "value.empty", "the datum needs a letter", "e.g. \"A\"")
  of "gtol":
    let s = gtolSymbol(n["symbol"].str).get
    let datums = n.hasKey("datums")
    if s.datum and not datums:
      result.add problem("datums", "jis.gtol_datum", s.name & " is measured from a datum",
        "add the datum letters, e.g. \"datums\": [\"A\"], and a `datum` symbol on that feature",
        warning = true)
    elif s.name in ["straightness", "flatness", "circularity", "cylindricity"] and datums:
      result.add problem("datums", "jis.gtol_datum", s.name & " is a form tolerance and takes no datum",
        "remove `datums`", warning = true)
    if n.hasKey("leader"):
      let pts = xy(n["at"]) & points(n["leader"])
      if pts[^1] == pts[^2]:
        result.add problem("leader", "geom.degenerate", "the last two leader points coincide",
          "the last segment gives the arrow its direction")
  else: discard
