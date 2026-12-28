## An SVG preview of a `Program`, made without AutoCAD. It reads back the
## `(entmake '(...))` forms the program will run, so it shows exactly what
## the `.lsp` draws, whether the program came from a JSON spec or Nim code.
##
## It is a check for people and agents, not a plot: text uses a generic font
## and its width is estimated, and linetypes are drawn by name (HIDDEN/DASHED
## dashed, CENTER/DASHDOT dash-dot, PHANTOM long-dash-double-dot). A block
## defined in the program is drawn at each INSERT; any other INSERT shows a
## marker. DIMENSION, HATCH and TOLERANCE are drawn the way AutoCAD would draw
## them with their DIMSTYLE, approximately: AutoCAD makes the real graphics
## itself. A tolerance frame's symbols are Unicode stand-ins.

import std/[math, strutils, tables, unicode]
import ./[program, dxf, readback, jisparts, entities]

type
  Box = object
    lo, hi: (float, float)
    empty: bool
  Layer = object
    color: int
    linetype: string
    lineweight: float                ## 1/100 mm, or -1 for the default
  DimLook = object                   ## a DIMSTYLE's sizes, already multiplied by DIMSCALE
    text, arrow, extOffset, extExtend, gap: float
    decimals: int
  Block = object
    records: seq[Record]             ## the entities between BLOCK and ENDBLK
    base: (float, float)
  Canvas = object
    layers: Table[string, Layer]
    dimStyles: Table[string, DimLook]
    blocks: Table[string, Block]
    defs: seq[string]                ## <pattern> elements for hatches

const
  glyphWidthRatio = 0.6              ## estimated advance of one character / height
  defaultLayer = Layer(color: 7, linetype: "Continuous", lineweight: -1.0)
  # AutoCAD's metric STANDARD-style sizes, for a dimension without a known DIMSTYLE.
  defaultDim = DimLook(text: 2.5, arrow: 2.5, extOffset: 0.625, extExtend: 1.25, gap: 0.625,
                       decimals: 2)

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
  var t = linetype.toUpperAscii
  t.removePrefix("JIS_")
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

proc plainText(t: string): string =
  ## Text codes as the reader sees them: %%c is ⌀, a stacked tolerance
  ## {\H0.7x;\S+0.1^-0.05;} reads " +0.1/-0.05".
  var t = t
  while true:
    let a = t.find("{\\H0.7x;\\S")
    if a < 0: break
    let b = t.find(";}", a)
    if b < 0: break
    t = t[0 ..< a] & " " & t[a + 10 ..< b].replace("^", "/") & t[b + 2 .. ^1]
  t.replace("%%c", "⌀").replace("%%C", "⌀").replace("%%d", "°").replace("%%p", "±")

proc measuredText(value: float, override: string, decimals: int, prefix = ""): string =
  ## The dimension text AutoCAD shows: the value with trailing zeros dropped
  ## (DIMZIN 8), put in place of "<>" in an override; %%c is the diameter sign.
  var v = formatFloat(value, ffDecimal, decimals)
  if '.' in v: v = v.strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'})
  let shown = prefix & v
  let t = if override.len == 0: shown
          elif "<>" in override: override.replace("<>", shown)
          else: override
  plainText(t)

proc textElement(tag, color: string, x, y, h, rotDeg: float, s: string,
                 anchor = "start"): string =
  result = "<text" & tag & " x=\"" & n(x) & "\" y=\"" & n(-y) & "\" font-size=\"" & n(h) &
           "\" fill=\"" & color & "\" font-family=\"sans-serif\" text-anchor=\"" & anchor & "\""
  if rotDeg != 0.0: result.add " transform=\"rotate(" & n(-rotDeg) & " " & n(x) & " " & n(-y) & ")\""
  result.add ">" & escapeXml(s) & "</text>"

