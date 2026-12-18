## Milestone 0.7: JIS parts and symbols, tolerances, TOLERANCE and solid fills.

import std/[json, math, options, sequtils, strutils, unittest]
import autolisp
import autolisp/readback
import autolisp/jisparts
import autolisp/spec/parts

proc c(n: LispNode): string = render(n, rsCompact)
proc o(x, y: float): Point3d = pt(x, y, 0.0)

const a3 = """{"size": "A3", "scale": "1:1"}"""
const a3half = """{"size": "A3", "scale": "1:2"}"""

proc spec(entities: string, sheet = a3): string =
  """{"specVersion": 1, "command": "T", """ &
    (if sheet.len > 0: "\"sheet\": " & sheet & ", " else: "") &
    "\"entities\": [" & entities & "]}"

proc diagnose(s: string): seq[Diagnostic] = validateSpec(parseJson(s))

proc codes(ds: seq[Diagnostic], sev = sevError): seq[(string, string)] =
  for d in ds:
    if d.severity == sev: result.add (d.path, d.code)

proc expanded(entity: string, sheet = a3): seq[JsonNode] =
  let s = parseJson(spec(entity, sheet))
  check not validateSpec(s).hasErrors
  expandParts(s).spec["entities"].elems

proc ofType(es: seq[JsonNode], kind: string): seq[JsonNode] =
  es.filterIt(it["type"].str == kind)

proc built(s: string): seq[Record] = records(buildSpec(parseJson(s)))

proc find(rs: seq[Record], kind: string): seq[Record] =
  for r in rs:
    if r.str(gcType) == kind: result.add r

suite "JIS tables":
  test "thread minor diameters follow D1 = d - 1.0825 P":
    check metricThread("M8").get.minor == 6.647
    check metricThread("M10").get.minor == 8.376
    check metricThread("M7").isNone

  test "an M8 cap screw sinks into ⌀14 deep 8.6 over a ⌀9 hole":
    let b = boltHole("M8").get
    check (b.clearance, b.cboreDia, b.cboreDepth) == (9.0, 14.0, 8.6)

  test "keys are picked by the shaft range, upper end included":
    check keyFor(25.0).get.width == 8.0
    check keyFor(30.0).get.width == 8.0
    check keyFor(30.5).get.width == 10.0
    check keyFor(6.0).isNone
    check keyFor(131.0).isNone

  test "numbers are written the way a drawing writes them":
    check short(8.6) == "8.6"
    check short(12.0) == "12"
    check signed(0.1) == "+0.1"
    check signed(-0.021) == "-0.021"
    check signed(0.0) == "0"

  test "a frame's text: symbol, ⌀ and value, then the datums":
    check gtolText(gtolSymbol("position").get, "0.2", true, ["A", "B"]) ==
      "{\\Fgdt;j}%%v{\\Fgdt;n}0.2%%vA%%vB"
    check gtolText(gtolSymbol("flatness").get, "0.05", false, []) == "{\\Fgdt;c}%%v0.05"

suite "TOLERANCE and solid HATCH":
  test "a TOLERANCE names its style, point, text and X direction":
    check c(entmake(newTolerance(o(1, 2), "{\\Fgdt;c}%%v0.05", "JIS", onLayer("THIN")))) ==
      "(entmake '((0 . \"TOLERANCE\") (100 . \"AcDbEntity\") (8 . \"THIN\") (100 . \"AcDbFcf\") " &
      "(3 . \"JIS\") (10 1.0 2.0 0.0) (1 . \"{\\\\Fgdt;c}%%v0.05\") (210 0.0 0.0 1.0) " &
      "(11 1.0 0.0 0.0)))"

  test "a solid hatch has no pattern lines":
    let s = c(entmake(newHatch([@[pt(0.0, 0.0), pt(1.0, 0.0), pt(0.0, 1.0)]], solid = true)))
    check "(2 . \"SOLID\") (70 . 1)" in s
    check s.endsWith("(75 . 0) (76 . 1) (98 . 0)))")
    check "(53 . " notin s

