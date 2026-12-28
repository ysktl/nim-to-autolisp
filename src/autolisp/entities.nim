## Typed entities. Each produces its DXF pairs through `toDxf`; the mandatory
## group codes (code 0 first, subclass markers, counts, flags) live in the
## `specs` table and the per-entity procs below, never at a call site.

import std/[math, options]
import ./[errors, sexp, forms, geom, dxf]

type
  CommonProps* = object
    layer*: string                 ## "" means: leave it on the current layer
    color*: Option[int]            ## aciByBlock, 1 .. 255, or aciByLayer
    linetype*: Option[string]
    lineweight*: Option[int]

  Line* = object
    props*: CommonProps
    startPt*, endPt*: Point3d
  Circle* = object
    props*: CommonProps
    center*: Point3d
    radius*: float
  Arc* = object
    props*: CommonProps
    center*: Point3d
    radius*: float
    startAngle*, endAngle*: Radians
  Polyline* = object               ## LWPOLYLINE
    props*: CommonProps
    vertices*: seq[Point2d]
    closed*: bool
  TextEnt* = object
    props*: CommonProps
    text*: string
    at*: Point3d
    height*: float
    rotation*: Radians
    style*: string                 ## text style; "" means the current style
  MTextAttachment* = enum
    matTopLeft = 1, matTopCenter, matTopRight,
    matMiddleLeft, matMiddleCenter, matMiddleRight,
    matBottomLeft, matBottomCenter, matBottomRight
  MTextEnt* = object
    props*: CommonProps
    text*: string
    at*: Point3d
    height*: float
    width*: float                  ## reference rectangle width; 0 means no wrapping
    rotation*: Radians
    attachment*: MTextAttachment
    style*: string                 ## text style; "" means the current style
  PointEnt* = object
    props*: CommonProps
    at*: Point3d
  Insert* = object                 ## block reference
    props*: CommonProps
    blockName*: string
    at*: Point3d
    scale*: float
    rotation*: Radians
  LayerDef* = object               ## a LAYER symbol-table record
    name*: string
    color*: int
    linetype*: string
    flags*: int
    lineweight*: Option[int]       ## 1/100 mm; none leaves the drawing default
  LinetypeDef* = object            ## an LTYPE record: a simple dash pattern
    name*: string
    description*: string
    pattern*: seq[float]           ## dash > 0, gap < 0, dot = 0, in drawing units
  TextStyleDef* = object           ## a STYLE record
    name*: string
    font*: string                  ## font file: a .shx or a TrueType file such as msgothic.ttc
    bigFont*: string               ## .shx big font for Asian text with an .shx font; "" for none
    widthFactor*: float
    typeface*: string              ## TrueType family name, e.g. "MS Gothic"; "" for none
    typefaceFlags*: int            ## charset << 8 | pitch-and-family (+ bold/italic bits)

  DimKind* = enum
    dkRotated = 0                  ## linear, measured along `rotation`
    dkAligned = 1                  ## linear, measured along the two points
    dkDiameter = 3
    dkRadius = 4
    dkAngular3 = 5                 ## angular, by its vertex and a point on each side
  Dimension* = object              ## a DIMENSION; AutoCAD draws its graphics
    props*: CommonProps
    kind*: DimKind
    defPoint*: Point3d             ## 10: dimension line end (linear), far chord end (diameter), centre (radius), a point on the arc (angular)
    textMid*: Point3d              ## 11: where the text goes before AutoCAD places it
    ext1*, ext2*: Point3d          ## 13, 14: extension line origins (linear only)
    arcPoint*: Point3d             ## 15: point on the circle (diameter, radius), the vertex (angular)
    rotation*: Radians             ## dkRotated only
    text*: string                  ## "" is the measured value; "<>" stands for it in an override
    style*: string                 ## DIMSTYLE name; "" means the current one
    overrides*: seq[DxfPair]       ## DIMSTYLE overrides of this dimension: (DIMxxx code, value)
  Hatch* = object                  ## a HATCH of closed polyline boundaries: ANSI31 or a solid fill
    props*: CommonProps
    boundaries*: seq[seq[Point2d]] ## the first is the outer one; the rest are islands
    solid*: bool                   ## SOLID fill; `scale` and `angle` are then unused
    scale*: float
    angle*: Radians                ## added to the pattern's own 45°
  Tolerance* = object              ## a TOLERANCE: a geometric tolerance frame
    props*: CommonProps
    at*: Point3d                   ## the middle of the frame's left edge
    text*: string                  ## gdt.shx codes, boxes separated by %%v (`jisparts.gtolText`)
    style*: string                 ## DIMSTYLE giving the text height; "" means the current one
  DimStyleDef* = object            ## a DIMSTYLE record; sizes are on paper, `scale` enlarges them
    name*, textStyle*: string
    scale*, textHeight*, arrowSize*, extOffset*, extExtend*, baselineSpacing*, textGap*: float
    decimals*: int

  Entity* = Line | Circle | Arc | Polyline | TextEnt | MTextEnt | PointEnt |
            Insert | LayerDef | LinetypeDef | TextStyleDef | Dimension | Hatch | Tolerance

  EntityKind = enum ekLine, ekCircle, ekArc, ekPolyline, ekText, ekMText,
                    ekPoint, ekInsert, ekLayer, ekLinetype, ekStyle, ekDimension, ekHatch, ekTolerance
  EntitySpec = object
    dxfName: string
    entityMarker: bool
    subclass: Option[string]

