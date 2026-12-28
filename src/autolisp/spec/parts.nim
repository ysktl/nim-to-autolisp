## JIS parts and symbols, expanded into the spec's own entities: a `hole`
## becomes circles, centre lines and a callout dimension; a `surface` becomes
## lines and text. Everything after expansion (building, preview, attaching
## dimensions, grading) sees only ordinary entities, so a part needs no code
## of its own there.
##
## Sizes on paper (text, arrows, symbols) are multiplied by the sheet's scale
## factor, which is why a part needs a `sheet`. The tables are in `jisparts`.

import std/[algorithm, json, math, options, strutils, unicode]
import ../[diagnostics, geom, jis, jisparts]
import ./model

type
  Problem* = object
    ## Something wrong with a part that the field table cannot say.
    field*, message*, hint*: string
    code*: DiagCode
    warning*: bool
  Origin* = object
    index*: int                  ## the entity in the original `entities`; -1 for one the
                                 ## sheet or a view adds
    field*: string               ## the field that made it ("callout", "leader"), or ""
    rename*: seq[(string, string)] ## a dimension's field and the part's field it came from:
                                 ## ("from", "points[2]") for a dim-chain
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
    let count = n["callout"]{"count"}.getInt(1)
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

# --- added parts: patterns, chamfers, dimension series, lines, side views -------

proc unit(a, b: (float, float)): (float, float) =
  let l = hypot(b[0] - a[0], b[1] - a[1])
  ((b[0] - a[0]) / l, (b[1] - a[1]) / l)

proc plus(a: (float, float), d: (float, float), t: float): (float, float) =
  (a[0] + d[0] * t, a[1] + d[1] * t)

proc patternCenters*(n: JsonNode): seq[(float, float)] =
  ## The centres of a hole with a valid `pattern`, the hole's own first.
  let c = xy(n["center"])
  let pat = n["pattern"]
  let count = pat["count"].getInt
  if pat["type"].str == "polar":
    let o = xy(pat["center"])
    let step = if pat.hasKey("step"): radians(pat["step"]) else: 2 * PI / float(count)
    let (dx, dy) = (c[0] - o[0], c[1] - o[1])
    for i in 0 ..< count:
      let t = step * float(i)
      result.add (o[0] + dx * cos(t) - dy * sin(t), o[1] + dx * sin(t) + dy * cos(t))
  else:
    let d = xy(pat["offset"])
    for i in 0 ..< count: result.add (c[0] + d[0] * float(i), c[1] + d[1] * float(i))

proc patternEntities(n: JsonNode, k: float, fields: var seq[string]): seq[JsonNode] =
  ## Each copy as a hole of its own; the first keeps the callout, which covers them all.
  let centers = patternCenters(n)
  for i, c in centers:
    var one = n.copy
    one.delete("pattern")
    one["center"] = p(c)
    if one.hasKey("callout"):
      if i > 0: one.delete("callout")
      elif not one["callout"].hasKey("count"): one["callout"]["count"] = %centers.len
    let es = holeEntities(one, k)
    for j, e in es:
      result.add e
      fields.add(if one.hasKey("callout") and j == es.high: "callout" else: "")
  let pat = n["pattern"]
  if pat["type"].str == "polar" and pat{"pitchCircle"}.getBool:
    let (o, c) = (xy(pat["center"]), xy(n["center"]))
    result.add circle(o, hypot(c[0] - o[0], c[1] - o[1]), "CENTER")
    fields.add "pattern"

proc chamferPoints(n: JsonNode): ((float, float), (float, float)) =
  ## Where a valid chamfer meets its two edges.
  let c = xy(n["corner"])
  let e = points(n["edges"])
  let s = n["size"].getFloat
  (plus(c, unit(c, e[0]), s), plus(c, unit(c, e[1]), s))

proc chamferEntities(n: JsonNode, k: float, fields: var seq[string]): seq[JsonNode] =
  let d = entityDescs[entityDesc("chamfer")]
  let (a, b) = chamferPoints(n)
  if field(n, d, "draw").getBool:
    result.add line(a, b, "OUTLINE")
    fields.add ""
  if n.hasKey("callout"):
    let count = sub(n, "callout", "count", d).getInt
    let text = (if count > 1: $count & "×" else: "") & "C" & short(n["size"].getFloat)
    let mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
    for e in leaderEntities(@[mid, xy(n["callout"]["at"])], "filled", text, k):
      result.add e
      fields.add "callout"

proc dimSeriesEntities(n: JsonNode, k: float,
                       renames: var seq[seq[(string, string)]]): seq[JsonNode] =
  ## dim-chain and dim-baseline as dim-linear entities on THIN.
  let pts = points(n["points"])
  let at = xy(n["at"])
  let dir = n["direction"].str
  proc dim(a, b, at: (float, float)): JsonNode =
    %*{"type": "dim-linear", "layer": "THIN", "from": p(a), "to": p(b), "at": p(at),
       "direction": dir}
  if n["type"].str == "dim-chain":
    for i in 0 ..< pts.high:
      result.add dim(pts[i], pts[i + 1], at)
      renames.add @[("from", "points[" & $i & "]"), ("to", "points[" & $(i + 1) & "]")]
  else:
    let p0 = pts[0]
    var away: (float, float)
    case dir
    of "horizontal": away = (0.0, (if at[1] >= p0[1]: 1.0 else: -1.0))
    of "vertical": away = ((if at[0] >= p0[0]: 1.0 else: -1.0), 0.0)
    else:
      let u = unit(p0, pts[^1])
      let perp = (-u[1], u[0])
      let side = (at[0] - p0[0]) * perp[0] + (at[1] - p0[1]) * perp[1]
      away = if side >= 0: perp else: (-perp[0], -perp[1])
    let spacing = dimBaselineSpacing * k
    for i in 1 .. pts.high:
      result.add dim(p0, pts[i], plus(at, away, spacing * float(i - 1)))
      renames.add @[("from", "points[0]"), ("to", "points[" & $i & "]")]

