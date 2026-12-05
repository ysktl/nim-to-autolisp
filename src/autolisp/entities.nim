## Typed entities. Each produces its DXF pairs through `toDxf`; the mandatory
## group codes (code 0 first, subclass markers, counts, flags) live in the
## `specs` table and the per-entity procs below, never at a call site.

import std/options
import ./[errors, sexp, forms, geom, dxf]

type
  CommonProps* = object
    layer*: string                 ## "" means: leave it on the current layer
    color*: Option[int]            ## ACI 1..255, or 256 = ByLayer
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

  Entity* = Line | Circle | Arc | Polyline | TextEnt | MTextEnt | PointEnt |
            Insert | LayerDef

  EntityKind = enum ekLine, ekCircle, ekArc, ekPolyline, ekText, ekMText,
                    ekPoint, ekInsert, ekLayer
  EntitySpec = object
    dxfName: string
    entityMarker: bool             ## emit (100 . "AcDbEntity") right after code 0
    subclass: string               ## marker emitted after the common props, or ""

const specs: array[EntityKind, EntitySpec] = [
  ekLine:     EntitySpec(dxfName: "LINE"),
  ekCircle:   EntitySpec(dxfName: "CIRCLE"),
  ekArc:      EntitySpec(dxfName: "ARC"),
  ekPolyline: EntitySpec(dxfName: "LWPOLYLINE", entityMarker: true, subclass: "AcDbPolyline"),
  ekText:     EntitySpec(dxfName: "TEXT"),
  ekMText:    EntitySpec(dxfName: "MTEXT", entityMarker: true, subclass: "AcDbMText"),
  ekPoint:    EntitySpec(dxfName: "POINT"),
  ekInsert:   EntitySpec(dxfName: "INSERT"),
  ekLayer:    EntitySpec(dxfName: "LAYER")]

# --- validation ------------------------------------------------------------

const nameForbidden = {'<', '>', '/', '\\', '"', ':', ';', '?', '*', '|', '=', ',', '`'}

proc checkName(what, name: string) =
  if name.len == 0: raiseAutoLisp(what & " name must not be empty")
  for c in name:
    if c in nameForbidden or c < ' ':
      raiseAutoLisp(what & " name \"" & name & "\" contains a character AutoCAD rejects")

proc checkProps(p: CommonProps) =
  if p.layer.len > 0: checkName("layer", p.layer)
  if p.color.isSome and p.color.get notin 0 .. 256:
    raiseAutoLisp("color " & $p.color.get & " is outside ACI 0..256")
  if p.lineweight.isSome and p.lineweight.get notin -3 .. 211:
    raiseAutoLisp("lineweight " & $p.lineweight.get & " is outside -3..211")

proc positive(what: string, v: float) =
  if not (v > 0.0): raiseAutoLisp(what & " must be positive, got " & $v)

proc onLayer*(name: string): CommonProps = CommonProps(layer: name)

# --- constructors ----------------------------------------------------------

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
              props = CommonProps()): TextEnt =
  checkProps props
  positive("text height", height)
  TextEnt(props: props, text: text, at: at, height: height, rotation: rotation)

proc newMText*(text: string, at: Point3d, height: float, width = 0.0,
               rotation = rad(0.0), attachment = matTopLeft,
               props = CommonProps()): MTextEnt =
  checkProps props
  positive("mtext height", height)
  if not (width >= 0.0): raiseAutoLisp("mtext width must not be negative")
  MTextEnt(props: props, text: text, at: at, height: height, width: width,
           rotation: rotation, attachment: attachment)

proc newPoint*(at: Point3d, props = CommonProps()): PointEnt =
  checkProps props
  PointEnt(props: props, at: at)

proc newInsert*(blockName: string, at: Point3d, scale = 1.0, rotation = rad(0.0),
                props = CommonProps()): Insert =
  checkProps props
  checkName("block", blockName)
  positive("insert scale", scale)
  Insert(props: props, blockName: blockName, at: at, scale: scale, rotation: rotation)

proc newLayer*(name: string, color = 7, linetype = "Continuous", flags = 0): LayerDef =
  checkName("layer", name)
  checkName("linetype", linetype)
  if color notin 1 .. 255: raiseAutoLisp("layer color " & $color & " is outside ACI 1..255")
  LayerDef(name: name, color: color, linetype: linetype, flags: flags)

# --- DXF pairs -------------------------------------------------------------

proc header(kind: EntityKind, props: CommonProps): seq[DxfPair] =
  ## Code 0, the AcDbEntity marker where the spec wants it, then the common props.
  let spec = specs[kind]
  result.add pair(gcType, spec.dxfName)
  if spec.entityMarker: result.add pair(gcSubclass, "AcDbEntity")
  if props.layer.len > 0: result.add pair(gcLayer, props.layer)
  if props.linetype.isSome: result.add pair(gcLinetype, props.linetype.get)
  if props.color.isSome: result.add pair(gcColor, props.color.get)
  if props.lineweight.isSome: result.add pair(gcLineweight, props.lineweight.get)
  if spec.subclass.len > 0: result.add pair(gcSubclass, spec.subclass)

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

proc toDxf*(e: MTextEnt): seq[DxfPair] =
  result = header(ekMText, e.props)
  result.add pair(gcPoint, e.at)
  result.add pair(gcTextHeight, e.height)
  if e.width > 0.0: result.add pair(gcTextWidth, e.width)
  result.add pair(gcAttachment, ord(e.attachment))
  result.add pair(gcText, e.text)
  result.add pair(gcRotation, e.rotation)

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

# --- entmake ---------------------------------------------------------------

proc entmake*(e: Entity): LispNode =
  ## `(entmake '((0 . "LINE") ...))`
  call("entmake", quote(toLisp(toDxf(e))))

proc ensureLayer*(l: LayerDef): LispNode =
  ## `entmake` fails quietly when the layer exists; this creates it only if absent.
  ifx(call("not", call("tblsearch", str("LAYER"), str(l.name))), entmake(l))
