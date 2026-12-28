## Milestone 0.6: DIMENSION with a JIS DIMSTYLE, HATCH, and block definitions.

import std/[json, math, options, strutils, unittest, xmlparser, xmltree]
import autolisp
import autolisp/readback
import ./tsexpcheck

proc c(n: LispNode): string = render(n, rsCompact)
proc o(x, y: float): Point3d = pt(x, y, 0.0)

proc diagnose(spec: string): seq[Diagnostic] = validateSpec(parseJson(spec))

proc codes(ds: seq[Diagnostic], sev: Severity): seq[(string, string)] =
  for d in ds:
    if d.severity == sev: result.add (d.path, $d.code)

proc spec(entities: string, sheet = "", blocks = ""): string =
  """{"specVersion": 1, "command": "T", """ &
    (if sheet.len > 0: "\"sheet\": " & sheet & ", " else: "") &
    (if blocks.len > 0: "\"blocks\": " & blocks & ", " else: "") &
    "\"entities\": [" & entities & "]}"

proc built(s: string): seq[Record] = records(buildSpec(parseJson(s)))

proc find(rs: seq[Record], kind: string): seq[Record] =
  for r in rs:
    if r.str(gcType) == kind: result.add r

suite "DIMENSION":
  test "a horizontal dimension: line end, text middle, type 32, both markers":
    golden c(entmake(newLinearDim(o(0, 0), o(40, 10), o(20, 30), style = "JIS",
                                  props = onLayer("THIN")))),
      "(entmake '((0 . \"DIMENSION\") (100 . \"AcDbEntity\") (8 . \"THIN\") (100 . \"AcDbDimension\") " &
      "(10 40.0 30.0 0.0) (11 20.0 30.0 0.0) (70 . 32) (1 . \"\") (3 . \"JIS\") " &
      "(100 . \"AcDbAlignedDimension\") (13 0.0 0.0 0.0) (14 40.0 10.0 0.0) (50 . 0.0) " &
      "(100 . \"AcDbRotatedDimension\")))"

  test "a vertical dimension puts its line through `at`, along +Y":
    let d = newLinearDim(o(0, 0), o(10, 40), o(-15, 99), toRadians(deg(90.0)))
    check d.defPoint.x == -15.0
    check abs(d.defPoint.y - 40.0) < 1e-9
    check abs(d.textMid.y - 20.0) < 1e-9

  test "an aligned dimension has no rotation and no rotated marker":
    let s = c(entmake(newAlignedDim(o(0, 0), o(30, 40), o(-4, 3))))
    check "(70 . 33)" in s
    check "AcDbRotatedDimension" notin s
    check "(50 . " notin s

  test "diameter: the two ends of a chord through the centre; radius: centre and arc point":
    let d = newDiameterDim(o(10, 0), 5.0, rad(0.0), text = "4-<>")
    check (d.defPoint, d.arcPoint) == (o(5, 0), o(15, 0))
    let s = c(entmake(d))
    check "(70 . 35)" in s and "AcDbDiametricDimension" in s and "(1 . \"4-<>\")" in s
    check "(40 . 0.0)" in s
    let r = newRadiusDim(o(0, 0), 8.0, toRadians(deg(90.0)))
    check r.defPoint == o(0, 0)
    check abs(r.arcPoint.y - 8.0) < 1e-9
    check "(70 . 36)" in c(entmake(r))

  test "a dimension that measures nothing is refused":
    expect AutoLispError: discard newLinearDim(o(0, 0), o(0, 10), o(0, 20))
    expect AutoLispError: discard newAlignedDim(o(1, 1), o(1, 1), o(0, 20))
    expect AutoLispError: discard newDiameterDim(o(0, 0), 0.0)