const specs: array[EntityKind, EntitySpec] = [
  ekLine:     EntitySpec(dxfName: "LINE"),
  ekCircle:   EntitySpec(dxfName: "CIRCLE"),
  ekArc:      EntitySpec(dxfName: "ARC"),
  ekPolyline: EntitySpec(dxfName: "LWPOLYLINE", entityMarker: true, subclass: some("AcDbPolyline")),
  ekText:     EntitySpec(dxfName: "TEXT"),
  ekMText:    EntitySpec(dxfName: "MTEXT", entityMarker: true, subclass: some("AcDbMText")),
  ekPoint:    EntitySpec(dxfName: "POINT"),
  ekInsert:   EntitySpec(dxfName: "INSERT"),
  ekLayer:    EntitySpec(dxfName: "LAYER"),
  ekLinetype: EntitySpec(dxfName: "LTYPE"),
  ekStyle:    EntitySpec(dxfName: "STYLE"),
  ekDimension: EntitySpec(dxfName: "DIMENSION", entityMarker: true, subclass: some("AcDbDimension")),
  ekHatch:    EntitySpec(dxfName: "HATCH", entityMarker: true, subclass: some("AcDbHatch")),
  ekTolerance: EntitySpec(dxfName: "TOLERANCE", entityMarker: true, subclass: some("AcDbFcf"))]

const
  ansi31Angle* = 45.0              ## ANSI31 in acadiso.pat: one family of lines at 45°,
  ansi31Spacing* = 3.175           ## 3.175 apart at scale 1

const nameForbidden* = {'<', '>', '/', '\\', '"', ':', ';', '?', '*', '|', '=', ',', '`'}

proc isValidTableName*(name: string): bool =
  ## A layer, linetype or block name AutoCAD accepts: not empty, no control
  ## character, nothing from `nameForbidden`.
  if name.len == 0: return false
  for c in name:
    if c in nameForbidden or c < ' ': return false
  true

proc checkName(what, name: string) =
  if name.len == 0: raiseAutoLisp(what & " name must not be empty")
  if not isValidTableName(name):
    raiseAutoLisp(what & " name \"" & name & "\" contains a character AutoCAD rejects")

proc checkProps(p: CommonProps) =
  if p.layer.len > 0: checkName("layer", p.layer)
  if p.color.isSome and p.color.get notin aciByBlock .. aciByLayer:
    raiseAutoLisp("color " & $p.color.get & " is outside ACI " &
                  $aciByBlock & ".." & $aciByLayer)
  if p.lineweight.isSome and p.lineweight.get notin -3 .. 211:
    raiseAutoLisp("lineweight " & $p.lineweight.get & " is outside -3..211")