proc drawDimension(c: Canvas, a: Record, tag, color, stroke: string,
                   body: var seq[string], box: var Box) =
  let look = c.dimStyles.getOrDefault(a.str(gcDimStyleName), defaultDim)
  template ln(p, q: (float, float)) =
    box.grow(p[0], p[1]); box.grow(q[0], q[1])
    body.add "<line" & tag & " x1=\"" & n(p[0]) & "\" y1=\"" & n(-p[1]) & "\" x2=\"" & n(q[0]) &
             "\" y2=\"" & n(-q[1]) & "\" " & stroke & "/>"
  template arrow(tip, dir: (float, float)) =
    ## A filled arrowhead at `tip`, pointing along `dir` (a unit vector).
    let (bx, by) = (tip[0] - dir[0] * look.arrow, tip[1] - dir[1] * look.arrow)
    let (wx, wy) = (-dir[1] * look.arrow / 6, dir[0] * look.arrow / 6)
    box.grow(tip[0], tip[1])
    body.add "<polygon" & tag & " points=\"" & n(tip[0]) & "," & n(-tip[1]) & " " &
             n(bx + wx) & "," & n(-(by + wy)) & " " & n(bx - wx) & "," & n(-(by - wy)) &
             "\" fill=\"" & color & "\" stroke=\"none\"/>"
  template label(p, q: (float, float), s: string) =
    ## Text above the segment p-q at its middle, turned to read from below or the right.
    var ang = arctan2(q[1] - p[1], q[0] - p[0])
    if ang > PI / 2 + 1e-9 or ang <= -PI / 2 + 1e-9: ang += PI
    let (ux, uy) = (cos(ang), sin(ang))
    let (mx, my) = ((p[0] + q[0]) / 2 - uy * look.gap, (p[1] + q[1]) / 2 + ux * look.gap)
    let w = float(s.runeLen) * look.text * glyphWidthRatio
    for (du, dv) in [(-w / 2, 0.0), (w / 2, 0.0), (-w / 2, look.text), (w / 2, look.text)]:
      box.grow(mx + du * ux - dv * uy, my + du * uy + dv * ux)
    body.add textElement(tag, color, mx, my, look.text, ang * 180 / PI, s, "middle")

  let kind = int(a.num(gcDimType)) and 0x0f
  let text = a.str(gcText)
  let def = a.point(gcPoint)
  let lfac = a.override(dimOverrideLfac)
  let scale = if lfac == lfac: lfac else: 1.0
  let skip1 = a.override(dimOverrideSe1) == 1.0     # a half dimension: no first side
  let framed = a.override(dimOverrideGap) < 0       # a basic dimension: the value boxed
  template boxed(p, q: (float, float), s: string) =
    label(p, q, s)
    if framed:
      var ang = arctan2(q[1] - p[1], q[0] - p[0])
      if ang > PI / 2 + 1e-9 or ang <= -PI / 2 + 1e-9: ang += PI
      let (ux, uy) = (cos(ang), sin(ang))
      let (mx, my) = ((p[0] + q[0]) / 2 - uy * look.gap, (p[1] + q[1]) / 2 + ux * look.gap)
      let w = float(s.runeLen) * look.text * glyphWidthRatio / 2 + look.gap
      let corners = [(-w, -look.gap), (w, -look.gap), (w, look.text + look.gap),
                     (-w, look.text + look.gap)]
      var pts: seq[string]
      for (du, dv) in corners:
        let (x, y) = (mx + du * ux - dv * uy, my + du * uy + dv * ux)
        box.grow(x, y)
        pts.add n(x) & "," & n(-y)
      body.add "<polygon" & tag & " points=\"" & pts.join(" ") & "\" " & stroke & "/>"
  case kind
  of 5:
    # Angular: an arc through the definition point, from side 1 to side 2
    # on the side the point is on, arrows at both ends.
    let v = a.point(gcDimArcPoint)
    let (p1, p2) = (a.point(gcDimExt1), a.point(gcDimExt2))
    let r = hypot(def[0] - v[0], def[1] - v[1])
    if r <= 0: return
    var (a1, a2) = (arctan2(p1[1] - v[1], p1[0] - v[0]), arctan2(p2[1] - v[1], p2[0] - v[0]))
    let at = arctan2(def[1] - v[1], def[0] - v[0])
    var sweep = floorMod(a2 - a1, 2 * PI)
    if floorMod(at - a1, 2 * PI) > sweep:
      (a1, a2) = (a2, a1)
      sweep = 2 * PI - sweep
    proc on(t: float): (float, float) = (v[0] + r * cos(t), v[1] + r * sin(t))
    for (p, t) in [(p1, arctan2(p1[1] - v[1], p1[0] - v[0])),
                   (p2, arctan2(p2[1] - v[1], p2[0] - v[0]))]:
      let d = hypot(p[0] - v[0], p[1] - v[1])
      if abs(d - r) > look.extOffset:
        let dir = if r > d: 1.0 else: -1.0
        let (c, s0) = (cos(t), sin(t))
        ln((v[0] + c * (d + dir * look.extOffset), v[1] + s0 * (d + dir * look.extOffset)),
           (v[0] + c * (r + dir * look.extExtend), v[1] + s0 * (r + dir * look.extExtend)))
    let (s0, e0) = (on(a1), on(a1 + sweep))
    box.grow(s0[0], s0[1]); box.grow(e0[0], e0[1])
    body.add "<path" & tag & " d=\"M " & n(s0[0]) & " " & n(-s0[1]) & " A " & n(r) & " " & n(r) &
             " 0 " & (if sweep > PI: "1" else: "0") & " 0 " & n(e0[0]) & " " & n(-e0[1]) & "\" " &
             stroke & "/>"
    arrow(s0, (sin(a1), -cos(a1)))
    arrow(e0, (-sin(a1 + sweep), cos(a1 + sweep)))
    let mid = a1 + sweep / 2
    let (m1, m2) = (on(mid - 0.01), on(mid + 0.01))
    var shown = formatFloat(radToDeg(sweep), ffDecimal, look.decimals)
    if '.' in shown: shown = shown.strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'})
    shown.add "°"
    let t = if text.len == 0: shown elif "<>" in text: text.replace("<>", shown) else: text
    boxed(m1, m2, plainText(t))
  of 0, 1:
    let (e1, e2) = (a.point(gcDimExt1), a.point(gcDimExt2))
    var u = if kind == 0: (cos(a.num(gcRotation)), sin(a.num(gcRotation)))
            else: (e2[0] - e1[0], e2[1] - e1[1])
    let len = hypot(u[0], u[1])
    if len <= 0: return
    u = (u[0] / len, u[1] / len)
    proc onLine(p: (float, float)): (float, float) =
      let t = (p[0] - def[0]) * u[0] + (p[1] - def[1]) * u[1]
      (def[0] + u[0] * t, def[1] + u[1] * t)
    let (d1, d2) = (onLine(e1), onLine(e2))
    for (i, e, d) in [(1, e1, d1), (2, e2, d2)]:
      if i == 1 and skip1: continue
      let (vx, vy) = (d[0] - e[0], d[1] - e[1])
      let vl = hypot(vx, vy)
      if vl > look.extOffset:
        let (wx, wy) = (vx / vl, vy / vl)
        ln((e[0] + wx * look.extOffset, e[1] + wy * look.extOffset),
           (d[0] + wx * look.extExtend, d[1] + wy * look.extExtend))
    let dl = hypot(d2[0] - d1[0], d2[1] - d1[1])
    let start = if skip1: ((d1[0] + d2[0]) / 2, (d1[1] + d2[1]) / 2) else: d1
    ln(start, d2)
    if dl > 0:
      let w = ((d2[0] - d1[0]) / dl, (d2[1] - d1[1]) / dl)
      if not skip1: arrow(d1, (-w[0], -w[1]))
      arrow(d2, w)
    boxed(start, d2, measuredText(dl * scale, text, look.decimals))
  of 3, 4:
    let p = a.point(gcDimArcPoint)
    let r = hypot(p[0] - def[0], p[1] - def[1])
    if r <= 0: return
    let w = ((p[0] - def[0]) / r, (p[1] - def[1]) / r)
    ln(def, p)
    arrow(p, w)
    if kind == 3: arrow(def, (-w[0], -w[1]))
    let mid = if kind == 3: ((def[0] + p[0]) / 2, (def[1] + p[1]) / 2) else: def
    boxed(mid, p, measuredText(r * scale, text, look.decimals, if kind == 3: "⌀" else: "R"))
  else:
    body.add "<!-- DIMENSION type " & $kind & " is not previewed -->"

