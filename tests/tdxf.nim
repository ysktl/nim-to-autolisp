import std/unittest
import autolisp
import ./tsexpcheck

proc c(p: DxfPair): string = render(toLisp(p), rsCompact)

suite "group-code constants":
  test "the named constants carry the DXF numbers":
    check [gcType, gcText, gcName, gcLinetype, gcStyle, gcLayer] == [0, 1, 2, 6, 7, 8]
    check [gcPoint, gcPoint2, gcRadius, gcTextHeight] == [10, 11, 40, 40]
    check [gcScaleX, gcScaleY, gcScaleZ, gcTextWidth] == [41, 42, 43, 41]
    check [gcRotation, gcStartAngle, gcEndAngle] == [50, 50, 51]
    check [gcColor, gcFlags, gcAttachment, gcVertexCount, gcSubclass, gcLineweight] ==
          [62, 70, 71, 90, 100, 370]

suite "pair rendering":
  test "scalars are dotted pairs":
    golden c(pair(gcType, "LINE")), "(0 . \"LINE\")"
    golden c(pair(gcColor, 3)), "(62 . 3)"
    golden c(pair(gcRadius, 5.0)), "(40 . 5.0)"

  test "points are flat lists, not dotted":
    golden c(pair(gcPoint, pt(1.0, 2.0, 0.0))), "(10 1.0 2.0 0.0)"
    golden c(pair(gcPoint, pt(1.0, 2.0))), "(10 1.0 2.0)"

  test "a whole-number real stays a real":
    golden c(pair(gcRadius, 5.0)), "(40 . 5.0)"
    golden c(pair(gcPoint, pt(0.0, 0.0, 0.0))), "(10 0.0 0.0 0.0)"

  test "only Radians converts to a DxfValue":
    golden c(pair(gcStartAngle, rad(1.5707963267948966))), "(50 . 1.5707963267948966)"
    check not compiles(pair(gcStartAngle, deg(90.0)))
    check not compiles(dxfValue(deg(90.0)))
    check compiles(dxfValue(toRadians(deg(90.0))))

  test "non-finite reals are refused at the boundary":
    expect AutoLispError: discard dxfValue(Inf)
    expect AutoLispError: discard dxfValue(pt(NaN, 0.0, 0.0))

  test "an out-of-range integer value raises when it becomes Lisp":
    expect AutoLispError: discard toLisp(pair(gcFlags, 3_000_000_000))

suite "extended data":
  test "xdata nests its pairs under the application name":
    golden c(xdata("ACAD", [pair(gcXdString, "MS Gothic"), pair(gcXdLong, 32817)])),
      "(-3 (\"ACAD\" (1000 . \"MS Gothic\") (1071 . 32817)))"
    expect AutoLispError: discard xdata("", [])