proc positive(what: string, v: float) =
  if not (v > 0.0): raiseAutoLisp(what & " must be positive, got " & $v)

proc onLayer*(name: string): CommonProps = CommonProps(layer: name)

proc newLine*(a, b: Point3d, props = CommonProps()): Line =
  checkProps props
  if a == b: raiseAutoLisp("a line needs two distinct points")
  Line(props: props, startPt: a, endPt: b)

proc newCircle*(center: Point3d, radius: float, props = CommonProps()): Circle =
  checkProps props
  positive("circle radius", radius)
  Circle(props: props, center: center, radius: radius)

proc newArc*(center: Point3d, radius: float, startAngle, endAngle: Radians,
             props = CommonProps()): Arc =
  checkProps props
  positive("arc radius", radius)
  Arc(props: props, center: center, radius: radius,
      startAngle: startAngle, endAngle: endAngle)

proc newPolyline*(vertices: openArray[Point2d], closed = false,
                  props = CommonProps()): Polyline =
  checkProps props
  if vertices.len < 2: raiseAutoLisp("a polyline needs at least two vertices")
  Polyline(props: props, vertices: @vertices, closed: closed)

proc newText*(text: string, at: Point3d, height: float, rotation = rad(0.0),
              props = CommonProps(), style = ""): TextEnt =
  checkProps props
  positive("text height", height)
  if style.len > 0: checkName("text style", style)
  TextEnt(props: props, text: text, at: at, height: height, rotation: rotation, style: style)

proc newMText*(text: string, at: Point3d, height: float, width = 0.0,
               rotation = rad(0.0), attachment = matTopLeft,
               props = CommonProps(), style = ""): MTextEnt =
  checkProps props
  positive("mtext height", height)
  if not (width >= 0.0): raiseAutoLisp("mtext width must not be negative")
  if style.len > 0: checkName("text style", style)
  MTextEnt(props: props, text: text, at: at, height: height, width: width,
           rotation: rotation, attachment: attachment, style: style)

proc newPoint*(at: Point3d, props = CommonProps()): PointEnt =
  checkProps props
  PointEnt(props: props, at: at)

proc newInsert*(blockName: string, at: Point3d, scale = 1.0, rotation = rad(0.0),
                props = CommonProps()): Insert =
  checkProps props
  checkName("block", blockName)
  positive("insert scale", scale)
  Insert(props: props, blockName: blockName, at: at, scale: scale, rotation: rotation)

proc newLayer*(name: string, color = 7, linetype = "Continuous", flags = 0,
               lineweight = none(int)): LayerDef =
  checkName("layer", name)
  checkName("linetype", linetype)
  if color notin 1 .. 255: raiseAutoLisp("layer color " & $color & " is outside ACI 1..255")
  if lineweight.isSome and lineweight.get notin 0 .. 211:
    raiseAutoLisp("layer lineweight " & $lineweight.get & " is outside 0..211")
  LayerDef(name: name, color: color, linetype: linetype, flags: flags, lineweight: lineweight)

proc newLinetype*(name, description: string, pattern: openArray[float]): LinetypeDef =
  checkName("linetype", name)
  if pattern.len == 0: raiseAutoLisp("a linetype needs at least one pattern element")
  LinetypeDef(name: name, description: description, pattern: @pattern)

proc newTextStyle*(name, font: string, bigFont = "", widthFactor = 1.0,
                   typeface = "", typefaceFlags = 0): TextStyleDef =
  ## A TrueType style should name its `typeface` too: a .ttc file holds
  ## several faces, and AutoCAD reads the family from the ACAD xdata.
  checkName("text style", name)
  if font.len == 0: raiseAutoLisp("a text style needs a font file")
  positive("text style width factor", widthFactor)
  TextStyleDef(name: name, font: font, bigFont: bigFont, widthFactor: widthFactor,
               typeface: typeface, typefaceFlags: typefaceFlags)

