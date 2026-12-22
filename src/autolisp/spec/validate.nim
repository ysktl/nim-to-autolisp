## Checks a parsed spec against `model` and collects every problem it finds.
## A spec with no error diagnostics is safe to hand to `buildSpec`: no
## smart constructor will raise on it.

import std/[json, math, options, sets, strutils, editdistance]
import ../[diagnostics, entities, geom, jis]
import ./[model, attach, parts]

const rootKeys = ["$schema", "specVersion", "command", "comment", "sheet", "layers", "blocks",
                  "entities"]

type Checker = object
  diags: seq[Diagnostic]

proc err(c: var Checker, path, code, message, hint: string) =
  ## Every diagnostic says how to fix it: `hint` is required.
  c.diags.add Diagnostic(severity: sevError, path: path, code: code,
                         message: message, hint: hint)

proc warn(c: var Checker, path, code, message, hint: string) =
  c.diags.add Diagnostic(severity: sevWarning, path: path, code: code,
                         message: message, hint: hint)

proc join(path, key: string): string =
  if path.len == 0: key else: path & "." & key

proc at(path: string, i: int): string = path & "[" & $i & "]"

proc jsonKind(n: JsonNode): string =
  case n.kind
  of JNull: "null"
  of JBool: "a boolean"
  of JInt, JFloat: "a number"
  of JString: "a string"
  of JObject: "an object"
  of JArray: "an array"

proc closest(word: string, candidates: openArray[string]): string =
  ## The candidate within edit distance 2 of `word`, if any.
  var best = 3
  for c in candidates:
    let d = editDistance(word.toLowerAscii, c.toLowerAscii)
    if d < best: (best, result) = (d, c)

proc unknownKeys(c: var Checker, path: string, n: JsonNode, allowed: openArray[string]) =
  for key in n.keys:
    if key notin allowed:
      let guess = closest(key, allowed)
      c.err(join(path, key), "schema.unknown_field", "unknown field \"" & key & "\"",
            (if guess.len > 0: "did you mean \"" & guess & "\"? " else: "") &
            "allowed fields: " & allowed.join(", "))

proc number(c: var Checker, path: string, n: JsonNode): bool =
  if n.kind notin {JInt, JFloat}:
    c.err(path, "schema.type", "expected a number, got " & jsonKind(n),
          "write the number without quotes")
    return false
  if classify(n.getFloat) in {fcNan, fcInf, fcNegInf}:
    c.err(path, "value.not_finite", "the number must be finite", "use a finite number")
    return false
  true

proc point(c: var Checker, path: string, n: JsonNode, dims: Slice[int]) =
  let shape = if dims.b == 2: "[x, y]" else: "[x, y] or [x, y, z]"
  if n.kind != JArray or n.len notin dims:
    c.err(path, "schema.type", "expected a point " & shape & ", got " &
          (if n.kind == JArray: "an array of " & $n.len else: jsonKind(n)),
          "write the point as " & shape & " in drawing units")
    return
  for i, v in n.elems: discard c.number(at(path, i), v)

proc checkFields(c: var Checker, path: string, n: JsonNode, fields: openArray[FieldDesc],
                 extraKeys: openArray[string] = [])

