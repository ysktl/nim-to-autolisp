## The fields, parts and checks added for the gaps found while writing eval
## tasks 21-40 (docs/agents/drawing-spec.md "Added on 2026-12-28"): angular,
## chamfer, half, chain and baseline dimensions and dimension symbols; the
## special-purpose layer, cutting and break lines, sheet notes and the
## projection symbol; views; side views of holes and keyseats, slots, hole
## patterns and tangent outlines; and the grader's new filters.

import std/[json, math, sequtils, strutils, unittest]
import autolisp
import autolisp/[readback, grade]
import autolisp/spec/parts

proc c(n: LispNode): string = render(n, rsCompact)

const a3 = """{"size": "A3", "scale": "1:1"}"""

proc spec(entities: string, sheet = a3, extra = ""): string =
  """{"specVersion": 1, "command": "T", """ &
    (if sheet.len > 0: "\"sheet\": " & sheet & ", " else: "") & extra &
    "\"entities\": [" & entities & "]}"

proc diagnose(s: string): seq[Diagnostic] = validateSpec(parseJson(s))

proc codes(ds: seq[Diagnostic], sev = sevError): seq[(string, string)] =
  for d in ds:
    if d.severity == sev: result.add (d.path, $d.code)

proc expanded(entity: string, sheet = a3): seq[JsonNode] =
  let s = parseJson(spec(entity, sheet))
  check validateSpec(s).codes.len == 0
  expandParts(s).spec["entities"].elems

proc ofType(es: seq[JsonNode], kind: string): seq[JsonNode] =
  es.filterIt(it["type"].str == kind)

proc built(s: string): seq[Record] = records(buildSpec(parseJson(s)))

proc find(rs: seq[Record], kind: string): seq[Record] =
  for r in rs:
    if r.str(gcType) == kind: result.add r

proc passes(s: string, check: JsonNode): bool =
  let j = parseJson(s)
  grade(buildSpec(j), %*{"checks": [check]}, validateSpec(j), validated = true)["passed"].getBool

proc xy(n: JsonNode): (float, float) = (n[0].getFloat, n[1].getFloat)

proc near(a, b: (float, float)): bool = abs(a[0] - b[0]) < 1e-6 and abs(a[1] - b[1]) < 1e-6

const plate = """{"type": "polyline", "layer": "OUTLINE", "closed": true,
                  "vertices": [[0, 0], [60, 0], [60, 40], [0, 40]]}"""

suite "dim-angular (1-1)":
  const lines = """{"type": "line", "layer": "OUTLINE", "from": [0, 0], "to": [40, 0]},
                   {"type": "line", "layer": "OUTLINE", "from": [0, 0], "to": [0, 30]}"""
  test "the angle on the side of `at`, in degrees, tied to the drawn lines":
    let s = spec(lines & """, {"type": "dim-angular", "layer": "THIN", "center": [0, 0],
                 "from": [40, 0], "to": [0, 30], "at": [20, 20]}""")
    check diagnose(s).len == 0
    let d = built(s).find("DIMENSION")[0]
    check d.num(gcDimType) == 37.0                       # 5 + 32
    check d.point(gcDimArcPoint) == (0.0, 0.0)            # the vertex
    check passes(s, %*{"type": "DIMENSION", "measures": 90})
    let o = spec(lines & """, {"type": "dim-angular", "layer": "THIN", "center": [0, 0],
                 "from": [40, 0], "to": [0, 30], "at": [-20, -20]}""")
    check passes(o, %*{"type": "DIMENSION", "measures": 270})
    check "\"_.DIMREASSOCIATE\"" in c(buildSpec(parseJson(s)).asCommand("T"))

  test "a tolerance in degrees, and errors":
    let s = spec(lines & """, {"type": "dim-angular", "layer": "THIN", "center": [0, 0],
                 "from": [40, 0], "to": [0, 30], "at": [20, 20], "tolerance": {"plusMinus": 0.5}}""")
    check built(s).find("DIMENSION")[0].str(gcText) == "<>%%p0.5%%d"
    let ds = diagnose(spec("""
      {"type": "dim-angular", "center": [0, 0], "from": [0, 0], "to": [0, 30], "at": [5, 5]},
      {"type": "dim-angular", "center": [0, 0], "from": [10, 0], "to": [20, 0], "at": [5, 5]},
      {"type": "dim-angular", "center": [0, 0], "from": [10, 0], "to": [0, 10], "at": [5, 5],
       "tolerance": {"fit": "H7"}}"""))
    check ds.codes == @[("entities[0].from", "geom.degenerate"), ("entities[1].to", "geom.degenerate"),
                        ("entities[2].tolerance.fit", "schema.unknown_field")]