proc drawHatch(c: var Canvas, a: Record, tag, color: string,
               body: var seq[string], box: var Box) =
  ## The boundaries filled with 45° lines through an SVG pattern, or solid;
  ## even-odd filling leaves the islands empty, as AutoCAD's normal hatch
  ## style does.
  var paint = color
  if a.str(gcHatchPattern) != "SOLID":
    let spacing = 3.175 * a.num(gcPatternScale, 1.0)
    let angle = a.num(gcLineAngle, PI / 4) * 180 / PI
    let id = "hatch" & $c.defs.len
    c.defs.add "<pattern id=\"" & id & "\" patternUnits=\"userSpaceOnUse\" width=\"" & n(spacing) &
               "\" height=\"" & n(spacing) & "\" patternTransform=\"rotate(" & n(-angle) &
               ")\"><line x1=\"0\" y1=\"0\" x2=\"" & n(spacing) & "\" y2=\"0\" stroke=\"" & color &
               "\" stroke-width=\"" & n(spacing / 12) & "\"/></pattern>"
    paint = "url(#" & id & ")"
  var d: seq[string]
  var ps = a.points(gcPoint)
  ps = ps[1 .. ^1]                     # the first 10 is the elevation point
  var i = 0
  for (code, v) in a:
    if code == gcPathVertices:
      let count =
        case v
        of LispInt(c): int(c)
        else: 0
      var part: seq[string]
      for k in 0 ..< count:
        let (x, y) = ps[i + k]
        box.grow(x, y)
        part.add n(x) & " " & n(-y)
      d.add "M " & part.join(" L ") & " Z"
      i += count
  body.add "<path" & tag & " d=\"" & d.join(" ") & "\" fill=\"" & paint &
           "\" fill-rule=\"evenodd\" stroke=\"none\"/>"

