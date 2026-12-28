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
  gcXdControl* = 1002    ## "{" and "}" around a list in xdata
  gcXdInt* = 1070        ## a 16-bit integer in xdata
  gcXdReal* = 1040       ## a real in xdata

const
  aciByBlock* = 0        ## colour 0: take the colour of the containing block
  aciByLayer* = 256      ## colour 256: take the colour of the layer

type
  DxfValue* = object
    case
    of DxfInt:    intVal*: int
    of DxfReal:   realVal*: float
    of DxfStr:    strVal*: string
    of DxfPoint2: p2*: Point2d
    of DxfPoint3: p3*: Point3d
    of DxfXdata:
      app*: string               ## registered application name, e.g. "ACAD"
      data*: seq[DxfPair]
  DxfPair* = object
    code*: int
    value*: DxfValue

proc finite(f: float): float =
  if f != f or f == Inf or f == -Inf:
    raiseAutoLisp("a DXF value cannot be the non-finite real " & $f)
  f

proc dxfValue*(i: int): DxfValue = DxfInt(intVal: i)
proc dxfValue*(f: float): DxfValue = DxfReal(realVal: finite(f))
proc dxfValue*(r: Radians): DxfValue = dxfValue(float(r))
proc dxfValue*(s: string): DxfValue = DxfStr(strVal: s)
proc dxfValue*(p: Point2d): DxfValue =
  DxfPoint2(p2: pt(finite(p.x), finite(p.y)))
proc dxfValue*(p: Point3d): DxfValue =
  DxfPoint3(p3: pt(finite(p.x), finite(p.y), finite(p.z)))

proc xdata*(app: string, data: openArray[DxfPair]): DxfPair =
  ## The `(-3 ("APP" pairs...))` entry that ends an entmake list.
  if app.len == 0: raiseAutoLisp("xdata needs an application name")
  DxfPair(code: gcXdata, value: DxfXdata(app: app, data: @data))

template pair*(groupCode: int, v: untyped): DxfPair =
  ## `pair(gcLayer, "WALLS")`. The value goes through `dxfValue`, so a
  ## `Degrees` is rejected at compile time.
  DxfPair(code: groupCode, value: dxfValue(v))

proc toLisp*(p: DxfPair): LispNode =
  ## Scalars are dotted pairs `(40 . 5.0)`; points are flat lists `(10 1.0 2.0 0.0)`.
  let code = num(p.code)
  case p.value
  of DxfInt(i): dotted(code, num(i))
  of DxfReal(f): dotted(code, real(f))
  of DxfStr(s): dotted(code, str(s))
  of DxfPoint2(q): lst(code, real(q.x), real(q.y))
  of DxfPoint3(q): lst(code, real(q.x), real(q.y), real(q.z))
  of DxfXdata(app, data):
    var group = lst(str(app))
    for d in data: group.add toLisp(d)
    lst(code, group)

proc toLisp*(pairs: openArray[DxfPair]): LispNode =
  ## The association list `((0 . "LINE") ...)`, unquoted.
  result = lst()
  for p in pairs: result.add toLisp(p)