proc dot(a, b: Point3d): float = a.x * b.x + a.y * b.y

proc unit(r: Radians): Point3d =
  ## The unit vector at `r`, with cos/sin rounding noise near 0 snapped away so
  ## that 90° gives exactly (0, 1) and the .lsp carries clean coordinates.
  proc snap(v: float): float = (if abs(v) < 1e-12: 0.0 else: v)
  pt(snap(cos(float(r))), snap(sin(float(r))), 0.0)

proc linearDim(kind: DimKind, a, b, at: Point3d, dir: Point3d, rotation: Radians,
               text, style: string, props: CommonProps): Dimension =
  checkProps props
  if style.len > 0: checkName("dimension style", style)
  if abs(dot(b - a, dir)) <= 1e-9:
    raiseAutoLisp("the two points measure 0 along the dimension direction")
  proc onDimLine(p: Point3d): Point3d = at + dir * dot(p - at, dir)
  let (pa, pb) = (onDimLine(a), onDimLine(b))
  Dimension(props: props, kind: kind, defPoint: pb, textMid: (pa + pb) * 0.5,
            ext1: a, ext2: b, rotation: rotation, text: text, style: style)

proc newLinearDim*(a, b, at: Point3d, rotation = rad(0.0), text = "", style = "",
                   props = CommonProps()): Dimension =
  ## The distance from `a` to `b` measured along `rotation` (0: horizontal,
  ## π/2: vertical), with the dimension line through `at`.
  linearDim(dkRotated, a, b, at, unit(rotation), rotation, text, style, props)

proc newAlignedDim*(a, b, at: Point3d, text = "", style = "",
                    props = CommonProps()): Dimension =
  ## The true distance from `a` to `b`, with the dimension line through `at`.
  let d = distance(a, b)
  if d <= 1e-9: raiseAutoLisp("an aligned dimension needs two distinct points")
  linearDim(dkAligned, a, b, at, (b - a) * (1.0 / d), rad(0.0), text, style, props)

proc newDiameterDim*(center: Point3d, radius: float, angle = toRadians(deg(45.0)),
                     text = "", style = "", props = CommonProps()): Dimension =
  ## The diameter of a circle, measured across it at `angle`.
  checkProps props
  positive("dimensioned radius", radius)
  if style.len > 0: checkName("dimension style", style)
  let u = unit(angle) * radius
  Dimension(props: props, kind: dkDiameter, defPoint: center - u, textMid: center,
            arcPoint: center + u, text: text, style: style)

proc newRadiusDim*(center: Point3d, radius: float, angle = toRadians(deg(45.0)),
                   text = "", style = "", props = CommonProps()): Dimension =
  ## The radius of a circle or arc, drawn from the centre at `angle`.
  checkProps props
  positive("dimensioned radius", radius)
  if style.len > 0: checkName("dimension style", style)
  let u = unit(angle) * radius
  Dimension(props: props, kind: dkRadius, defPoint: center, textMid: center + u * 0.5,
            arcPoint: center + u, text: text, style: style)

proc newAngularDim*(vertex, a, b, arcAt: Point3d, text = "", style = "",
                    props = CommonProps()): Dimension =
  ## The angle at `vertex` between `a` and `b`, with the dimension arc through `arcAt`.
  checkProps props
  if style.len > 0: checkName("dimension style", style)
  for p in [a, b, arcAt]:
    if distance(p, vertex) <= 1e-9:
      raiseAutoLisp("an angular dimension needs its points away from the vertex")
  Dimension(props: props, kind: dkAngular3, defPoint: arcAt, textMid: arcAt,
            ext1: a, ext2: b, arcPoint: vertex, text: text, style: style)

const
  dimOverrideLfac* = 144           ## DIMLFAC: the measured length is multiplied by it
  dimOverrideSe1* = 75             ## DIMSE1: suppress the first extension line
  dimOverrideSd1* = 281            ## DIMSD1: suppress the first dimension line
  dimOverrideGap* = 147            ## DIMGAP: negative frames the text (a basic dimension)

