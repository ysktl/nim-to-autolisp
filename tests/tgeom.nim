import std/[unittest, math]
import autolisp

suite "angles":
  test "degrees and radians convert both ways":
    check abs(float(toRadians(deg(90.0))) - PI / 2) < 1e-15
    check abs(float(toDegrees(rad(PI))) - 180.0) < 1e-12
    check float(toRadians(deg(0.0))) == 0.0

  test "Degrees cannot stand in for Radians":
    check not compiles(toDegrees(deg(1.0)))
    check not compiles(toRadians(rad(1.0)))
    check not compiles(rad(1.0) == deg(1.0))
    check compiles(rad(1.0) == rad(1.0))
    check not compiles(float(1.0) + rad(1.0))

suite "points":
  test "construction and arithmetic":
    check pt(1.0, 2.0, 3.0) + pt(1.0, 1.0, 1.0) == pt(2.0, 3.0, 4.0)
    check pt(3.0, 4.0, 0.0) - pt(0.0, 0.0, 0.0) == pt(3.0, 4.0, 0.0)
    check distance(pt(0.0, 0.0, 0.0), pt(3.0, 4.0, 0.0)) == 5.0
    check pt(1.0, 2.0).to3d == pt(1.0, 2.0, 0.0)
    check pt(1.0, 2.0, 9.0).to2d == pt(1.0, 2.0)

  test "polar goes counter-clockwise from +X in radians":
    let p = polar(pt(1.0, 1.0, 5.0), toRadians(deg(90.0)), 2.0)
    check abs(p.x - 1.0) < 1e-12
    check abs(p.y - 3.0) < 1e-12
    check p.z == 5.0