suite "chamfer (1-2)":
  test "the 45° edge on OUTLINE and C1 on a leader":
    let es = expanded("""{"type": "chamfer", "corner": [60, 0], "edges": [[0, 0], [60, 40]],
                         "size": 2, "callout": {"at": [75, -10]}}""")
    let l = es.ofType("line")[0]
    check l["layer"].str == "OUTLINE"
    check near(xy(l["from"]), (58.0, 0.0)) and near(xy(l["to"]), (60.0, 2.0))
    check es.ofType("mtext")[0]["text"].str == "C2"
    check expanded("""{"type": "chamfer", "corner": [60, 0], "edges": [[0, 0], [60, 40]],
                      "size": 1, "draw": false, "callout": {"at": [75, -10], "count": 4}}""")
          .ofType("mtext")[0]["text"].str == "4×C1"

  test "only a right-angled corner, and a chamfer shorter than the edges":
    let ds = diagnose(spec("""
      {"type": "chamfer", "corner": [0, 0], "edges": [[10, 0], [10, 10]], "size": 1},
      {"type": "chamfer", "corner": [0, 0], "edges": [[10, 0], [0, 3]], "size": 3},
      {"type": "chamfer", "corner": [0, 0], "edges": [[10, 0]], "size": 1}"""))
    check ds.codes == @[("entities[0].edges", "part.invalid"), ("entities[1].size", "geom.out_of_range"),
                        ("entities[2].edges", "geom.too_few_vertices")]

suite "half dimensions (1-3)":
  test "measures from the mirror of `to`, leaves out the first side, ties only `to`":
    let s = spec("""{"type": "line", "layer": "CENTER", "from": [0, -5], "to": [0, 45]},
      {"type": "line", "layer": "OUTLINE", "from": [20, 0], "to": [20, 40]},
      {"type": "dim-linear", "layer": "THIN", "from": [0, 40], "to": [20, 40], "at": [0, 50],
       "direction": "horizontal", "half": true}""")
    check diagnose(s).len == 0
    let d = built(s).find("DIMENSION")[0]
    check d.point(gcDimExt1) == (-20.0, 40.0)
    check d.override(dimOverrideSe1) == 1.0 and d.override(dimOverrideSd1) == 1.0
    check passes(s, %*{"type": "DIMENSION", "measures": 40})
    let lsp = c(buildSpec(parseJson(s)).asCommand("T"))
    check "\"_.DIMREASSOCIATE\" ntaDim1 \"\" \"\" \"_end\"" in lsp

suite "dimension symbols, reference and basic dimensions (1-4, 1-8)":
  test "the symbol goes before the value":
    proc text(e: string): string =
      built(spec(e)).find("DIMENSION")[0].str(gcText)
    check text("""{"type": "dim-linear", "from": [0, 0], "to": [20, 0], "at": [0, 10],
                   "direction": "horizontal", "symbol": "square"}""") == "□<>"
    check text("""{"type": "dim-diameter", "center": [0, 0], "radius": 5,
                   "symbol": "sphere-dia"}""") == "S<>"
    check text("""{"type": "dim-linear", "from": [0, 0], "to": [0, 6], "at": [10, 0],
                   "direction": "vertical", "symbol": "thickness", "reference": true}""") == "(t<>)"
    check text("""{"type": "dim-radius", "center": [0, 0], "radius": 5, "symbol": "sphere-r",
                   "tolerance": {"plusMinus": 0.1}}""") == "S<>%%p0.1"

  test "a basic dimension frames its value":
    let d = built(spec("""{"type": "dim-linear", "from": [0, 0], "to": [20, 0], "at": [0, 10],
                         "direction": "horizontal", "basic": true}""")).find("DIMENSION")[0]
    check d.override(dimOverrideGap) == -1.0

  test "errors":
    let ds = diagnose(spec("""
      {"type": "dim-diameter", "center": [0, 0], "radius": 5, "symbol": "square"},
      {"type": "dim-linear", "from": [0, 0], "to": [20, 0], "at": [0, 10],
       "direction": "horizontal", "basic": true, "tolerance": {"plusMinus": 0.1}},
      {"type": "dim-radius", "center": [0, 0], "radius": 5, "basic": true, "reference": true}"""))
    check ds.codes == @[("entities[0].symbol", "part.invalid"), ("entities[1].basic", "part.invalid"),
                        ("entities[2].reference", "part.invalid")]