proc withOverride*(d: Dimension, code: int, value: float): Dimension =
  ## `d` with the DIMSTYLE variable `code` overridden: an integer variable
  ## (75, 281) takes the value rounded, a real one (144, 147) as it is.
  result = d
  if code in [dimOverrideSe1, dimOverrideSd1]: result.overrides.add pair(code, int(value))
  else: result.overrides.add pair(code, value)

proc loopArea*(vs: openArray[Point2d]): float =
  ## Signed area (shoelace); 0 for a degenerate loop.
  for i in 0 ..< vs.len:
    let (p, q) = (vs[i], vs[(i + 1) mod vs.len])
    result += p.x * q.y - q.x * p.y
  result / 2

proc newHatch*(boundaries: openArray[seq[Point2d]], scale = 1.0, angle = rad(0.0),
               props = CommonProps(), solid = false): Hatch =
  ## ANSI31 section lining, or with `solid` a solid fill, inside closed
  ## boundaries. The first boundary is the outline; each further one is an
  ## island (a hole) left unfilled.
  checkProps props
  positive("hatch scale", scale)
  if boundaries.len == 0: raiseAutoLisp("a hatch needs at least one boundary")
  for b in boundaries:
    if b.len < 3: raiseAutoLisp("a hatch boundary needs at least three vertices")
    if abs(loopArea(b)) <= 1e-9: raiseAutoLisp("a hatch boundary encloses no area")
  Hatch(props: props, boundaries: @boundaries, solid: solid, scale: scale, angle: angle)

proc newTolerance*(at: Point3d, text: string, style = "", props = CommonProps()): Tolerance =
  checkProps props
  if text.len == 0: raiseAutoLisp("a tolerance frame needs its text")
  if style.len > 0: checkName("dimension style", style)
  Tolerance(props: props, at: at, text: text, style: style)

proc newDimStyle*(name, textStyle: string, scale, textHeight, arrowSize, extOffset,
                  extExtend, baselineSpacing, textGap: float, decimals: int): DimStyleDef =
  checkName("dimension style", name)
  checkName("text style", textStyle)
  for (what, v) in [("dimension scale", scale), ("dimension text height", textHeight),
                    ("arrow size", arrowSize)]:
    positive(what, v)
  if decimals notin 0 .. 8: raiseAutoLisp("dimension decimals must be in 0..8")
  DimStyleDef(name: name, textStyle: textStyle, scale: scale, textHeight: textHeight,
              arrowSize: arrowSize, extOffset: extOffset, extExtend: extExtend,
              baselineSpacing: baselineSpacing, textGap: textGap, decimals: decimals)

proc header(kind: EntityKind, props: CommonProps): seq[DxfPair] =
  let spec = specs[kind]
  result.add pair(gcType, spec.dxfName)
  if spec.entityMarker: result.add pair(gcSubclass, "AcDbEntity")
  if props.layer.len > 0: result.add pair(gcLayer, props.layer)
  if props.linetype.isSome: result.add pair(gcLinetype, props.linetype.get)
  if props.color.isSome: result.add pair(gcColor, props.color.get)
  if props.lineweight.isSome: result.add pair(gcLineweight, props.lineweight.get)
  if spec.subclass.isSome: result.add pair(gcSubclass, spec.subclass.get)

proc toDxf*(e: Line): seq[DxfPair] =
  result = header(ekLine, e.props)
  result.add pair(gcPoint, e.startPt)
  result.add pair(gcPoint2, e.endPt)

proc toDxf*(e: Circle): seq[DxfPair] =
  result = header(ekCircle, e.props)
  result.add pair(gcPoint, e.center)
  result.add pair(gcRadius, e.radius)

proc toDxf*(e: Arc): seq[DxfPair] =
  result = header(ekArc, e.props)
  result.add pair(gcPoint, e.center)
  result.add pair(gcRadius, e.radius)
  result.add pair(gcStartAngle, e.startAngle)
  result.add pair(gcEndAngle, e.endAngle)