proc drawTolerance(c: Canvas, a: Record, tag, color, stroke: string,
                   body: var seq[string], box: var Box) =
  ## A row of boxes, as high as two text heights, from the middle of the left
  ## edge: the symbol, the value, then each datum. Empty fields draw no box.
  let look = c.dimStyles.getOrDefault(a.str(gcDimStyleName), defaultDim)
  let h = look.text
  let (x0, y00) = a.point(gcPoint)
  let rows = a.str(gcText).split("^J")
  for row, rowText in rows:
    let y0 = y00 - 2 * h * float(row)       # a second row sits under the first
    var cells: seq[string]
    for cell in rowText.split("%%v"):
      if cell.len == 0: continue
      var t = cell
      for s in gtolSymbols: t = t.replace("{\\Fgdt;" & s.gdt & "}", s.glyph)
      cells.add t.replace("{\\Fgdt;" & gdtDiameter & "}", "⌀")
    var x = x0
    let (top, bottom) = (y0 + h, y0 - h)
    for i, t in cells:
      let w = if i == 0: 2 * h else: max(2 * h, float(t.runeLen) * h * glyphWidthRatio + h)
      body.add "<rect" & tag & " x=\"" & n(x) & "\" y=\"" & n(-top) & "\" width=\"" & n(w) &
               "\" height=\"" & n(2 * h) & "\" " & stroke & "/>"
      body.add textElement(tag, color, x + w / 2, y0 - h / 2, h, 0.0, t, "middle")
      x += w
    box.grow(x0, bottom); box.grow(x, top)

proc draw(c: var Canvas, a: Record, inherit: string, body: var seq[string], box: var Box)

