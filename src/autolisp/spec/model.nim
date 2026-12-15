## The drawing spec, described once as data. The validator, the builder's
## defaults and the JSON Schema all read these tables, so a field added here
## shows up in all three and they cannot drift apart.
##
## A spec is a JSON object:
##
##   {"specVersion": 1, "command": "HELLO", "comment": "...",
##    "layers": [{"name": "HELLO", "color": 3}],
##    "entities": [{"type": "line", "layer": "HELLO", "from": [0, 0], "to": [100, 50]}]}
##
## With `"sheet": {"size": "A3", "scale": "1:2", ...}` the drawing follows the
## JIS conventions in `jis.nim`: standard layers, linetypes, a text style, and
## a border with a title block.

import std/json

type
  FieldKind* = enum
    fkPoint      ## [x, y] or [x, y, z]; z defaults to 0
    fkPoints2    ## at least two [x, y] vertices
    fkNumber     ## finite JSON number, constrained by `rule`
    fkAngle      ## {"deg": n} or {"rad": n}: the unit is never implied
    fkString     ## any text
    fkName       ## a layer / linetype / block name AutoCAD accepts
    fkInt        ## integer in lo .. hi
    fkBool
    fkEnum       ## one of `choices`
    fkScale      ## "drawn:actual", e.g. "1:2"
    fkObject     ## a nested object described by `fields`

  NumRule* = enum nrAny, nrPositive, nrNonNegative

  FieldDesc* = object
    name*: string
    kind*: FieldKind
    required*: bool
    doc*: string
    rule*: NumRule
    lo*, hi*: int
    choices*: seq[string]
    default*: string         ## JSON text of the default, "" when there is none
    fields*: seq[FieldDesc]  ## fkObject only

  ItemDesc* = object
    typeName*: string
    doc*: string
    fields*: seq[FieldDesc]

const currentSpecVersion* = 1

proc req(name: string, kind: FieldKind, doc: string, rule = nrAny): FieldDesc =
  FieldDesc(name: name, kind: kind, required: true, doc: doc, rule: rule)

proc opt(name: string, kind: FieldKind, doc: string, default = "",
         rule = nrAny): FieldDesc =
  FieldDesc(name: name, kind: kind, doc: doc, default: default, rule: rule)

proc intField(name: string, lo, hi: int, doc: string, default = ""): FieldDesc =
  FieldDesc(name: name, kind: fkInt, doc: doc, lo: lo, hi: hi, default: default)

const mtextAttachments* = ["top-left", "top-center", "top-right",
                           "middle-left", "middle-center", "middle-right",
                           "bottom-left", "bottom-center", "bottom-right"]

let commonFields* = @[
  opt("layer", fkName, "Layer to draw on. Omit to use the current layer. " &
      "Must be \"0\", a layer declared in `layers`, or, with a `sheet`, a standard " &
      "layer: OUTLINE, THIN, HIDDEN, CENTER, PHANTOM, FRAME, TITLE."),
  intField("color", 0, 256, "ACI colour: 0 is ByBlock, 256 is ByLayer. Omit for ByLayer."),
  opt("linetype", fkName, "Linetype name. Omit for ByLayer."),
  intField("lineweight", -3, 211, "Lineweight in 1/100 mm, or -1 ByLayer, -2 ByBlock, -3 default.")]

let layerDesc* = ItemDesc(typeName: "layer",
  doc: "A layer the command creates if the drawing does not have it yet.",
  fields: @[
    req("name", fkName, "Layer name."),
    intField("color", 1, 255, "ACI colour of the layer.", default = "7"),
    opt("linetype", fkName, "Linetype of the layer. It must already be loaded in the drawing.",
        default = "\"Continuous\"")])

