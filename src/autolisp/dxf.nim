## DXF group codes by name, and the value/pair types entities are made of.
## Only `Radians` converts to a `DxfValue`; a `Degrees` is a compile error.

import ./[errors, sexp, geom]

const
  gcText* = 1            ## the string of TEXT / MTEXT
  gcName* = 2            ## block name (INSERT), layer name (LAYER)
  gcLinetype* = 6
  gcStyle* = 7
  gcLayer* = 8
  gcType* = 0            ## entity type
  gcPoint* = 10          ## primary point: start, center, insertion, vertex
  gcPoint2* = 11         ## secondary point: LINE end
  gcRadius* = 40
  gcTextHeight* = 40
  gcScaleX* = 41
  gcTextWidth* = 41      ## MTEXT reference rectangle width
  gcScaleY* = 42
  gcScaleZ* = 43
  gcRotation* = 50       ## radians in entmake
  gcStartAngle* = 50     ## radians in entmake
  gcEndAngle* = 51       ## radians in entmake
  gcColor* = 62
  gcFlags* = 70          ## LWPOLYLINE closed flag, LAYER flags
  gcAttachment* = 71     ## MTEXT attachment point
  gcVertexCount* = 90
  gcSubclass* = 100
  gcLineweight* = 370
  gcDescription* = 3     ## LTYPE description, STYLE font file
  gcStyleBigFont* = 4
  gcStyleLastHeight* = 42
  gcStyleGenFlags* = 71
  gcLtAlignment* = 72    ## always 65 ('A')
  gcLtElementCount* = 73
  gcLtPatternLength* = 40
  gcLtElementLength* = 49
  gcLtElementType* = 74
  # DIMENSION
  gcDimStyleName* = 3    ## the DIMSTYLE a DIMENSION uses
  gcDimTextMid* = 11
  gcDimExt1* = 13        ## first extension line origin
  gcDimExt2* = 14        ## second extension line origin
  gcDimArcPoint* = 15    ## the point on the circle (diameter, radius)
  gcDimLeader* = 40      ## leader length (diameter, radius)
  gcDimType* = 70        ## 0 rotated, 1 aligned, 3 diameter, 4 radius; +32 always
  # HATCH
  gcExtrusion* = 210
  gcHatchPattern* = 2
  gcHatchSolid* = 70
  gcHatchAssoc* = 71
  gcHatchPaths* = 91
  gcPathFlags* = 92      ## 1 external, 2 polyline
  gcPathBulges* = 72
  gcPathClosed* = 73
  gcPathVertices* = 93
  gcPathSources* = 97
  gcHatchStyle* = 75     ## 0 normal (odd parity)
  gcPatternType* = 76    ## 1 predefined
  gcPatternAngle* = 52
  gcPatternScale* = 41
  gcPatternDouble* = 77
  gcPatternLines* = 78
  gcLineAngle* = 53
  gcLineBaseX* = 43
  gcLineBaseY* = 44
  gcLineOffsetX* = 45
  gcLineOffsetY* = 46
  gcLineDashes* = 79
  gcSeedCount* = 98
  gcXdata* = -3          ## extended data: (-3 ("APPNAME" (1000 . "...") ...))
  gcXdString* = 1000
  gcXdLong* = 1071

const
  aciByBlock* = 0        ## colour 0: take the colour of the containing block
  aciByLayer* = 256      ## colour 256: take the colour of the layer

type
  DxfValueKind* = enum dvInt, dvReal, dvStr, dvPoint2, dvPoint3, dvXdata
  DxfValue* = object
    case kind*: DxfValueKind
    of dvInt:    intVal*: int
    of dvReal:   realVal*: float
    of dvStr:    strVal*: string
    of dvPoint2: p2*: Point2d
    of dvPoint3: p3*: Point3d
    of dvXdata:
      app*: string               ## registered application name, e.g. "ACAD"
      data*: seq[DxfPair]
  DxfPair* = object
    code*: int
    value*: DxfValue

proc finite(f: float): float =
  if f != f or f == Inf or f == -Inf:
    raiseAutoLisp("a DXF value cannot be the non-finite real " & $f)
  f

proc dxfValue*(i: int): DxfValue = DxfValue(kind: dvInt, intVal: i)
proc dxfValue*(f: float): DxfValue = DxfValue(kind: dvReal, realVal: finite(f))
proc dxfValue*(r: Radians): DxfValue = dxfValue(float(r))
proc dxfValue*(s: string): DxfValue = DxfValue(kind: dvStr, strVal: s)
proc dxfValue*(p: Point2d): DxfValue =
  DxfValue(kind: dvPoint2, p2: pt(finite(p.x), finite(p.y)))
proc dxfValue*(p: Point3d): DxfValue =
  DxfValue(kind: dvPoint3, p3: pt(finite(p.x), finite(p.y), finite(p.z)))

proc xdata*(app: string, data: openArray[DxfPair]): DxfPair =
  ## The `(-3 ("APP" pairs...))` entry that ends an entmake list.
  if app.len == 0: raiseAutoLisp("xdata needs an application name")
  DxfPair(code: gcXdata, value: DxfValue(kind: dvXdata, app: app, data: @data))

template pair*(groupCode: int, v: untyped): DxfPair =
  ## `pair(gcLayer, "WALLS")`. The value goes through `dxfValue`, so a
  ## `Degrees` is rejected at compile time.
  DxfPair(code: groupCode, value: dxfValue(v))

proc toLisp*(p: DxfPair): LispNode =
  ## Scalars are dotted pairs `(40 . 5.0)`; points are flat lists `(10 1.0 2.0 0.0)`.
  let code = num(p.code)
  case p.value.kind
  of dvInt: dotted(code, num(p.value.intVal))
  of dvReal: dotted(code, real(p.value.realVal))
  of dvStr: dotted(code, str(p.value.strVal))
  of dvPoint2: lst(code, real(p.value.p2.x), real(p.value.p2.y))
  of dvPoint3: lst(code, real(p.value.p3.x), real(p.value.p3.y), real(p.value.p3.z))
  of dvXdata:
    var group = lst(str(p.value.app))
    for d in p.value.data: group.items.add toLisp(d)
    lst(code, group)

proc toLisp*(pairs: openArray[DxfPair]): LispNode =
  ## The association list `((0 . "LINE") ...)`, unquoted.
  result = lst()
  for p in pairs: result.items.add toLisp(p)
