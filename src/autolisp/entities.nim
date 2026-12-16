## Typed entities. Each produces its DXF pairs through `toDxf`; the mandatory
## group codes (code 0 first, subclass markers, counts, flags) live in the
## `specs` table and the per-entity procs below, never at a call site.

import std/options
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

  Entity* = Line | Circle | Arc | Polyline | TextEnt | MTextEnt | PointEnt |
            Insert | LayerDef | LinetypeDef | TextStyleDef

  EntityKind = enum ekLine, ekCircle, ekArc, ekPolyline, ekText, ekMText,
                    ekPoint, ekInsert, ekLayer, ekLinetype, ekStyle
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
  ekStyle:    EntitySpec(dxfName: "STYLE")]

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

proc entmake*(e: Entity): LispNode =
  ## `(entmake '((0 . "LINE") ...))`
  call("entmake", quote(toLisp(toDxf(e))))

proc ensureRecord(table, name: string, record: LispNode): LispNode =
  ## `entmake` fails quietly when the record exists; this creates it only if absent.
  ifx(call("not", call("tblsearch", str(table), str(name))), record)

proc ensureLayer*(l: LayerDef): LispNode = ensureRecord("LAYER", l.name, entmake(l))
proc ensureLinetype*(l: LinetypeDef): LispNode = ensureRecord("LTYPE", l.name, entmake(l))
proc ensureTextStyle*(s: TextStyleDef): LispNode = ensureRecord("STYLE", s.name, entmake(s))