const
  sectionEnd = 5.0               ## [choice] mm on paper of thick line at each end of a cutting line
  sectionBend = 2.5              ## [choice] mm on paper each side of a bend
  sectionArrow = 7.0             ## [choice] mm on paper: length of a view arrow
  labelHeight = 5.0              ## [choice] mm on paper: section letters and view names

proc sectionLineEntities(n: JsonNode, k: float): seq[JsonNode] =
  let pts = points(n["points"])
  let view = radians(n["view"])
  let vd = (cos(view), sin(view))
  let letter = n["letter"].str
  result.add polyline(pts, false, "CENTER")
  proc seg(a, b: (float, float), length: float): JsonNode =
    let l = min(length, hypot(b[0] - a[0], b[1] - a[1]))
    line(a, plus(a, unit(a, b), l), "OUTLINE")
  result.add seg(pts[0], pts[1], sectionEnd * k)
  result.add seg(pts[^1], pts[^2], sectionEnd * k)
  for i in 1 ..< pts.high:
    result.add seg(pts[i], pts[i - 1], sectionBend * k)
    result.add seg(pts[i], pts[i + 1], sectionBend * k)
  for (e, inner) in [(pts[0], pts[1]), (pts[^1], pts[^2])]:
    let tip = plus(e, vd, sectionArrow * k)
    for x in leaderEntities(@[tip, e], "filled", "", k): result.add x
    let outward = unit(inner, e)
    let at = plus(plus(e, vd, sectionArrow * k / 2), outward, 0.7 * labelHeight * k)
    result.add %*{"type": "mtext", "layer": "THIN", "text": letter, "at": p(at),
                  "height": r6(labelHeight * k), "attachment": "middle-center"}
  if n.hasKey("label"):
    result.add %*{"type": "mtext", "layer": "THIN", "text": letter & "-" & letter,
                  "at": n["label"], "height": r6(labelHeight * k),
                  "attachment": "bottom-center"}

proc breakLineEntities(n: JsonNode, k: float): seq[JsonNode] =
  let d = entityDescs[entityDesc("break-line")]
  let (a, b) = (xy(n["from"]), xy(n["to"]))
  let u = unit(a, b)
  let perp = (-u[1], u[0])
  let length = hypot(b[0] - a[0], b[1] - a[1])
  var vs: seq[(float, float)]
  if field(n, d, "style").str == "zigzag":
    let amp = 2.5 * k
    vs = @[a, plus(a, u, 0.42 * length), plus(plus(a, u, 0.47 * length), perp, amp),
           plus(plus(a, u, 0.53 * length), perp, -amp), plus(a, u, 0.58 * length), b]
  else:
    const steps = 16
    let amp = 1.5 * k
    for i in 0 .. steps:
      let t = float(i) / float(steps)
      vs.add plus(plus(a, u, t * length), perp, amp * sin(3 * PI * t))
  @[polyline(vs, false, "THIN")]

proc slotEntities(n: JsonNode, k: float): seq[JsonNode] =
  let d = entityDescs[entityDesc("slot")]
  let dir = radians(field(n, d, "angle"))
  let f = Frame(o: xy(n["center"]), dir: dir)
  let (half, r) = (n["length"].getFloat / 2, n["width"].getFloat / 2)
  result.add line(f.world(-r, -half), f.world(-r, half), "OUTLINE")
  result.add line(f.world(r, -half), f.world(r, half), "OUTLINE")
  result.add arc(f.world(0, half), r, dir - PI / 2, dir + PI / 2, "OUTLINE")
  result.add arc(f.world(0, -half), r, dir + PI / 2, dir + 3 * PI / 2, "OUTLINE")
  if field(n, d, "centerLines").getBool:
    let o = centreLineOverrun * k
    result.add line(f.world(0, -(half + r + o)), f.world(0, half + r + o), "CENTER")
    for v in [-half, half]:
      result.add line(f.world(-(r + o), v), f.world(r + o, v), "CENTER")

proc holeSideEntities(n: JsonNode, k: float): seq[JsonNode] =
  let d = entityDescs[entityDesc("hole-side")]
  let f = Frame(o: xy(n["from"]), dir: radians(n["dir"]))
  let section = field(n, d, "section").getBool
  let through = field(n, d, "through").getBool
  let (thick, thin) = if section: ("OUTLINE", "THIN") else: ("HIDDEN", "HIDDEN")
  let depth = n["depth"].getFloat
  let point = tan(PI / 6)          # a 120° drill point is r × tan 30° long
  template sides(r, v0, v1: float, layer: string) =
    result.add line(f.world(-(r), v0), f.world(-(r), v1), layer)
    result.add line(f.world(r, v0), f.world(r, v1), layer)
  var bottom: float                # where the hole ends on the axis
  if n.hasKey("thread"):
    let t = metricThread(n["thread"].str).get
    let (r1, r2) = (t.minor / 2, t.major / 2)
    let drill = if through: depth else: n{"drillDepth"}.getFloat(depth + 3 * t.pitch)
    sides(r1, 0, drill, thick)
    sides(r2, 0, depth, thin)
    bottom = drill
    if not through:
      result.add line(f.world(-r2, depth), f.world(r2, depth), thick)
      result.add polyline([f.world(-r1, drill), f.world(0, drill + r1 * point),
                           f.world(r1, drill)], false, thick)
      bottom = drill + r1 * point
  else:
    let s = holeSize(n)
    let r = s.drill / 2
    var start = 0.0
    if s.cbore > 0:
      let rc = s.cbore / 2
      start = s.cboreDepth
      sides(rc, 0, start, thick)
      result.add line(f.world(-rc, start), f.world(-r, start), thick)
      result.add line(f.world(rc, start), f.world(r, start), thick)
    sides(r, start, depth, thick)
    bottom = depth
    if not through:
      result.add polyline([f.world(-r, depth), f.world(0, depth + r * point),
                           f.world(r, depth)], false, thick)
      bottom = depth + r * point
  if field(n, d, "centerLine").getBool:
    let o = centreLineOverrun * k
    result.add line(f.world(0, -o), f.world(0, bottom + o), "CENTER")

