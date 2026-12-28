## Which drawn geometry each top-level dimension of a valid spec measures, so
## the command can tie the dimension to it (`dimassoc`). The validator reads
## this to warn about a dimension that stays loose; the builder reads it to
## emit the DIMREASSOCIATE pass.
##
## Geometry is what the spec draws: lines, polylines, arcs and circles at the
## top level and inside the inserts of blocks it defines. The sheet's border
## and anything already in the drawing are not.

import std/[json, math, options, tables]
import ../[geom, dimassoc]
import ./model

type
  Curve = object
    center: Point3d
    radius: float
    start, sweep: float          ## radians; a circle sweeps 2π
  Geometry = object
    ends: seq[Point3d]           ## line and arc ends, polyline vertices
    curves: seq[Curve]
  Placement = object             ## block coordinates → drawing: at + rotate(p - base) × scale
    at, base: Point3d
    scale, rotation: float
  DimAttachment* = object
    index*: int                  ## position in `entities`
    link*: Option[DimLink]       ## none when some point has no geometry under it
    loose*: seq[string]          ## the fields with no geometry under them

const eps = 1e-6

proc p3(n: JsonNode): Point3d =
  pt(n[0].getFloat, n[1].getFloat, if n.len > 2: n[2].getFloat else: 0.0)

proc radians(n: JsonNode): float =
  if n.hasKey("deg"): degToRad(n["deg"].getFloat) else: n["rad"].getFloat

proc apply(pl: Placement, p: Point3d): Point3d =
  let (dx, dy) = ((p.x - pl.base.x) * pl.scale, (p.y - pl.base.y) * pl.scale)
  let (c, s) = (cos(pl.rotation), sin(pl.rotation))
  pt(pl.at.x + dx * c - dy * s, pl.at.y + dx * s + dy * c, pl.at.z + (p.z - pl.base.z) * pl.scale)

const identity = Placement(scale: 1.0)

proc pointAt(c: Curve, a: float): Point3d =
  pt(c.center.x + c.radius * cos(a), c.center.y + c.radius * sin(a), c.center.z)

proc spans(c: Curve, a: float): bool =
  floorMod(a - c.start, 2 * PI) <= c.sweep

proc clearOf(c: Curve, a: float): Point3d =
  ## A point on `c` well away from angle `a`, where a dimension's own line
  ## meets it: a quarter turn off if the curve reaches there, else inside the arc.
  for b in [a + PI / 2, a - PI / 2, a + PI]:
    if c.spans(b): return c.pointAt(b)
  for f in [0.25, 0.75, 0.5]:
    let b = c.start + c.sweep * f
    if abs(floorMod(b - a + PI, 2 * PI) - PI) > 1e-3: return c.pointAt(b)
  c.pointAt(c.start + c.sweep / 2)

proc add(g: var Geometry, n: JsonNode, pl: Placement, blocks: Table[string, JsonNode]) =
  let d = entityDescs[entityDesc(n["type"].str)]
  template f(name: string): JsonNode = field(n, d, name)
  case d.typeName
  of "line":
    g.ends.add pl.apply(p3(f"from"))
    g.ends.add pl.apply(p3(f"to"))
  of "polyline":
    for v in f"vertices": g.ends.add pl.apply(p3(v))
  of "circle", "arc":
    let c = pl.apply(p3(f"center"))
    let r = f"radius".getFloat * pl.scale
    if d.typeName == "circle":
      g.curves.add Curve(center: c, radius: r, start: 0.0, sweep: 2 * PI)
    else:
      let (a0, a1) = (radians(f"start") + pl.rotation, radians(f"end") + pl.rotation)
      var sweep = floorMod(a1 - a0, 2 * PI)
      if sweep == 0.0: sweep = 2 * PI
      let curve = Curve(center: c, radius: r, start: a0, sweep: sweep)
      g.curves.add curve
      g.ends.add curve.pointAt(a0)
      g.ends.add curve.pointAt(a0 + sweep)
  of "insert":
    let b = blocks.getOrDefault(f"block".str)
    if b.isNil: return
    let inner = Placement(at: p3(f"at"), base: p3(field(b, blockDesc, "base")),
                          scale: f"scale".getFloat, rotation: radians(f"rotation"))
    for e in b["entities"]: g.add(e, inner, blocks)
  else: discard

proc near(a, b: Point3d): bool = distance(a, b) <= eps

proc snapAt(g: Geometry, p: Point3d): Option[Snap] =
  for e in g.ends:
    if near(e, p): return some(Snap(mode: snapEnd, pick: p))
  for c in g.curves:
    if near(c.center, p): return some(Snap(mode: snapCen, pick: c.clearOf(0.0)))

proc dimAttachments*(spec: JsonNode): seq[DimAttachment] =
  ## One entry per top-level dimension of a spec `validateSpec` accepts, in order.
  var blocks: Table[string, JsonNode]
  for b in spec{"blocks"}.getElems: blocks[b["name"].str] = b
  var g: Geometry
  for e in spec["entities"]: g.add(e, identity, blocks)
  for i, n in spec["entities"].elems:
    let kind = n["type"].str
    case kind
    of "dim-linear":
      var a = DimAttachment(index: i)
      let half = n{"half"}.getBool
      # A half dimension's first point is the mirror of `to` across the axis,
      # where nothing is drawn: only `to` is tied.
      let s1 = if half: some(Snap(mode: snapSkip)) else: g.snapAt(p3(n["from"]))
      let s2 = g.snapAt(p3(n["to"]))
      if s1.isNone: a.loose.add "from"
      if s2.isNone: a.loose.add "to"
      if a.loose.len == 0: a.link = some(LinkPoints(ext1: s1.get, ext2: s2.get))
      result.add a
    of "dim-angular":
      var a = DimAttachment(index: i)
      var snaps: seq[Snap]
      for f in ["center", "from", "to"]:
        let s = g.snapAt(p3(n[f]))
        if s.isNone: a.loose.add f
        else: snaps.add s.get
      if a.loose.len == 0:
        a.link = some(LinkAngle(vertex: snaps[0], side1: snaps[1], side2: snaps[2]))
      result.add a
    of "dim-diameter", "dim-radius":
      var a = DimAttachment(index: i, loose: @["center"])
      let d = entityDescs[entityDesc(kind)]
      let (c, r) = (p3(n["center"]), n["radius"].getFloat)
      for curve in g.curves:
        if near(curve.center, c) and abs(curve.radius - r) <= eps:
          a.link = some(LinkCurve(onCurve: curve.clearOf(radians(field(n, d, "angle")))))
          a.loose = @[]
          break
      result.add a
    else: discard