suite "DIMSTYLE":
  test "the record goes through append so its text style can be a handle":
    let d = newDimStyle("JIS", "JIS", 2.0, 3.5, 3.0, 1.0, 2.0, 7.0, 1.0, 2)
    let s = c(ensureDimStyle(d))
    check s.startsWith("(if (not (tblsearch \"DIMSTYLE\" \"JIS\")) (entmake (append '((0 . \"DIMSTYLE\")")
    check s.endsWith("(list (cons 340 (tblobjname \"STYLE\" \"JIS\"))))))")
    for want in ["(40 . 2.0)", "(140 . 3.5)", "(41 . 3.0)", "(77 . 1)", "(278 . 46)", "(271 . 2)"]:
      checkpoint want
      check want in s
    assertWellFormed(s)

  test "readback sees the quoted part of an append":
    var p: Program
    p.add ensureDimStyle(newDimStyle("D", "S", 1.0, 2.5, 2.5, 1.0, 2.0, 7.0, 1.0, 2))
    let rs = records(p)
    check rs.len == 1
    check rs[0].str(gcType) == "DIMSTYLE"
    check rs[0].num(140) == 2.5

  test "a sheet brings the JIS dimension style at its scale, after the text style":
    let rs = built(spec("", sheet = """{"size": "A3", "scale": "1:2"}"""))
    var kinds: seq[string]
    for r in rs: kinds.add r.str(gcType)
    check kinds.find("STYLE") < kinds.find("DIMSTYLE")
    check rs.find("DIMSTYLE")[0].num(40) == 2.0

suite "HATCH":
  test "one closed polyline path per boundary, then the ANSI31 line family":
    let h = newHatch([@[pt(0.0, 0.0), pt(10.0, 0.0), pt(10.0, 10.0)]], scale = 2.0,
                     props = onLayer("THIN"))
    let s = c(entmake(h))
    for want in ["(2 . \"ANSI31\")", "(70 . 0)", "(91 . 1)", "(92 . 3)", "(73 . 1)", "(93 . 3)",
                 "(10 10.0 10.0)", "(97 . 0)", "(76 . 1)", "(41 . 2.0)", "(78 . 1)", "(98 . 0)"]:
      checkpoint want
      check want in s
    let r = records(Program(stmts: @[entmake(h)]))[0]
    check abs(r.num(gcLineAngle) - PI / 4) < 1e-12
    check abs(r.num(gcLineOffsetX) + 3.175 * 2 * sin(PI / 4)) < 1e-12
    check abs(r.num(gcLineOffsetY) - 3.175 * 2 * cos(PI / 4)) < 1e-12

  test "islands are plain polyline paths":
    let h = newHatch([@[pt(0.0, 0.0), pt(10.0, 0.0), pt(10.0, 10.0), pt(0.0, 10.0)],
                      @[pt(4.0, 4.0), pt(6.0, 4.0), pt(6.0, 6.0)]])
    let s = c(entmake(h))
    check "(91 . 2)" in s and "(92 . 2)" in s

  test "a boundary must enclose an area":
    expect AutoLispError: discard newHatch([@[pt(0.0, 0.0), pt(1.0, 1.0), pt(2.0, 2.0)]])
    expect AutoLispError: discard newHatch([@[pt(0.0, 0.0), pt(1.0, 1.0)]])
    expect AutoLispError: discard newHatch(newSeq[seq[Point2d]]())

suite "block definitions":
  test "BLOCK, the entities, ENDBLK, only if the drawing lacks the block":
    var body: Program
    body.draw newCircle(o(0, 0), 4.5, onLayer("OUTLINE"))
    golden c(ensureBlock("HOLE", o(0, 0), body)),
      "(if (not (tblsearch \"BLOCK\" \"HOLE\")) (progn " &
      "(entmake '((0 . \"BLOCK\") (2 . \"HOLE\") (70 . 0) (10 0.0 0.0 0.0))) " &
      "(entmake '((0 . \"CIRCLE\") (8 . \"OUTLINE\") (10 0.0 0.0 0.0) (40 . 4.5))) " &
      "(entmake '((0 . \"ENDBLK\")))))"
    expect AutoLispError: discard ensureBlock("A/B", o(0, 0), body)
    expect AutoLispError: discard ensureBlock("EMPTY", o(0, 0), Program())

  test "a spec's blocks are defined before the entities that insert them":
    let rs = built(spec("""{"type": "insert", "block": "B", "at": [10, 0]}""",
      blocks = """[{"name": "B", "entities": [{"type": "circle", "center": [0, 0], "radius": 1}]}]"""))
    var kinds: seq[string]
    for r in rs: kinds.add r.str(gcType)
    check kinds == @["BLOCK", "CIRCLE", "ENDBLK", "INSERT"]