proc draw(c: var Canvas, a: Record, inherit: string, body: var seq[string], box: var Box) =
  ## One entity record as SVG. `inherit` is the layer that entities on layer
  ## "0" take (an INSERT's layer, inside a block), or "".
  let kind = a.str(gcType)
  var layerName = a.str(gcLayer, "0")
  if layerName == "0" and inherit.len > 0: layerName = inherit
  let layer = c.layers.getOrDefault(layerName, defaultLayer)
  var aci = int(a.num(gcColor, 256.0))
  if aci == 256 or aci == 0: aci = layer.color
  let linetype = a.str(gcLinetype, layer.linetype)
  let color = aciColor(aci)
  var lw = a.num(gcLineweight, -1.0)
  if lw < 0: lw = layer.lineweight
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
    var pts: seq[string]
    for (x, y) in a.points(gcPoint):
      box.grow(x, y)
      pts.add n(x) & "," & n(-y)
    let closed = int(a.num(gcFlags)) == 1
    body.add "<" & (if closed: "polygon" else: "polyline") & tag & " points=\"" &
             pts.join(" ") & "\" " & stroke & "/>"
  of "TEXT", "MTEXT":
    let (x, y) = a.point(gcPoint)
    let h = a.num(gcTextHeight)
    let rot = a.num(gcRotation) * 180.0 / PI
    let lines = plainText(a.str(gcText)).replace("\\P", "\n").splitLines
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
    let name = a.str(gcName)
    let btag = tag & " data-block=\"" & escapeXml(name) & "\""
    if name notin c.blocks:
      box.grow(x, y)
      body.add "<g" & btag & "><path d=\"M " & n(x - 5) & " " & n(-y) & " H " & n(x + 5) &
               " M " & n(x) & " " & n(-y - 5) & " V " & n(-y + 5) & "\" " & stroke & "/></g>"
    else:
      # Draw the block's records on this INSERT's layer, so its layer-0
      # entities inherit it, then place them: base → origin, scale, rotate, move.
      let blk = c.blocks[name]
      var inner: seq[string]
      var local = Box(empty: true)
      for r in blk.records: c.draw(r, layerName, inner, local)
      let k = a.num(gcScaleX, 1.0)
      let rot = a.num(gcRotation)
      if not local.empty:
        let (cr, sr) = (cos(rot), sin(rot))
        for (u0, v0) in [local.lo, local.hi, (local.lo[0], local.hi[1]), (local.hi[0], local.lo[1])]:
          let (u, v) = (u0 - blk.base[0], v0 - blk.base[1])
          box.grow(x + k * (u * cr - v * sr), y + k * (u * sr + v * cr))
      body.add "<g" & btag & " transform=\"translate(" & n(x) & " " & n(-y) & ") rotate(" &
               n(-rot * 180 / PI) & ") scale(" & n(k) & ") translate(" & n(-blk.base[0]) & " " &
               n(blk.base[1]) & ")\">"
      body.add inner
      body.add "</g>"
  of "DIMENSION": c.drawDimension(a, tag, color, stroke, body, box)
  of "HATCH": c.drawHatch(a, tag, color, body, box)
  of "TOLERANCE": c.drawTolerance(a, tag, color, stroke, body, box)
  else:
    body.add "<!-- " & escapeXml(kind) & " is not previewed -->"

proc previewSvg*(p: Program): string =
  ## A standalone SVG document. Drawing units become SVG user units with +Y up;
  ## stroke widths stay constant on screen.
  var c = Canvas(layers: {"0": defaultLayer}.toTable)
  var body: seq[string]
  var box = Box(empty: true)
  var inBlock = ""                   # the block being defined, between BLOCK and ENDBLK
  for a in records(p):
    let kind = a.str(gcType)
    case kind
    of "LAYER":
      c.layers[a.str(gcName)] = Layer(color: int(a.num(gcColor, 7.0)),
                                      linetype: a.str(gcLinetype, "Continuous"),
                                      lineweight: a.num(gcLineweight, -1.0))
    of "DIMSTYLE":
      let k = a.num(40, 1.0)           # DIMSCALE
      c.dimStyles[a.str(gcName)] = DimLook(
        text: a.num(140, 2.5) * k, arrow: a.num(41, 2.5) * k, extOffset: a.num(42, 0.625) * k,
        extExtend: a.num(44, 1.25) * k, gap: a.num(147, 0.625) * k,
        decimals: int(a.num(271, 2.0)))
    of "LTYPE", "STYLE": discard       # table records draw nothing
    of "BLOCK":
      inBlock = a.str(gcName)
      c.blocks[inBlock] = Block(base: a.point(gcPoint))
    of "ENDBLK": inBlock = ""
    else:
      if inBlock.len > 0: c.blocks[inBlock].records.add a
      else: c.draw(a, "", body, box)

  if box.empty: box = Box(lo: (0.0, 0.0), hi: (100.0, 100.0))
  let pad = max(max(box.hi[0] - box.lo[0], box.hi[1] - box.lo[1]) * 0.05, 1.0)
  let (vx, vy) = (box.lo[0] - pad, -box.hi[1] - pad)
  let (vw, vh) = (box.hi[0] - box.lo[0] + 2 * pad, box.hi[1] - box.lo[1] + 2 * pad)
  result = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"" & n(vx) & " " & n(vy) & " " &
           n(vw) & " " & n(vh) & "\" width=\"800\" height=\"" & n(800 * vh / vw) & "\">\n" &
           "<rect x=\"" & n(vx) & "\" y=\"" & n(vy) & "\" width=\"" & n(vw) & "\" height=\"" &
           n(vh) & "\" fill=\"#ffffff\"/>\n"
  if c.defs.len > 0: result.add "<defs>" & c.defs.join("") & "</defs>\n"
  for line in body: result.add line & "\n"
  result.add "</svg>\n"
