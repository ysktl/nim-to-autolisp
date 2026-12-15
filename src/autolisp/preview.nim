## An SVG preview of a `Program`, made without AutoCAD. It reads back the
## `(entmake '(...))` forms the program will run, so it shows exactly what
## the `.lsp` draws, whether the program came from a JSON spec or Nim code.
##
## It is a check for people and agents, not a plot: text uses a generic font
## and its width is estimated, INSERT shows a marker (block contents live in
## the drawing), and linetypes are drawn by name (HIDDEN/DASHED dashed,
## CENTER/DASHDOT dash-dot, PHANTOM long-dash-double-dot).

import std/[math, strutils, tables]
import ./[sexp, program, dxf]

type
  Alist = seq[(int, LispNode)]       ## one entmake list: group code → value node
  Box = object
    lo, hi: (float, float)
    empty: bool

const glyphWidthRatio = 0.6          ## estimated advance of one character / height

proc entmakeLists(n: LispNode, acc: var seq[Alist]) =
  ## Every quoted alist under an `entmake` call, in program order.
  if n.isNil: return
  case n.kind
  of lkList:
    if n.items.len == 2 and isSym(n.items[0], "entmake") and n.items[1].kind == lkQuote and
       n.items[1].quoted.kind == lkList:
      var a: Alist
      for it in n.items[1].quoted.items:
        if it.kind == lkDotted and it.car.kind == lkInt:
          a.add (int(it.car.intVal), it.cdr)
        elif it.kind == lkList and it.items.len > 0 and it.items[0].kind == lkInt:
          a.add (int(it.items[0].intVal), it)
      acc.add a
    else:
      for c in n.items: entmakeLists(c, acc)
  of lkQuote: entmakeLists(n.quoted, acc)
  else: discard

proc get(a: Alist, code: int): LispNode =
  for (c, v) in a:
    if c == code: return v
  nil

proc f(n: LispNode): float =
  case n.kind
  of lkReal: n.realVal
  of lkInt: float(n.intVal)
  else: 0.0

proc str(a: Alist, code: int, default = ""): string =
  let n = a.get(code)
  if n.isNil or n.kind != lkStr: default else: n.strVal

proc num(a: Alist, code: int, default = 0.0): float =
  let n = a.get(code)
  if n.isNil: default else: f(n)

proc points(a: Alist, code: int): seq[(float, float)] =
  for (c, v) in a:
    if c == code and v.kind == lkList and v.items.len >= 3:
      result.add (f(v.items[1]), f(v.items[2]))

proc point(a: Alist, code: int): (float, float) =
  let ps = a.points(code)
  if ps.len > 0: ps[0] else: (0.0, 0.0)

proc aciColor(aci: int): string =
  ## ACI 1..7 as on a white sheet: colour 7 is black, yellow is darkened to stay legible.
  case aci
  of 1: "#e00000"
  of 2: "#b8a000"
  of 3: "#00a000"
  of 4: "#00a0b0"
  of 5: "#0000e0"
  of 6: "#c000c0"
  of 7: "#000000"
  of 8: "#808080"
  of 9: "#c0c0c0"
  else: "#606060"

proc dashes(linetype: string): string =
  let t = linetype.toUpperAscii
  if t.startsWith("HIDDEN") or t.startsWith("DASHED"): "6 3"
  elif t.startsWith("CENTER") or t.startsWith("DASHDOT"): "12 3 2 3"
  elif t.startsWith("PHANTOM"): "12 3 2 3 2 3"
  else: ""

proc n(x: float): string =
  ## Fixed, short and deterministic: at most 4 decimals, no trailing zeros, no "-0".
  result = formatFloat(x, ffDecimal, 4)
  result = result.strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'})
  if result == "-0" or result.len == 0: result = "0"

proc grow(b: var Box, x, y: float) =
  if b.empty:
    b = Box(lo: (x, y), hi: (x, y))
  else:
    b.lo = (min(b.lo[0], x), min(b.lo[1], y))
    b.hi = (max(b.hi[0], x), max(b.hi[1], y))

