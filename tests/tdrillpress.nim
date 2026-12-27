## Regression checks for the reviewed JSON example, not a drawing generator or
## independent design review. All geometry remains in DrawingSpec v1 JSON.
import std/[algorithm, json, strutils, unittest]
import autolisp
import autolisp/grade

let drawing = parseFile("examples/drill_press_a2.json")
let entities = drawing["entities"].getElems

proc labelIndex(text: string): int =
  for i, e in entities:
    if e.getOrDefault("text").getStr == text: return i
  raise newException(ValueError, "missing view label: " & text)

proc outlineBounds(view: seq[JsonNode]): array[4, float] =
  result = [Inf, Inf, NegInf, NegInf]
  template includePoint(x, y: float) =
    result[0] = min(result[0], x)
    result[1] = min(result[1], y)
    result[2] = max(result[2], x)
    result[3] = max(result[3], y)
  for e in view:
    if e.getOrDefault("layer").getStr != "OUTLINE": continue
    case e["type"].getStr
    of "polyline":
      for p in e["vertices"]: includePoint(p[0].getFloat, p[1].getFloat)
    of "line":
      for field in ["from", "to"]:
        includePoint(e[field][0].getFloat, e[field][1].getFloat)
    of "circle":
      let x = e["center"][0].getFloat
      let y = e["center"][1].getFloat
      let r = e["radius"].getFloat
      includePoint(x - r, y - r)
      includePoint(x + r, y + r)
    else:
      raise newException(ValueError, "unhandled outline entity")

proc hasCircle(view: seq[JsonNode], center: JsonNode, radius: float): bool =
  for e in view:
    if e["type"].getStr == "circle" and e["center"] == center and
        e["radius"].getFloat == radius: return true

proc hasLine(view: seq[JsonNode], first, last: JsonNode): bool =
  for e in view:
    if e["type"].getStr == "line" and e["from"] == first and e["to"] == last:
      return true

let frontEnd = labelIndex("正面図")
let sideEnd = labelIndex("右側面図")
var planStart = sideEnd + 1
while entities[planStart].getOrDefault("layer").getStr != "OUTLINE": inc planStart
let front = entities[0 ..< frontEnd]
let side = entities[frontEnd + 1 ..< sideEnd]
let plan = entities[planStart ..< labelIndex("平面図")]

suite "bench drill press A2 example":
  test "valid DrawingSpec with no errors or warnings":
    check validateSpec(drawing).len == 0
    check drawing["specVersion"].getInt == 1
    check drawing["command"].getStr == "DRILLPRESS"
    check drawing["sheet"]["size"].getStr == "A2"
    check drawing["sheet"]["orientation"].getStr == "landscape"
    check drawing["sheet"]["scale"].getStr == "1:5"

  test "three outline envelopes measure width 300, depth 500 and height 800 mm":
    check outlineBounds(front) == [-650.0, 0.0, -350.0, 800.0]
    check outlineBounds(side) == [150.0, 0.0, 650.0, 800.0]
    check outlineBounds(plan) == [-650.0, 1000.0, -350.0, 1500.0]

  test "only the three envelope dimensions are given, with attached endpoints":
    var values: seq[float]
    var vertices: seq[JsonNode]
    for e in entities:
      if e["type"].getStr == "polyline":
        for p in e["vertices"]: vertices.add p
    for e in entities:
      if e["type"].getStr != "dim-linear": continue
      check e["direction"].getStr in ["horizontal", "vertical"]
      let axis = if e["direction"].getStr == "horizontal": 0 else: 1
      values.add abs(e["to"][axis].getFloat - e["from"][axis].getFloat)
      check e["from"] in vertices
      check e["to"] in vertices
      check not e.hasKey("text")
    values.sort()
    check values == @[300.0, 500.0, 800.0]
    # Read back the emitted DIMENSION objects, not just the source coordinates.
    let g = grade(buildSpec(drawing), %*{"checks": [
      {"id": "dimension-count", "type": "DIMENSION", "count": 3},
      {"id": "width", "type": "DIMENSION", "measures": 300, "count": 1},
      {"id": "depth", "type": "DIMENSION", "measures": 500, "count": 1},
      {"id": "height", "type": "DIMENSION", "measures": 800, "count": 1}]})
    check g["passed"].getBool

  test "view labels, spindle axis and table heights agree":
    for label in ["正面図", "右側面図", "平面図"]:
      var count = 0
      for e in entities:
        if e.getOrDefault("text").getStr == label: inc count
      check count == 1
    check hasLine(front, %*[-500, -20], %*[-500, 830])
    check hasLine(side, %*[325, 365], %*[325, 815])
    check hasCircle(plan, %*[-500, 1175], 18)
    for view in [front, side]:
      var tables = 0
      for e in view:
        if e["type"].getStr != "polyline" or not e.getOrDefault("closed").getBool: continue
        var heights: seq[float]
        for p in e["vertices"]:
          let y = p[1].getFloat
          if y notin heights: heights.add y
        heights.sort()
        if heights == @[315.0, 345.0]: inc tables
      check tables == 1

  test "the handle ball projects to the same X, depth and height":
    check hasCircle(front, %*[-365, 690], 15)
    check hasCircle(side, %*[500, 690], 15)
    check hasCircle(plan, %*[-365, 1350], 15)

  test "material, tolerances and machining capacity stay unspecified":
    check not drawing["sheet"]["title"].hasKey("material")
    var notes = ""
    for e in entities:
      check not e.hasKey("tolerance")
      check e["type"].getStr notin ["gtol", "surface", "hole", "thread", "keyway"]
      notes.add e.getOrDefault("text").getStr & "\n"
    check "概略図・製作には使用しない" in notes
    check "単位：mm" in notes
    check "プレビュー確認前・未承認" in notes

  test "LSP and SVG are unchanged from the reviewed R02 goldens":
    let program = buildSpec(drawing)
    check render(program) == readFile("examples/golden/drill_press_a2.lsp")
    check previewSvg(program) == readFile("docs/gallery/drill_press_a2.svg")
