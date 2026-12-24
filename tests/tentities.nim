import std/[unittest, options, strutils, sequtils]
import autolisp
import ./tsexpcheck

proc c(n: LispNode): string = render(n, rsCompact)

proc codes(pairs: seq[DxfPair]): seq[int] =
  for p in pairs: result.add p.code

suite "entmake output":
  test "LINE":
    golden c(entmake(newLine(pt(0.0, 0.0, 0.0), pt(10.0, 5.0, 0.0), onLayer("A-WALL")))),
      "(entmake '((0 . \"LINE\") (8 . \"A-WALL\") (10 0.0 0.0 0.0) (11 10.0 5.0 0.0)))"

  test "CIRCLE with every common property":
    let props = CommonProps(layer: "L", color: some(1), linetype: some("DASHED"), lineweight: some(30))
    golden c(entmake(newCircle(pt(1.0, 2.0, 0.0), 3.0, props))),
      "(entmake '((0 . \"CIRCLE\") (8 . \"L\") (6 . \"DASHED\") (62 . 1) (370 . 30) (10 1.0 2.0 0.0) (40 . 3.0)))"

  test "ARC angles are radians":
    let a = newArc(pt(0.0, 0.0, 0.0), 900.0, rad(0.0), toRadians(deg(90.0)))
    golden c(entmake(a)),
      "(entmake '((0 . \"ARC\") (10 0.0 0.0 0.0) (40 . 900.0) (50 . 0.0) (51 . 1.5707963267948966)))"

  test "LWPOLYLINE carries its two markers, the count, the flag, and 2D vertices":
    let p = newPolyline([pt(0.0, 0.0), pt(100.0, 0.0), pt(100.0, 50.0)], closed = true, onLayer("W"))
    golden c(entmake(p)),
      "(entmake '((0 . \"LWPOLYLINE\") (100 . \"AcDbEntity\") (8 . \"W\") (100 . \"AcDbPolyline\") " &
      "(90 . 3) (70 . 1) (10 0.0 0.0) (10 100.0 0.0) (10 100.0 50.0)))"
    check c(entmake(newPolyline([pt(0.0, 0.0), pt(1.0, 1.0)]))).contains("(70 . 0)")

  test "TEXT: rotation is radians, Japanese text is untouched":
    let t = newText("寸法 6000", pt(1.0, 2.0, 0.0), 250.0, toRadians(deg(90.0)), onLayer("T"))
    let text = c(entmake(t))
    golden text,
      "(entmake '((0 . \"TEXT\") (8 . \"T\") (10 1.0 2.0 0.0) (40 . 250.0) (1 . \"寸法 6000\") (50 . 1.5707963267948966)))"
    check text.contains("\xE5\xAF\xB8\xE6\xB3\x95")

  test "MTEXT carries AcDbEntity and AcDbMText":
    let t = newMText("line1\\Pline2", pt(0.0, 0.0, 0.0), 200.0, width = 1000.0, attachment = matMiddleCenter)
    golden c(entmake(t)),
      "(entmake '((0 . \"MTEXT\") (100 . \"AcDbEntity\") (100 . \"AcDbMText\") (10 0.0 0.0 0.0) " &
      "(40 . 200.0) (41 . 1000.0) (71 . 5) (1 . \"line1\\\\Pline2\") (50 . 0.0)))"

  test "POINT and INSERT":
    golden c(entmake(newPoint(pt(1.0, 1.0, 0.0)))), "(entmake '((0 . \"POINT\") (10 1.0 1.0 0.0)))"
    golden c(entmake(newInsert("DOOR", pt(5.0, 0.0, 0.0), 2.0, rad(0.0)))),
      "(entmake '((0 . \"INSERT\") (2 . \"DOOR\") (10 5.0 0.0 0.0) (41 . 2.0) (42 . 2.0) (43 . 2.0) (50 . 0.0)))"

  test "LAYER carries the symbol-table markers":
    golden c(entmake(newLayer("A-WALL", color = 5))),
      "(entmake '((0 . \"LAYER\") (100 . \"AcDbSymbolTableRecord\") (100 . \"AcDbLayerTableRecord\") " &
      "(2 . \"A-WALL\") (70 . 0) (62 . 5) (6 . \"Continuous\")))"

  test "ensureLayer only creates a layer that is absent":
    golden c(ensureLayer(newLayer("X"))),
      "(if (not (tblsearch \"LAYER\" \"X\")) (entmake '((0 . \"LAYER\") (100 . \"AcDbSymbolTableRecord\") " &
      "(100 . \"AcDbLayerTableRecord\") (2 . \"X\") (70 . 0) (62 . 7) (6 . \"Continuous\"))))"

  test "an empty layer leaves the entity on the current layer":
    check not c(entmake(newPoint(pt(0.0, 0.0, 0.0)))).contains("(8 ")