proc keyseatToward(n: JsonNode): float =
  let (a, b) = (xy(n["from"]), xy(n["to"]))
  if n.hasKey("toward"): radians(n["toward"])
  else: arctan2(b[1] - a[1], b[0] - a[0]) + PI / 2

proc keyseatSideEntities(n: JsonNode): seq[JsonNode] =
  let (a, b) = (xy(n["from"]), xy(n["to"]))
  let dia = n["dia"].getFloat
  let key = keyFor(dia).get
  let length = hypot(b[0] - a[0], b[1] - a[1])
  let dir = arctan2(b[1] - a[1], b[0] - a[0])
  if n["view"].str == "plan":
    let f = Frame(o: a, dir: dir)
    let w = key.width / 2
    result.add line(f.world(-w, w), f.world(-w, length - w), "OUTLINE")
    result.add line(f.world(w, w), f.world(w, length - w), "OUTLINE")
    result.add arc(f.world(0, length - w), w, dir - PI / 2, dir + PI / 2, "OUTLINE")
    result.add arc(f.world(0, w), w, dir + PI / 2, dir + 3 * PI / 2, "OUTLINE")
  else:
    let t = keyseatToward(n)
    let td = (cos(t), sin(t))
    let (r, bottom) = (dia / 2, dia / 2 - key.shaftDepth)
    result.add line(plus(a, td, bottom), plus(b, td, bottom), "OUTLINE")
    result.add line(plus(a, td, bottom), plus(a, td, r), "OUTLINE")
    result.add line(plus(b, td, bottom), plus(b, td, r), "OUTLINE")

type Tangent = object
  a, b: (float, float)             ## where the line leaves circle i and meets circle i + 1
  angle: float                     ## direction from each centre to its tangent point

proc tangents*(cs: seq[((float, float), float)]): seq[Tangent] =
  ## The outer tangent from each circle to the next, the outside on the right.
  for i in 0 ..< cs.len:
    let (c1, r1) = cs[i]
    let (c2, r2) = cs[(i + 1) mod cs.len]
    let u = unit(c1, c2)
    let dist = hypot(c2[0] - c1[0], c2[1] - c1[1])
    let cosPhi = (r1 - r2) / dist
    let sinPhi = sqrt(max(0.0, 1 - cosPhi * cosPhi))
    let nrm = (u[0] * cosPhi + u[1] * sinPhi, u[1] * cosPhi - u[0] * sinPhi)
    result.add Tangent(a: plus(c1, nrm, r1), b: plus(c2, nrm, r2),
                       angle: arctan2(nrm[1], nrm[0]))

proc outlineCircles(n: JsonNode): seq[((float, float), float)] =
  for c in n["circles"]: result.add (xy(c["center"]), c["radius"].getFloat)

proc outlineEntities(n: JsonNode): seq[JsonNode] =
  let d = entityDescs[entityDesc("outline")]
  let layer = field(n, d, "layer").str
  let cs = outlineCircles(n)
  let ts = tangents(cs)
  for i, (c, r) in cs:
    let (tin, tout) = (ts[(i + cs.len - 1) mod cs.len], ts[i])
    if r > 0 and abs(floorMod(tout.angle - tin.angle, 2 * PI)) > 1e-9:
      result.add arc(c, r, tin.angle, tout.angle, layer)
  for t in ts: result.add line(t.a, t.b, layer)

proc datumTargetEntities(n: JsonNode, k: float): seq[JsonNode] =
  let h = textHeight * k
  let at = xy(n["at"])
  let c = xy(n["label"])
  let x = 0.6 * h
  result.add line((at[0] - x, at[1] - x), (at[0] + x, at[1] + x), "THIN")
  result.add line((at[0] - x, at[1] + x), (at[0] + x, at[1] - x), "THIN")
  let r = 1.6 * h                  # [choice] radius of the target's circle
  result.add circle(c, r, "THIN")
  result.add line((c[0] - r, c[1]), (c[0] + r, c[1]), "THIN")
  result.add line(plus(c, unit(c, at), r), at, "THIN")
  if n.hasKey("size"):
    result.add %*{"type": "mtext", "layer": "THIN", "text": n["size"].str,
                  "at": p(c[0], c[1] + r / 2), "height": r6(0.7 * h), "attachment": "middle-center"}
  result.add %*{"type": "mtext", "layer": "THIN", "text": n["letter"].str,
                "at": p(c[0], c[1] - r / 2), "height": r6(0.7 * h), "attachment": "middle-center"}

# --- sheet notes and views --------------------------------------------------------

proc sheetFrom*(n: JsonNode): Sheet =
  ## The `Sheet` of a validated `sheet` object, defaults applied.
  let center = field(n, sheetDesc, "center")
  let t = n{"title"}
  newSheet(parseEnum[SheetSize](n["size"].str),
           parseScale(field(n, sheetDesc, "scale").str).get,
           parseEnum[Orientation](field(n, sheetDesc, "orientation").str),
           pt(center[0].getFloat, center[1].getFloat),
           TitleBlock(name: t{"name"}.getStr, number: t{"number"}.getStr,
                      material: t{"material"}.getStr, drawnBy: t{"drawnBy"}.getStr,
                      date: t{"date"}.getStr),
           n{"projection"}.getStr)

