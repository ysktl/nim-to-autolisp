## JIS drafting conventions as data, and the forms that put them in a drawing:
## linetypes, a text style, standard layers with lineweights, and a sheet
## (paper edge, border, centre marks, title block) at a given scale.
##
## The part is drawn full size in model space. The sheet is drawn enlarged by
## the scale denominator (1:2 draws an A3 sheet 840 × 594), and LTSCALE is set
## to the same factor, so linetype patterns read at their paper size.
##
## Sources. Values marked [confirmed] were checked against public summaries on
## 2026-12-16; values marked [to verify] follow ISO 128-20 / ISO 5457 / ISO 7200,
## which these JIS are said to adopt, and must be checked against the JIS text
## (JISC / JSA Webdesk) before 1.0. No JIS text is quoted here.

import std/[options, strutils]
import ./[errors, sexp, geom, entities, program]

type
  SheetSize* = enum A0 = "A0", A1 = "A1", A2 = "A2", A3 = "A3", A4 = "A4"
  Orientation* = enum landscape = "landscape", portrait = "portrait"
  DrawingScale* = object
    drawn*, actual*: int           ## "drawn:actual": 1:2 halves, 2:1 doubles
  TitleBlock* = object
    name*, number*, material*, drawnBy*, date*: string
  Sheet* = object
    size*: SheetSize
    orientation*: Orientation
    scale*: DrawingScale
    center*: Point2d               ## model point at the centre of the sheet
    title*: TitleBlock
    projection*: string            ## "third", "first", or "" (third angle named, no symbol)
  StandardLayer* = object
    name*, use*: string
    color*: int
    linetype*: string
    lineweight*: int               ## 1/100 mm

const
  # JIS Z 8311 (= ISO 5457) [confirmed]: A-series trimmed sizes, short × long side.
  sheetMillimetres*: array[SheetSize, (float, float)] = [
    A0: (841.0, 1189.0), A1: (594.0, 841.0), A2: (420.0, 594.0),
    A3: (297.0, 420.0), A4: (210.0, 297.0)]
  # JIS Z 8311 [confirmed]: border 20 mm in from the edge on A0/A1, 10 mm on A2..A4.
  borderMargin*: array[SheetSize, float] = [A0: 20.0, A1: 20.0, A2: 10.0, A3: 10.0, A4: 10.0]
  # [to verify] how far a centre mark reaches inside the border.
  centreMarkInside* = 5.0
  # JIS Z 8312 [confirmed]: thin : thick = 1 : 2, from the 0.13 .. 2 mm series.
  thinWeight* = 25                 ## 0.25 mm
  thickWeight* = 50                ## 0.5 mm
  thinWidth* = 0.25
  # JIS Z 8313 [to verify]: the nominal lettering heights, in paper mm.
  textHeights* = [2.5, 3.5, 5.0, 7.0, 10.0, 14.0, 20.0]
  # JIS Z 8314 (= ISO 5455) [to verify, format confirmed]: recommended scales.
  recommendedScales* = ["50:1", "20:1", "10:1", "5:1", "2:1", "1:1",
                        "1:2", "1:5", "1:10", "1:20", "1:50", "1:100", "1:200",
                        "1:500", "1:1000", "1:2000", "1:5000", "1:10000"]
  # ISO 128-20 element lengths [to verify against JIS Z 8312], for line width d:
  # dash 12d, gap 3d, long dash 24d, dot ~0 (drawn as an AutoCAD dot).
  styleName* = "JIS"
  styleFont* = "msgothic.ttc"      ## [choice] MS Gothic: present on Japanese Windows
  # [to verify on a real machine] The family AutoCAD picks inside msgothic.ttc,
  # and its flags: SHIFTJIS_CHARSET (128) << 8 | FIXED_PITCH (1) | FF_MODERN (0x30).
  styleTypeface* = "MS Gothic"
  styleTypefaceFlags* = 128 shl 8 or 0x31
  # The JIS dimension style, in paper mm, enlarged by the scale factor
  # (DIMSCALE). [to verify against JIS Z 8317-1]: arrow length, how far the
  # extension line starts off the feature and runs past the dimension line.
  dimStyleName* = "JIS"
  dimTextHeight* = 3.5             ## a JIS lettering height [confirmed series]
  dimArrowSize* = 3.0              ## [to verify]
  dimExtOffset* = 1.0              ## [to verify] gap between the feature and the extension line
  dimExtExtend* = 2.0              ## [to verify] extension past the dimension line
  dimBaselineSpacing* = 7.0        ## [choice] two text heights apart
  dimTextGap* = 1.0                ## [choice]
  dimDecimals* = 2                 ## trailing zeros are dropped: 12, 5.5, 0.25
  # The title block (ISO 7200 [to verify]: at most 180 mm wide, bottom right).
  titleWidth* = 140.0
  titleRowHeight* = 10.0
  titleNameRowHeight* = 14.0