suite "0.6 spec":
  test "on a sheet, dimensions use the JIS style and hatches the scale factor":
    let rs = built(spec("""
      {"type": "dim-linear", "layer": "THIN", "from": [0, 0], "to": [20, 0], "at": [10, 10],
       "direction": "horizontal"},
      {"type": "dim-diameter", "layer": "THIN", "center": [0, 0], "radius": 5},
      {"type": "hatch", "layer": "THIN", "boundaries": [[[0, 0], [5, 0], [5, 5]]]}""",
      sheet = """{"size": "A3", "scale": "1:2"}"""))
    for d in rs.find("DIMENSION"): check d.str(gcDimStyleName) == "JIS"
    check rs.find("HATCH")[0].num(gcPatternScale) == 2.0

  test "without a sheet, a dimension names no style and a hatch has scale 1":
    let rs = built(spec("""
      {"type": "dim-radius", "center": [0, 0], "radius": 5},
      {"type": "hatch", "boundaries": [[[0, 0], [5, 0], [5, 5]]], "scale": 0.5}"""))
    check rs.find("DIMENSION")[0].get(gcDimStyleName).isNil
    check rs.find("HATCH")[0].num(gcPatternScale) == 0.5

  test "vertical dim-linear measures along Y":
    let d = built(spec("""{"type": "dim-linear", "from": [0, 0], "to": [5, 30], "at": [-10, 0],
                           "direction": "vertical"}"""))[0]
    check abs(d.num(gcRotation) - PI / 2) < 1e-12

  test "errors":
    let cases = @[
      (spec("""{"type": "dim-linear", "from": [0, 0], "to": [0, 10], "at": [5, 5],
                "direction": "horizontal"}"""), @{"entities[0].to": "geom.degenerate"}),
      (spec("""{"type": "dim-linear", "from": [0, 0], "to": [10, 0], "at": [5, 5]}"""),
       @{"entities[0].direction": "schema.required"}),
      (spec("""{"type": "dim-linear", "from": [0, 0], "to": [10, 0], "at": [5, 5],
                "direction": "horizantal"}"""), @{"entities[0].direction": "schema.enum"}),
      (spec("""{"type": "dim-diameter", "center": [0, 0], "radius": -1}"""),
       @{"entities[0].radius": "value.not_positive"}),
      (spec("""{"type": "hatch", "boundaries": [[[0, 0], [1, 1]]]}"""),
       @{"entities[0].boundaries[0]": "geom.too_few_vertices"}),
      (spec("""{"type": "hatch", "boundaries": [[[0, 0], [1, 1], [2, 2]]]}"""),
       @{"entities[0].boundaries[0]": "geom.degenerate"}),
      (spec("""{"type": "hatch", "boundaries": []}"""), @{"entities[0].boundaries": "schema.type"}),
      (spec("""{"type": "hatch", "boundaries": [[[0, 0], [1, 0, 0], [1, 1]]]}"""),
       @{"entities[0].boundaries[0][1]": "schema.type"}),
      (spec("", blocks = """[{"name": "B", "entities": [
          {"type": "dim-radius", "center": [0, 0], "radius": 1}]}]"""),
       @{"blocks[0].entities[0].type": "block.unsupported_entity"}),
      (spec("", blocks = """[{"name": "B", "entities": []}]"""),
       @{"blocks[0].entities": "schema.required"}),
      (spec("", blocks = """[{"name": "B", "entities": [{"type": "point", "at": [0, 0]}]},
                             {"name": "B", "entities": [{"type": "point", "at": [0, 0]}]}]"""),
       @{"blocks[1].name": "ref.duplicate_block"}),
      (spec("", blocks = """[{"nmae": "B", "entities": [{"type": "point", "at": [0, 0]}]}]"""),
       @{"blocks[0].nmae": "schema.unknown_field", "blocks[0].name": "schema.required"})]
    for (s, expected) in cases:
      checkpoint s
      check diagnose(s).codes(sevError) == expected

  test "warnings: an undefined block, and dimensions or hatching off the thin layer":
    let ds = diagnose(spec("""
      {"type": "insert", "layer": "OUTLINE", "block": "NOPE", "at": [0, 0]},
      {"type": "dim-radius", "layer": "OUTLINE", "center": [0, 0], "radius": 5},
      {"type": "hatch", "layer": "THIN", "boundaries": [[[0, 0], [5, 0], [5, 5]]]}""",
      sheet = """{"size": "A3"}"""))
    check ds.codes(sevError).len == 0
    check ds.codes(sevWarning) == @{"entities[0].block": "ref.unknown_block",
                                    "entities[1].layer": "jis.layer_use",
                                    "entities[1].center": "dim.unattached"}