type Box* = tuple[lo, hi: (float, float)]

proc sheetNotes*(sheetNode: JsonNode, reserved: var seq[Box]): seq[JsonNode] =
  ## The sheet's surface texture, general tolerance and notes, stacked above
  ## the title block, and its revision table at the top right; `reserved`
  ## gets the title block and the area these take.
  let s = sheetFrom(sheetNode)
  let k = factor(s.scale)
  let (w, h) = paperSize(s)
  let m = borderMargin[s.size]
  let x0 = w - m - titleWidth
  proc at(x, y: float): (float, float) =
    let q = s.paperPoint(x, y)
    (q.x, q.y)
  proc text(t: string, x, y, height: float, layer = "THIN"): JsonNode =
    %*{"type": "text", "layer": layer, "text": t, "at": p(at(x, y)), "height": r6(height * k)}
  var y = m + 2 * titleRowHeight + titleNameRowHeight + 2.0
  let surf = sheetNode{"surface"}
  if not surf.isNil:
    var x = x0 + 2.0
    template symbol(value, process: string) =
      let e = %*{"type": "surface", "at": p(at(x, y)), "angle": {"deg": 90}, "value": value,
                 "process": process}
      for q in surfaceEntities(e, k): result.add q
      let hh = textHeight
      x += (surfaceLongLeg * hh - 0.3 * hh) * tan(PI / 6) + 0.3 * hh +
           textWidth(value, hh) + 0.3 * hh + 2.0
    symbol(surf["value"].str, surf{"process"}.getStr("removal"))
    if surf.hasKey("except"):
      result.add text("(", x, y, 7.0)
      x += 4.5
      for v in surf["except"]: symbol(v.str, "removal")
      result.add text(")", x, y, 7.0)
    y += surfaceLongLeg * textHeight + 3.0
  let gt = sheetNode{"generalTolerance"}
  if not gt.isNil:
    var parts: seq[string]
    if gt.hasKey("linear"): parts.add "JIS B 0405-" & gt["linear"].str
    if gt.hasKey("geometric"): parts.add "JIS B 0419-" & gt["geometric"].str
    if parts.len > 0:
      result.add text("普通公差 " & parts.join("、"), x0, y, textHeight)
      y += 6.0
  let notes = sheetNode{"notes"}
  if not notes.isNil:
    for i in countdown(notes.len - 1, 0):
      result.add text($(i + 1) & ". " & notes[i].str, x0 + 2.0, y, textHeight)
      y += 6.0
    result.add text("注記", x0, y, textHeight)
    y += 6.0
  reserved.add (at(x0, m), at(w - m, max(y, m + 2 * titleRowHeight + titleNameRowHeight)))
  let revs = sheetNode{"revisions"}
  if not revs.isNil:
    const rowH = 7.0
    let (x1, top) = (w - m, h - m)
    let bottom = top - rowH * float(revs.len + 1)
    let cols = [x0, x0 + 15.0, x0 + 45.0]
    result.add polyline([at(x0, top), at(x0, bottom), at(x1, bottom)], false, "TITLE")
    for i in 1 .. revs.len:
      result.add line(at(x0, top - rowH * float(i)), at(x1, top - rowH * float(i)), "TITLE")
    for c in cols[1 .. ^1]: result.add line(at(c, top), at(c, bottom), "TITLE")
    for i, label in ["記号", "日付", "内容"]:
      result.add text(label, cols[i] + 1.5, top - rowH + 2.0, 2.5, "TITLE")
    for j, r in revs.elems:
      let yb = top - rowH * float(j + 2) + 2.0
      result.add text(r["mark"].str, cols[0] + 1.5, yb, textHeight, "TITLE")
      if r.hasKey("date"): result.add text(r["date"].str, cols[1] + 1.5, yb, textHeight, "TITLE")
      if r.hasKey("note"): result.add text(r["note"].str, cols[2] + 1.5, yb, textHeight, "TITLE")
    reserved.add (at(x0, bottom), at(x1, top))

proc viewBox*(v: JsonNode): Box =
  let (a, b) = (xy(v["box"][0]), xy(v["box"][1]))
  ((min(a[0], b[0]), min(a[1], b[1])), (max(a[0], b[0]), max(a[1], b[1])))

proc inside*(b: Box, q: (float, float)): bool =
  q[0] >= b.lo[0] - 1e-9 and q[0] <= b.hi[0] + 1e-9 and
    q[1] >= b.lo[1] - 1e-9 and q[1] <= b.hi[1] + 1e-9

proc viewLabel*(v: JsonNode): string =
  if v.hasKey("label"): v["label"].str
  elif v.hasKey("detail"):
    v["detail"]["letter"].str & " (" & v{"scale"}.getStr("1:1") & ")"
  else: ""

proc viewEntities(views: JsonNode, k: float): seq[JsonNode] =
  ## Each view's name above its box, and each detail's circle and letter.
  for v in views:
    let b = viewBox(v)
    let label = viewLabel(v)
    if label.len > 0:
      result.add %*{"type": "mtext", "layer": "THIN", "text": label,
                    "at": p((b.lo[0] + b.hi[0]) / 2, b.hi[1] + 1.5 * k),
                    "height": r6(labelHeight * k), "attachment": "bottom-center"}
    if v.hasKey("detail"):
      let dt = v["detail"]
      let c = xy(dt["center"])
      let r = dt["radius"].getFloat
      result.add circle(c, r, "THIN")
      let at = plus(c, (cos(PI / 4), sin(PI / 4)), r + 0.8 * labelHeight * k)
      result.add %*{"type": "mtext", "layer": "THIN", "text": dt["letter"].str, "at": p(at),
                    "height": r6(labelHeight * k), "attachment": "middle-center"}