proc linetypes*(): seq[LinetypeDef] =
  let d = thinWidth
  @[newLinetype("JIS_HIDDEN", "JIS hidden line __ __ __", [12 * d, -3 * d]),
    newLinetype("JIS_CENTER", "JIS long-dash dot ____ . ____", [24 * d, -3 * d, 0.0, -3 * d]),
    newLinetype("JIS_PHANTOM", "JIS long-dash double-dot ____ . . ____",
                [24 * d, -3 * d, 0.0, -3 * d, 0.0, -3 * d])]

const standardLayers* = [
  StandardLayer(name: "OUTLINE", use: "visible outlines (thick continuous)", color: 7,
                linetype: "Continuous", lineweight: thickWeight),
  StandardLayer(name: "THIN", use: "dimension, extension and leader lines, hatching (thin continuous)",
                color: 3, linetype: "Continuous", lineweight: thinWeight),
  StandardLayer(name: "HIDDEN", use: "hidden outlines (thin dashed)", color: 2,
                linetype: "JIS_HIDDEN", lineweight: thinWeight),
  StandardLayer(name: "CENTER", use: "centre lines, pitch circles (thin long-dash dot)", color: 1,
                linetype: "JIS_CENTER", lineweight: thinWeight),
  StandardLayer(name: "PHANTOM", use: "imaginary lines, adjacent parts (thin long-dash double-dot)",
                color: 6, linetype: "JIS_PHANTOM", lineweight: thinWeight),
  StandardLayer(name: "FRAME", use: "border, centre marks, title block outline (thick)", color: 7,
                linetype: "Continuous", lineweight: thickWeight),
  StandardLayer(name: "TITLE", use: "paper edge, title block rules and text (thin)", color: 8,
                linetype: "Continuous", lineweight: thinWeight)]

const specialLayer* = StandardLayer(name: "SPECIAL",
  use: "surfaces with a special requirement, e.g. hardening (thick long-dash dot)",
  color: 5, linetype: "JIS_CENTER", lineweight: thickWeight)
  ## JIS Z 8312 / B 0001 [to verify]: the special-purpose line. Unlike the
  ## standard layers it is created only when an entity uses it, so drawings
  ## that do not use it are unchanged, and a spec may still declare its own.

proc isStandardLayer*(name: string): bool =
  for l in standardLayers:
    if l.name == name: return true
  false

proc parseScale*(s: string): Option[DrawingScale] =
  ## "1:2" → drawn 1, actual 2. Both sides positive integers, one of them 1.
  let parts = s.split(':')
  if parts.len != 2: return none(DrawingScale)
  try:
    let (a, b) = (parseInt(parts[0].strip), parseInt(parts[1].strip))
    if a < 1 or b < 1 or (a != 1 and b != 1): return none(DrawingScale)
    some(DrawingScale(drawn: a, actual: b))
  except ValueError:
    none(DrawingScale)

proc `$`*(s: DrawingScale): string = $s.drawn & ":" & $s.actual

proc factor*(s: DrawingScale): float =
  ## Model units per paper millimetre: 2.0 at 1:2, 0.5 at 2:1.
  float(s.actual) / float(s.drawn)

proc paperSize*(s: Sheet): (float, float) =
  let (short, long) = sheetMillimetres[s.size]
  if s.orientation == landscape: (long, short) else: (short, long)

proc interior*(s: Sheet): tuple[lo, hi: Point2d] =
  ## The area inside the border, in model coordinates.
  let (w, h) = paperSize(s)
  let k = factor(s.scale)
  let (hw, hh) = ((w / 2 - borderMargin[s.size]) * k, (h / 2 - borderMargin[s.size]) * k)
  (pt(s.center.x - hw, s.center.y - hh), pt(s.center.x + hw, s.center.y + hh))

proc isJisTextHeight*(paperHeight: float): bool =
  for h in textHeights:
    if abs(h - paperHeight) <= 1e-9: return true
  false

proc newSheet*(size: SheetSize, scale = DrawingScale(drawn: 1, actual: 1),
               orientation = landscape, center = pt(0.0, 0.0),
               title = TitleBlock(), projection = ""): Sheet =
  if scale.drawn < 1 or scale.actual < 1:
    raiseAutoLisp("scale " & $scale & " must have positive sides")
  if projection notin ["", "third", "first"]:
    raiseAutoLisp("projection must be third or first, got " & projection)
  Sheet(size: size, orientation: orientation, scale: scale, center: center, title: title,
        projection: projection)

proc paperPoint*(s: Sheet, x, y: float): Point2d =
  ## The model point at (x, y) mm from the paper's bottom left corner.
  let (w, h) = paperSize(s)
  let k = factor(s.scale)
  pt(s.center.x + (x - w / 2) * k, s.center.y + (y - h / 2) * k)

proc titleBox*(s: Sheet): tuple[lo, hi: Point2d] =
  ## The title block's rectangle in model coordinates.
  let (w, _) = paperSize(s)
  let m = borderMargin[s.size]
  (s.paperPoint(w - m - titleWidth, m),
   s.paperPoint(w - m, m + 2 * titleRowHeight + titleNameRowHeight))

