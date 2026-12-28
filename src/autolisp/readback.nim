## Reads a finished `Program` back as the entity records it will `entmake`.
## The SVG preview and the evaluation checks both start here, so they judge
## what the `.lsp` actually draws, not what the spec meant to draw.

import std/options
import ./[sexp, program, dxf]

type
  Record* = seq[(int, LispNode)]     ## one entmake list: group code → value node
  Pt* = (float, float)

proc entmakeAlist(form: seq[LispNode]): Option[seq[LispNode]] =
  ## The entries of the quoted alist of `(entmake '(...))`, or of
  ## `(entmake (append '(...) ...))`, whose evaluated tail (a DIMSTYLE's text
  ## style handle) is left out. None for any other form.
  if form.len != 2 or not isSym(form[0], "entmake"): return
  var arg = form[1]
  case form[1]
  of LispList(xs):
    if xs.len >= 2 and isSym(xs[0], "append"): arg = xs[1]
  else: discard
  case arg
  of LispQuote(q):
    case q
    of LispList(entries): some(entries)
    else: none(seq[LispNode])
  else: none(seq[LispNode])

proc groupCode(n: LispNode): Option[int] =
  case n
  of LispInt(i): some(int(i))
  else: none(int)

proc entry(it: LispNode): Option[(int, LispNode)] =
  ## `(code . value)` or a point `(code x y z)`, as group code → value node.
  case it
  of LispDotted(car, cdr):
    let code = groupCode(car)
    if code.isSome: return some((code.get, cdr))
  of LispList(xs):
    if xs.len > 0:
      let code = groupCode(xs[0])
      if code.isSome: return some((code.get, it))
  else: discard

proc collect(n: LispNode, acc: var seq[Record]) =
  if n.isNil: return
  case n
  of LispList(items):
    let alist = entmakeAlist(items)
    if alist.isSome:
      var r: Record
      for it in alist.get:
        let e = entry(it)
        if e.isSome: r.add e.get
      acc.add r
    else:
      for c in items: collect(c, acc)
  of LispQuote(q): collect(q, acc)
  else: discard

proc records*(p: Program): seq[Record] =
  ## Every quoted alist under an `entmake` call, in program order: table
  ## records and BLOCK ... ENDBLK included.
  for st in p.stmts: collect(st, result)

proc get*(r: Record, code: int): LispNode =
  for (c, v) in r:
    if c == code: return v
  nil

proc toFloat(n: LispNode): float =
  case n
  of LispReal(f): f
  of LispInt(i): float(i)
  else: 0.0

proc str*(r: Record, code: int, default = ""): string =
  let n = r.get(code)
  if n.isNil: return default
  case n
  of LispStr(v): v
  else: default

proc num*(r: Record, code: int, default = 0.0): float =
  let n = r.get(code)
  if n.isNil: default else: toFloat(n)

proc points*(r: Record, code: int): seq[Pt] =
  ## Every point under `code`, as (x, y); z is dropped.
  for (c, v) in r:
    if c == code:
      case v
      of LispList(xs):
        if xs.len >= 3: result.add (toFloat(xs[1]), toFloat(xs[2]))
      else: discard

proc point*(r: Record, code: int): Pt =
  let ps = r.points(code)
  if ps.len > 0: ps[0] else: (0.0, 0.0)

proc override*(r: Record, code: int): float =
  ## A DIMENSION's DIMSTYLE override `code` from its ACAD DSTYLE xdata, or NaN:
  ## (-3 ("ACAD" (1000 . "DSTYLE") (1002 . "{") (1070 . code) (1040 . value) ... (1002 . "}"))).
  result = NaN
  let x = r.get(gcXdata)
  if x.isNil: return
  var values: seq[LispNode]          # the xdata values after "{", in order
  case x
  of LispList(outer):
    if outer.len < 2: return
    case outer[1]
    of LispList(app):
      var open = false
      for it in app:
        case it
        of LispDotted(_, cdr):
          case cdr
          of LispStr(t):
            if t == "{": open = true
            elif t == "}": open = false
          else:
            if open: values.add cdr
        else: discard
    else: discard
  else: discard
  proc number(n: LispNode): float =
    case n
    of LispInt(i): float(i)
    of LispReal(f): f
    else: NaN
  var i = 0
  while i + 1 < values.len:
    if number(values[i]) == float(code): return number(values[i + 1])
    i += 2