proc checkField(c: var Checker, path: string, f: FieldDesc, n: JsonNode) =
  case f.kind
  of fkPoint: c.point(path, n, 2 .. 3)
  of fkPoints2:
    if n.kind != JArray:
      c.err(path, "schema.type", "expected an array of [x, y] vertices, got " & jsonKind(n),
            "write the vertices as [[x1, y1], [x2, y2], ...]")
      return
    let least = if f.lo > 0: f.lo else: 2
    if n.len < least:
      c.err(path, "geom.too_few_vertices", "needs at least " & $least & " points, got " & $n.len,
            "add points" & (if least == 2: ", or use a point entity for a single location" else: ""))
    for i, v in n.elems: c.point(at(path, i), v, 2 .. 2)
  of fkLoops:
    if n.kind != JArray or n.len == 0:
      c.err(path, "schema.type", "expected an array of boundaries, got " &
            (if n.kind == JArray: "an empty array" else: jsonKind(n)),
            "write [[[x1, y1], [x2, y2], [x3, y3], ...]]: a list of closed vertex lists")
      return
    for i, loop in n.elems:
      let lp = at(path, i)
      if loop.kind != JArray:
        c.err(lp, "schema.type", "expected a boundary (an array of [x, y]), got " & jsonKind(loop),
              "write the boundary as [[x1, y1], [x2, y2], [x3, y3], ...]")
        continue
      let before = c.diags.len
      for j, v in loop.elems: c.point(at(lp, j), v, 2 .. 2)
      if c.diags.len > before: continue
      if loop.len < 3:
        c.err(lp, "geom.too_few_vertices", "a boundary needs at least three vertices, got " & $loop.len,
              "list every corner of the closed outline")
        continue
      var area = 0.0
      for j in 0 ..< loop.len:
        let (p, q) = (loop[j], loop[(j + 1) mod loop.len])
        area += p[0].getFloat * q[1].getFloat - q[0].getFloat * p[1].getFloat
      if abs(area) <= 1e-9:
        c.err(lp, "geom.degenerate", "the boundary encloses no area",
              "the vertices must go round a face, not along one line")
  of fkNumber:
    if not c.number(path, n): return
    let v = n.getFloat
    case f.rule
    of nrAny: discard
    of nrPositive:
      if not (v > 0.0):
        c.err(path, "value.not_positive", f.name & " must be greater than 0, got " & $v,
              "use a positive " & f.name)
    of nrNonNegative:
      if v < 0.0:
        c.err(path, "value.negative", f.name & " must not be negative, got " & $v,
              "use 0 or a positive " & f.name)
  of fkAngle:
    if n.kind != JObject or n.len != 1 or not (n.hasKey("deg") or n.hasKey("rad")):
      c.err(path, "angle.unit", "an angle must be {\"deg\": n} or {\"rad\": n}",
            "write the unit explicitly, e.g. {\"deg\": 90}")
      return
    for key, v in n.pairs: discard c.number(join(path, key), v)
  of fkString:
    if n.kind != JString:
      c.err(path, "schema.type", "expected a string, got " & jsonKind(n),
            "put the text in double quotes")
  of fkName:
    if n.kind != JString:
      c.err(path, "schema.type", "expected a name string, got " & jsonKind(n),
            "put the name in double quotes")
    elif not isValidTableName(n.str):
      c.err(path, "name.invalid", "\"" & n.str & "\" is not a name AutoCAD accepts",
            "use a non-empty name without control characters or any of < > / \\ \" : ; ? * | = , `")
  of fkInt:
    if n.kind != JInt:
      c.err(path, "schema.type", "expected an integer, got " &
            (if n.kind == JFloat: "the real " & $n.fnum else: jsonKind(n)),
            "write a whole number without a decimal point, in " & $f.lo & ".." & $f.hi)
    elif n.num notin f.lo .. f.hi:
      c.err(path, "value.out_of_range", f.name & " " & $n.num & " is outside " &
            $f.lo & ".." & $f.hi, "use a value in " & $f.lo & ".." & $f.hi)
  of fkBool:
    if n.kind != JBool:
      c.err(path, "schema.type", "expected true or false, got " & jsonKind(n),
            "write true or false without quotes")
  of fkEnum:
    if n.kind != JString or n.str notin f.choices:
      c.err(path, "schema.enum", "expected one of " & f.choices.join(", "),
            if n.kind == JString and closest(n.str, f.choices).len > 0:
              "did you mean \"" & closest(n.str, f.choices) & "\"?"
            else: "write one of the listed values as a string")
  of fkScale:
    if n.kind != JString:
      c.err(path, "schema.type", "expected a scale string, got " & jsonKind(n),
            "write the scale as \"1:2\" (drawn:actual)")
    elif parseScale(n.str).isNone:
      c.err(path, "value.scale", "\"" & n.str & "\" is not a scale",
            "write drawn:actual with positive integers, one side 1: \"1:2\", \"2:1\"")
    elif n.str notin recommendedScales:
      c.warn(path, "jis.scale_not_recommended", n.str & " is not a recommended scale (JIS Z 8314)",
             "prefer one of " & recommendedScales.join(", "))
  of fkLabels:
    if n.kind != JArray or n.len notin 1 .. 3:
      c.err(path, "schema.type", "expected 1 to 3 strings, got " &
            (if n.kind == JArray: "an array of " & $n.len else: jsonKind(n)),
            "write the letters as [\"A\"] or [\"A\", \"B\"]")
      return
    for i, v in n.elems:
      if v.kind != JString or v.str.len == 0:
        c.err(at(path, i), "schema.type", "expected a non-empty string", "write a letter such as \"A\"")
  of fkObject:
    if n.kind != JObject:
      c.err(path, "schema.type", "expected an object, got " & jsonKind(n),
            "write it as {...} with the fields the schema lists")
    else:
      c.checkFields(path, n, f.fields)

