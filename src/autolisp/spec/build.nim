## Turns a validated spec into a `Program`: an optional header comment, then
## one `c:COMMAND` defun that ensures each layer, defines each block and
## draws each entity in order. An omitted field takes its default from the `model` tables. With a
## `sheet`, the JIS standards come first and the sheet is drawn before the
## entities. Each dimension that measures drawn geometry is kept in a local
## and tied to that geometry at the end (`dimassoc`).

import std/[json, options, tables]
import ../[errors, geom, entities, program, sexp, forms, diagnostics, jis, jisparts, dimassoc]
import ./[model, validate, attach, parts]

proc flt(n: JsonNode): float = n.getFloat

proc point3(n: JsonNode): Point3d =
  pt(n[0].flt, n[1].flt, if n.len > 2: n[2].flt else: 0.0)

proc point2(n: JsonNode): Point2d = pt(n[0].flt, n[1].flt)

proc angle(n: JsonNode): Radians =
  if n.hasKey("deg"): toRadians(deg(n["deg"].flt)) else: rad(n["rad"].flt)

proc props(n: JsonNode): CommonProps =
  result.layer = n{"layer"}.getStr
  if n.hasKey("color"): result.color = some(n["color"].getInt)
  if n.hasKey("linetype"): result.linetype = some(n["linetype"].getStr)
  if n.hasKey("lineweight"): result.lineweight = some(n["lineweight"].getInt)

proc attachment(name: string): MTextAttachment =
  for a in MTextAttachment:
    if mtextAttachments[ord(a) - 1] == name: return a
  raiseAutoLisp("unknown mtext attachment " & name)

proc dimExtras(d: Dimension, n: JsonNode): Dimension =
  ## The overrides a dimension's own fields ask for: a framed (basic) value,
  ## and the length factor of a scaled view (`expandParts` sets it).
  result = d
  if n{"basic"}.getBool: result = result.withOverride(dimOverrideGap, -dimTextGap)
  let lfac = n{"lengthFactor"}.getFloat(1.0)
  if lfac != 1.0: result = result.withOverride(dimOverrideLfac, lfac)

type Defaults = object
  ## What an omitted field means here: with a sheet, the JIS styles and scale.
  textStyle, dimStyle: string
  hatchScale: float

proc drawEntity(body: var Program, n: JsonNode, defaults: Defaults) =
  let d = entityDescs[entityDesc(n["type"].str)]
  template f(name: string): JsonNode = field(n, d, name)
  let p = props(n)
  let style = n{"style"}.getStr(defaults.textStyle)
  let dimStyle = n{"dimstyle"}.getStr(defaults.dimStyle)
  let dimText = toleranceText(n)
  case d.typeName
  of "line": body.draw newLine(point3(f"from"), point3(f"to"), p)
  of "circle": body.draw newCircle(point3(f"center"), f"radius".flt, p)
  of "arc":
    body.draw newArc(point3(f"center"), f"radius".flt, angle(f"start"), angle(f"end"), p)
  of "polyline":
    var vs: seq[Point2d]
    for v in f"vertices": vs.add point2(v)
    body.draw newPolyline(vs, f"closed".getBool, p)
  of "text":
    body.draw newText(f"text".str, point3(f"at"), f"height".flt, angle(f"rotation"), p, style)
  of "mtext":
    body.draw newMText(f"text".str, point3(f"at"), f"height".flt, f"width".flt,
                       angle(f"rotation"), attachment(f"attachment".str), p, style)
  of "point": body.draw newPoint(point3(f"at"), p)
  of "insert":
    body.draw newInsert(f"block".str, point3(f"at"), f"scale".flt, angle(f"rotation"), p)
  of "dim-linear":
    var (a, b, at) = (point3(f"from"), point3(f"to"), point3(f"at"))
    let text = dimText
    let half = n{"half"}.getBool
    var dim =
      case f"direction".str
      of "horizontal":
        if half: a = pt(2 * a.x - b.x, b.y, b.z)
        newLinearDim(a, b, at, rad(0.0), text, dimStyle, p)
      of "vertical":
        if half: a = pt(b.x, 2 * a.y - b.y, b.z)
        newLinearDim(a, b, at, toRadians(deg(90.0)), text, dimStyle, p)
      else:
        if half: a = a * 2.0 - b
        newAlignedDim(a, b, at, text, dimStyle, p)
    # A half dimension measures from the mirror of `to` across the axis, so
    # its value is the whole width; its first half is left out.
    if half: dim = dim.withOverride(dimOverrideSe1, 1).withOverride(dimOverrideSd1, 1)
    body.draw dim.dimExtras(n)
  of "dim-angular":
    body.draw newAngularDim(point3(f"center"), point3(f"from"), point3(f"to"), point3(f"at"),
                            dimText, dimStyle, p).dimExtras(n)
  of "dim-diameter":
    body.draw newDiameterDim(point3(f"center"), f"radius".flt, angle(f"angle"),
                             dimText, dimStyle, p).dimExtras(n)
  of "dim-radius":
    body.draw newRadiusDim(point3(f"center"), f"radius".flt, angle(f"angle"),
                           dimText, dimStyle, p).dimExtras(n)
  of "hatch":
    var loops: seq[seq[Point2d]]
    for loop in f"boundaries":
      var vs: seq[Point2d]
      for v in loop: vs.add point2(v)
      loops.add vs
    body.draw newHatch(loops, n{"scale"}.getFloat(defaults.hatchScale), angle(f"angle"), p,
                       solid = f"pattern".str == "SOLID")
  of "gtol":
    var datums: seq[string]
    for d in n{"datums"}.getElems: datums.add d.str
    let value = f"value".str & (if f"common".getBool: " CZ" else: "")
    var text = gtolText(gtolSymbol(f"symbol".str).get, value, f"diameter".getBool, datums)
    if n.hasKey("second"):
      # A second row of the frame [to verify: TOLERANCE separates rows with ^J].
      let row = n["second"]
      var datums2: seq[string]
      for d in row{"datums"}.getElems: datums2.add d.str
      text.add "^J" & gtolText(gtolSymbol(row{"symbol"}.getStr(f"symbol".str)).get,
                               row["value"].str, row{"diameter"}.getBool, datums2)
    body.draw newTolerance(point3(f"at"), text, dimStyle, p)
  else: raiseAutoLisp("no builder for entity type " & d.typeName)