proc toDxf*(e: Polyline): seq[DxfPair] =
  result = header(ekPolyline, e.props)
  result.add pair(gcVertexCount, e.vertices.len)
  result.add pair(gcFlags, if e.closed: 1 else: 0)
  for v in e.vertices: result.add pair(gcPoint, v)

proc toDxf*(e: TextEnt): seq[DxfPair] =
  result = header(ekText, e.props)
  result.add pair(gcPoint, e.at)
  result.add pair(gcTextHeight, e.height)
  result.add pair(gcText, e.text)
  result.add pair(gcRotation, e.rotation)
  if e.style.len > 0: result.add pair(gcStyle, e.style)

proc toDxf*(e: MTextEnt): seq[DxfPair] =
  result = header(ekMText, e.props)
  result.add pair(gcPoint, e.at)
  result.add pair(gcTextHeight, e.height)
  if e.width > 0.0: result.add pair(gcTextWidth, e.width)
  result.add pair(gcAttachment, ord(e.attachment))
  result.add pair(gcText, e.text)
  result.add pair(gcRotation, e.rotation)
  if e.style.len > 0: result.add pair(gcStyle, e.style)

proc toDxf*(e: PointEnt): seq[DxfPair] =
  result = header(ekPoint, e.props)
  result.add pair(gcPoint, e.at)

proc toDxf*(e: Insert): seq[DxfPair] =
  result = header(ekInsert, e.props)
  result.add pair(gcName, e.blockName)
  result.add pair(gcPoint, e.at)
  result.add pair(gcScaleX, e.scale)
  result.add pair(gcScaleY, e.scale)
  result.add pair(gcScaleZ, e.scale)
  result.add pair(gcRotation, e.rotation)

proc toDxf*(e: LayerDef): seq[DxfPair] =
  ## A symbol-table record, not an entity: its own markers, no layer/color props.
  result.add pair(gcType, specs[ekLayer].dxfName)
  result.add pair(gcSubclass, "AcDbSymbolTableRecord")
  result.add pair(gcSubclass, "AcDbLayerTableRecord")
  result.add pair(gcName, e.name)
  result.add pair(gcFlags, e.flags)
  result.add pair(gcColor, e.color)
  result.add pair(gcLinetype, e.linetype)
  if e.lineweight.isSome: result.add pair(gcLineweight, e.lineweight.get)

proc toDxf*(e: LinetypeDef): seq[DxfPair] =
  ## Group 72 is always 65 ('A'); 73 counts the elements, 40 is the pattern
  ## length, then one 49 (length) + 74 (0: a plain element) per element.
  var total = 0.0
  for x in e.pattern: total += abs(x)
  result.add pair(gcType, specs[ekLinetype].dxfName)
  result.add pair(gcSubclass, "AcDbSymbolTableRecord")
  result.add pair(gcSubclass, "AcDbLinetypeTableRecord")
  result.add pair(gcName, e.name)
  result.add pair(gcFlags, 0)
  result.add pair(gcDescription, e.description)
  result.add pair(gcLtAlignment, 65)
  result.add pair(gcLtElementCount, e.pattern.len)
  result.add pair(gcLtPatternLength, total)
  for x in e.pattern:
    result.add pair(gcLtElementLength, x)
    result.add pair(gcLtElementType, 0)

proc toDxf*(e: TextStyleDef): seq[DxfPair] =
  result.add pair(gcType, specs[ekStyle].dxfName)
  result.add pair(gcSubclass, "AcDbSymbolTableRecord")
  result.add pair(gcSubclass, "AcDbTextStyleTableRecord")
  result.add pair(gcName, e.name)
  result.add pair(gcFlags, 0)
  result.add pair(gcTextHeight, 0.0)          # 0: height is set per text
  result.add pair(gcScaleX, e.widthFactor)
  result.add pair(gcRotation, 0.0)            # oblique angle
  result.add pair(gcStyleGenFlags, 0)
  result.add pair(gcStyleLastHeight, 2.5)
  result.add pair(gcDescription, e.font)
  result.add pair(gcStyleBigFont, e.bigFont)
  if e.typeface.len > 0:
    result.add xdata("ACAD", [pair(gcXdString, e.typeface), pair(gcXdLong, e.typefaceFlags)])