proc checkFields(c: var Checker, path: string, n: JsonNode, fields: openArray[FieldDesc],
                 extraKeys: openArray[string]) =
  var allowed = @extraKeys
  for f in fields: allowed.add f.name
  c.unknownKeys(path, n, allowed)
  for f in fields:
    if n.hasKey(f.name): c.checkField(join(path, f.name), f, n[f.name])
    elif f.required:
      c.err(join(path, f.name), "schema.required", "missing required field \"" & f.name & "\"",
            f.doc)

proc pointsEqual(a, b: JsonNode): bool =
  ## Both already checked as points; a missing z is 0.
  for i in 0 .. 2:
    let x = if i < a.len: a[i].getFloat else: 0.0
    let y = if i < b.len: b[i].getFloat else: 0.0
    if x != y: return false
  true

proc sheetFrom*(n: JsonNode): Sheet =
  ## The `Sheet` of a validated `sheet` object, defaults applied.
  let center = field(n, sheetDesc, "center")
  let t = n{"title"}
  newSheet(parseEnum[SheetSize](n["size"].str),
           parseScale(field(n, sheetDesc, "scale").str).get,
           parseEnum[Orientation](field(n, sheetDesc, "orientation").str),
           pt(center[0].getFloat, center[1].getFloat),
           TitleBlock(name: t{"name"}.getStr, number: t{"number"}.getStr,
                      material: t{"material"}.getStr, drawnBy: t{"drawnBy"}.getStr,
                      date: t{"date"}.getStr))

proc extent(n: JsonNode, k: float): seq[(float, float)] =
  ## The points that bound a validated entity, for the outside-the-border check.
  proc p(j: JsonNode): (float, float) = (j[0].getFloat, j[1].getFloat)
  if isPart(n["type"].str):
    var fields: seq[string]
    for e in expandEntity(n, k, fields): result.add extent(e, k)
    return
  case n["type"].str
  of "line": @[p(n["from"]), p(n["to"])]
  of "circle", "arc":
    let (x, y) = p(n["center"])
    let r = n["radius"].getFloat
    @[(x - r, y - r), (x + r, y + r)]
  of "polyline":
    var ps: seq[(float, float)]
    for v in n["vertices"]: ps.add p(v)
    ps
  of "dim-linear": @[p(n["from"]), p(n["to"]), p(n["at"])]
  of "dim-diameter", "dim-radius":
    let (x, y) = p(n["center"])
    let r = n["radius"].getFloat
    @[(x - r, y - r), (x + r, y + r)]
  of "hatch":
    var ps: seq[(float, float)]
    for loop in n["boundaries"]:
      for v in loop: ps.add p(v)
    ps
  of "gtol":
    var ps = @[p(n["at"])]
    for v in n{"leader"}.getElems: ps.add p(v)
    ps
  else: @[p(n["at"])]