suite "dim-chain and dim-baseline (1-6)":
  test "a chain shares one line; a baseline steps 7 mm on paper away from the part":
    let chain = expanded("""{"type": "dim-chain", "points": [[0, 0], [20, 0], [60, 0]],
                            "at": [0, -10], "direction": "horizontal"}""").ofType("dim-linear")
    check chain.len == 2 and chain.allIt(it["at"] == %*[0.0, -10.0])
    let base = expanded("""{"type": "dim-baseline", "points": [[0, 0], [20, 0], [60, 0]],
                           "at": [0, -10], "direction": "horizontal"}""",
                        """{"size": "A3", "scale": "1:2"}""").ofType("dim-linear")
    check base.mapIt(it["at"]) == @[%*[0.0, -10.0], %*[0.0, -24.0]]
    check base.mapIt(it["to"]) == @[%*[20.0, 0.0], %*[60.0, 0.0]]

  test "a loose point is named by its place in `points`":
    let ds = diagnose(spec(plate & """, {"type": "dim-chain", "points": [[0, 0], [25, 0], [60, 0]],
                                        "at": [0, -10], "direction": "horizontal"}"""))
    check ds.codes(sevWarning) == @[("entities[1].points[1]", "dim.unattached")]

  test "errors":
    let ds = diagnose(spec("""
      {"type": "dim-chain", "points": [[0, 0], [0, 10]], "at": [0, -10], "direction": "horizontal"},
      {"type": "dim-baseline", "points": [[0, 0], [10, 0]], "at": [20, 0], "direction": "horizontal"}"""))
    check ds.codes == @[("entities[0].points[1]", "geom.degenerate"), ("entities[1].at", "geom.degenerate")]

suite "views, detail views and their dimensions (3-1, 3-2, 1-7, 2-4)":
  const views = """"views": [
    {"name": "front", "kind": "front", "box": [[-10, -10], [70, 50]]},
    {"name": "top", "kind": "top", "box": [[-10, 60], [70, 100]], "projectedFrom": "front"},
    {"name": "right", "kind": "right", "box": [[80, -10], [130, 50]], "projectedFrom": "front"},
    {"name": "B", "kind": "detail", "box": [[150, 0], [200, 60]], "scale": "5:1",
     "detail": {"of": "front", "center": [60, 0], "radius": 5, "letter": "B"}}], """
  const front = """{"type": "polyline", "layer": "OUTLINE", "closed": true,
                    "vertices": [[0, 0], [60, 0], [60, 40], [0, 40]]}"""
  const top = """{"type": "polyline", "layer": "OUTLINE", "closed": true,
                  "vertices": [[0, 70], [60, 70], [60, 90], [0, 90]]}"""
  const right = """{"type": "polyline", "layer": "OUTLINE", "closed": true,
                    "vertices": [[90, 0], [110, 0], [110, 40], [90, 40]]}"""
  test "views that line up give no warning; the detail is marked and labelled":
    let s = spec(front & ", " & top & ", " & right, extra = views)
    check diagnose(s).len == 0
    let es = expandParts(parseJson(s)).spec["entities"].elems
    check es.ofType("mtext").mapIt(it["text"].str) == @["B (5:1)", "B"]
    check es.ofType("circle").anyIt(it["radius"].getFloat == 5.0 and it["layer"].str == "THIN")

  test "a dimension in a 5:1 detail shows the actual size":
    let s = spec(front & """, {"type": "line", "layer": "OUTLINE", "from": [160, 10], "to": [190, 10]},
      {"type": "dim-linear", "layer": "THIN", "from": [160, 10], "to": [190, 10], "at": [160, 20],
       "direction": "horizontal"}""", extra = views)
    let d = built(s).find("DIMENSION")[0]
    check d.override(dimOverrideLfac) == 0.2
    check passes(s, %*{"type": "DIMENSION", "measures": 6})

  test "a top view below the front view, or not lined up, warns":
    let low = views.replace("[[-10, 60], [70, 100]]", "[[-10, -60], [70, -20]]")
    let s = spec(front & """, {"type": "polyline", "layer": "OUTLINE", "closed": true,
                 "vertices": [[0, -50], [60, -50], [60, -30], [0, -30]]}""", extra = low)
    check diagnose(s).codes(sevWarning) == @[("views[1].box", "jis.view_projection")]
    let first = spec(front & """, {"type": "polyline", "layer": "OUTLINE", "closed": true,
                 "vertices": [[0, -50], [60, -50], [60, -30], [0, -30]]}""",
                 sheet = """{"size": "A3", "projection": "first"}""", extra = low)
    # first angle: the top view goes below, but the right side view to the left
    check diagnose(first).codes(sevWarning) == @[("views[2].box", "jis.view_projection")]
    let skew = spec(front & """, {"type": "polyline", "layer": "OUTLINE", "closed": true,
                 "vertices": [[0, 70], [62, 70], [62, 90], [0, 90]]}""", extra = views)
    check diagnose(skew).codes(sevWarning) == @[("views[1]", "jis.view_projection")]

  test "errors":
    let ds = diagnose(spec(front, extra = """"views": [
      {"name": "front", "kind": "front", "box": [[0, 0], [10, 10]]},
      {"name": "front", "kind": "top", "box": [[0, 20], [10, 20]], "projectedFrom": "side"}], """))
    check ds.codes == @[("views[1].name", "ref.duplicate_view"), ("views[1].box", "geom.degenerate"),
                        ("views[1].projectedFrom", "ref.unknown_view")]

  test "a view with a wrong field still counts as named":
    let ds = diagnose(spec(front, extra = """"views": [
      {"name": "front", "kind": "front", "box": [[0, 0], [10, 10]], "label": 5},
      {"name": "top", "kind": "top", "box": [[0, 20], [10, 30]], "projectedFrom": "front"}], """))
    check ds.codes == @[("views[0].label", "schema.type")]