suite "hole":
  test "a counterbored bolt hole: drill, counterbore, two centre lines 3 mm past":
    let es = expanded("""{"type": "hole", "center": [10, 0], "bolt": "M8", "counterbore": {}}""")
    let circles = es.ofType("circle")
    check circles.mapIt(it["radius"].getFloat) == @[4.5, 7.0]
    check circles.allIt(it["layer"].str == "OUTLINE")
    let lines = es.ofType("line")
    check lines.len == 2 and lines.allIt(it["layer"].str == "CENTER")
    check lines[0]["from"] == %*[0.0, 0.0] and lines[0]["to"] == %*[20.0, 0.0]

  test "the centre lines overrun by 3 mm on paper: 6 model units at 1:2":
    let es = expanded("""{"type": "hole", "center": [0, 0], "dia": 10}""", a3half)
    check es.ofType("line")[0]["from"] == %*[-11.0, 0.0]

  test "a tapped hole: thick minor circle, thin 3/4 major arc":
    let es = expanded("""{"type": "hole", "center": [0, 0], "thread": "M10"}""")
    check es.ofType("circle")[0]["radius"].getFloat == 4.188
    let arc = es.ofType("arc")[0]
    check arc["layer"].str == "THIN" and arc["radius"].getFloat == 5.0
    check arc["start"] == %*{"deg": 90.0} and arc["end"] == %*{"deg": 0.0}

  test "callouts: drilled, counterbored, countersunk and tapped":
    proc note(e: string): string = expanded(e).ofType("dim-diameter")[0]["text"].str
    check note("""{"type": "hole", "center": [0, 0], "dia": 6, "callout": {"count": 4}}""") ==
      "4×<>キリ"
    check note("""{"type": "hole", "center": [0, 0], "bolt": "M8", "counterbore": {},
                   "callout": {}}""") == "<>キリ %%c14深ザグリ深さ8.6"
    check note("""{"type": "hole", "center": [0, 0], "dia": 6.6, "countersink": {"dia": 13},
                   "callout": {}}""") == "<>キリ %%c13皿ザグリ"
    check note("""{"type": "hole", "center": [0, 0], "thread": "M10", "depth": 15,
                   "callout": {"count": 2}}""") == "2×M10深さ15"

  test "the callout measures the drill, or the thread's major arc, and ties to it":
    let s = spec("""{"type": "hole", "center": [0, 0], "thread": "M10", "callout": {}}""")
    check diagnose(s).codes(sevWarning).len == 0
    let ex = expandParts(parseJson(s))
    check ex.spec["entities"][^1]["radius"].getFloat == 5.0
    check ex.origin[^1] == Origin(index: 0, field: "callout")
    check "DIMREASSOCIATE" in c(buildSpec(parseJson(s)).asCommand("T"))

  test "errors":
    let ds = diagnose(spec("""
      {"type": "hole", "center": [0, 0]},
      {"type": "hole", "center": [0, 0], "dia": 5, "bolt": "M5"},
      {"type": "hole", "center": [0, 0], "thread": "M8", "counterbore": {}},
      {"type": "hole", "center": [0, 0], "dia": 9, "counterbore": {"dia": 14}},
      {"type": "hole", "center": [0, 0], "dia": 9, "counterbore": {"dia": 8, "depth": 3}},
      {"type": "hole", "center": [0, 0], "dia": 9, "countersink": {"dia": 18}, "counterbore": {}},
      {"type": "hole", "center": [0, 0], "bolt": "M7"},
      {"type": "hole", "center": [0, 0], "dia": 5, "layer": "OUTLINE"}"""))
    check ds.codes == @[
      ("entities[0].dia", "part.size"), ("entities[1].dia", "part.size"),
      ("entities[2].thread", "part.invalid"), ("entities[3].counterbore.depth", "schema.required"),
      ("entities[4].counterbore.dia", "geom.out_of_range"),
      ("entities[5].countersink", "part.invalid"), ("entities[6].bolt", "schema.enum"),
      ("entities[7].layer", "schema.unknown_field")]

  test "a part needs a sheet, and cannot go in a block":
    check diagnose(spec("""{"type": "hole", "center": [0, 0], "dia": 5}""", "")).codes ==
      @[("entities[0].type", "part.needs_sheet")]
    let ds = diagnose("""{"specVersion": 1, "command": "T", "sheet": {"size": "A3"},
      "blocks": [{"name": "B", "entities": [{"type": "hole", "center": [0, 0], "dia": 5}]}],
      "entities": []}""")
    check ds.codes == @[("blocks[0].entities[0].type", "block.unsupported_entity")]

  test "a part off the sheet warns, by what it draws":
    let ds = diagnose(spec("""{"type": "hole", "center": [198, 0], "dia": 4}"""))
    check ds.codes(sevWarning) == @[("entities[0]", "jis.outside_frame")]