suite "dimensions tied to geometry":
  proc lsp(s: string): string = render(buildSpec(parseJson(s)), rsCompact)
  proc links(s: string): seq[DimAttachment] = dimAttachments(parseJson(s))
  proc snaps(l: DimLink): (Snap, Snap) =
    case l
    of LinkPoints(a, b): (a, b)
    of LinkCurve, LinkAngle: raise newException(AssertionDefect, "expected the two extension line snaps")
  proc curvePick(l: DimLink): Point3d =
    case l
    of LinkCurve(p): p
    of LinkPoints, LinkAngle: raise newException(AssertionDefect, "expected a point on a curve")

  test "a dimension on drawn corners is kept and reassociated with endpoint snaps":
    let s = lsp(spec("""
      {"type": "polyline", "closed": true, "vertices": [[0, 0], [40, 0], [40, 20], [0, 20]]},
      {"type": "dim-linear", "from": [0, 0], "to": [40, 0], "at": [20, -10], "direction": "horizontal"}"""))
    check s.startsWith("(defun c:T (/ *error* ntaSaved ntaDim1)")
    check "(100 . \"AcDbRotatedDimension\"))) (setq ntaDim1 (entlast))" in s
    check "(command \"_.DIMREASSOCIATE\" ntaDim1 \"\" \"_end\" (trans '(0.0 0.0 0.0) 0 1) " &
          "\"_end\" (trans '(40.0 0.0 0.0) 0 1)) (while (> (getvar \"CMDACTIVE\") 0) (command \"\"))" in s
    for want in ["(setvar \"OSMODE\" 0)", "(command \"_.ZOOM\" \"_W\" ", "(command \"_.ZOOM\" \"_P\")",
                 "(foreach v ntaSaved (setvar (car v) (cdr v))) (princ))"]:
      checkpoint want
      check want in s
    assertWellFormed(s)

  test "a centre is snapped with _cen, picked on the circle":
    let a = links(spec("""
      {"type": "circle", "center": [10, 0], "radius": 4},
      {"type": "line", "from": [0, -5], "to": [0, 5]},
      {"type": "dim-linear", "from": [0, 5], "to": [10, 0], "at": [5, 15], "direction": "horizontal"}"""))
    check a.len == 1 and a[0].index == 2
    let (e1, e2) = a[0].link.get.snaps
    check e1 == Snap(mode: snapEnd, pick: o(0, 5))
    check e2.mode == snapCen
    check abs(distance(e2.pick, o(10, 0)) - 4) < 1e-9

  test "a diameter of a circle in a rotated, scaled insert picks it a quarter turn off the dimension":
    let a = links(spec("""
      {"type": "insert", "block": "H", "at": [100, 50], "scale": 2, "rotation": {"deg": 90}},
      {"type": "dim-diameter", "center": [100, 50], "radius": 6, "angle": {"deg": 45}}""",
      blocks = """[{"name": "H", "base": [1, 0], "entities": [{"type": "circle", "center": [1, 0], "radius": 3}]}]"""))
    let p = a[0].link.get.curvePick
    check abs(distance(p, o(100, 50)) - 6) < 1e-9
    check abs(arctan2(p.y - 50, p.x - 100) - degToRad(135.0)) < 1e-9

  test "a radius of an arc picks a point on the arc, not past its ends":
    let a = links(spec("""
      {"type": "arc", "center": [0, 0], "radius": 10, "start": {"deg": 0}, "end": {"deg": 60}},
      {"type": "dim-radius", "center": [0, 0], "radius": 10, "angle": {"deg": 30}},
      {"type": "dim-linear", "from": [10, 0], "to": [0, 0], "at": [5, -5], "direction": "horizontal"}"""))
    let p = a[0].link.get.curvePick
    let ang = radToDeg(arctan2(p.y, p.x))
    check ang > 0.0 and ang < 60.0 and abs(ang - 30.0) > 1.0
    check a[1].link.get.snaps[0].mode == snapEnd
    check a[1].link.get.snaps[1].mode == snapCen

  test "a dimension with nothing drawn under it warns and stays out of the pass":
    let s = spec("""
      {"type": "line", "from": [0, 0], "to": [10, 0]},
      {"type": "dim-linear", "from": [0, 0], "to": [9, 0], "at": [5, 5], "direction": "horizontal"},
      {"type": "dim-radius", "center": [0, 0], "radius": 10},
      {"type": "circle", "center": [0, 0], "radius": 5},
      {"type": "dim-diameter", "center": [0, 0], "radius": 5}""")
    check diagnose(s).codes(sevWarning) == @{"entities[1].to": "dim.unattached",
                                             "entities[2].center": "dim.unattached"}
    let text = lsp(s)
    check text.startsWith("(defun c:T (/ *error* ntaSaved ntaDim1)")
    check text.count("_.DIMREASSOCIATE") == 1
    check text.count("(entlast)") == 1

  test "no dimension to tie, no pass and no locals":
    let text = lsp(spec("""{"type": "dim-radius", "center": [0, 0], "radius": 10}"""))
    check text.startsWith("(defun c:T ()")
    check "command" notin text