suite "section views (3-3)":
  test "hidden lines, no hatching, a partial section without a break line":
    proc warns(section, entities: string): seq[(string, string)] =
      diagnose(spec(entities, extra = """"views": [{"name": "A", "kind": "section",
        "box": [[-10, -10], [70, 50]], "section": {"type": """" & section & """"}}], """))
        .codes(sevWarning)
    let hidden = plate & """, {"type": "line", "layer": "HIDDEN", "from": [10, 10], "to": [50, 10]}"""
    let hatch = """, {"type": "hatch", "layer": "THIN", "boundaries": [[[0, 0], [60, 0], [60, 40]]]}"""
    check warns("full", hidden & hatch) == @[("views[0]", "jis.view_section")]
    check warns("full", plate) == @[("views[0]", "jis.view_section")]
    check warns("full", plate & hatch).len == 0
    check warns("partial", plate & hatch) == @[("views[0]", "jis.view_section")]
    check warns("partial", plate & hatch & """, {"type": "break-line", "from": [30, 0], "to": [30, 40]}""").len == 0

suite "lines and symbols (2-1, 2-2, 2-3, 2-6, 2-7)":
  test "SPECIAL is a thick long-dash dot layer, made only when used":
    let used = built(spec("""{"type": "line", "layer": "SPECIAL", "from": [0, 0], "to": [10, 0]}"""))
    let layer = used.find("LAYER").filterIt(it.str(gcName) == "SPECIAL")
    check layer.len == 1 and layer[0].str(gcLinetype) == "JIS_CENTER" and layer[0].num(gcLineweight) == 50
    check built(spec("""{"type": "line", "layer": "THIN", "from": [0, 0], "to": [10, 0]}"""))
          .find("LAYER").allIt(it.str(gcName) != "SPECIAL")
    let own = spec("""{"type": "line", "layer": "SPECIAL", "from": [0, 0], "to": [10, 0]}""",
                   extra = """"layers": [{"name": "SPECIAL", "color": 4, "linetype": "JIS_CENTER"}], """)
    check diagnose(own).len == 0
    check built(own).find("LAYER").filterIt(it.str(gcName) == "SPECIAL").len == 1

  test "a cutting line: chain line, thick ends, arrows, letters and its name":
    let es = expanded("""{"type": "section-line", "points": [[-10, 20], [70, 20]], "letter": "A",
                         "view": {"deg": 90}, "label": [30, 60]}""")
    check es.ofType("polyline")[0]["layer"].str == "CENTER"
    let thick = es.ofType("line").filterIt(it["layer"].str == "OUTLINE")
    check thick.len == 2 and near(xy(thick[0]["to"]), (-5.0, 20.0))
    check es.ofType("hatch").len == 2                      # the two arrowheads
    check es.ofType("mtext").mapIt(it["text"].str) == @["A", "A", "A-A"]

  test "break lines":
    check expanded("""{"type": "break-line", "from": [0, 0], "to": [0, 40], "style": "zigzag"}""")
          .ofType("polyline")[0]["vertices"].len == 6
    let f = expanded("""{"type": "break-line", "from": [0, 0], "to": [0, 40]}""").ofType("polyline")[0]
    check f["layer"].str == "THIN" and f["vertices"].len == 17

  test "a surface symbol on a leader, a two-row frame, a common zone, a datum target":
    let es = expanded("""{"type": "surface", "at": [0, -10], "value": "Ra 1.6", "leader": [[0, -3], [5, 0]]}""")
    check es.ofType("hatch").len == 1
    let t = built(spec("""{"type": "gtol", "layer": "THIN", "at": [0, 0], "symbol": "position",
      "value": "0.2", "diameter": true, "datums": ["A"], "common": true,
      "second": {"value": "0.05", "diameter": true, "datums": ["A"]}}""")).find("TOLERANCE")[0].str(gcText)
    check t == "{\\Fgdt;j}%%v{\\Fgdt;n}0.2 CZ%%v%%vA^J{\\Fgdt;j}%%v{\\Fgdt;n}0.05%%v%%vA"
    let dt = expanded("""{"type": "datum-target", "at": [0, 0], "label": [-20, -20], "letter": "A1", "size": "⌀5"}""")
    check dt.ofType("circle").len == 1 and dt.ofType("mtext").mapIt(it["text"].str) == @["⌀5", "A1"]