proc usesSpecial(spec: JsonNode): bool =
  ## Whether something is drawn on the SPECIAL layer and the spec does not
  ## declare that layer itself.
  for l in spec{"layers"}.getElems:
    if l{"name"}.getStr == specialLayer.name: return false
  for e in spec["entities"]:
    if e{"layer"}.getStr == specialLayer.name: return true
  for b in spec{"blocks"}.getElems:
    for e in b["entities"]:
      if e{"layer"}.getStr == specialLayer.name: return true
  false

proc buildSpec*(spec: JsonNode): Program =
  ## The `.lsp` program for a spec that `validateSpec` accepts. Raises
  ## `AutoLispError` on a spec it would reject.
  if validateSpec(spec).hasErrors:
    raiseAutoLisp("the spec has errors; run validateSpec for the details")
  let spec = expandParts(spec).spec
  var body: Program
  let sheet = if spec.hasKey("sheet"): some(sheetFrom(spec["sheet"])) else: none(Sheet)
  if sheet.isSome:
    body.addStandards(sheet.get)
    if usesSpecial(spec):
      let l = specialLayer
      body.add ensureLayer(newLayer(l.name, l.color, l.linetype, lineweight = some(l.lineweight)))
  for l in spec{"layers"}.getElems:
    body.add ensureLayer(newLayer(field(l, layerDesc, "name").str,
                                  field(l, layerDesc, "color").getInt,
                                  field(l, layerDesc, "linetype").str))
  let defaults =
    if sheet.isSome: Defaults(textStyle: styleName, dimStyle: dimStyleName,
                              hatchScale: factor(sheet.get.scale))
    else: Defaults(hatchScale: 1.0)
  for b in spec{"blocks"}.getElems:
    var blockBody: Program
    for e in b["entities"]: blockBody.drawEntity(e, defaults)
    body.add ensureBlock(b["name"].str, point3(field(b, blockDesc, "base")), blockBody)
  if sheet.isSome: body.addSheet(sheet.get)
  var links = initTable[int, DimLink]()
  for a in dimAttachments(spec):
    if a.link.isSome: links[a.index] = a.link.get
  var linked: seq[DimLink]
  for i, e in spec["entities"].elems:
    body.drawEntity(e, defaults)
    if i in links:
      linked.add links[i]
      body.add setq(dimVar(linked.len), call("entlast"))
  for f in associationPass(linked): body.add f
  if spec.hasKey("comment"): result.add comment(spec["comment"].str)
  result.add body.asCommand(spec["command"].str, associationLocals(linked.len))