suite "0.6 preview":
  proc svg(s: string): XmlNode = parseXml(previewSvg(buildSpec(parseJson(s))))
  proc all(x: XmlNode, tag: string, acc: var seq[XmlNode]) =
    for ch in x:
      if ch.kind == xnElement:
        if ch.tag == tag: acc.add ch
        all(ch, tag, acc)
  proc texts(x: XmlNode): seq[string] =
    var ts: seq[XmlNode]
    all(x, "text", ts)
    for t in ts: result.add t.innerText

  test "dimensions show their measured value, sign and override":
    let x = svg(spec("""
      {"type": "dim-linear", "from": [0, 0], "to": [40, 0], "at": [20, 10], "direction": "horizontal"},
      {"type": "dim-linear", "from": [0, 0], "to": [0, 12.5], "at": [-10, 0], "direction": "vertical",
       "text": "%%c<>"},
      {"type": "dim-diameter", "center": [0, 0], "radius": 5.5, "text": "6-<>"},
      {"type": "dim-radius", "center": [0, 0], "radius": 3}""", sheet = """{"size": "A3"}"""))
    let ts = texts(x)
    for want in ["40", "⌀12.5", "6-⌀11", "R3"]:
      checkpoint want
      check want in ts

  test "a hatch fills its boundaries with a pattern, islands even-odd":
    let x = svg(spec("""{"type": "hatch", "boundaries": [[[0, 0], [10, 0], [10, 10], [0, 10]],
                                                          [[4, 4], [6, 4], [6, 6]]]}"""))
    var ps, pats: seq[XmlNode]
    all(x, "path", ps)
    all(x, "pattern", pats)
    check pats.len == 1
    check ps[0].attr("fill") == "url(#hatch0)"
    check ps[0].attr("fill-rule") == "evenodd"
    check ps[0].attr("d").count('M') == 2

  test "an INSERT of a defined block draws its contents, placed and on its layer":
    let x = svg(spec("""{"type": "insert", "layer": "OUTLINE", "block": "B", "at": [100, 50],
                         "rotation": {"deg": 90}, "scale": 2}""",
      sheet = """{"size": "A3"}""",
      blocks = """[{"name": "B", "base": [1, 0], "entities": [{"type": "circle", "center": [1, 0], "radius": 3}]}]"""))
    var gs, cs: seq[XmlNode]
    all(x, "g", gs)
    var g: XmlNode
    for each in gs:
      if each.attr("data-block") == "B": g = each
    check g.attr("transform") == "translate(100 -50) rotate(-90) scale(2) translate(-1 0)"
    all(g, "circle", cs)
    check cs.len == 1
    check cs[0].attr("data-layer") == "OUTLINE"
