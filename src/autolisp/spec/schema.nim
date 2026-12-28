## JSON Schema (draft 2020-12) for the drawing spec, generated from `model`
## so it always matches what `validateSpec` accepts. Rules the schema cannot
## state (a line's points must differ, a layer must be declared before use)
## are still checked by `validateSpec`.

import std/json
import ./model

proc fieldsSchema(fields: seq[FieldDesc], doc: string, typeTag = ""): JsonNode

proc fieldSchema(f: FieldDesc): JsonNode =
  result = case f.kind
    of fkPoint: %*{"$ref": "#/$defs/coordinate"}
    of fkPoints2: %*{"type": "array", "minItems": (if f.lo > 0: f.lo else: 2),
                     "items": {"$ref": "#/$defs/point2"}}
    of fkLoops: %*{"type": "array", "minItems": 1, "items":
                   {"type": "array", "minItems": 3, "items": {"$ref": "#/$defs/point2"}}}
    of fkNumber:
      case f.rule
      of nrAny: %*{"type": "number"}
      of nrPositive: %*{"type": "number", "exclusiveMinimum": 0}
      of nrNonNegative: %*{"type": "number", "minimum": 0}
    of fkAngle: %*{"$ref": "#/$defs/angle"}
    of fkString: %*{"type": "string"}
    of fkName: %*{"$ref": "#/$defs/name"}
    of fkInt: %*{"type": "integer", "minimum": f.lo, "maximum": f.hi}
    of fkBool: %*{"type": "boolean"}
    of fkEnum: %*{"enum": f.choices}
    of fkScale: %*{"type": "string", "pattern": "^[0-9]+:[0-9]+$"}
    of fkObject: fieldsSchema(f.fields, f.doc)
    of fkLabels: %*{"type": "array", "minItems": 1, "maxItems": 3,
                    "items": {"type": "string", "minLength": 1}}
    of fkStrings: %*{"type": "array", "minItems": 1, "items": {"type": "string", "minLength": 1}}
    of fkObjects: %*{"type": "array", "minItems": (if f.lo > 0: f.lo else: 1),
                     "items": fieldsSchema(f.fields, f.doc)}
  if f.doc.len > 0: result["description"] = %f.doc
  if f.default.len > 0: result["default"] = parseJson(f.default)

proc fieldsSchema(fields: seq[FieldDesc], doc: string, typeTag = ""): JsonNode =
  var props = newJObject()
  var required = newJArray()
  if typeTag.len > 0:
    props["type"] = %*{"const": typeTag}
    required.add %"type"
  for f in fields:
    props[f.name] = fieldSchema(f)
    if f.required: required.add %f.name
  %*{"type": "object", "description": doc, "properties": props,
     "required": required, "additionalProperties": false}

proc specSchema*(): JsonNode =
  var defs = %*{
    "coordinate": {"type": "array", "minItems": 2, "maxItems": 3, "items": {"type": "number"},
              "description": "[x, y] or [x, y, z] in drawing units; z defaults to 0."},
    "point2": {"type": "array", "minItems": 2, "maxItems": 2, "items": {"type": "number"},
               "description": "[x, y] in drawing units."},
    "angle": {"description": "An angle with its unit written out.",
              "oneOf": [
                {"type": "object", "properties": {"deg": {"type": "number"}},
                 "required": ["deg"], "additionalProperties": false},
                {"type": "object", "properties": {"rad": {"type": "number"}},
                 "required": ["rad"], "additionalProperties": false}]},
    "name": {"type": "string", "minLength": 1, "pattern": "^[^<>/\\\\\":;?*|=,`\\u0000-\\u001f]+$",
             "description": "A layer, linetype or block name."}}
  defs["layer"] = fieldsSchema(layerDesc.fields, layerDesc.doc)
  defs["sheet"] = fieldsSchema(sheetDesc.fields, sheetDesc.doc)
  defs["view"] = fieldsSchema(viewDesc.fields, viewDesc.doc)
  var entityRefs, blockEntityRefs = newJArray()
  for d in entityDescs:
    let fields = if d.part: d.fields else: commonFields & d.fields
    defs[d.typeName] = fieldsSchema(fields, d.doc, typeTag = d.typeName)
    entityRefs.add %*{"$ref": "#/$defs/" & d.typeName}
    if d.typeName in blockEntityTypes: blockEntityRefs.add %*{"$ref": "#/$defs/" & d.typeName}
  var blockSchema = fieldsSchema(blockDesc.fields, blockDesc.doc)
  blockSchema["properties"]["entities"] = %*{"type": "array", "minItems": 1,
    "items": {"oneOf": blockEntityRefs},
    "description": "What the block draws, in block coordinates."}
  blockSchema["required"].add %"entities"
  defs["block"] = blockSchema
  %*{
    "$schema": "https://json-schema.org/draft/2020-12/schema",
    "title": "nim-to-autolisp drawing spec",
    "description": "A drawing an AutoCAD command makes. Validate with `autolispc validate`.",
    "type": "object",
    "properties": {
      "$schema": {"type": "string"},
      "specVersion": {"const": currentSpecVersion},
      "command": {"type": "string", "pattern": "^[A-Za-z][A-Za-z0-9_-]*$",
                  "description": "The AutoCAD command name, without the c: prefix."},
      "comment": {"type": "string", "description": "A comment written at the top of the .lsp."},
      "sheet": {"$ref": "#/$defs/sheet"},
      "layers": {"type": "array", "items": {"$ref": "#/$defs/layer"}},
      "views": {"type": "array", "items": {"$ref": "#/$defs/view"},
                "description": "The views of the part: named areas of the sheet."},
      "blocks": {"type": "array", "items": {"$ref": "#/$defs/block"}},
      "entities": {"type": "array", "items": {"oneOf": entityRefs}}},
    "required": ["specVersion", "command", "entities"],
    "additionalProperties": false,
    "$defs": defs}
