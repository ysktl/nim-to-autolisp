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
## a border with a title block, and a JIS dimension style.
##
## `"blocks": [{"name": "BOLT", "base": [0, 0], "entities": [...]}]` defines
## blocks that `insert` entities place.
##
## Parts (`hole`, `keyway`, `thread`, `surface`, `datum`, `leader`) are JIS
## features and symbols. They need a `sheet`, draw on fixed standard layers,
## and `spec/parts.nim` expands each into the entities above before building.

import std/json

type
  FieldKind* = enum
    fkPoint      ## [x, y] or [x, y, z]; z defaults to 0
    fkPoints2    ## at least `lo` (default two) [x, y] vertices
    fkLoops      ## at least one closed loop of at least three [x, y] vertices
    fkNumber     ## finite JSON number, constrained by `rule`
    fkAngle      ## {"deg": n} or {"rad": n}: the unit is never implied
    fkString     ## any text
    fkName       ## a layer / linetype / block name AutoCAD accepts
    fkInt        ## integer in lo .. hi
    fkBool
    fkEnum       ## one of `choices`
    fkScale      ## "drawn:actual", e.g. "1:2"
    fkObject     ## a nested object described by `fields`
    fkLabels     ## 1 .. 3 short strings, e.g. datum letters ["A", "B"]
    fkStrings    ## at least one string, e.g. the lines of a note
    fkObjects    ## at least `lo` (default one) objects, each described by `fields`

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
    part*: bool              ## a JIS part: no common fields, expanded before building
    needsSheet*: bool        ## sized from the sheet's scale, so a `sheet` is required

const currentSpecVersion* = 1

proc req(name: string, kind: FieldKind, doc: string, rule = nrAny): FieldDesc =
  FieldDesc(name: name, kind: kind, required: true, doc: doc, rule: rule)

proc opt(name: string, kind: FieldKind, doc: string, default = "",
         rule = nrAny): FieldDesc =
  FieldDesc(name: name, kind: kind, doc: doc, default: default, rule: rule)

proc intField(name: string, lo, hi: int, doc: string, default = ""): FieldDesc =
  FieldDesc(name: name, kind: fkInt, doc: doc, lo: lo, hi: hi, default: default)

proc obj(name, doc: string, fields: seq[FieldDesc], required = false): FieldDesc =
  FieldDesc(name: name, kind: fkObject, doc: doc, fields: fields, required: required)

proc choice(name: string, choices: openArray[string], doc: string, default = "",
            required = false): FieldDesc =
  FieldDesc(name: name, kind: fkEnum, choices: @choices, doc: doc, default: default,
            required: required)

const gtolSymbolNames = @["straightness", "flatness", "circularity", "cylindricity",
                          "line-profile", "surface-profile", "parallelism",
                          "perpendicularity", "angularity", "position",
                          "concentricity", "symmetry", "circular-runout", "total-runout"]

const threadSizes* = ["M3", "M4", "M5", "M6", "M8", "M10", "M12", "M16", "M20", "M24"]

let toleranceField = obj("tolerance",
  "A tolerance written after the value. Give `upper` and `lower` (stacked deviations, " &
  "e.g. +0.1 / -0.05), or `plusMinus` (±), or `fit` (a fit class such as \"H7\").",
  @[opt("upper", fkNumber, "Upper deviation, e.g. 0.1 or 0."),
    opt("lower", fkNumber, "Lower deviation, e.g. -0.05 or 0; not above `upper`."),
    opt("plusMinus", fkNumber, "Symmetric deviation: 0.05 reads ±0.05.", rule = nrPositive),
    opt("fit", fkString, "ISO fit class: a hole is upper case (\"H7\"), a shaft lower (\"g6\").")])

