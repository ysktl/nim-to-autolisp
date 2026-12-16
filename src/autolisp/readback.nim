## Reads a finished `Program` back as the entity records it will `entmake`.
## The SVG preview and the evaluation checks both start here, so they judge
## what the `.lsp` actually draws, not what the spec meant to draw.

import ./[sexp, program]

type
  Record* = seq[(int, LispNode)]     ## one entmake list: group code → value node
  Pt* = (float, float)

proc entmakeList(n: LispNode): LispNode =
  ## The quoted alist of `(entmake '(...))`, or of `(entmake (append '(...) ...))`,
  ## whose evaluated tail (a DIMSTYLE's text style handle) is left out. Else nil.
  if n.items.len != 2 or not isSym(n.items[0], "entmake"): return nil
  var arg = n.items[1]
  if arg.kind == lkList and arg.items.len >= 2 and isSym(arg.items[0], "append"):
    arg = arg.items[1]
  if arg.kind == lkQuote and arg.quoted.kind == lkList: arg.quoted else: nil

proc collect(n: LispNode, acc: var seq[Record]) =
  if n.isNil: return
  case n.kind
  of lkList:
    let alist = entmakeList(n)
    if not alist.isNil:
      var r: Record
      for it in alist.items:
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
  ## Every quoted alist under an `entmake` call, in program order: table
  ## records and BLOCK ... ENDBLK included.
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
