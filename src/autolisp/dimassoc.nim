## Ties dimensions to the geometry they measure. `entmake` makes a true
## DIMENSION but cannot link it to geometry: AutoCAD keeps that link in an
## AcDbDimAssoc object that only its dimension commands create. So once
## everything is drawn, the command runs DIMREASSOCIATE on each dimension and
## answers its prompts with object snaps at points the caller already knows
## lie on drawn geometry.

import ./[sexp, forms, geom]

type
  SnapMode* = enum
    snapEnd = "_end"         ## a line or arc end, or a polyline vertex: picked at the point itself
    snapCen = "_cen"         ## the centre of a circle or arc: picked on the curve
    snapSkip = ""            ## leave this point as it is: Enter at its prompt
  Snap* = object
    mode*: SnapMode
    pick*: Point3d
  DimLink* = object
    ## What DIMREASSOCIATE asks for: the two extension line origins of a
    ## linear dimension, or the circle or arc of a diameter or radius one.
    case
    of LinkPoints: ext1*, ext2*: Snap
    of LinkCurve: onCurve*: Point3d   ## a point on the curve, clear of the dimension's own lines
    of LinkAngle: vertex*, side1*, side2*: Snap ## a 3-point angular dimension [to verify the prompts]

const
  savedVar = "ntaSaved"
  changedVars = ["CMDECHO", "OSMODE", "OSOPTIONS"]

proc dimVar*(i: int): string =
  ## The local that holds the `i`th dimension to associate, set from `(entlast)`.
  "ntaDim" & $i

proc associationLocals*(count: int): seq[string] =
  ## The locals `associationPass` needs for `count` dimensions.
  if count == 0: return
  result = @["*error*", savedVar]
  for i in 1 .. count: result.add dimVar(i)

proc ucsPoint(p: Point3d): LispNode =
  ## Command input is in the current UCS; the drawing's points are WCS.
  call("trans", quote(lst(real(p.x), real(p.y), real(p.z))), num(0), num(1))

proc finishCommand(): LispNode =
  ## If a snap found nothing the command is still waiting; Enter means <next>.
  whileLoop(call(">", call("getvar", str("CMDACTIVE")), num(0)), call("command", str("")))

proc restoreVars(): LispNode =
  foreachLoop("v", sym(savedVar), call("setvar", call("car", sym("v")), call("cdr", sym("v"))))

proc reassociate*(dim: string, link: DimLink): seq[LispNode] =
  ## `(command "_.DIMREASSOCIATE" dim "" ...)`, then Enter until it ends.
  var c = call("command", str("_.DIMREASSOCIATE"), sym(dim), str(""))
  proc answer(c: var LispNode, s: Snap) =
    c.add str($s.mode)
    if s.mode != snapSkip: c.add ucsPoint(s.pick)
  case link
  of LinkPoints(ext1, ext2):
    for s in [ext1, ext2]: c.answer(s)
  of LinkCurve(onCurve): c.add ucsPoint(onCurve)
  of LinkAngle(vertex, side1, side2):
    for s in [vertex, side1, side2]: c.answer(s)
  @[c, finishCommand()]

proc associationPass*(links: openArray[DimLink]): seq[LispNode] =
  ## The forms that tie dimension `dimVar(i + 1)` to `links[i]`. Object snaps
  ## only find what is on screen, so the view is zoomed to the picks and back;
  ## running snaps are off and hatches ignored meanwhile, and an `*error*`
  ## handler puts the system variables back if the command is cancelled.
  if links.len == 0: return
  var lo = pt(Inf, Inf, 0.0)
  var hi = pt(-Inf, -Inf, 0.0)
  proc grow(p: Point3d) =
    lo = pt(min(lo.x, p.x), min(lo.y, p.y), 0.0)
    hi = pt(max(hi.x, p.x), max(hi.y, p.y), 0.0)
  for l in links:
    case l
    of LinkPoints(e1, e2):
      for s in [e1, e2]:
        if s.mode != snapSkip: grow(s.pick)
    of LinkCurve(p): grow(p)
    of LinkAngle(v, a, b): (grow(v.pick); grow(a.pick); grow(b.pick))
  let pad = max(0.1 * max(hi.x - lo.x, hi.y - lo.y), 1.0)
  let margin = pt(pad, pad, 0.0)

  var saved = call("list")
  for v in changedVars: saved.add call("cons", str(v), call("getvar", str(v)))
  result.add defun("*error*", ["msg"], [],
    restoreVars(),
    ifx(call("not", call("wcmatch", call("strcase", sym("msg")), str("*CANCEL*,*QUIT*,*BREAK*"))),
        call("princ", call("strcat", str("\nError: "), sym("msg")))),
    call("princ"))
  result.add setq(savedVar, saved)
  result.add call("setvar", str("CMDECHO"), num(0))
  result.add call("setvar", str("OSMODE"), num(0))
  result.add call("setvar", str("OSOPTIONS"), call("logior", num(1), call("getvar", str("OSOPTIONS"))))
  result.add call("command", str("_.ZOOM"), str("_W"), ucsPoint(lo - margin), ucsPoint(hi + margin))
  for i, l in links: result.add reassociate(dimVar(i + 1), l)
  result.add call("command", str("_.ZOOM"), str("_P"))
  result.add restoreVars()