let dimSymbolField = FieldDesc(name: "symbol", kind: fkEnum,
  choices: @["square", "sphere-dia", "sphere-r", "thickness"],
  doc: "A dimension symbol (JIS B 0001) written before the value: \"square\" □ (dim-linear), " &
       "\"sphere-dia\" S⌀ (dim-diameter), \"sphere-r\" SR (dim-radius), \"thickness\" t " &
       "(dim-linear across a plate).")
let dimReferenceField = FieldDesc(name: "reference", kind: fkBool, default: "false",
  doc: "A reference dimension: the value is written in parentheses, (<>).")
let dimBasicField = FieldDesc(name: "basic", kind: fkBool, default: "false",
  doc: "A theoretically exact dimension (JIS B 0021): the value is framed. No tolerance.")

const mtextAttachments* = ["top-left", "top-center", "top-right",
                           "middle-left", "middle-center", "middle-right",
                           "bottom-left", "bottom-center", "bottom-right"]

let commonFields* = @[
  opt("layer", fkName, "Layer to draw on. Omit to use the current layer. " &
      "Must be \"0\", a layer declared in `layers`, or, with a `sheet`, a standard " &
      "layer: OUTLINE, THIN, HIDDEN, CENTER, PHANTOM, FRAME, TITLE, or SPECIAL (thick " &
      "long-dash dot, for a surface with a special requirement; created when used)."),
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
  ItemDesc(typeName: "insert",
    doc: "An INSERT of a block: one defined in `blocks`, or one the drawing already has.",
    fields: @[req("block", fkName, "Block name."),
              req("at", fkPoint, "Insertion point."),
              opt("scale", fkNumber, "Uniform scale.", default = "1", rule = nrPositive),
              opt("rotation", fkAngle, "Rotation.", default = "{\"deg\": 0}")]),
  ItemDesc(typeName: "dim-linear",
    doc: "A linear DIMENSION between two points. AutoCAD draws the extension lines, " &
         "arrows and the measured value; editing the points updates the value.",
    fields: @[req("from", fkPoint, "First point measured, on the part."),
              req("to", fkPoint, "Second point measured, on the part."),
              req("at", fkPoint, "Any point the dimension line passes through, " &
                  "away from the part (about 10 mm on paper)."),
              FieldDesc(name: "direction", kind: fkEnum, required: true,
                        choices: @["horizontal", "vertical", "aligned"],
                        doc: "Measure the X distance (horizontal), the Y distance (vertical), " &
                             "or the true distance along from-to (aligned)."),
              opt("text", fkString, "Override text. \"<>\" stands for the measured value: " &
                  "\"%%c<>\" prefixes a diameter sign. Omit to show the value."),
              opt("dimstyle", fkName, "Dimension style. With a `sheet` it defaults to \"JIS\"; " &
                  "otherwise omit it to use the current style."),
              toleranceField,
              FieldDesc(name: "half", kind: fkBool, default: "false",
                        doc: "A half dimension of a symmetric part (a half section): `from` is " &
                             "on the axis of symmetry, `to` on the feature. The value shown is " &
                             "twice from-to, and only the `to` side gets an extension line and " &
                             "an arrow."),
              dimSymbolField, dimReferenceField, dimBasicField]),
  ItemDesc(typeName: "dim-angular",
    doc: "An angular DIMENSION (3-point): the angle at `center` between `from` and `to`, on " &
         "the side where `at` is. The value is in degrees.",
    fields: @[req("center", fkPoint, "Vertex of the angle: a circle centre or a line end."),
              req("from", fkPoint, "A point on the first side, away from `center`."),
              req("to", fkPoint, "A point on the second side, away from `center`."),
              req("at", fkPoint, "A point the dimension arc passes through; its side of the " &
                  "vertex picks which of the two angles is measured."),
              opt("text", fkString, "Override text. \"<>\" stands for the measured value."),
              opt("dimstyle", fkName, "Dimension style. With a `sheet` it defaults to \"JIS\"."),
              obj("tolerance", "A tolerance in degrees: `plusMinus`, or `upper` and `lower`.",
                  @[opt("upper", fkNumber, "Upper deviation in degrees."),
                    opt("lower", fkNumber, "Lower deviation in degrees."),
                    opt("plusMinus", fkNumber, "Symmetric deviation in degrees.",
                        rule = nrPositive)]),
              dimReferenceField, dimBasicField]),
  ItemDesc(typeName: "dim-diameter",
    doc: "A diameter DIMENSION of a circle, drawn across it; the value gets the diameter sign.",
    fields: @[req("center", fkPoint, "Centre of the circle."),
              req("radius", fkNumber, "Radius of the circle (half the diameter).", nrPositive),
              opt("angle", fkAngle, "Direction of the dimension line across the circle.",
                  default = "{\"deg\": 45}"),
              opt("text", fkString, "Override text. \"<>\" stands for the measured value, " &
                  "e.g. \"6-<> キリ\"."),
              opt("dimstyle", fkName, "Dimension style. With a `sheet` it defaults to \"JIS\"."),
              toleranceField, dimSymbolField, dimReferenceField, dimBasicField]),
  ItemDesc(typeName: "dim-radius",
    doc: "A radius DIMENSION of a circle or arc, drawn from the centre; the value gets an R.",
    fields: @[req("center", fkPoint, "Centre of the arc."),
              req("radius", fkNumber, "Radius of the arc.", nrPositive),
              opt("angle", fkAngle, "Direction from the centre to the arc.",
                  default = "{\"deg\": 45}"),
              opt("text", fkString, "Override text. \"<>\" stands for the measured value."),
              opt("dimstyle", fkName, "Dimension style. With a `sheet` it defaults to \"JIS\"."),
              toleranceField, dimSymbolField, dimReferenceField, dimBasicField]),
  ItemDesc(typeName: "hatch",
    doc: "Section lining (the ANSI31 pattern: thin lines at 45°) inside closed boundaries.",
    fields: @[req("boundaries", fkLoops, "Closed boundaries as lists of [x, y] vertices, " &
                  "without repeating the first vertex. The first is the outline of the cut " &
                  "face; each further one is a hole left unhatched."),
              opt("scale", fkNumber, "Pattern scale: lines are 3.175 × scale apart. With a " &
                  "`sheet` it defaults to the scale factor (3.175 mm on paper); otherwise 1.",
                  rule = nrPositive),
              opt("angle", fkAngle, "Added to the pattern's 45°: {\"deg\": 90} gives 135°, " &
                  "for an adjacent part.", default = "{\"deg\": 0}"),
              choice("pattern", ["ANSI31", "SOLID"], "ANSI31 section lining, or SOLID fill.",
                     default = "\"ANSI31\"")]),
  ItemDesc(typeName: "gtol", needsSheet: true,
    doc: "A geometric tolerance frame (TOLERANCE, JIS B 0021): symbol, value and datums " &
         "in boxes, sized by the JIS dimension style. Put it on THIN.",
    fields: @[req("at", fkPoint, "The middle of the frame's left edge."),
              FieldDesc(name: "symbol", kind: fkEnum, required: true,
                        choices: gtolSymbolNames,
                        doc: "The geometric characteristic."),
              req("value", fkString, "The tolerance value, e.g. \"0.05\"."),
              FieldDesc(name: "diameter", kind: fkBool, default: "false",
                        doc: "Put ⌀ before the value: the zone is a cylinder (position of a hole)."),
              opt("datums", fkLabels, "Datum letters, primary first, e.g. [\"A\", \"B\"]."),
              FieldDesc(name: "leader", kind: fkPoints2, lo: 1,
                        doc: "A leader from the frame to the feature: it starts at `at`, runs " &
                             "through these points and ends with the arrow at the last one, " &
                             "on the feature or its extension line."),
              FieldDesc(name: "common", kind: fkBool, default: "false",
                        doc: "A common tolerance zone over several features: CZ after the value."),
              obj("second", "A second row under the first (a composite frame), e.g. the " &
                  "position of a pattern within a tighter zone.",
                  @[FieldDesc(name: "symbol", kind: fkEnum, choices: gtolSymbolNames,
                              doc: "The characteristic; omit to repeat the first row's."),
                    req("value", fkString, "The tolerance value."),
                    FieldDesc(name: "diameter", kind: fkBool, default: "false",
                              doc: "Put ⌀ before the value."),
                    opt("datums", fkLabels, "Datum letters of this row.")])]),
  ItemDesc(typeName: "leader", part: true, needsSheet: true,
    doc: "A leader line (THIN) from a feature to a note: the arrow at the first point.",
    fields: @[req("points", fkPoints2, "From the tip on the feature to the end of the line."),
              choice("arrow", ["filled", "dot", "none"], "A filled arrow on an outline; a " &
                     "dot when the tip is inside a face.", default = "\"filled\""),
              opt("text", fkString, "A note written at the end of the line, 3.5 mm on paper.")]),
  ItemDesc(typeName: "hole", part: true, needsSheet: true,
    doc: "A round hole seen end-on, with its centre lines: drilled (`dia`), a clearance " &
         "hole for a bolt (`bolt`), or tapped (`thread`), optionally counterbored or " &
         "countersunk, with an optional JIS callout.",
    fields: @[req("center", fkPoint, "Centre of the hole."),
              opt("dia", fkNumber, "Drill diameter.", rule = nrPositive),
              choice("bolt", threadSizes, "A clearance hole for this bolt (JIS B 1001 class 2): " &
                     "M8 gives ⌀9."),
              choice("thread", threadSizes, "A tapped hole: the minor diameter thick, the " &
                     "major diameter as a thin 3/4 circle (JIS B 0002)."),
              obj("counterbore", "A counterbore. With `bolt`, omitted sizes are those for a " &
                  "hex socket head cap screw (M8: ⌀14 deep 8.6).",
                  @[opt("dia", fkNumber, "Counterbore diameter.", rule = nrPositive),
                    opt("depth", fkNumber, "Counterbore depth.", rule = nrPositive)]),
              obj("countersink", "A 90° countersink.",
                  @[req("dia", fkNumber, "Diameter at the surface.", nrPositive)]),
              opt("depth", fkNumber, "Depth of a blind hole or thread, for the callout.",
                  rule = nrPositive),
              FieldDesc(name: "centerLines", kind: fkBool, default: "true",
                        doc: "Draw the two centre lines (CENTER), 3 mm past the hole on paper."),
              obj("callout", "Write the JIS note with a diameter dimension, e.g. " &
                  "\"4×⌀9キリ ⌀14深ザグリ深さ8.6\".",
                  @[intField("count", 1, 999, "How many such holes the note covers. With a " &
                             "`pattern` it defaults to the pattern's count, otherwise to 1."),
                    opt("angle", fkAngle, "Direction of the dimension line.",
                        default = "{\"deg\": 45}")]),
              obj("pattern", "Repeat the hole: `polar` turns copies about `center` (equally " &
                  "spaced on a pitch circle unless `step` is given); `linear` moves copies by " &
                  "`offset`. The hole's own `center` is the first copy; only it gets the callout.",
                  @[choice("type", ["polar", "linear"], "How the copies are placed.",
                           required = true),
                    intField("count", 2, 999, "How many holes in all, the first included."),
                    opt("center", fkPoint, "polar: the centre of the pitch circle."),
                    opt("step", fkAngle, "polar: the angle between neighbours; omit to space " &
                        "`count` holes over 360°."),
                    opt("offset", fkPoint, "linear: [dx, dy] from one hole to the next."),
                    FieldDesc(name: "pitchCircle", kind: fkBool, default: "false",
                              doc: "polar: draw the pitch circle (CENTER) through the centres.")])]),
  ItemDesc(typeName: "thread", part: true, needsSheet: true,
    doc: "An external thread seen from the side (JIS B 0002): thin minor-diameter lines " &
         "and a thick thread-end line. Draw the major diameter in the outline yourself.",
    fields: @[req("from", fkPoint, "Axis point where the thread starts (the shaft end)."),
              req("to", fkPoint, "Axis point where the full thread ends."),
              choice("size", threadSizes, "Metric coarse thread.", required = true)]),
  ItemDesc(typeName: "keyway", part: true, needsSheet: true,
    doc: "A shaft or hub section with a parallel-key keyway (JIS B 1301), sized from the " &
         "shaft diameter, with centre lines.",
    fields: @[req("center", fkPoint, "Centre of the shaft or bore."),
              req("dia", fkNumber, "Shaft (or bore) diameter, over 6 up to 130.", nrPositive),
              choice("on", ["shaft", "hub"], "A keyseat cut into a shaft, or a keyway in a " &
                     "hub's bore.", required = true),
              opt("angle", fkAngle, "Direction from the centre to the keyway.",
                  default = "{\"deg\": 90}"),
              FieldDesc(name: "hatch", kind: fkBool, default: "false",
                        doc: "Hatch the shaft section (shaft only)."),
              FieldDesc(name: "centerLines", kind: fkBool, default: "true",
                        doc: "Draw the two centre lines.")]),
  ItemDesc(typeName: "surface", part: true, needsSheet: true,
    doc: "A surface texture symbol (JIS B 0031), its point on the surface or an extension line.",
    fields: @[req("at", fkPoint, "The symbol's point, on the surface."),
              opt("angle", fkAngle, "Direction the symbol stands out from the surface: 90 " &
                  "stands up from a top face.", default = "{\"deg\": 90}"),
              opt("value", fkString, "The requirement, e.g. \"Ra 1.6\"."),
              choice("process", ["removal", "any", "no-removal"],
                     "Material removal required, any process, or removal not allowed.",
                     default = "\"removal\""),
              FieldDesc(name: "leader", kind: fkPoints2, lo: 1,
                        doc: "Put the symbol on a leader, for a face it cannot stand on (a " &
                             "bottom face, a narrow face): the symbol stands at `at`, and the " &
                             "leader runs from `at` through these points to the arrow at the " &
                             "last one, on the surface or its extension line.")]),
  ItemDesc(typeName: "datum", part: true, needsSheet: true,
    doc: "A datum feature symbol (JIS B 0021): a filled triangle on the feature, joined " &
         "to a square with the letter.",
    fields: @[req("at", fkPoint, "Middle of the triangle's base, on the feature or its " &
                  "extension line."),
              opt("angle", fkAngle, "Direction from the feature to the letter.",
                  default = "{\"deg\": -90}"),
              req("letter", fkString, "The datum letter, e.g. \"A\".")]),
  ItemDesc(typeName: "datum-target", part: true, needsSheet: true,
    doc: "A datum target (JIS B 0021): an X at the target point, joined by a leader to a " &
         "circle split in two, the target's size above and its letter and number below.",
    fields: @[req("at", fkPoint, "The target point, on the feature."),
              req("label", fkPoint, "Centre of the circle."),
              req("letter", fkString, "Datum letter and number, e.g. \"A1\"."),
              opt("size", fkString, "The target area above the line, e.g. \"⌀5\"; omit for a " &
                  "point target.")]),
  ItemDesc(typeName: "chamfer", part: true, needsSheet: true,
    doc: "A 45° chamfer of a corner (JIS B 0001: C): the chamfer edge on OUTLINE, and " &
         "optionally its note C1 on a leader. Draw the outline round the cut corner yourself.",
    fields: @[req("corner", fkPoint, "The sharp corner the chamfer cuts off."),
              FieldDesc(name: "edges", kind: fkPoints2, required: true,
                        doc: "Two points, one on each edge that meets at the corner, " &
                             "away from it. The edges must be at right angles."),
              req("size", fkNumber, "The chamfer size C: how far it cuts along each edge.",
                  nrPositive),
              FieldDesc(name: "draw", kind: fkBool, default: "true",
                        doc: "Draw the chamfer edge. Turn off when the outline already has it " &
                             "and only the note is wanted."),
              obj("callout", "Write C<size> (or 2×C<size>) at the end of a leader from the " &
                  "middle of the chamfer edge.",
                  @[req("at", fkPoint, "Where the leader ends and the note goes."),
                    intField("count", 1, 999, "How many such chamfers the note covers.",
                             default = "1")])]),
  ItemDesc(typeName: "dim-chain", part: true, needsSheet: true,
    doc: "Chain dimensioning (JIS Z 8317-1): one dim-linear between each pair of " &
         "neighbouring points, all on one dimension line.",
    fields: @[FieldDesc(name: "points", kind: fkPoints2, required: true,
                        doc: "The points measured, in order along the dimension."),
              req("at", fkPoint, "A point the dimension line passes through."),
              choice("direction", ["horizontal", "vertical", "aligned"],
                     "As for dim-linear; aligned measures along the first point to the last.",
                     required = true)]),
  ItemDesc(typeName: "dim-baseline", part: true, needsSheet: true,
    doc: "Parallel dimensioning from a base (JIS Z 8317-1): one dim-linear from the first " &
         "point to each other point, the dimension lines stacked away from the part at the " &
         "JIS style's spacing (7 mm on paper).",
    fields: @[FieldDesc(name: "points", kind: fkPoints2, required: true,
                        doc: "The base first, then the points measured from it, nearest first."),
              req("at", fkPoint, "A point the first (shortest) dimension line passes " &
                  "through; the others step away from the part from there."),
              choice("direction", ["horizontal", "vertical", "aligned"],
                     "As for dim-linear; aligned measures along the first point to the last.",
                     required = true)]),
  ItemDesc(typeName: "section-line", part: true, needsSheet: true,
    doc: "A cutting plane line (JIS Z 8316): a thin chain line, thick at its ends and " &
         "bends, with arrows showing the direction of view and the section letter.",
    fields: @[FieldDesc(name: "points", kind: fkPoints2, required: true,
                        doc: "The cutting line, end to end; a bend at each inner point."),
              req("letter", fkString, "The section letter, e.g. \"A\"."),
              req("view", fkAngle, "The direction the arrows point: the direction of view."),
              opt("label", fkPoint, "Where to write the section's name \"A-A\" (above the " &
                  "section view), 5 mm on paper.")]),
  ItemDesc(typeName: "break-line", part: true, needsSheet: true,
    doc: "A break line (JIS Z 8312): where a view is broken off, thin, freehand or zigzag.",
    fields: @[req("from", fkPoint, "One end."),
              req("to", fkPoint, "The other end."),
              choice("style", ["freehand", "zigzag"], "A wavy freehand line, or a straight " &
                     "line with one zigzag.", default = "\"freehand\"")]),
  ItemDesc(typeName: "slot", part: true, needsSheet: true,
    doc: "A slot (long hole) seen end-on: two straight sides and two half circles on " &
         "OUTLINE, with centre lines.",
    fields: @[req("center", fkPoint, "The middle of the slot."),
              req("length", fkNumber, "Distance between the centres of the two ends.",
                  nrPositive),
              req("width", fkNumber, "Width of the slot (the diameter of the ends).", nrPositive),
              opt("angle", fkAngle, "Direction of the slot's length.", default = "{\"deg\": 0}"),
              FieldDesc(name: "centerLines", kind: fkBool, default: "true",
                        doc: "Draw the centre lines: along the slot and across each end.")]),
  ItemDesc(typeName: "hole-side", part: true, needsSheet: true,
    doc: "A round hole seen from the side or cut in a section (JIS B 0001, B 0002): drilled " &
         "(`dia`), a bolt clearance hole (`bolt`) or tapped (`thread`), blind with a 120° " &
         "drill point or through, optionally counterbored, with its centre line. Hidden " &
         "lines in a view, outlines in a section.",
    fields: @[req("from", fkPoint, "The axis point where the hole enters the part."),
              req("dir", fkAngle, "Direction of the hole into the part."),
              opt("dia", fkNumber, "Drill diameter.", rule = nrPositive),
              choice("bolt", threadSizes, "A clearance hole for this bolt."),
              choice("thread", threadSizes, "A tapped hole: the minor diameter is the drill, " &
                     "the major diameter thin up to the thread depth (JIS B 0002)."),
              req("depth", fkNumber, "Depth of the full diameter (the thread depth for " &
                  "`thread`), or the thickness for a through hole.", nrPositive),
              opt("drillDepth", fkNumber, "thread: depth of the tap drill; defaults to `depth` " &
                  "plus three pitches.", rule = nrPositive),
              FieldDesc(name: "through", kind: fkBool, default: "false",
                        doc: "A through hole: no drill point."),
              obj("counterbore", "A counterbore at the entry. With `bolt`, omitted sizes are " &
                  "those for a hex socket head cap screw.",
                  @[opt("dia", fkNumber, "Counterbore diameter.", rule = nrPositive),
                    opt("depth", fkNumber, "Counterbore depth.", rule = nrPositive)]),
              FieldDesc(name: "section", kind: fkBool, default: "false",
                        doc: "The hole is cut by the section plane: outlines (and thin " &
                             "thread lines) instead of hidden lines."),
              FieldDesc(name: "centerLine", kind: fkBool, default: "true",
                        doc: "Draw the axis (CENTER), 3 mm past the hole on paper.")]),
  ItemDesc(typeName: "keyseat-side", part: true, needsSheet: true,
    doc: "A shaft's parallel-key keyseat seen from the side (JIS B 1301), sized from the " &
         "shaft diameter: in `plan` the end-milled slot seen from above, in `side` the " &
         "keyseat's bottom line and ends. Leave the shaft's outline open over the keyseat " &
         "in `side`.",
    fields: @[req("from", fkPoint, "Axis point at one end of the keyseat."),
              req("to", fkPoint, "Axis point at the other end."),
              req("dia", fkNumber, "Shaft diameter, over 6 up to 130.", nrPositive),
              choice("view", ["plan", "side"], "Looking at the keyseat, or across it.",
                     required = true),
              opt("toward", fkAngle, "side: direction from the axis to the side the keyseat " &
                  "is on; defaults to a quarter turn left of from-to.")]),
  ItemDesc(typeName: "outline", part: true, needsSheet: true,
    doc: "An outline of circular bosses joined by tangent lines (a lever, a link): the " &
         "tangent points are computed. A radius of 0 is a sharp corner.",
    fields: @[FieldDesc(name: "circles", kind: fkObjects, lo: 2, required: true,
                        doc: "The bosses (or corners) counter-clockwise round the outline.",
                        fields: @[req("center", fkPoint, "Centre of the boss."),
                                  req("radius", fkNumber, "Its radius; 0 for a corner.",
                                      nrNonNegative)]),
              opt("layer", fkName, "Layer of the outline.", default = "\"OUTLINE\"")])]