suite "sheet: projection, notes, general tolerance, surface, revisions (2-5, 2-8, 5-1, 5-2, 5-3)":
  test "projection names the method and draws its symbol only when asked":
    let plain = built(spec(plate))
    let first = built(spec(plate, sheet = """{"size": "A3", "projection": "first"}"""))
    check plain.find("TEXT").anyIt(it.str(gcText) == "第三角法")
    check first.find("TEXT").anyIt(it.str(gcText) == "第一角法")
    check first.find("CIRCLE").len == plain.find("CIRCLE").len + 2

  test "notes, the general tolerance and the simplified surface texture above the title block":
    let s = spec(plate, sheet = """{"size": "A3", "notes": ["バリなきこと", "焼入れ"],
      "generalTolerance": {"linear": "m"}, "surface": {"value": "Ra 6.3", "except": ["Ra 1.6"]},
      "revisions": [{"mark": "A", "date": "2026-12-28", "note": "初版"}]}""")
    check diagnose(s).len == 0
    let texts = built(s).find("TEXT").mapIt(it.str(gcText))
    for t in ["1. バリなきこと", "2. 焼入れ", "注記", "普通公差 JIS B 0405-m", "Ra 6.3", "Ra 1.6",
              "(", ")", "記号", "A", "2026-12-28", "初版"]:
      checkpoint t
      check t in texts

suite "the title block area (3-4)":
  test "an entity in the title block or the notes above it warns":
    let inTitle = spec("""{"type": "circle", "layer": "OUTLINE", "center": [180, -130], "radius": 5}""")
    check diagnose(inTitle).codes(sevWarning) == @[("entities[0]", "jis.overlaps_title")]
    let inNotes = spec("""{"type": "line", "layer": "OUTLINE", "from": [100, -90], "to": [200, -90]}""",
                       sheet = """{"size": "A3", "notes": ["a", "b", "c"]}""")
    check diagnose(inNotes).codes(sevWarning) == @[("entities[0]", "jis.overlaps_title")]
    check diagnose(spec(plate)).len == 0

  test "an arc warns only where its own sweep runs, not its whole circle":
    # The circle through this arc reaches into the title block (y -138.5..-102.5);
    # its upper half stays above y -80.
    proc arc(start, finish: float): string =
      spec("""{"type": "arc", "layer": "OUTLINE", "center": [130, -80], "radius": 45,
               "start": {"deg": """ & $start & """}, "end": {"deg": """ & $finish & "}}")
    check diagnose(arc(0, 180)).len == 0
    check diagnose(arc(180, 360)).codes(sevWarning) == @[("entities[0]", "jis.overlaps_title")]