suite "thread and keyway":
  test "an external thread: thin minor lines along the axis, a thick end line":
    let es = expanded("""{"type": "thread", "from": [0, 0], "to": [20, 0], "size": "M16"}""")
    check es.len == 3
    check es[0]["layer"].str == "THIN" and es[0]["from"] == %*[0.0, 6.9175]
    check es[0]["to"] == %*[20.0, 6.9175]
    check es[2]["layer"].str == "OUTLINE"
    check es[2]["from"] == %*[20.0, 8.0] and es[2]["to"] == %*[20.0, -8.0]

  test "a shaft keyseat ⌀25: 8 wide, 4 deep, the outline an arc and a notch":
    let es = expanded("""{"type": "keyway", "center": [0, 0], "dia": 25, "on": "shaft"}""")
    let notch = es.ofType("polyline")[0]["vertices"]
    check notch[1] == %*[-4.0, 8.5] and notch[2] == %*[4.0, 8.5]
    let arc = es.ofType("arc")[0]
    check abs(arc["start"]["deg"].getFloat - radToDeg(arctan2(sqrt(12.5 * 12.5 - 16), -4.0))) < 1e-5
    check es.ofType("hatch").len == 0
    check es.ofType("line").len == 2

  test "a hub keyway goes out of the bore by t2; the shaft one can be hatched":
    let hub = expanded("""{"type": "keyway", "center": [0, 0], "dia": 25, "on": "hub",
                           "angle": {"deg": 0}}""")
    check hub.ofType("polyline")[0]["vertices"][1] == %*[15.8, 4.0]
    let shaft = expanded("""{"type": "keyway", "center": [0, 0], "dia": 25, "on": "shaft",
                             "hatch": true}""")
    check shaft.ofType("hatch")[0]["boundaries"][0].len == 51

  test "errors":
    let ds = diagnose(spec("""
      {"type": "keyway", "center": [0, 0], "dia": 200, "on": "shaft"},
      {"type": "keyway", "center": [0, 0], "dia": 20, "on": "hub", "hatch": true},
      {"type": "thread", "from": [0, 0], "to": [0, 0], "size": "M8"}"""))
    check ds.codes == @[("entities[0].dia", "part.out_of_range"),
                        ("entities[1].hatch", "part.invalid"), ("entities[2].to", "geom.degenerate")]

suite "symbols":
  test "a surface symbol: legs at 60°, the removal bar, the value under its bar":
    let es = expanded("""{"type": "surface", "at": [0, 0], "value": "Ra 1.6"}""")
    let legs = es.ofType("polyline")[0]["vertices"]
    check legs[1] == %*[0.0, 0.0]
    check abs(legs[0][1].getFloat - 5.0) < 1e-6 and abs(legs[2][1].getFloat - 10.5) < 1e-6
    check abs(legs[2][0].getFloat - 10.5 * tan(PI / 6)) < 1e-6
    let lines = es.ofType("line")
    check lines.len == 2 and lines[0]["from"][1].getFloat == 5.0
    check es.ofType("text")[0]["text"].str == "Ra 1.6"

  test "no removal is a circle in the V; any process has neither":
    let no = expanded("""{"type": "surface", "at": [0, 0], "process": "no-removal"}""")
    check no.ofType("circle")[0]["radius"].getFloat == 1.666667
    let any = expanded("""{"type": "surface", "at": [0, 0], "process": "any"}""")
    check any.len == 1

  test "a symbol turns with its angle and grows with the scale":
    let es = expanded("""{"type": "surface", "at": [0, 0], "angle": {"deg": 0}}""", a3half)
    let legs = es.ofType("polyline")[0]["vertices"]
    check abs(legs[2][0].getFloat - 21.0) < 1e-6 and legs[2][1].getFloat < 0

  test "a datum: a filled triangle on the feature, a stem, a square, the letter upright":
    let es = expanded("""{"type": "datum", "at": [0, 0], "letter": "A"}""")
    check es.ofType("hatch")[0]["pattern"].str == "SOLID"
    let letter = es.ofType("mtext")[0]
    check letter["text"].str == "A" and letter["attachment"].str == "middle-center"
    check letter["at"][1].getFloat < -7.0
    check not letter.hasKey("rotation")

  test "a leader: the line, a filled arrow at the first point, the note at the last":
    let es = expanded("""{"type": "leader", "points": [[0, 0], [10, 10], [20, 10]],
                          "text": "焼入れ"}""")
    check es.ofType("polyline")[0]["vertices"].len == 3
    let arrow = es.ofType("hatch")[0]["boundaries"][0]
    check arrow[0] == %*[0.0, 0.0]
    let note = es.ofType("mtext")[0]
    check note["at"] == %*[21.0, 10.0] and note["attachment"].str == "middle-left"

  test "a tolerance frame's leader puts the arrow at its last point":
    let es = expanded("""{"type": "gtol", "layer": "THIN", "at": [0, 0], "symbol": "flatness",
                          "value": "0.05", "leader": [[0, 0], [-10, 0], [-10, -20]]}""")
    check es[0]["type"].str == "gtol" and not es[0].hasKey("leader")
    check es.ofType("hatch")[0]["boundaries"][0][0] == %*[-10.0, -20.0]

  test "datums: required for orientation, refused for form":
    let ds = diagnose(spec("""
      {"type": "gtol", "layer": "THIN", "at": [0, 0], "symbol": "parallelism", "value": "0.1"},
      {"type": "gtol", "layer": "THIN", "at": [0, 0], "symbol": "flatness", "value": "0.1",
       "datums": ["A"]},
      {"type": "gtol", "layer": "OUTLINE", "at": [0, 0], "symbol": "position", "value": "0.1",
       "datums": []}"""))
    check ds.codes(sevWarning) == @[("entities[0].datums", "jis.gtol_datum"),
                                    ("entities[1].datums", "jis.gtol_datum")]
    check ds.codes == @[("entities[2].datums", "schema.type")]

  test "a frame becomes a TOLERANCE in the JIS style":
    let rs = built(spec("""{"type": "gtol", "layer": "THIN", "at": [5, 5], "symbol": "position",
                            "value": "0.2", "diameter": true, "datums": ["A"]}"""))
    let t = rs.find("TOLERANCE")[0]
    check t.str(1) == "{\\Fgdt;j}%%v{\\Fgdt;n}0.2%%vA"
    check t.str(3) == "JIS"