proc toDxf*(e: Dimension): seq[DxfPair] =
  result = header(ekDimension, e.props)
  result.add pair(gcPoint, e.defPoint)
  result.add pair(gcDimTextMid, e.textMid)
  result.add pair(gcDimType, ord(e.kind) + 32)
  result.add pair(gcText, e.text)
  if e.style.len > 0: result.add pair(gcDimStyleName, e.style)
  case e.kind
  of dkRotated, dkAligned:
    result.add pair(gcSubclass, "AcDbAlignedDimension")
    result.add pair(gcDimExt1, e.ext1)
    result.add pair(gcDimExt2, e.ext2)
    if e.kind == dkRotated:
      result.add pair(gcRotation, e.rotation)
      result.add pair(gcSubclass, "AcDbRotatedDimension")
  of dkDiameter, dkRadius:
    result.add pair(gcSubclass,
                    if e.kind == dkDiameter: "AcDbDiametricDimension" else: "AcDbRadialDimension")
    result.add pair(gcDimArcPoint, e.arcPoint)
    result.add pair(gcDimLeader, 0.0)
  of dkAngular3:
    result.add pair(gcSubclass, "AcDb3PointAngularDimension")
    result.add pair(gcDimExt1, e.ext1)
    result.add pair(gcDimExt2, e.ext2)
    result.add pair(gcDimArcPoint, e.arcPoint)
  if e.overrides.len > 0:
    # Per-dimension DIMSTYLE overrides: (1070 . code) then (1070 . int) or (1040 . real).
    var data = @[pair(gcXdString, "DSTYLE"), pair(gcXdControl, "{")]
    for o in e.overrides:
      data.add pair(gcXdInt, o.code)
      case o.value
      of DxfInt(i): data.add pair(gcXdInt, i)
      of DxfReal(f): data.add pair(gcXdReal, f)
      else: raiseAutoLisp("a dimension override is an integer or a real")
    data.add pair(gcXdControl, "}")
    result.add xdata("ACAD", data)

proc toDxf*(e: Hatch): seq[DxfPair] =
  ## One polyline path per boundary, then the ANSI31 line family at
  ## `scale` and `angle`: its offset is (0, spacing) turned by the line angle.
  result = header(ekHatch, e.props)
  result.add pair(gcPoint, pt(0.0, 0.0, 0.0))
  result.add pair(gcExtrusion, pt(0.0, 0.0, 1.0))
  result.add pair(gcHatchPattern, if e.solid: "SOLID" else: "ANSI31")
  result.add pair(gcHatchSolid, if e.solid: 1 else: 0)
  result.add pair(gcHatchAssoc, 0)
  result.add pair(gcHatchPaths, e.boundaries.len)
  for i, b in e.boundaries:
    result.add pair(gcPathFlags, if i == 0: 3 else: 2)
    result.add pair(gcPathBulges, 0)
    result.add pair(gcPathClosed, 1)
    result.add pair(gcPathVertices, b.len)
    for v in b: result.add pair(gcPoint, v)
    result.add pair(gcPathSources, 0)
  if e.solid:
    result.add pair(gcHatchStyle, 0)
    result.add pair(gcPatternType, 1)
    result.add pair(gcSeedCount, 0)
    return
  let lineAngle = float(toRadians(deg(ansi31Angle))) + float(e.angle)
  let spacing = ansi31Spacing * e.scale
  result.add pair(gcHatchStyle, 0)
  result.add pair(gcPatternType, 1)
  result.add pair(gcPatternAngle, e.angle)
  result.add pair(gcPatternScale, e.scale)
  result.add pair(gcPatternDouble, 0)
  result.add pair(gcPatternLines, 1)
  result.add pair(gcLineAngle, rad(lineAngle))
  result.add pair(gcLineBaseX, 0.0)
  result.add pair(gcLineBaseY, 0.0)
  result.add pair(gcLineOffsetX, -spacing * sin(lineAngle))
  result.add pair(gcLineOffsetY, spacing * cos(lineAngle))
  result.add pair(gcLineDashes, 0)
  result.add pair(gcSeedCount, 0)