suite "hole-side, keyseat-side, slot (4-1, 4-2, 4-3)":
  test "a blind drilled hole in a view: hidden sides and a 120° point":
    let es = expanded("""{"type": "hole-side", "from": [0, 40], "dir": {"deg": -90}, "dia": 10, "depth": 20}""")
    let sides = es.ofType("line").filterIt(it["layer"].str == "HIDDEN")
    check sides.len == 2
    let tip = es.ofType("polyline")[0]["vertices"][1]
    check near(xy(tip), (0.0, 40 - 20 - 5 * tan(PI / 6)))
    check es.ofType("line").filterIt(it["layer"].str == "CENTER").len == 1

  test "a tapped hole in a section: thick drill, thin thread, thick thread end":
    let es = expanded("""{"type": "hole-side", "from": [0, 0], "dir": {"deg": 90}, "thread": "M10",
                         "depth": 15, "section": true}""")
    let thin = es.ofType("line").filterIt(it["layer"].str == "THIN")
    check thin.len == 2 and near(xy(thin[0]["to"]), (-5.0, 15.0))
    let thick = es.ofType("line").filterIt(it["layer"].str == "OUTLINE")
    check thick.len == 3                                    # drill sides and the thread end
    check near(xy(thick[0]["to"]), (-4.188, 19.5))          # 15 + 3 × 1.5 pitch

  test "a counterbored bolt hole through a plate":
    let es = expanded("""{"type": "hole-side", "from": [0, 0], "dir": {"deg": 90}, "bolt": "M8",
                         "counterbore": {}, "depth": 20, "through": true, "section": true}""")
    check es.ofType("polyline").len == 0
    check es.ofType("line").filterIt(it["layer"].str == "OUTLINE").len == 6

  test "keyseats from the side and from above, sized by the shaft":
    let side = expanded("""{"type": "keyseat-side", "from": [0, 0], "to": [30, 0], "dia": 25, "view": "side"}""")
    check near(xy(side[0]["from"]), (0.0, 8.5))            # r 12.5 - t1 4.0
    let plan = expanded("""{"type": "keyseat-side", "from": [0, 0], "to": [30, 0], "dia": 25, "view": "plan"}""")
    check plan.ofType("arc").len == 2 and near(xy(plan[0]["from"]), (4.0, 4.0))

  test "a slot: two sides, two ends and its centre lines":
    let es = expanded("""{"type": "slot", "center": [0, 0], "length": 20, "width": 8}""")
    check es.ofType("arc").len == 2 and es.ofType("line").filterIt(it["layer"].str == "OUTLINE").len == 2
    check near(xy(es[0]["from"]), (-10.0, 4.0))

  test "errors":
    let ds = diagnose(spec("""
      {"type": "hole-side", "from": [0, 0], "dir": {"deg": 90}, "depth": 5},
      {"type": "hole-side", "from": [0, 0], "dir": {"deg": 90}, "dia": 5, "depth": 5,
       "counterbore": {"dia": 9, "depth": 6}},
      {"type": "keyseat-side", "from": [0, 0], "to": [5, 0], "dia": 25, "view": "plan"},
      {"type": "keyseat-side", "from": [0, 0], "to": [30, 0], "dia": 25, "view": "side", "toward": {"deg": 45}}"""))
    check ds.codes == @[("entities[0].dia", "part.size"), ("entities[1].counterbore.depth", "geom.out_of_range"),
                        ("entities[2].to", "geom.out_of_range"), ("entities[3].toward", "part.invalid")]

