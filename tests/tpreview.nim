import std/[json, os, strutils, unittest, xmlparser, xmltree]
import autolisp

proc svgOf(entities: string, layers = "[]"): XmlNode =
  let spec = parseJson("""{"specVersion": 1, "command": "T", "layers": """ & layers &
                       """, "entities": [""" & entities & "]}")
  parseXml(previewSvg(buildSpec(spec)))

proc shapes(svg: XmlNode): seq[XmlNode] =
  for c in svg:
    if c.kind == xnElement and c.tag != "rect": result.add c

proc viewBox(svg: XmlNode): (float, float, float, float) =
  let v = svg.attr("viewBox").splitWhitespace
  (parseFloat(v[0]), parseFloat(v[1]), parseFloat(v[2]), parseFloat(v[3]))

proc inside(svg: XmlNode, x, y: float): bool =
  ## (x, y) in drawing coordinates, +Y up.
  let (vx, vy, vw, vh) = viewBox(svg)
  x >= vx and x <= vx + vw and -y >= vy and -y <= vy + vh

suite "SVG preview":
  test "every entity type becomes an element, and the document is well-formed XML":
    let svg = svgOf("""
      {"type": "line", "from": [0, 0], "to": [10, 0]},
      {"type": "circle", "center": [0, 0], "radius": 5},
      {"type": "arc", "center": [0, 0], "radius": 5, "start": {"deg": 0}, "end": {"deg": 90}},
      {"type": "polyline", "vertices": [[0, 0], [1, 1], [2, 0]], "closed": true},
      {"type": "text", "text": "a<b", "at": [0, 0], "height": 2},
      {"type": "mtext", "text": "one\\Ptwo", "at": [0, 0], "height": 2},
      {"type": "point", "at": [3, 3]},
      {"type": "insert", "block": "B", "at": [4, 4]}""")
    var tags: seq[string]
    for s in shapes(svg): tags.add s.tag
    check tags == @["line", "circle", "path", "polygon", "text", "text", "circle", "g"]
    check shapes(svg)[4].innerText == "a<b"
    check shapes(svg)[5].len == 2              # one tspan per MTEXT line

  test "+Y is up: drawing y becomes negative SVG y":
    let line = shapes(svgOf("""{"type": "line", "from": [0, 0], "to": [0, 10]}"""))[0]
    check line.attr("y2") == "-10"

  test "an arc over 180 degrees sets the large-arc flag; one under does not":
    let big = shapes(svgOf("""{"type": "arc", "center": [0, 0], "radius": 1,
                               "start": {"deg": 0}, "end": {"deg": 270}}"""))[0]
    let small = shapes(svgOf("""{"type": "arc", "center": [0, 0], "radius": 1,
                                 "start": {"deg": 0}, "end": {"deg": 90}}"""))[0]
    check big.attr("d") == "M 1 0 A 1 1 0 1 0 0 1"
    check small.attr("d") == "M 1 0 A 1 1 0 0 0 0 -1"

  test "the view contains the whole arc, including the quadrant it sweeps through":
    let svg = svgOf("""{"type": "arc", "center": [0, 0], "radius": 10,
                        "start": {"deg": 45}, "end": {"deg": 135}}""")
    check inside(svg, 0, 10)

  test "ByLayer colour and linetype come from the layer":
    let line = shapes(svgOf("""{"type": "line", "layer": "H", "from": [0, 0], "to": [1, 0]}""",
                            """[{"name": "H", "color": 1, "linetype": "HIDDEN"}]"""))[0]
    check line.attr("stroke") == "#e00000"
    check line.attr("stroke-dasharray") == "6 3"
    check line.attr("data-layer") == "H"

  test "an explicit colour overrides the layer":
    let line = shapes(svgOf("""{"type": "line", "layer": "H", "color": 5, "from": [0, 0], "to": [1, 0]}""",
                            """[{"name": "H", "color": 1}]"""))[0]
    check line.attr("stroke") == "#0000e0"

  test "rotated text turns the other way in SVG, whose y points down":
    let t = shapes(svgOf("""{"type": "text", "text": "x", "at": [0, 0], "height": 1,
                             "rotation": {"deg": 90}}"""))[0]
    check t.attr("transform") == "rotate(-90 0 0)"

  test "a program built in Nim previews the same as its JSON twin":
    var body: Program
    body.add ensureLayer(newLayer("HELLO", color = 3))
    body.draw newLine(pt(0.0, 0.0, 0.0), pt(100.0, 50.0, 0.0), onLayer("HELLO"))
    var nimProgram: Program
    nimProgram.add body.asCommand("HELLO")
    let spec = parseJson("""{"specVersion": 1, "command": "HELLO",
      "layers": [{"name": "HELLO", "color": 3}],
      "entities": [{"type": "line", "layer": "HELLO", "from": [0, 0], "to": [100, 50]}]}""")
    check previewSvg(nimProgram) == previewSvg(buildSpec(spec))

  test "example previews are deterministic and keep every drawn point in view":
    for f in walkFiles("examples/*.json"):
      let p = buildSpec(parseJson(readFile(f)))
      let text = previewSvg(p)
      check text == previewSvg(p)
      let svg = parseXml(text)
      for s in shapes(svg):
        if s.tag == "line":
          check inside(svg, parseFloat(s.attr("x1")), -parseFloat(s.attr("y1")))
          check inside(svg, parseFloat(s.attr("x2")), -parseFloat(s.attr("y2")))