proc lengthFactor*(views: JsonNode, sheetScale: float, e: JsonNode): float =
  ## DIMLFAC for a dimension inside a scaled view: what the drawn length is
  ## multiplied by to show the actual size. 1 outside one.
  var pts: seq[(float, float)]
  case e["type"].str
  of "dim-linear": pts = @[xy(e["from"]), xy(e["to"])]
  of "dim-diameter", "dim-radius": pts = @[xy(e["center"])]
  else: return 1.0
  for v in views:
    if not v.hasKey("scale"): continue
    let b = viewBox(v)
    var all = true
    for q in pts:
      if not b.inside(q): all = false
    if all: return factor(parseScale(v["scale"].str).get) / sheetScale
  1.0

# --- expansion -------------------------------------------------------------------

proc expandEntity*(n: JsonNode, k: float, fields: var seq[string],
                   renames: var seq[seq[(string, string)]]): seq[JsonNode] =
  ## The entities a valid entity becomes at scale factor `k`, and for each the
  ## field of `n` that made it ("" for the part itself) and, for a dimension
  ## series, which of its points each dimension's `from` and `to` are. A
  ## non-part is itself, except that a `gtol`'s and a `surface`'s `leader`
  ## become their own entities.
  let before = fields.len
  defer:
    while renames.len < fields.len - before: renames.add @[]
  case n["type"].str
  of "hole":
    if n.hasKey("pattern"):
      return patternEntities(n, k, fields)
    result = holeEntities(n, k)
    for i in 0 ..< result.len:
      fields.add(if n.hasKey("callout") and i == result.high: "callout" else: "")
    return
  of "chamfer": return chamferEntities(n, k, fields)
  of "dim-chain", "dim-baseline":
    result = dimSeriesEntities(n, k, renames)
    for _ in result: fields.add ""
    return
  of "thread": result = threadEntities(n)
  of "keyway": result = keywayEntities(n, k)
  of "surface":
    result = surfaceEntities(n, k)
    for _ in result: fields.add ""
    if n.hasKey("leader"):
      var pts = xy(n["at"]) & points(n["leader"])
      pts.reverse
      for e in leaderEntities(pts, "filled", "", k):
        result.add e
        fields.add "leader"
    return
  of "datum": result = datumEntities(n, k)
  of "datum-target": result = datumTargetEntities(n, k)
  of "section-line": result = sectionLineEntities(n, k)
  of "break-line": result = breakLineEntities(n, k)
  of "slot": result = slotEntities(n, k)
  of "hole-side": result = holeSideEntities(n, k)
  of "keyseat-side": result = keyseatSideEntities(n)
  of "outline": result = outlineEntities(n)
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

proc expandEntity*(n: JsonNode, k: float, fields: var seq[string]): seq[JsonNode] =
  var renames: seq[seq[(string, string)]]
  expandEntity(n, k, fields, renames)

proc scaleFactor*(spec: JsonNode): float =
  ## The scale factor of a valid spec's sheet, or 1 without one.
  if not spec.hasKey("sheet"): return 1.0
  factor(parseScale(field(spec["sheet"], sheetDesc, "scale").str).get)

proc expandParts*(spec: JsonNode): Expanded =
  ## `spec` (valid) with every part expanded, and where each entity came from.
  ## The views' names and detail marks and the sheet's notes come last; a
  ## dimension inside a scaled view gets the `lengthFactor` it shows sizes by.
  let k = scaleFactor(spec)
  result.spec = spec.copy
  var entities = newJArray()
  for i, n in spec["entities"].elems:
    var fields: seq[string]
    var renames: seq[seq[(string, string)]]
    for e in expandEntity(n, k, fields, renames): entities.add e
    for j, f in fields: result.origin.add Origin(index: i, field: f, rename: renames[j])
  if spec.hasKey("views"):
    for i in 0 ..< entities.len:
      let f = lengthFactor(spec["views"], k, entities[i])
      if f != 1.0:
        var e = entities[i].copy        # the entity may be the caller's own node
        e["lengthFactor"] = %r6(f)
        entities.elems[i] = e
    for e in viewEntities(spec["views"], k):
      entities.add e
      result.origin.add Origin(index: -1, field: "views")
  if spec.hasKey("sheet"):
    var reserved: seq[Box]
    for e in sheetNotes(spec["sheet"], reserved):
      entities.add e
      result.origin.add Origin(index: -1, field: "sheet")
  result.spec["entities"] = entities

# --- checks --------------------------------------------------------------------

proc problem(field: string, code: DiagCode, message, hint: string, warning = false): Problem =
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
    result.add problem("tolerance", toleranceForm,
      "give exactly one kind of tolerance", "write {\"upper\": 0.1, \"lower\": 0}, " &
      "or {\"plusMinus\": 0.05}, or {\"fit\": \"H7\"}")
  elif t.hasKey("upper") != t.hasKey("lower"):
    result.add problem("tolerance", schemaRequired, "`upper` and `lower` go together",
      "give both deviations; write 0 for the one that is zero")
  elif t.hasKey("upper") and t["upper"].getFloat < t["lower"].getFloat:
    result.add problem("tolerance.lower", valueOutOfRange,
      "the lower deviation is above the upper one", "swap them: `upper` is the larger")
  elif t.hasKey("fit") and not isFitClass(t["fit"].str):
    result.add problem("tolerance.fit", valueFit,
      "\"" & t["fit"].str & "\" is not a fit class", "write a letter and a grade: \"H7\", \"g6\", \"js6\"")