suite "hole patterns and tangent outlines (4-4, 4-5)":
  test "a polar pattern: six holes on the pitch circle, one callout for all":
    let es = expanded("""{"type": "hole", "center": [35, 0], "thread": "M5", "depth": 10,
                         "callout": {}, "pattern": {"type": "polar", "center": [0, 0], "count": 6,
                         "pitchCircle": true}}""")
    let minor = es.ofType("circle").filterIt(it["layer"].str == "OUTLINE")
    check minor.len == 6
    check near(xy(minor[1]["center"]), (17.5, 30.310889))
    check es.ofType("dim-diameter").mapIt(it["text"].str) == @["6×M5深さ10"]
    check es.ofType("circle").anyIt(it["layer"].str == "CENTER" and it["radius"].getFloat == 35.0)

  test "a linear pattern, and errors":
    let es = expanded("""{"type": "hole", "center": [0, 0], "dia": 6,
                         "pattern": {"type": "linear", "count": 3, "offset": [20, 0]}}""")
    check es.ofType("circle").mapIt(xy(it["center"])) == @[(0.0, 0.0), (20.0, 0.0), (40.0, 0.0)]
    let ds = diagnose(spec("""
      {"type": "hole", "center": [0, 0], "dia": 6, "pattern": {"type": "polar", "count": 3}},
      {"type": "hole", "center": [0, 0], "dia": 6, "pattern": {"type": "linear", "offset": [1, 0],
       "count": 2, "pitchCircle": true}}"""))
    check ds.codes == @[("entities[0].pattern.center", "schema.required"),
                        ("entities[1].pattern.pitchCircle", "part.invalid")]

  test "two bosses joined by their outer tangents":
    let es = expanded("""{"type": "outline", "circles": [{"center": [0, 0], "radius": 10},
                         {"center": [50, 0], "radius": 10}]}""")
    let lines = es.ofType("line")
    check lines.len == 2
    check near(xy(lines[0]["from"]), (0.0, -10.0)) and near(xy(lines[0]["to"]), (50.0, -10.0))
    check es.ofType("arc").len == 2

  test "unequal bosses touch their tangent at the computed points":
    let es = expanded("""{"type": "outline", "circles": [{"center": [0, 0], "radius": 20},
                         {"center": [60, 0], "radius": 10}, {"center": [30, 40], "radius": 0}]}""")
    for l in es.ofType("line"):
      check l["layer"].str == "OUTLINE"
    let t = es.ofType("line")[0]
    check abs(hypot(xy(t["from"])[0], xy(t["from"])[1]) - 20) < 1e-5
    let ds = diagnose(spec("""{"type": "outline", "circles": [{"center": [0, 0], "radius": 5},
      {"center": [30, 40], "radius": 5}, {"center": [60, 0], "radius": 5}]}"""))
    check ds.codes == @[("entities[0].circles", "part.invalid")]

suite "grading (6-1, 6-2, 6-3)":
  test "WARNING checks count the validator's warnings":
    let clean = spec(plate)
    check passes(clean, %*{"type": "WARNING", "count": 0})
    let loose = spec(plate & """, {"type": "dim-linear", "layer": "THIN", "from": [0, 0], "to": [25, 0],
                     "at": [0, -10], "direction": "horizontal"}""")
    check not passes(loose, %*{"type": "WARNING", "count": 0})
    check passes(loose, %*{"type": "WARNING", "code": "dim.unattached", "count": 1})
    check not grade(buildSpec(parseJson(clean)), %*{"checks": [{"type": "WARNING", "count": 0}]})["passed"].getBool

  test "height on paper and the lineweight a layer gives":
    let s = spec("""{"type": "text", "layer": "THIN", "text": "x", "at": [0, 0], "height": 7}""",
                 sheet = """{"size": "A3", "scale": "1:2"}""")
    check passes(s, %*{"type": "TEXT", "text_contains": "x", "height": 3.5})
    check not passes(s, %*{"type": "TEXT", "text_contains": "x", "height": 7})
    check passes(s, %*{"type": "TEXT", "text_contains": "x", "lineweight": 25})

  test "a segment is a line or one edge of a polyline":
    let s = spec(plate & """, {"type": "line", "layer": "OUTLINE", "from": [0, 50], "to": [10, 50]}""")
    check passes(s, %*{"type": "LINE|LWPOLYLINE", "layer": "OUTLINE", "segment": [[60, 40], [60, 0]]})
    check passes(s, %*{"type": "LINE|LWPOLYLINE", "segment": [[0, 40], [0, 0]]})     # the closing edge
    check passes(s, %*{"type": "LINE|LWPOLYLINE", "segment": [[10, 50], [0, 50]]})
    check not passes(s, %*{"type": "LINE|LWPOLYLINE", "segment": [[0, 0], [60, 40]]})

suite "schema":
  test "the new parts, the views and the sheet's new fields are in the schema":
    let sc = specSchema()
    for t in ["dim-angular", "chamfer", "dim-chain", "dim-baseline", "section-line", "break-line",
              "slot", "hole-side", "keyseat-side", "outline", "datum-target", "view"]:
      checkpoint t
      check sc["$defs"].hasKey(t)
    check sc["properties"].hasKey("views")
    for f in ["projection", "generalTolerance", "notes", "surface", "revisions"]:
      check sc["$defs"]["sheet"]["properties"].hasKey(f)