proc toDxf*(e: Tolerance): seq[DxfPair] =
  result = header(ekTolerance, e.props)
  if e.style.len > 0: result.add pair(gcDimStyleName, e.style)
  result.add pair(gcPoint, e.at)
  result.add pair(gcText, e.text)
  result.add pair(gcExtrusion, pt(0.0, 0.0, 1.0))
  result.add pair(gcPoint2, pt(1.0, 0.0, 0.0))     # the frame's X direction

proc toDxf*(e: DimStyleDef): seq[DxfPair] =
  ## Everything but the text style, which is a handle (group 340) that only
  ## the running drawing knows: `ensureDimStyle` adds it.
  result.add pair(gcType, "DIMSTYLE")
  result.add pair(gcSubclass, "AcDbSymbolTableRecord")
  result.add pair(gcSubclass, "AcDbDimStyleTableRecord")
  result.add pair(gcName, e.name)
  result.add pair(gcFlags, 0)
  result.add pair(40, e.scale)              # DIMSCALE
  result.add pair(41, e.arrowSize)          # DIMASZ
  result.add pair(42, e.extOffset)          # DIMEXO
  result.add pair(43, e.baselineSpacing)    # DIMDLI
  result.add pair(44, e.extExtend)          # DIMEXE
  result.add pair(140, e.textHeight)        # DIMTXT
  result.add pair(141, 0.0)                 # DIMCEN: no centre mark; centre lines are drawn
  result.add pair(147, e.textGap)           # DIMGAP
  result.add pair(73, 0)                    # DIMTIH: text inside aligned with the dimension line
  result.add pair(74, 0)                    # DIMTOH: text outside aligned too
  result.add pair(77, 1)                    # DIMTAD: text above the dimension line
  result.add pair(78, 8)                    # DIMZIN: drop trailing zeros (12, 5.5)
  result.add pair(172, 1)                   # DIMTOFL: dimension line between extension lines
  result.add pair(176, aciByLayer)          # DIMCLRD
  result.add pair(177, aciByLayer)          # DIMCLRE
  result.add pair(178, aciByLayer)          # DIMCLRT
  result.add pair(179, 0)                   # DIMADEC
  result.add pair(271, e.decimals)          # DIMDEC
  result.add pair(275, 0)                   # DIMAUNIT: decimal degrees
  result.add pair(277, 2)                   # DIMLUNIT: decimal
  result.add pair(278, ord('.'))            # DIMDSEP

proc entmake*(e: Entity): LispNode =
  ## `(entmake '((0 . "LINE") ...))`
  call("entmake", quote(toLisp(toDxf(e))))

proc ensureRecord(table, name: string, record: LispNode): LispNode =
  ## `entmake` fails quietly when the record exists; this creates it only if absent.
  ifx(call("not", call("tblsearch", str(table), str(name))), record)

proc ensureLayer*(l: LayerDef): LispNode = ensureRecord("LAYER", l.name, entmake(l))
proc ensureLinetype*(l: LinetypeDef): LispNode = ensureRecord("LTYPE", l.name, entmake(l))
proc ensureTextStyle*(s: TextStyleDef): LispNode = ensureRecord("STYLE", s.name, entmake(s))

proc ensureDimStyle*(d: DimStyleDef): LispNode =
  ## `(entmake (append '(...) (list (cons 340 (tblobjname "STYLE" name)))))`:
  ## the text style goes in by handle, looked up when the command runs.
  ensureRecord("DIMSTYLE", d.name,
    call("entmake", call("append", quote(toLisp(toDxf(d))),
      call("list", call("cons", num(340), call("tblobjname", str("STYLE"), str(d.textStyle)))))))
