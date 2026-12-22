import std/[json, options, strutils, unittest]
import autolisp
import autolisp/readback
import ./tsexpcheck

proc diagnose(spec: string): seq[Diagnostic] = validateSpec(parseJson(spec))

proc codes(ds: seq[Diagnostic], sev: Severity): seq[(string, string)] =
  for d in ds:
    if d.severity == sev: result.add (d.path, $d.code)

proc sheetSpec(sheet: string, entities = "", layers = "[]"): string =
  """{"specVersion": 1, "command": "T", "sheet": """ & sheet & """, "layers": """ & layers &
    """, "entities": [""" & entities & "]}"

proc built(spec: string): seq[Record] = records(buildSpec(parseJson(spec)))

proc find(rs: seq[Record], kind: string, layer = ""): seq[Record] =
  for r in rs:
    if r.str(gcType) == kind and (layer.len == 0 or r.str(gcLayer) == layer): result.add r

suite "JIS data":
  test "scales parse as drawn:actual and turn into a model-per-paper factor":
    check parseScale("1:2").get.factor == 2.0
    check parseScale("5:1").get.factor == 0.2
    check parseScale("1:1").get.factor == 1.0
    for bad in ["1:0", "2:3", "1-2", "a:1", "1:2:3", ""]:
      checkpoint bad
      check parseScale(bad).isNone

  test "A3 landscape is 420 x 297 with a 10 mm border; A1 has 20 mm":
    let a3 = newSheet(A3)
    check paperSize(a3) == (420.0, 297.0)
    check interior(a3) == (pt(-200.0, -138.5), pt(200.0, 138.5))
    check paperSize(newSheet(A4, orientation = portrait)) == (210.0, 297.0)
    check borderMargin[A1] == 20.0

  test "the JIS lettering heights":
    check isJisTextHeight(3.5)
    check not isJisTextHeight(3.0)

suite "table records":
  test "LTYPE carries its markers, element count and pattern length":
    let dxf = toDxf(newLinetype("X", "x", [3.0, -0.75, 0.0, -0.75]))
    golden render(toLisp(dxf), rsCompact),
      "((0 . \"LTYPE\") (100 . \"AcDbSymbolTableRecord\") (100 . \"AcDbLinetypeTableRecord\") " &
      "(2 . \"X\") (70 . 0) (3 . \"x\") (72 . 65) (73 . 4) (40 . 4.5) (49 . 3.0) (74 . 0) " &
      "(49 . -0.75) (74 . 0) (49 . 0.0) (74 . 0) (49 . -0.75) (74 . 0))"

  test "STYLE names its font file and big font":
    let s = render(toLisp(toDxf(newTextStyle("JIS", "msgothic.ttc"))), rsCompact)
    check "(100 . \"AcDbTextStyleTableRecord\")" in s
    check "(3 . \"msgothic.ttc\")" in s
    check "(4 . \"\")" in s
    check "-3" notin s

  test "the JIS style names MS Gothic in its ACAD xdata, after the font file":
    let s = render(toLisp(toDxf(newTextStyle(styleName, styleFont, typeface = styleTypeface,
                                             typefaceFlags = styleTypefaceFlags))), rsCompact)
    check s.endsWith("(3 . \"msgothic.ttc\") (4 . \"\") " &
                     "(-3 (\"ACAD\" (1000 . \"MS Gothic\") (1071 . 32817))))")

  test "a layer lineweight is written only when given":
    check "370" notin render(toLisp(toDxf(newLayer("A"))), rsCompact)
    check "(370 . 50)" in render(toLisp(toDxf(newLayer("A", lineweight = some(50)))), rsCompact)

  test "a text style is written only when given":
    check "(7 . " notin $entmake(newText("a", pt(0.0, 0.0, 0.0), 1.0))
    check "(7 . \"JIS\")" in $entmake(newText("a", pt(0.0, 0.0, 0.0), 1.0, style = "JIS"))
    expect AutoLispError: discard newText("a", pt(0.0, 0.0, 0.0), 1.0, style = "a/b")