proc checkJis(c: var Checker, path: string, n: JsonNode, sheet: Sheet) =
  ## Warnings for a well-formed entity on a JIS sheet.
  let k = factor(sheet.scale)
  let kind = n["type"].str
  if not isPart(kind) and not n.hasKey("layer"):
    c.warn(path, "jis.no_layer", "the entity has no layer, so it lands on the current layer",
           "put it on a standard layer: OUTLINE for outlines, THIN, HIDDEN, CENTER or PHANTOM")
  if n.hasKey("layer") and n["layer"].str != "THIN" and
     (kind.startsWith("dim-") or kind in ["hatch", "gtol"]):
    c.warn(join(path, "layer"), "jis.layer_use",
           (case kind
            of "hatch": "hatching"
            of "gtol": "a tolerance frame"
            else: "a dimension") & " belongs on a thin line, not on " &
           n["layer"].str, "put it on the THIN layer")
  if kind in ["text", "mtext"]:
    let paper = n["height"].getFloat / k
    if not isJisTextHeight(paper):
      var best = textHeights[0]
      for h in textHeights:
        if abs(h - paper) < abs(best - paper): best = h
      c.warn(join(path, "height"), "jis.text_height",
             "text height " & $n["height"].getFloat & " is " & $paper &
             " mm on paper, not a JIS lettering height",
             "use " & $(best * k) & " (" & $best & " mm on paper at " & $sheet.scale &
             "); heights are 2.5, 3.5, 5, 7, 10, 14, 20 mm on paper")
  let (lo, hi) = interior(sheet)
  for (x, y) in extent(n, k):
    if x < lo.x or x > hi.x or y < lo.y or y > hi.y:
      c.warn(path, "jis.outside_frame", "the entity reaches outside the sheet border",
             "keep x within " & $lo.x & ".." & $hi.x & " and y within " & $lo.y & ".." & $hi.y &
             ", or choose a larger sheet or a smaller scale")
      break

type Scope = object
  ## What an entity may refer to, and where it sits.
  layers, blocks: HashSet[string]
  sheet: Option[Sheet]           ## set for top-level entities on a JIS sheet
  types: seq[string]             ## the entity types allowed here
  standard: bool                 ## the sheet's standard layers exist

proc measured(n: JsonNode): float =
  ## How far a well-formed dim-linear measures.
  let (a, b) = (n["from"], n["to"])
  let (dx, dy) = (b[0].getFloat - a[0].getFloat, b[1].getFloat - a[1].getFloat)
  case n["direction"].str
  of "horizontal": abs(dx)
  of "vertical": abs(dy)
  else: sqrt(dx * dx + dy * dy)

proc checkEntity(c: var Checker, path: string, n: JsonNode, scope: Scope) =
  if n.kind != JObject:
    c.err(path, "schema.type", "expected an entity object, got " & jsonKind(n),
          "write the entity as {\"type\": ..., ...}")
    return
  let types = scope.types
  if not n.hasKey("type") or n["type"].kind != JString:
    c.err(join(path, "type"), "schema.required", "every entity needs a \"type\" string",
          "one of " & types.join(", "))
    return
  let idx = entityDesc(n["type"].str)
  if idx >= 0 and n["type"].str notin types:
    c.err(join(path, "type"), "block.unsupported_entity",
          "a block cannot hold a \"" & n["type"].str & "\" entity",
          "inside a block use one of " & types.join(", ") &
          "; put dimensions and inserts in the top-level `entities`")
    return
  if idx < 0:
    let guess = closest(n["type"].str, types)
    c.err(join(path, "type"), "schema.enum", "unknown entity type \"" & n["type"].str & "\"",
          (if guess.len > 0: "did you mean \"" & guess & "\"? " else: "") &
          "one of " & types.join(", "))
    return
  let desc = entityDescs[idx]
  if desc.needsSheet and scope.sheet.isNone:
    c.err(join(path, "type"), "part.needs_sheet",
          "a \"" & desc.typeName & "\" is sized for a JIS sheet, and the spec has no `sheet`",
          "add \"sheet\": {\"size\": \"A3\"} (with the scale you draw at)")
    return
  let errorsBefore = c.diags.len
  c.checkFields(path, n, (if desc.part: desc.fields else: commonFields & desc.fields), ["type"])
  let fieldsOk = c.diags.len == errorsBefore
  if n.hasKey("layer") and n["layer"].kind == JString:
    let layer = n["layer"].str
    if layer != "0" and layer notin scope.layers and isValidTableName(layer):
      c.err(join(path, "layer"), "ref.unknown_layer", "layer \"" & layer & "\" is not declared",
            "add {\"name\": \"" & layer & "\"} to `layers`, or draw on layer \"0\"" &
            (if scope.standard: ", or use a standard layer (OUTLINE, THIN, HIDDEN, CENTER, PHANTOM)" else: ""))
  if not fieldsOk: return
  for q in partProblems(n):
    if q.warning: c.warn(join(path, q.field), q.code, q.message, q.hint)
    else: c.err(join(path, q.field), q.code, q.message, q.hint)
  if c.diags[errorsBefore .. ^1].hasErrors: return
  case n["type"].str
  of "line":
    if pointsEqual(n["from"], n["to"]):
      c.err(join(path, "to"), "geom.degenerate", "a line needs two distinct points",
            "move `to` away from `from`, or use a point entity")
  of "dim-linear":
    if measured(n) <= 1e-9:
      c.err(join(path, "to"), "geom.degenerate",
            "`from` and `to` are 0 apart " & (if n["direction"].str == "aligned": "" else:
            "in the " & n["direction"].str & " direction"),
            "measure two different points, or pick the direction they differ in")
  of "insert":
    let b = n["block"].str
    if b notin scope.blocks:
      c.warn(join(path, "block"), "ref.unknown_block", "block \"" & b & "\" is not defined in `blocks`",
             "define it in `blocks`, unless the drawing that runs the command already has it")
  else: discard
  if scope.sheet.isSome: c.checkJis(path, n, scope.sheet.get)

