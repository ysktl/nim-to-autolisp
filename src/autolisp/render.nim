## `LispNode` to text, compact (one line per form) and pretty (indented).

import std/[strutils, unicode]
import ./[errors, sexp]

type RenderStyle* = enum rsCompact, rsPretty

const prettyWidth* = 78

proc formatReal*(f: float): string =
  ## Shortest text that parses back to `f`, always with a decimal point and,
  ## when an exponent is needed, in the `1.0e-7` form AutoLISP reads.
  let s = $f
  let e = s.find({'e', 'E'})
  if e < 0:
    return if '.' in s: s else: s & ".0"
  var mantissa = s[0 ..< e]
  if '.' notin mantissa: mantissa.add ".0"
  var exp = s[e + 1 .. ^1]
  let negative = exp.startsWith("-")
  exp = exp.strip(chars = {'+', '-', '0'}, trailing = false)
  if exp.len == 0: exp = "0"
  mantissa & "e" & (if negative: "-" else: "") & exp

proc escapeString*(s: string): string =
  ## Only the bytes AutoLISP treats specially are touched; UTF-8 passes through.
  result = newStringOfCap(s.len + 2)
  for c in s:
    case c
    of '\\': result.add "\\\\"
    of '"': result.add "\\\""
    of '\n': result.add "\\n"
    of '\r': result.add "\\r"
    of '\t': result.add "\\t"
    of '\e': result.add "\\e"
    else: result.add c

proc checked(n: LispNode): LispNode =
  if n.isNil: raiseAutoLisp("cannot render a nil LispNode reference")
  n

proc inlineComment(text: string): string =
  ";| " & text.replace("|;", "| ;").replace('\n', ' ').replace('\r', ' ') & " |;"

proc addCompact(s: var string, n: LispNode) =
  case checked(n).kind
  of lkNil: s.add "nil"
  of lkT: s.add "t"
  of lkInt: s.add $n.intVal
  of lkReal: s.add formatReal(n.realVal)
  of lkStr: s.add '"'; s.add escapeString(n.strVal); s.add '"'
  of lkSym: s.add n.symName
  of lkList:
    s.add '('
    for i, c in n.items:
      if i > 0: s.add ' '
      addCompact(s, c)
    s.add ')'
  of lkDotted:
    s.add '('; addCompact(s, n.car); s.add " . "; addCompact(s, n.cdr); s.add ')'
  of lkQuote: s.add '\''; addCompact(s, n.quoted)
  of lkComment: s.add inlineComment(n.text)
  of lkRaw: s.add n.raw

proc hasComment(n: LispNode): bool =
  case n.kind
  of lkComment: true
  of lkList:
    for c in n.items:
      if hasComment(c): return true
    false
  of lkQuote: hasComment(n.quoted)
  else: false

proc currentColumn(s: string): int =
  let nl = s.rfind('\n')
  s[nl + 1 .. ^1].runeLen

proc addPretty(s: var string, n: LispNode, col: int)

proc addOnePerLine(s: var string, n: LispNode, col: int) =
  let headIsSym = n.items[0].kind == lkSym
  let onHeadLine = if not headIsSym: 0 elif isSym(n.items[0], "defun"): 2 else: 1
  let childCol = col + (if headIsSym: 2 else: 1)
  s.add '('
  addPretty(s, n.items[0], col + 1)
  for i in 1 ..< n.items.len:
    let child = n.items[i]
    if i <= onHeadLine and child.kind != lkComment and not hasComment(child):
      s.add ' '
      addPretty(s, child, currentColumn(s))
    else:
      s.add '\n'; s.add ' '.repeat(childCol)
      addPretty(s, child, childCol)
  if n.items[^1].kind == lkComment:
    s.add '\n'; s.add ' '.repeat(col)
  s.add ')'

proc addPretty(s: var string, n: LispNode, col: int) =
  discard checked(n)
  if n.kind == lkComment:
    let lines = n.text.splitLines
    for i, line in lines:
      if i > 0: s.add '\n'; s.add ' '.repeat(col)
      s.add (if line.len == 0: ";" else: "; " & line)
    return
  if n.kind == lkQuote:
    s.add '\''
    addPretty(s, n.quoted, col + 1)
    return
  if not hasComment(n):
    var flat = ""
    addCompact(flat, n)
    if n.kind != lkList or n.items.len == 0 or col + flat.runeLen <= prettyWidth:
      s.add flat
      return
  addOnePerLine(s, n, col)

proc render*(n: LispNode, style = rsPretty): string =
  case style
  of rsCompact: addCompact(result, n)
  of rsPretty: addPretty(result, n, 0)

proc `$`*(n: LispNode): string = render(n, rsCompact)

proc renderForms*(stmts: openArray[LispNode], style = rsPretty): string =
  ## Top-level forms, one per line (compact) or separated by blank lines
  ## (pretty). A comment sits directly above the form it introduces.
  for i, st in stmts:
    result.add render(st, style)
    result.add (if style == rsPretty and checked(st).kind != lkComment and i < stmts.high: "\n\n" else: "\n")