suite "dimension tolerances":
  proc text(tol: string, override = ""): string =
    let s = spec("""{"type": "dim-linear", "layer": "THIN", "from": [0, 0], "to": [30, 0],
      "at": [15, -10], "direction": "horizontal", """ &
      (if override.len > 0: "\"text\": \"" & override & "\", " else: "") &
      "\"tolerance\": " & tol & "}")
    built(s).find("DIMENSION")[0].str(1)

  test "deviations stack, ± follows the value, a fit class is appended":
    check text("""{"upper": 0.1, "lower": -0.05}""") == "<>{\\H0.7x;\\S+0.1^-0.05;}"
    check text("""{"upper": 0, "lower": -0.021}""", "%%c<>") == "%%c<>{\\H0.7x;\\S0^-0.021;}"
    check text("""{"plusMinus": 0.05}""") == "<>%%p0.05"
    check text("""{"fit": "H7"}""", "%%c<>") == "%%c<>H7"

  test "errors":
    proc dim(tol: string): string =
      """{"type": "dim-radius", "layer": "THIN", "center": [0, 0], "radius": 5, "tolerance": """ &
        tol & "}"
    let ds = diagnose(spec(@[dim("{}"), dim("""{"fit": "H7", "plusMinus": 0.1}"""),
                             dim("""{"upper": 0.1}"""), dim("""{"upper": -0.1, "lower": 0.1}"""),
                             dim("""{"fit": "7H"}""")].join(", ")))
    check ds.codes == @[
      ("entities[0].tolerance", "tolerance.form"), ("entities[1].tolerance", "tolerance.form"),
      ("entities[2].tolerance", "schema.required"), ("entities[3].tolerance.lower", "value.out_of_range"),
      ("entities[4].tolerance.fit", "value.fit")]

suite "0.7 preview":
  test "frames, solid fills and stacked tolerances are drawn":
    let svg = previewSvg(buildSpec(parseJson(spec("""
      {"type": "gtol", "layer": "THIN", "at": [0, 0], "symbol": "position", "value": "0.2",
       "diameter": true, "datums": ["A"]},
      {"type": "datum", "at": [0, -20], "letter": "A"},
      {"type": "dim-linear", "layer": "THIN", "from": [0, 0], "to": [30, 0], "at": [15, -10],
       "direction": "horizontal", "tolerance": {"upper": 0.1, "lower": 0}}"""))))
    check svg.count("<rect data-layer=\"THIN\"") == 3
    check ">⊕</text>" in svg and ">⌀0.2</text>" in svg
    check "fill=\"#00a000\" fill-rule=\"evenodd\"" in svg
    check ">30 +0.1/0</text>" in svg

  test "the examples validate clean":
    for f in ["examples/cover_plate_a3.json", "examples/shaft_a3.json"]:
      check validateSpec(parseJson(readFile(f))).len == 0
