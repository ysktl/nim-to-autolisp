## Points, and angles that cannot be confused with each other.

import std/math

type
  Point2d* = object
    x*, y*: float
  Point3d* = object
    x*, y*, z*: float
  Radians* = distinct float
  Degrees* = distinct float

proc pt*(x, y: float): Point2d = Point2d(x: x, y: y)
proc pt*(x, y, z: float): Point3d = Point3d(x: x, y: y, z: z)

proc to3d*(p: Point2d, z = 0.0): Point3d = pt(p.x, p.y, z)
proc to2d*(p: Point3d): Point2d = pt(p.x, p.y)

proc `+`*(a, b: Point3d): Point3d = pt(a.x + b.x, a.y + b.y, a.z + b.z)
proc `-`*(a, b: Point3d): Point3d = pt(a.x - b.x, a.y - b.y, a.z - b.z)
proc `*`*(a: Point3d, k: float): Point3d = pt(a.x * k, a.y * k, a.z * k)
proc distance*(a, b: Point3d): float =
  let d = b - a
  sqrt(d.x * d.x + d.y * d.y + d.z * d.z)

proc rad*(x: float): Radians = Radians(x)
proc deg*(x: float): Degrees = Degrees(x)
proc toRadians*(d: Degrees): Radians = Radians(float(d) * PI / 180.0)
proc toDegrees*(r: Radians): Degrees = Degrees(float(r) * 180.0 / PI)

proc `==`*(a, b: Radians): bool {.borrow.}
proc `==`*(a, b: Degrees): bool {.borrow.}
proc `$`*(r: Radians): string = $float(r) & " rad"
proc `$`*(d: Degrees): string = $float(d) & " deg"

proc polar*(origin: Point3d, angle: Radians, dist: float): Point3d =
  ## The point `dist` away from `origin` at `angle`, in the XY plane (AutoLISP `polar`).
  pt(origin.x + dist * cos(float(angle)), origin.y + dist * sin(float(angle)), origin.z)