let entityDescs* = @[
  ItemDesc(typeName: "line", doc: "A LINE between two distinct points.",
    fields: @[req("from", fkPoint, "Start point."),
              req("to", fkPoint, "End point; must differ from `from`.")]),
  ItemDesc(typeName: "circle", doc: "A CIRCLE.",
    fields: @[req("center", fkPoint, "Centre."),
              req("radius", fkNumber, "Radius.", nrPositive)]),
  ItemDesc(typeName: "arc",
    doc: "An ARC drawn counter-clockwise from `start` to `end`.",
    fields: @[req("center", fkPoint, "Centre."),
              req("radius", fkNumber, "Radius.", nrPositive),
              req("start", fkAngle, "Start angle, measured from +X."),
              req("end", fkAngle, "End angle, measured from +X.")]),
  ItemDesc(typeName: "polyline", doc: "An LWPOLYLINE through 2D vertices.",
    fields: @[req("vertices", fkPoints2, "At least two [x, y] vertices."),
              FieldDesc(name: "closed", kind: fkBool, default: "false",
                        doc: "Join the last vertex back to the first.")]),
  ItemDesc(typeName: "text", doc: "A single-line TEXT; `at` is its left baseline point.",
    fields: @[req("text", fkString, "The text."),
              req("at", fkPoint, "Insertion point."),
              req("height", fkNumber, "Text height in drawing units.", nrPositive),
              opt("rotation", fkAngle, "Rotation.", default = "{\"deg\": 0}"),
              opt("style", fkName, "Text style. With a `sheet` it defaults to \"JIS\"; " &
                  "otherwise omit it to use the current style.")]),
  ItemDesc(typeName: "mtext", doc: "A multi-line MTEXT.",
    fields: @[req("text", fkString, "The text, with MTEXT formatting codes if needed."),
              req("at", fkPoint, "Insertion point."),
              req("height", fkNumber, "Text height in drawing units.", nrPositive),
              opt("width", fkNumber, "Wrapping width; 0 means no wrapping.",
                  default = "0", rule = nrNonNegative),
              opt("rotation", fkAngle, "Rotation.", default = "{\"deg\": 0}"),
              FieldDesc(name: "attachment", kind: fkEnum, choices: @mtextAttachments,
                        default: "\"top-left\"",
                        doc: "Which point of the text box `at` is."),
              opt("style", fkName, "Text style. With a `sheet` it defaults to \"JIS\"; " &
                  "otherwise omit it to use the current style.")]),
  ItemDesc(typeName: "point", doc: "A POINT.",
    fields: @[req("at", fkPoint, "Location.")]),
  ItemDesc(typeName: "insert", doc: "An INSERT of a block already defined in the drawing.",
    fields: @[req("block", fkName, "Block name."),
              req("at", fkPoint, "Insertion point."),
              opt("scale", fkNumber, "Uniform scale.", default = "1", rule = nrPositive),
              opt("rotation", fkAngle, "Rotation.", default = "{\"deg\": 0}")])]

let titleDesc* = ItemDesc(typeName: "title",
  doc: "The title block's entries. Any of them may be left out.",
  fields: @[opt("name", fkString, "Drawing title (図名)."),
            opt("number", fkString, "Drawing number (図番)."),
            opt("material", fkString, "Material (材質), e.g. \"S45C\"."),
            opt("drawnBy", fkString, "Who drew it (作成)."),
            opt("date", fkString, "Date (日付), e.g. \"2026-12-16\".")])

let sheetDesc* = ItemDesc(typeName: "sheet",
  doc: "A JIS drawing sheet: border, centre marks and title block, plus the standard " &
       "layers, linetypes and text style. The part is drawn full size; the sheet is " &
       "enlarged by the scale denominator.",
  fields: @[
    FieldDesc(name: "size", kind: fkEnum, required: true, choices: @["A0", "A1", "A2", "A3", "A4"],
              doc: "Paper size (JIS Z 8311)."),
    FieldDesc(name: "orientation", kind: fkEnum, choices: @["landscape", "portrait"],
              default: "\"landscape\"", doc: "Long side horizontal (landscape) or vertical."),
    opt("scale", fkScale, "Scale as \"drawn:actual\": \"1:2\" draws the part at half size. " &
        "Prefer a recommended scale (JIS Z 8314): 1:1, 1:2, 1:5, 1:10, 2:1, 5:1 ...",
        default = "\"1:1\""),
    opt("center", fkPoint, "The model point at the centre of the sheet.", default = "[0, 0]"),
    FieldDesc(name: "title", kind: fkObject, fields: titleDesc.fields, doc: titleDesc.doc)])

proc entityDesc*(typeName: string): int =
  ## Index into `entityDescs`, or -1.
  for i, d in entityDescs:
    if d.typeName == typeName: return i
  -1

proc entityTypeNames*(): seq[string] =
  for d in entityDescs: result.add d.typeName

proc field*(n: JsonNode, d: ItemDesc, name: string): JsonNode =
  ## `n[name]`, or the field's default from the table when `n` omits it.
  if n.hasKey(name): return n[name]
  for f in d.fields:
    if f.name == name:
      if f.default.len == 0: raise newException(KeyError, d.typeName & "." & name & " has no default")
      return parseJson(f.default)
  raise newException(KeyError, d.typeName & " has no field " & name)