const blockEntityTypes* = ["line", "circle", "arc", "polyline", "text", "mtext", "point", "hatch"]

let blockDesc* = ItemDesc(typeName: "block",
  doc: "A block the command defines if the drawing does not have it yet; " &
       "`insert` places it. Entity coordinates are relative to the block.",
  fields: @[req("name", fkName, "Block name."),
            opt("base", fkPoint, "Insertion base point, in block coordinates.", default = "[0, 0]")])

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
    FieldDesc(name: "title", kind: fkObject, fields: titleDesc.fields, doc: titleDesc.doc),
    choice("projection", ["third", "first"], "The projection method (JIS Z 8315): the title " &
           "block names it and draws its symbol. Omit to name third angle without a symbol, " &
           "as before."),
    obj("generalTolerance", "General tolerances, written above the title block: " &
        "\"普通公差 JIS B 0405-m\".",
        @[choice("linear", ["f", "m", "c", "v"], "JIS B 0405 class for lengths and angles."),
          choice("geometric", ["H", "K", "L"], "JIS B 0419 class for geometrical tolerances.")]),
    FieldDesc(name: "notes", kind: fkStrings,
              doc: "Notes (注記), numbered and written above the title block, first at the top."),
    obj("surface", "The simplified surface texture indication (JIS B 0031): the requirement " &
        "for most surfaces, written above the title block, with the others in parentheses.",
        @[req("value", fkString, "The requirement for most surfaces, e.g. \"Ra 6.3\"."),
          choice("process", ["removal", "any", "no-removal"], "As for `surface`.",
                 default = "\"removal\""),
          FieldDesc(name: "except", kind: fkStrings,
                    doc: "The other requirements on the drawing, e.g. [\"Ra 1.6\"].")]),
    FieldDesc(name: "revisions", kind: fkObjects,
              doc: "The revision table (Z 8311), in the top right corner inside the border.",
              fields: @[req("mark", fkString, "Revision mark, e.g. \"A\"."),
                        opt("date", fkString, "Date of the revision."),
                        opt("note", fkString, "What changed.")])])