proc toleranceText*(n: JsonNode): string =
  ## A dimension's text override with its symbol before the value, its
  ## tolerance after it, and the parentheses of a reference dimension. ""
  ## when none of these is given: AutoCAD then shows the measured value.
  let base = n{"text"}.getStr
  let t = n{"tolerance"}
  let symbol = case n{"symbol"}.getStr
               of "square": "□"
               of "sphere-dia", "sphere-r": "S"
               of "thickness": "t"
               else: ""
  let reference = n{"reference"}.getBool
  if t.isNil and symbol.len == 0 and not reference: return base
  var value = if base.len == 0: "<>" else: base
  if symbol.len > 0:
    value = if "<>" in value: value.replace("<>", symbol & "<>") else: symbol & value
  if not t.isNil:
    let deg = if n{"type"}.getStr == "dim-angular": "%%d" else: ""
    if t.hasKey("fit"): value.add t["fit"].str
    elif t.hasKey("plusMinus"): value.add "%%p" & short(t["plusMinus"].getFloat) & deg
    else: value.add "{\\H0.7x;\\S" & signed(t["upper"].getFloat) & deg & "^" &
                    signed(t["lower"].getFloat) & deg & ";}"
  if reference: value = "(" & value & ")"
  value

proc holeProblems(n: JsonNode): seq[Problem] =
  let given = ord(n.hasKey("dia")) + ord(n.hasKey("bolt")) + ord(n.hasKey("thread"))
  if given != 1:
    return @[problem("dia", partSize, "give exactly one of `dia`, `bolt` and `thread`",
      "`dia` for a drilled hole, `bolt: \"M8\"` for a clearance hole, `thread: \"M8\"` " &
      "for a tapped hole")]
  if n.hasKey("thread") and (n.hasKey("counterbore") or n.hasKey("countersink")):
    return @[problem("thread", partInvalid, "a tapped hole has no counterbore or countersink",
      "remove `counterbore` / `countersink`, or use `bolt` for a clearance hole")]
  if n.hasKey("counterbore") and n.hasKey("countersink"):
    return @[problem("countersink", partInvalid, "a hole has a counterbore or a countersink, not both",
      "remove one of them")]
  if n.hasKey("dia") and n.hasKey("counterbore"):
    for f in ["dia", "depth"]:
      if not n["counterbore"].hasKey(f):
        result.add problem("counterbore." & f, schemaRequired,
          "with `dia`, the counterbore needs its " & f,
          "give it, or use `bolt` to take the cap-screw sizes from the JIS table")
    if result.len > 0: return
  let s = holeSize(n)
  if s.cbore > 0 and s.cbore <= s.drill:
    result.add problem("counterbore.dia", geomOutOfRange,
      "the counterbore (⌀" & short(s.cbore) & ") is not larger than the hole (⌀" & short(s.drill) & ")",
      "make the counterbore diameter larger than the hole")
  if s.csink > 0 and s.csink <= s.drill:
    result.add problem("countersink.dia", geomOutOfRange,
      "the countersink (⌀" & short(s.csink) & ") is not larger than the hole (⌀" & short(s.drill) & ")",
      "make the countersink diameter larger than the hole")

proc dimProblems(n: JsonNode): seq[Problem] =
  let kind = n["type"].str
  if n.hasKey("tolerance"): result = toleranceProblems(n["tolerance"])
  if n.hasKey("symbol"):
    let s = n["symbol"].str
    let fits = case s
               of "square", "thickness": kind == "dim-linear"
               of "sphere-dia": kind == "dim-diameter"
               else: kind == "dim-radius"
    if not fits:
      result.add problem("symbol", partInvalid, "\"" & s & "\" does not go on a " & kind,
        "square and thickness go on dim-linear, sphere-dia on dim-diameter, " &
        "sphere-r on dim-radius")
  if n{"basic"}.getBool and n.hasKey("tolerance"):
    result.add problem("basic", partInvalid, "a theoretically exact dimension has no tolerance",
      "remove `tolerance`: the tolerance is in the frame of the feature it locates")
  if n{"basic"}.getBool and n{"reference"}.getBool:
    result.add problem("reference", partInvalid, "a dimension is basic or a reference, not both",
      "remove one of them")

proc angularProblems(n: JsonNode): seq[Problem] =
  let c = xy(n["center"])
  for f in ["from", "to", "at"]:
    if xy(n[f]) == c:
      result.add problem(f, geomDegenerate, "`" & f & "` is on the vertex",
        "give a point away from `center`, on the side of the angle")
  if result.len > 0: return
  let (a, b) = (xy(n["from"]), xy(n["to"]))
  let cross = (a[0] - c[0]) * (b[1] - c[1]) - (a[1] - c[1]) * (b[0] - c[0])
  let dot = (a[0] - c[0]) * (b[0] - c[0]) + (a[1] - c[1]) * (b[1] - c[1])
  if abs(cross) <= 1e-9 * hypot(a[0] - c[0], a[1] - c[1]) * hypot(b[0] - c[0], b[1] - c[1]) and
     dot > 0:
    result.add problem("to", geomDegenerate, "`from` and `to` lie in the same direction from " &
      "the vertex, so the angle is 0", "put `to` on the other side of the angle")

proc patternProblems(n: JsonNode): seq[Problem] =
  let pat = n["pattern"]
  if not pat.hasKey("count"):
    result.add problem("pattern.count", schemaRequired, "a pattern needs its `count`",
      "how many holes in all, the first included, e.g. 6")
  if pat["type"].str == "polar":
    if not pat.hasKey("center"):
      result.add problem("pattern.center", schemaRequired, "a polar pattern needs its `center`",
        "the centre of the pitch circle")
    elif xy(pat["center"]) == xy(n["center"]):
      result.add problem("pattern.center", geomDegenerate,
        "the pitch circle's centre is the hole's own centre",
        "the hole's `center` is the first hole on the pitch circle")
    if pat.hasKey("offset"):
      result.add problem("pattern.offset", partInvalid, "`offset` is for a linear pattern",
        "remove it, or use \"type\": \"linear\"")
  else:
    if not pat.hasKey("offset"):
      result.add problem("pattern.offset", schemaRequired, "a linear pattern needs its `offset`",
        "[dx, dy] from one hole to the next")
    elif xy(pat["offset"]) == (0.0, 0.0):
      result.add problem("pattern.offset", geomDegenerate, "the offset is 0",
        "move each copy by a non-zero [dx, dy]")
    for f in ["center", "step", "pitchCircle"]:
      if pat.hasKey(f):
        result.add problem("pattern." & f, partInvalid, "`" & f & "` is for a polar pattern",
          "remove it, or use \"type\": \"polar\"")