suite "mandatory group codes live in the table":
  test "every entity starts with code 0":
    let o = pt(0.0, 0.0, 0.0)
    let all = [toDxf(newLine(o, pt(1.0, 0.0, 0.0))), toDxf(newCircle(o, 1.0)),
               toDxf(newArc(o, 1.0, rad(0.0), rad(1.0))),
               toDxf(newPolyline([pt(0.0, 0.0), pt(1.0, 1.0)])),
               toDxf(newText("t", o, 1.0)), toDxf(newMText("t", o, 1.0)),
               toDxf(newPoint(o)), toDxf(newInsert("B", o)), toDxf(newLayer("L"))]
    for pairs in all:
      check pairs[0].code == gcType
      check (case pairs[0].value
             of DxfStr: true
             else: false)

  test "LWPOLYLINE code order: 0, 100, 100, 90, 70, then one 10 per vertex":
    let pairs = toDxf(newPolyline([pt(0.0, 0.0), pt(1.0, 0.0), pt(1.0, 1.0)], true))
    check codes(pairs) == @[gcType, gcSubclass, gcSubclass, gcVertexCount, gcFlags, gcPoint, gcPoint, gcPoint]
    check pairs[3].toLisp.render == "(90 . 3)"
    check pairs[4].toLisp.render == "(70 . 1)"

  test "MTEXT and LAYER markers appear exactly twice":
    check codes(toDxf(newMText("x", pt(0.0, 0.0, 0.0), 1.0))).count(gcSubclass) == 2
    check codes(toDxf(newLayer("L"))).count(gcSubclass) == 2

suite "angle branding":
  test "Degrees where Radians is required does not compile":
    let o = pt(0.0, 0.0, 0.0)
    check not compiles(newArc(o, 1.0, deg(0.0), deg(90.0)))
    check not compiles(newText("t", o, 1.0, deg(90.0)))
    check not compiles(newInsert("B", o, 1.0, deg(45.0)))
    check compiles(newArc(o, 1.0, rad(0.0), rad(1.0)))
    check compiles(newArc(o, 1.0, toRadians(deg(0.0)), toRadians(deg(90.0))))

suite "constructors validate once, the rest trusts the type":
  let a = pt(0.0, 0.0, 0.0)
  let b = pt(1.0, 0.0, 0.0)
  test "circle and arc radius":
    for r in [0.0, -1.0, NaN]:
      expect AutoLispError: discard newCircle(a, r)
      expect AutoLispError: discard newArc(a, r, rad(0.0), rad(1.0))
  test "polyline needs two vertices":
    expect AutoLispError: discard newPolyline([pt(0.0, 0.0)])
    expect AutoLispError: discard newPolyline(newSeq[Point2d]())
  test "text height":
    expect AutoLispError: discard newText("t", a, 0.0)
    expect AutoLispError: discard newMText("t", a, -2.0)
  test "line with two equal points":
    expect AutoLispError: discard newLine(a, a)
    discard newLine(a, b)
  test "layer and block names AutoCAD rejects":
    expect AutoLispError: discard newLayer("")
    expect AutoLispError: discard newLayer("a/b")
    expect AutoLispError: discard newLine(a, b, onLayer("bad:name"))
    expect AutoLispError: discard newInsert("", a)
    expect AutoLispError: discard newLayer("L", color = 0)
  test "properties out of range":
    expect AutoLispError: discard newPoint(a, CommonProps(color: some(300)))
    expect AutoLispError: discard newPoint(a, CommonProps(lineweight: some(500)))
  test "a non-finite coordinate cannot reach the drawing":
    expect AutoLispError: discard entmake(newPoint(pt(NaN, 0.0, 0.0)))