proc isCommandName*(s: string): bool =
  ## A letter, then letters, digits, `_` or `-`: what `specSchema` allows.
  s.len > 0 and s[0] in Letters and s.allCharsInSet(Letters + Digits + {'_', '-'})

proc validateSpec*(spec: JsonNode): seq[Diagnostic] =
  ## Every problem with `spec`, in document order. No error means `buildSpec`
  ## will succeed.
  var c: Checker
  if spec.kind != JObject:
    c.err("", "schema.type", "a spec must be a JSON object, got " & jsonKind(spec),
          "wrap the spec in {...}; see `autolispc schema`")
    return c.diags
  c.unknownKeys("", spec, rootKeys)

  if not spec.hasKey("specVersion"):
    c.err("specVersion", "schema.required", "missing required field \"specVersion\"",
          "add \"specVersion\": " & $currentSpecVersion)
  elif spec["specVersion"].kind != JInt or spec["specVersion"].num != currentSpecVersion:
    c.err("specVersion", "spec.version", "unsupported specVersion " & $spec["specVersion"],
          "this tool reads specVersion " & $currentSpecVersion)

  if not spec.hasKey("command"):
    c.err("command", "schema.required", "missing required field \"command\"",
          "the AutoCAD command that draws the spec, e.g. \"PARTDRAW\"")
  elif spec["command"].kind != JString:
    c.err("command", "schema.type", "expected a string, got " & jsonKind(spec["command"]),
          "write the command name in double quotes, e.g. \"PARTDRAW\"")
  elif not isCommandName(spec["command"].str):
    c.err("command", "name.invalid", "\"" & spec["command"].str & "\" cannot be an AutoCAD command name",
          "use letters, digits, - and _ only, starting with a letter")

  if spec.hasKey("comment") and spec["comment"].kind != JString:
    c.err("comment", "schema.type", "expected a string, got " & jsonKind(spec["comment"]),
          "write the comment as one string, or leave it out")

  var sheet: Option[Sheet]
  var layers, blocks: HashSet[string]
  if spec.hasKey("sheet"):
    let before = c.diags.len
    c.checkField("sheet", FieldDesc(name: "sheet", kind: fkObject, fields: sheetDesc.fields), spec["sheet"])
    if not c.diags[before .. ^1].hasErrors:
      sheet = some(sheetFrom(spec["sheet"]))
      for l in standardLayers: layers.incl l.name

  if spec.hasKey("layers"):
    let ls = spec["layers"]
    if ls.kind != JArray:
      c.err("layers", "schema.type", "expected an array of layers, got " & jsonKind(ls),
            "write [{\"name\": \"...\"}, ...]")
    else:
      for i, l in ls.elems:
        let path = at("layers", i)
        if l.kind != JObject:
          c.err(path, "schema.type", "expected a layer object, got " & jsonKind(l),
                "write the layer as {\"name\": \"...\", \"color\": 7}")
          continue
        c.checkFields(path, l, layerDesc.fields)
        if l.hasKey("name") and l["name"].kind == JString:
          if sheet.isSome and isStandardLayer(l["name"].str):
            c.err(join(path, "name"), "ref.duplicate_layer",
                  "layer \"" & l["name"].str & "\" is a standard layer the sheet already provides",
                  "remove it from `layers`, or give your layer another name")
          elif l["name"].str in layers:
            c.err(join(path, "name"), "ref.duplicate_layer",
                  "layer \"" & l["name"].str & "\" is declared twice", "remove one of them")
          layers.incl l["name"].str

  if spec.hasKey("blocks"):
    let bs = spec["blocks"]
    if bs.kind != JArray:
      c.err("blocks", "schema.type", "expected an array of blocks, got " & jsonKind(bs),
            "write [{\"name\": \"...\", \"entities\": [...]}, ...]")
    else:
      let inner = Scope(layers: layers, types: @blockEntityTypes,
                        standard: sheet.isSome)
      for i, b in bs.elems:
        let path = at("blocks", i)
        if b.kind != JObject:
          c.err(path, "schema.type", "expected a block object, got " & jsonKind(b),
                "write the block as {\"name\": \"...\", \"entities\": [...]}")
          continue
        c.checkFields(path, b, blockDesc.fields, ["entities"])
        if b.hasKey("name") and b["name"].kind == JString:
          if b["name"].str in blocks:
            c.err(join(path, "name"), "ref.duplicate_block",
                  "block \"" & b["name"].str & "\" is defined twice", "remove one of them")
          blocks.incl b["name"].str
        let es = b{"entities"}
        if es.isNil or es.kind != JArray or es.len == 0:
          c.err(join(path, "entities"), "schema.required", "a block needs a non-empty \"entities\" array",
                "list what the block draws, in block coordinates")
        else:
          for j, e in es.elems: c.checkEntity(at(join(path, "entities"), j), e, inner)

  if not spec.hasKey("entities"):
    c.err("entities", "schema.required", "missing required field \"entities\"",
          "an array of entities to draw")
  elif spec["entities"].kind != JArray:
    c.err("entities", "schema.type", "expected an array of entities, got " &
          jsonKind(spec["entities"]), "write [{\"type\": \"line\", ...}, ...]")
  else:
    let top = Scope(layers: layers, blocks: blocks, sheet: sheet, types: entityTypeNames(),
                    standard: sheet.isSome)
    for i, e in spec["entities"].elems:
      c.checkEntity(at("entities", i), e, top)
  if not c.diags.hasErrors:
    let ex = expandParts(spec)
    for a in dimAttachments(ex.spec):
      let o = ex.origin[a.index]
      for f in a.loose:
        let base = at("entities", o.index)
        let path = join(if o.field.len > 0: join(base, o.field) else: base, f)
        if f == "center":
          c.warn(path, "dim.unattached",
                 "the spec draws no circle or arc with this centre and radius, so the " &
                 "dimension will not follow the geometry",
                 "give the centre and radius of a circle or arc the spec draws, at the top " &
                 "level or in an inserted block")
        else:
          c.warn(path, "dim.unattached",
                 "no line end, polyline vertex, arc end or circle centre the spec draws is " &
                 "here, so the dimension will not follow the geometry",
                 "measure from a corner or centre of the drawn part, with exactly its coordinates")
  c.diags

proc parseSpec*(text: string, diags: var seq[Diagnostic]): JsonNode =
  ## Parses JSON text; a syntax error becomes a `json.syntax` diagnostic and
  ## the result is nil.
  try:
    result = parseJson(text)
  except JsonParsingError as e:
    diags.add Diagnostic(severity: sevError, path: "", code: "json.syntax",
                         message: e.msg, hint: "the spec must be one valid JSON object")
