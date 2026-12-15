## JSON Schema (draft 2020-12) for the drawing spec, generated from `model`
## so it always matches what `validateSpec` accepts. Rules the schema cannot
## state (a line's points must differ, a layer must be declared before use)
## are still checked by `validateSpec`.

import std/json
import ./model

proc fieldSchema(f: FieldDesc): JsonNode =
  result = case f.kind
    of fkPoint: %*{"$ref": "#/$defs/point"}
    of fkPoints2: %*{"type": "array", "minItems": 2, "items": {"$ref": "#/$defs/point2"}}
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
  if f.doc.len > 0: result["description"] = %f.doc
  if f.default.len > 0: result["default"] = parseJson(f.default)

proc objectSchema(d: ItemDesc, fields: seq[FieldDesc], typeTag: bool): JsonNode =
  var props = newJObject()
  var required = newJArray()
  if typeTag:
    props["type"] = %*{"const": d.typeName}
    required.add %"type"
  for f in fields:
    props[f.name] = fieldSchema(f)
    if f.required: required.add %f.name
  %*{"type": "object", "description": d.doc, "properties": props,
     "required": required, "additionalProperties": false}

proc specSchema*(): JsonNode =
  var defs = %*{
    "point": {"type": "array", "minItems": 2, "maxItems": 3, "items": {"type": "number"},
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
  defs["layer"] = objectSchema(layerDesc, layerDesc.fields, typeTag = false)
  var entityRefs = newJArray()
  for d in entityDescs:
    defs[d.typeName] = objectSchema(d, commonFields & d.fields, typeTag = true)
    entityRefs.add %*{"$ref": "#/$defs/" & d.typeName}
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
      "layers": {"type": "array", "items": {"$ref": "#/$defs/layer"}},
      "entities": {"type": "array", "items": {"oneOf": entityRefs}}},
    "required": ["specVersion", "command", "entities"],
    "additionalProperties": false,
    "$defs": defs}