proc chamferProblems(n: JsonNode): seq[Problem] =
  let c = xy(n["corner"])
  let e = points(n["edges"])
  if e.len != 2:
    return @[problem("edges", geomTooFewVertices, "give exactly two points, one on each edge",
      "e.g. the far ends of the two edges that meet at the corner")]
  for i, q in e:
    if q == c:
      return @[problem("edges[" & $i & "]", geomDegenerate, "the point is the corner itself",
        "give a point along the edge, away from the corner")]
  let (u1, u2) = (unit(c, e[0]), unit(c, e[1]))
  if abs(u1[0] * u2[0] + u1[1] * u2[1]) > 1e-6:
    result.add problem("edges", partInvalid, "C is a 45° chamfer of a right-angled corner",
      "the two edges must be at right angles; dimension another chamfer with dim-linear " &
      "and dim-angular")
  let s = n["size"].getFloat
  for i, q in e:
    if s >= hypot(q[0] - c[0], q[1] - c[1]):
      result.add problem("size", geomOutOfRange, "the chamfer is as long as the edge to " &
        "edges[" & $i & "]", "make the chamfer smaller, or give a point further along the edge")

proc seriesProblems(n: JsonNode): seq[Problem] =
  let pts = points(n["points"])
  let dir = n["direction"].str
  proc gap(a, b: (float, float)): float =
    case dir
    of "horizontal": abs(b[0] - a[0])
    of "vertical": abs(b[1] - a[1])
    else: hypot(b[0] - a[0], b[1] - a[1])
  let chain = n["type"].str == "dim-chain"
  for i in 1 .. pts.high:
    let a = if chain: pts[i - 1] else: pts[0]
    if gap(a, pts[i]) <= 1e-9:
      result.add problem("points[" & $i & "]", geomDegenerate,
        "this point measures 0 from " & (if chain: "the one before" else: "the base") &
        " in the " & dir & " direction", "remove it, or pick the direction the points differ in")
  if result.len > 0 or chain: return
  let (p0, at) = (pts[0], xy(n["at"]))
  let side = case dir
             of "horizontal": at[1] - p0[1]
             of "vertical": at[0] - p0[0]
             else:
               let u = unit(p0, pts[^1])
               (at[0] - p0[0]) * -u[1] + (at[1] - p0[1]) * u[0]
  if abs(side) <= 1e-9:
    result.add problem("at", geomDegenerate, "`at` is on the base point's line, so the " &
      "dimension lines cannot step away from the part", "move `at` off the part, about 10 mm on paper")

proc holeSideProblems(n: JsonNode): seq[Problem] =
  let given = ord(n.hasKey("dia")) + ord(n.hasKey("bolt")) + ord(n.hasKey("thread"))
  if given != 1:
    return @[problem("dia", partSize, "give exactly one of `dia`, `bolt` and `thread`",
      "`dia` for a drilled hole, `bolt` for a clearance hole, `thread` for a tapped hole")]
  if n.hasKey("thread") and n.hasKey("counterbore"):
    return @[problem("counterbore", partInvalid, "a tapped hole has no counterbore",
      "remove `counterbore`, or use `bolt` for a clearance hole")]
  if n.hasKey("drillDepth") and not n.hasKey("thread"):
    return @[problem("drillDepth", partInvalid, "`drillDepth` is for a tapped hole",
      "remove it; `depth` is the drilled depth")]
  if n.hasKey("dia") and n.hasKey("counterbore"):
    for f in ["dia", "depth"]:
      if not n["counterbore"].hasKey(f):
        result.add problem("counterbore." & f, schemaRequired,
          "with `dia`, the counterbore needs its " & f, "give it, or use `bolt`")
    if result.len > 0: return
  let depth = n["depth"].getFloat
  if n.hasKey("thread"):
    if n.hasKey("drillDepth") and n["drillDepth"].getFloat < depth:
      result.add problem("drillDepth", geomOutOfRange, "the tap drill is shallower than the thread",
        "make `drillDepth` at least `depth`")
    return
  let s = holeSize(n)
  if s.cbore > 0:
    if s.cbore <= s.drill:
      result.add problem("counterbore.dia", geomOutOfRange,
        "the counterbore is not larger than the hole", "make it larger than the hole")
    if s.cboreDepth >= depth:
      result.add problem("counterbore.depth", geomOutOfRange,
        "the counterbore is as deep as the hole", "make the hole deeper than the counterbore")

proc outlineProblems(n: JsonNode): seq[Problem] =
  let cs = outlineCircles(n)
  for i in 0 ..< cs.len:
    let (c1, r1) = cs[i]
    let (c2, r2) = cs[(i + 1) mod cs.len]
    let dist = hypot(c2[0] - c1[0], c2[1] - c1[1])
    if dist <= abs(r1 - r2) + 1e-9:
      return @[problem("circles[" & $((i + 1) mod cs.len) & "]", geomOutOfRange,
        "this circle is inside or on the one before, so no line touches both",
        "move the circles apart, or merge them into one")]
  if cs.len >= 3:
    var area = 0.0
    for i in 0 ..< cs.len:
      let (a, b) = (cs[i][0], cs[(i + 1) mod cs.len][0])
      area += a[0] * b[1] - b[0] * a[1]
    if area <= 0:
      return @[problem("circles", partInvalid, "the circles do not go counter-clockwise",
        "list them counter-clockwise round the outline")]
    let ts = tangents(cs)
    for i in 0 ..< ts.len:
      let (t0, t1) = (ts[(i + ts.len - 1) mod ts.len], ts[i])
      let d0 = unit(t0.a, t0.b)
      let d1 = unit(t1.a, t1.b)
      if d0[0] * d1[1] - d0[1] * d1[0] < -1e-9:
        return @[problem("circles[" & $i & "]", partInvalid,
          "the outline bends inwards at this circle, and only a convex outline is drawn",
          "leave the circle out and draw that part with lines and arcs")]

