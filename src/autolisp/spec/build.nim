## Turns a validated spec into a `Program`: an optional header comment, then
## one `c:COMMAND` defun that ensures each layer and draws each entity in
## order. An omitted field takes its default from the `model` tables. With a
## `sheet`, the JIS standards come first and the sheet is drawn before the
## entities.

import std/[json, options]
import ../[errors, geom, entities, program, sexp, diagnostics, jis]
import ./[model, validate]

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

proc drawEntity(body: var Program, n: JsonNode, defaultStyle: string) =
  let d = entityDescs[entityDesc(n["type"].str)]
  template f(name: string): JsonNode = field(n, d, name)
  let p = props(n)
  let style = n{"style"}.getStr(defaultStyle)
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
  else: raiseAutoLisp("no builder for entity type " & d.typeName)

proc buildSpec*(spec: JsonNode): Program =
  ## The `.lsp` program for a spec that `validateSpec` accepts. Raises
  ## `AutoLispError` on a spec it would reject.
  if validateSpec(spec).hasErrors:
    raiseAutoLisp("the spec has errors; run validateSpec for the details")
  var body: Program
  let sheet = if spec.hasKey("sheet"): some(sheetFrom(spec["sheet"])) else: none(Sheet)
  if sheet.isSome: body.addStandards(sheet.get)
  for l in spec{"layers"}.getElems:
    body.add ensureLayer(newLayer(field(l, layerDesc, "name").str,
                                  field(l, layerDesc, "color").getInt,
                                  field(l, layerDesc, "linetype").str))
  if sheet.isSome: body.addSheet(sheet.get)
  let defaultStyle = if sheet.isSome: styleName else: ""
  for e in spec["entities"]: body.drawEntity(e, defaultStyle)
  if spec.hasKey("comment"): result.add comment(spec["comment"].str)
  result.add body.asCommand(spec["command"].str)