suite "a sheet in a spec":
  test "it brings the linetypes, the style and the standard layers with lineweights":
    let rs = built(sheetSpec("""{"size": "A3"}"""))
    var ltypes, layers: seq[string]
    for r in rs.find("LTYPE"): ltypes.add r.str(gcName)
    check ltypes == @["JIS_HIDDEN", "JIS_CENTER", "JIS_PHANTOM"]
    check rs.find("STYLE").len == 1
    for r in rs.find("LAYER"): layers.add r.str(gcName) & "/" & $int(r.num(gcLineweight))
    check layers == @["OUTLINE/50", "THIN/25", "HIDDEN/25", "CENTER/25", "PHANTOM/25",
                      "FRAME/50", "TITLE/25"]

  test "at 1:2 the sheet is drawn twice its paper size around the centre":
    let rs = built(sheetSpec("""{"size": "A3", "scale": "1:2", "center": [100, 50]}"""))
    let border = rs.find("LWPOLYLINE", "FRAME")[0].points(gcPoint)
    check border == @[(100.0 - 400.0, 50.0 - 277.0), (500.0, -227.0), (500.0, 327.0), (-300.0, 327.0)]
    let edge = rs.find("LWPOLYLINE", "TITLE")[0].points(gcPoint)
    check edge[0] == (100.0 - 420.0, 50.0 - 297.0)

  test "LTSCALE follows the scale":
    check "(setvar \"LTSCALE\" 2.0)" in render(buildSpec(parseJson(sheetSpec("""{"size": "A4", "scale": "1:2"}"""))))

  test "the title block shows the scale and the given entries; empty ones are left out":
    let rs = built(sheetSpec("""{"size": "A3", "scale": "1:5", "title": {"name": "軸", "material": "S45C"}}"""))
    var texts: seq[string]
    for r in rs.find("TEXT", "TITLE"):
      texts.add r.str(gcText)
      check r.str(gcStyle) == "JIS"
    for want in ["軸", "S45C", "1:5", "第三角法", "図名", "図番"]:
      checkpoint want
      check want in texts
    check "" notin texts

  test "text on a sheet defaults to the JIS style":
    let rs = built(sheetSpec("""{"size": "A3"}""",
      """{"type": "text", "layer": "THIN", "text": "a", "at": [0, 0], "height": 3.5}"""))
    check rs.find("TEXT", "THIN")[0].str(gcStyle) == "JIS"

  test "standard layers need no declaration on a sheet":
    check diagnose(sheetSpec("""{"size": "A3"}""",
      """{"type": "line", "layer": "CENTER", "from": [0, 0], "to": [1, 0]}""")).len == 0

suite "sheet validation":
  test "errors":
    let cases = @[
      (sheetSpec("""{"size": "B4"}"""), @{"sheet.size": "schema.enum"}),
      (sheetSpec("""{}"""), @{"sheet.size": "schema.required"}),
      (sheetSpec("""{"size": "A3", "scale": "1:0"}"""), @{"sheet.scale": "value.scale"}),
      (sheetSpec("""{"size": "A3", "scale": 2}"""), @{"sheet.scale": "schema.type"}),
      (sheetSpec("""{"size": "A3", "title": {"nmae": "x"}}"""), @{"sheet.title.nmae": "schema.unknown_field"}),
      (sheetSpec("""{"size": "A3"}""", layers = """[{"name": "OUTLINE"}]"""),
       @{"layers[0].name": "ref.duplicate_layer"})]
    for (spec, expected) in cases:
      checkpoint spec
      check diagnose(spec).codes(sevError) == expected

  test "warnings say what JIS expects":
    let ds = diagnose(sheetSpec("""{"size": "A3", "scale": "1:3"}""", """
      {"type": "text", "layer": "THIN", "text": "a", "at": [0, 0], "height": 4},
      {"type": "circle", "center": [0, 0], "radius": 1},
      {"type": "line", "layer": "OUTLINE", "from": [0, 0], "to": [5000, 0]}"""))
    check ds.codes(sevError).len == 0
    check ds.codes(sevWarning) == @{"sheet.scale": "jis.scale_not_recommended",
      "entities[0].height": "jis.text_height", "entities[1]": "jis.no_layer",
      "entities[2]": "jis.outside_frame"}

  test "the text height hint names the nearest JIS height at the drawing's scale":
    let ds = diagnose(sheetSpec("""{"size": "A3", "scale": "1:2"}""",
      """{"type": "text", "layer": "THIN", "text": "a", "at": [0, 0], "height": 6.6}"""))
    check ds[0].hint.startsWith("use 7.0 (3.5 mm on paper at 1:2)")

  test "a spec without a sheet gets no JIS warnings":
    check diagnose("""{"specVersion": 1, "command": "T", "entities": [
      {"type": "text", "text": "a", "at": [0, 0], "height": 4}]}""").len == 0
