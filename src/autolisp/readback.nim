## Reads a finished `Program` back as the entity records it will `entmake`.
## The SVG preview and the evaluation checks both start here, so they judge
## what the `.lsp` actually draws, not what the spec meant to draw.

import ./[sexp, program]

type
  Record* = seq[(int, LispNode)]     ## one entmake list: group code → value node
  Pt* = (float, float)

proc collect(n: LispNode, acc: var seq[Record]) =
  if n.isNil: return
  case n.kind
  of lkList:
    if n.items.len == 2 and isSym(n.items[0], "entmake") and n.items[1].kind == lkQuote and
       n.items[1].quoted.kind == lkList:
      var r: Record
      for it in n.items[1].quoted.items:
        if it.kind == lkDotted and it.car.kind == lkInt:
          r.add (int(it.car.intVal), it.cdr)
        elif it.kind == lkList and it.items.len > 0 and it.items[0].kind == lkInt:
          r.add (int(it.items[0].intVal), it)
      acc.add r
    else:
      for c in n.items: collect(c, acc)
  of lkQuote: collect(n.quoted, acc)
  else: discard

proc records*(p: Program): seq[Record] =
  ## Every quoted alist under an `entmake` call, in program order, LAYER
  ## records included.
  for st in p.stmts: collect(st, result)

proc get*(r: Record, code: int): LispNode =
  for (c, v) in r:
    if c == code: return v
  nil

proc toFloat(n: LispNode): float =
  case n.kind
  of lkReal: n.realVal
  of lkInt: float(n.intVal)
  else: 0.0

proc str*(r: Record, code: int, default = ""): string =
  let n = r.get(code)
  if n.isNil or n.kind != lkStr: default else: n.strVal

proc num*(r: Record, code: int, default = 0.0): float =
  let n = r.get(code)
  if n.isNil: default else: toFloat(n)

proc points*(r: Record, code: int): seq[Pt] =
  ## Every point under `code`, as (x, y); z is dropped.
  for (c, v) in r:
    if c == code and v.kind == lkList and v.items.len >= 3:
      result.add (toFloat(v.items[1]), toFloat(v.items[2]))

proc point*(r: Record, code: int): Pt =
  let ps = r.points(code)
  if ps.len > 0: ps[0] else: (0.0, 0.0)