proc escapeXml(s: string): string =
  s.multiReplace(("&", "&amp;"), ("<", "&lt;"), (">", "&gt;"), ("\"", "&quot;"))

type Layer = object
  color: int
  linetype: string

proc previewSvg*(p: Program): string =
  ## A standalone SVG document. Drawing units become SVG user units with +Y up;
  ## stroke widths stay constant on screen.
  var lists: seq[Alist]
  for st in p.stmts: entmakeLists(st, lists)

  var layers = initTable[string, Layer]()
  layers["0"] = Layer(color: 7, linetype: "Continuous")
  var body: seq[string]
  var box = Box(empty: true)

  for a in lists:
    let kind = a.str(gcType)
    if kind == "LAYER":
      layers[a.str(gcName)] = Layer(color: int(a.num(gcColor, 7.0)),
                                    linetype: a.str(gcLinetype, "Continuous"))
      continue
    let layerName = a.str(gcLayer, "0")
    let layer = layers.getOrDefault(layerName, Layer(color: 7, linetype: "Continuous"))
    var aci = int(a.num(gcColor, 256.0))
    if aci == 256 or aci == 0: aci = layer.color
    let linetype = a.str(gcLinetype, layer.linetype)
    let color = aciColor(aci)
    let lw = a.num(gcLineweight, -1.0)
    let width = if lw > 0: max(1.0, lw / 25.0) else: 1.0
    var stroke = "stroke=\"" & color & "\" stroke-width=\"" & n(width) &
                 "\" fill=\"none\" vector-effect=\"non-scaling-stroke\""
    let d = dashes(linetype)
    if d.len > 0: stroke.add " stroke-dasharray=\"" & d & "\""
    let tag = " data-layer=\"" & escapeXml(layerName) & "\""

    case kind
    of "LINE":
      let (x1, y1) = a.point(gcPoint)
      let (x2, y2) = a.point(gcPoint2)
      box.grow(x1, y1); box.grow(x2, y2)
      body.add "<line" & tag & " x1=\"" & n(x1) & "\" y1=\"" & n(-y1) & "\" x2=\"" & n(x2) &
               "\" y2=\"" & n(-y2) & "\" " & stroke & "/>"
    of "CIRCLE":
      let (cx, cy) = a.point(gcPoint)
      let r = a.num(gcRadius)
      box.grow(cx - r, cy - r); box.grow(cx + r, cy + r)
      body.add "<circle" & tag & " cx=\"" & n(cx) & "\" cy=\"" & n(-cy) & "\" r=\"" & n(r) &
               "\" " & stroke & "/>"
    of "ARC":
      let (cx, cy) = a.point(gcPoint)
      let r = a.num(gcRadius)
      let a0 = a.num(gcStartAngle)
      var span = (a.num(gcEndAngle) - a0) mod (2 * PI)
      if span <= 0: span += 2 * PI
      let (sx, sy) = (cx + r * cos(a0), cy + r * sin(a0))
      let (ex, ey) = (cx + r * cos(a0 + span), cy + r * sin(a0 + span))
      box.grow(sx, sy); box.grow(ex, ey)
      for q in 0 .. 3:                 # the quadrant extremes the arc passes through
        let t = float(q) * PI / 2
        if ((t - a0) mod (2 * PI) + 2 * PI) mod (2 * PI) <= span:
          box.grow(cx + r * cos(t), cy + r * sin(t))
      body.add "<path" & tag & " d=\"M " & n(sx) & " " & n(-sy) & " A " & n(r) & " " & n(r) &
               " 0 " & (if span > PI: "1" else: "0") & " 0 " & n(ex) & " " & n(-ey) & "\" " &
               stroke & "/>"
    of "LWPOLYLINE":
      let ps = a.points(gcPoint)
      var pts: seq[string]
      for (x, y) in ps:
        box.grow(x, y)
        pts.add n(x) & "," & n(-y)
      let closed = int(a.num(gcFlags)) == 1
      body.add "<" & (if closed: "polygon" else: "polyline") & tag & " points=\"" &
               pts.join(" ") & "\" " & stroke & "/>"
    of "TEXT", "MTEXT":
      let (x, y) = a.point(gcPoint)
      let h = a.num(gcTextHeight)
      let rot = a.num(gcRotation) * 180.0 / PI
      let lines = a.str(gcText).replace("\\P", "\n").splitLines
      var longest = 0
      for l in lines: longest = max(longest, l.len)
      var anchor = "start"
      var dy = 0.0                     # baseline shift for the first line, in drawing units
      if kind == "MTEXT":
        let att = int(a.num(gcAttachment, 1.0))
        anchor = ["start", "middle", "end"][(att - 1) mod 3]
        let total = float(lines.len) * h * 1.4
        dy = case (att - 1) div 3
             of 0: h
             of 1: h - total / 2
             else: h - total
      # The estimated text box, rotated about the insertion point.
      let w = float(longest) * h * glyphWidthRatio
      let left = case anchor
                 of "middle": -w / 2
                 of "end": -w
                 else: 0.0
      let top = h - dy
      let bottom = top - float(lines.len) * h * 1.4
      let (c, s) = (cos(rot * PI / 180.0), sin(rot * PI / 180.0))
      for (u, v) in [(left, bottom), (left + w, bottom), (left, top), (left + w, top)]:
        box.grow(x + u * c - v * s, y + u * s + v * c)
      var t = "<text" & tag & " x=\"" & n(x) & "\" y=\"" & n(-y) & "\" font-size=\"" & n(h) &
              "\" fill=\"" & color & "\" font-family=\"sans-serif\" text-anchor=\"" & anchor & "\""
      if rot != 0.0: t.add " transform=\"rotate(" & n(-rot) & " " & n(x) & " " & n(-y) & ")\""
      t.add ">"
      for i, l in lines:
        let shift = if i == 0: dy else: h * 1.4
        t.add "<tspan x=\"" & n(x) & "\" dy=\"" & n(shift) & "\">" & escapeXml(l) & "</tspan>"
      body.add t & "</text>"
    of "POINT":
      let (x, y) = a.point(gcPoint)
      box.grow(x, y)
      body.add "<circle" & tag & " cx=\"" & n(x) & "\" cy=\"" & n(-y) &
               "\" r=\"2\" fill=\"" & color & "\" vector-effect=\"non-scaling-stroke\"/>"
    of "INSERT":
      let (x, y) = a.point(gcPoint)
      box.grow(x, y)
      body.add "<g" & tag & " data-block=\"" & escapeXml(a.str(gcName)) & "\"><path d=\"M " &
               n(x - 5) & " " & n(-y) & " H " & n(x + 5) & " M " & n(x) & " " & n(-y - 5) &
               " V " & n(-y + 5) & "\" " & stroke & "/></g>"
    else:
      body.add "<!-- " & escapeXml(kind) & " is not previewed -->"

  if box.empty: box = Box(lo: (0.0, 0.0), hi: (100.0, 100.0))
  let pad = max(max(box.hi[0] - box.lo[0], box.hi[1] - box.lo[1]) * 0.05, 1.0)
  let (vx, vy) = (box.lo[0] - pad, -box.hi[1] - pad)
  let (vw, vh) = (box.hi[0] - box.lo[0] + 2 * pad, box.hi[1] - box.lo[1] + 2 * pad)
  result = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"" & n(vx) & " " & n(vy) & " " &
           n(vw) & " " & n(vh) & "\" width=\"800\" height=\"" & n(800 * vh / vw) & "\">\n" &
           "<rect x=\"" & n(vx) & "\" y=\"" & n(vy) & "\" width=\"" & n(vw) & "\" height=\"" &
           n(vh) & "\" fill=\"#ffffff\"/>\n"
  for line in body: result.add line & "\n"
  result.add "</svg>\n"