proc partProblems*(n: JsonNode): seq[Problem] =
  ## Problems with an entity whose fields are each well formed.
  let kind = n["type"].str
  case kind
  of "dim-linear", "dim-diameter", "dim-radius": result = dimProblems(n)
  of "dim-angular":
    result = dimProblems(n)
    result.add angularProblems(n)
  of "hole":
    result = holeProblems(n)
    if n.hasKey("pattern"): result.add patternProblems(n)
  of "chamfer": result = chamferProblems(n)
  of "dim-chain", "dim-baseline": result = seriesProblems(n)
  of "section-line":
    let pts = points(n["points"])
    for i in 1 .. pts.high:
      if pts[i] == pts[i - 1]:
        result.add problem("points[" & $i & "]", geomDegenerate,
          "this point is the one before it", "remove it")
    if n["letter"].str.len == 0:
      result.add problem("letter", valueEmpty, "the cutting line needs a letter", "e.g. \"A\"")
  of "break-line", "keyseat-side":
    if xy(n["from"]) == xy(n["to"]):
      result.add problem("to", geomDegenerate, "`from` and `to` coincide", "give two different points")
    elif kind == "keyseat-side":
      let dia = n["dia"].getFloat
      let key = keyFor(dia)
      let (a, b) = (xy(n["from"]), xy(n["to"]))
      if key.isNone:
        result.add problem("dia", partOutOfRange, "no JIS B 1301 key for a shaft of ⌀" & short(dia),
          "the table covers shafts over 6 up to 130 mm")
      elif n["view"].str == "plan" and hypot(b[0] - a[0], b[1] - a[1]) <= key.get.width:
        result.add problem("to", geomOutOfRange, "the keyseat is not longer than it is wide (" &
          short(key.get.width) & ")", "the keyseat runs from `from` to `to`, ends included")
      if n["view"].str == "side":
        let t = keyseatToward(n)
        let u = unit(a, b)
        if abs(cos(t) * u[0] + sin(t) * u[1]) > 1e-6:
          result.add problem("toward", partInvalid, "`toward` is not square to the axis",
            "give the direction from the axis to the keyseat, a quarter turn from from-to")
  of "hole-side": result = holeSideProblems(n)
  of "outline": result = outlineProblems(n)
  of "datum-target":
    if n["letter"].str.len == 0:
      result.add problem("letter", valueEmpty, "the target needs its letter", "e.g. \"A1\"")
    if xy(n["at"]) == xy(n["label"]):
      result.add problem("label", geomDegenerate, "the circle sits on the target point",
        "put the circle away from the feature, with room for the leader")
  of "surface":
    if n.hasKey("leader"):
      let pts = xy(n["at"]) & points(n["leader"])
      if pts[^1] == pts[^2]:
        result.add problem("leader", geomDegenerate, "the last two leader points coincide",
          "the last segment gives the arrow its direction")
  of "keyway":
    let dia = n["dia"].getFloat
    if keyFor(dia).isNone:
      result.add problem("dia", partOutOfRange,
        "no JIS B 1301 key for a shaft of ⌀" & short(dia),
        "the table covers shafts over 6 up to 130 mm")
    if n["on"].str == "hub" and n{"hatch"}.getBool:
      result.add problem("hatch", partInvalid, "only a shaft section is hatched here",
        "remove `hatch`, and hatch the hub with a `hatch` entity")
  of "thread":
    if xy(n["from"]) == xy(n["to"]):
      result.add problem("to", geomDegenerate, "the thread has no length",
        "`to` is where the full thread ends, away from `from` along the axis")
  of "leader":
    let pts = points(n["points"])
    if pts[0] == pts[1]:
      result.add problem("points", geomDegenerate, "the first two points coincide",
        "the leader's first segment gives the arrow its direction")
  of "datum":
    if n["letter"].str.len == 0:
      result.add problem("letter", valueEmpty, "the datum needs a letter", "e.g. \"A\"")
  of "gtol":
    let s = gtolSymbol(n["symbol"].str).get
    let datums = n.hasKey("datums")
    if s.datum and not datums:
      result.add problem("datums", jisGtolDatum, s.name & " is measured from a datum",
        "add the datum letters, e.g. \"datums\": [\"A\"], and a `datum` symbol on that feature",
        warning = true)
    elif s.name in ["straightness", "flatness", "circularity", "cylindricity"] and datums:
      result.add problem("datums", jisGtolDatum, s.name & " is a form tolerance and takes no datum",
        "remove `datums`", warning = true)
    if n.hasKey("leader"):
      let pts = xy(n["at"]) & points(n["leader"])
      if pts[^1] == pts[^2]:
        result.add problem("leader", geomDegenerate, "the last two leader points coincide",
          "the last segment gives the arrow its direction")
    if n.hasKey("second"):
      let row = n["second"]
      let s2 = gtolSymbol(row{"symbol"}.getStr(n["symbol"].str)).get
      if s2.datum and not row.hasKey("datums"):
        result.add problem("second.datums", jisGtolDatum, s2.name & " is measured from a datum",
          "add the datum letters of the second row", warning = true)
  else: discard