const viewKinds* = ["front", "top", "bottom", "left", "right", "rear", "section", "detail",
                    "auxiliary"]

let viewDesc* = ItemDesc(typeName: "view",
  doc: "A view of the part: a named area of the sheet. The entities stay in `entities`; an " &
       "entity belongs to the view whose `box` holds it. Views let the tool check the " &
       "projection, scale the dimensions of a detail view and label each view.",
  fields: @[
    req("name", fkString, "A name other views refer to, e.g. \"front\"."),
    choice("kind", viewKinds, "What the view is: front, top, bottom, left, right or rear " &
           "(placed by the sheet's projection), a section, a detail or an auxiliary view.",
           required = true),
    FieldDesc(name: "box", kind: fkPoints2, required: true,
              doc: "Two opposite corners [x, y] of the area the view's entities lie in."),
    opt("projectedFrom", fkString, "top, bottom, left, right, rear: the view it is projected " &
        "from, usually \"front\". The tool warns when the two do not line up."),
    opt("scale", fkScale, "detail: the view's own scale, e.g. \"5:1\". Draw its entities " &
        "enlarged by it; dimensions inside it show the actual size."),
    obj("detail", "detail: the area of another view it enlarges, marked there with a thin " &
        "circle and the letter.",
        @[req("of", fkString, "The view that holds the area."),
          req("center", fkPoint, "Centre of the area, in that view."),
          req("radius", fkNumber, "Radius of the marking circle.", nrPositive),
          req("letter", fkString, "The detail's letter, e.g. \"B\".")]),
    obj("section", "section: the kind of section the view is.",
        @[choice("type", ["full", "half", "partial", "revolved"],
                 "Full, half (one quarter cut away), partial (bounded by a break line), " &
                 "or revolved in place.", required = true)]),
    opt("label", fkString, "The view's name written above it, 5 mm on paper, e.g. \"A-A\". " &
        "A detail view writes \"B (5:1)\" by itself.")])

proc entityDesc*(typeName: string): int =
  ## Index into `entityDescs`, or -1.
  for i, d in entityDescs:
    if d.typeName == typeName: return i
  -1

proc isPart*(typeName: string): bool =
  let i = entityDesc(typeName)
  i >= 0 and entityDescs[i].part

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