proc jisDimStyle*(s: Sheet): DimStyleDef =
  newDimStyle(dimStyleName, styleName, factor(s.scale), dimTextHeight, dimArrowSize,
              dimExtOffset, dimExtExtend, dimBaselineSpacing, dimTextGap, dimDecimals)

proc addStandards*(p: var Program, s: Sheet) =
  ## LTSCALE, the JIS linetypes, the text style, the dimension style and
  ## the standard layers.
  p.add call("setvar", str("LTSCALE"), real(factor(s.scale)))
  for lt in linetypes(): p.add ensureLinetype(lt)
  p.add ensureTextStyle(newTextStyle(styleName, styleFont,
                                         typeface = styleTypeface,
                                         typefaceFlags = styleTypefaceFlags))
  p.add ensureDimStyle(jisDimStyle(s))
  for l in standardLayers:
    p.add ensureLayer(newLayer(l.name, l.color, l.linetype, lineweight = some(l.lineweight)))

proc addSheet*(p: var Program, s: Sheet) =
  ## The paper edge, border, centre marks and title block, after `addStandards`.
  var q: Program
  let (w, h) = paperSize(s)
  let m = borderMargin[s.size]
  let k = factor(s.scale)
  proc at(x, y: float): Point3d = pt(s.center.x + (x - w / 2) * k, s.center.y + (y - h / 2) * k, 0.0)
  proc rect(x0, y0, x1, y1: float, layer: string) =
    q.draw newPolyline([at(x0, y0).to2d, at(x1, y0).to2d, at(x1, y1).to2d, at(x0, y1).to2d],
                       closed = true, props = onLayer(layer))
  proc line(x0, y0, x1, y1: float, layer: string) =
    q.draw newLine(at(x0, y0), at(x1, y1), onLayer(layer))
  proc text(s: string, x, y, height: float) =
    if s.len > 0:
      q.draw newText(s, at(x, y), height * k, props = onLayer("TITLE"), style = styleName)

  rect(0, 0, w, h, "TITLE")                          # paper edge
  rect(m, m, w - m, h - m, "FRAME")                  # border
  let reach = m + centreMarkInside
  line(w / 2, 0, w / 2, reach, "FRAME")
  line(w / 2, h, w / 2, h - reach, "FRAME")
  line(0, h / 2, reach, h / 2, "FRAME")
  line(w, h / 2, w - reach, h / 2, "FRAME")

  # Title block: a name row on top, then two rows of three cells.
  let (x0, x1, y0) = (w - m - titleWidth, w - m, m)
  let yMid = y0 + titleRowHeight
  let yNameRow = y0 + 2 * titleRowHeight
  let yTop = yNameRow + titleNameRowHeight
  rect(x0, y0, x1, yTop, "FRAME")
  line(x0, yNameRow, x1, yNameRow, "TITLE")
  line(x0, yMid, x1, yMid, "TITLE")
  let cols = [x0, x0 + 70.0, x0 + 105.0]
  for c in cols[1 .. ^1]: line(c, y0, c, yNameRow, "TITLE")
  proc cell(col: int, rowBottom: float, label, value: string) =
    text(label, cols[col] + 1.5, rowBottom + titleRowHeight - 3.5, 2.5)
    text(value, cols[col] + 1.5, rowBottom + 1.5, 3.5)
  text("図名", x0 + 1.5, yTop - 3.5, 2.5)
  text(s.title.name, x0 + 1.5, yNameRow + 2.0, 5.0)
  cell(0, yMid, "図番", s.title.number)
  cell(1, yMid, "尺度", $s.scale)
  cell(2, yMid, "投影法", if s.projection == "first": "第一角法" else: "第三角法")
  if s.projection.len > 0:
    # The projection symbol (a truncated cone seen from the side and from its
    # small end, ISO 5456-2 [to verify against JIS Z 8315]) at the right of the
    # cell: third angle puts the end view on the left, first angle on the right.
    let yc = yMid + 4.5
    let cx = cols[2]
    let (circleX, coneX) = if s.projection == "third": (cx + 20.5, cx + 25.0)
                           else: (cx + 31.5, cx + 18.0)
    q.draw newCircle(at(circleX, yc), 3.0 * k, onLayer("TITLE"))
    q.draw newCircle(at(circleX, yc), 1.5 * k, onLayer("TITLE"))
    q.draw newPolyline([at(coneX, yc - 1.5).to2d, at(coneX + 7.0, yc - 3.0).to2d,
                        at(coneX + 7.0, yc + 3.0).to2d, at(coneX, yc + 1.5).to2d],
                       closed = true, props = onLayer("TITLE"))
  cell(0, y0, "材質", s.title.material)
  cell(1, y0, "作成", s.title.drawnBy)
  cell(2, y0, "日付", s.title.date)
  for st in q.stmts: p.add st
