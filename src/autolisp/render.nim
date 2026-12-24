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
  case checked(n)
  of LispNil: s.add "nil"
  of LispT: s.add "t"
  of LispInt(i): s.add $i
  of LispReal(f): s.add formatReal(f)
  of LispStr(v): s.add '"'; s.add escapeString(v); s.add '"'
  of LispSym(name): s.add name
  of LispList(items):
    s.add '('
    for i, c in items:
      if i > 0: s.add ' '
      addCompact(s, c)
    s.add ')'
  of LispDotted(car, cdr):
    s.add '('; addCompact(s, car); s.add " . "; addCompact(s, cdr); s.add ')'
  of LispQuote(q): s.add '\''; addCompact(s, q)
  of LispComment(text): s.add inlineComment(text)
  of LispRaw(r): s.add r

proc hasComment(n: LispNode): bool =
  case n
  of LispComment: true
  of LispList(items):
    for c in items:
      if hasComment(c): return true
    false
  of LispQuote(q): hasComment(q)
  else: false

proc isSymbol(n: LispNode): bool =
  case n
  of LispSym: true
  else: false

proc currentColumn(s: string): int =
  let nl = s.rfind('\n')
  s[nl + 1 .. ^1].runeLen

proc addPretty(s: var string, n: LispNode, col: int)

proc addOnePerLine(s: var string, items: seq[LispNode], col: int) =
  let headIsSym = items[0].isSymbol
  let onHeadLine = if not headIsSym: 0 elif isSym(items[0], "defun"): 2 else: 1
  let childCol = col + (if headIsSym: 2 else: 1)
  s.add '('
  addPretty(s, items[0], col + 1)
  for i in 1 ..< items.len:
    let child = items[i]
    if i <= onHeadLine and not child.isComment and not hasComment(child):
      s.add ' '
      addPretty(s, child, currentColumn(s))
    else:
      s.add '\n'; s.add ' '.repeat(childCol)
      addPretty(s, child, childCol)
  if items[^1].isComment:
    s.add '\n'; s.add ' '.repeat(col)
  s.add ')'

proc addPretty(s: var string, n: LispNode, col: int) =
  case checked(n)
  of LispComment(text):
    let lines = text.splitLines
    for i, line in lines:
      if i > 0: s.add '\n'; s.add ' '.repeat(col)
      s.add (if line.len == 0: ";" else: "; " & line)
  of LispQuote(q):
    s.add '\''
    addPretty(s, q, col + 1)
  of LispList(items):
    if not hasComment(n):
      var flat = ""
      addCompact(flat, n)
      if items.len == 0 or col + flat.runeLen <= prettyWidth:
        s.add flat
        return
    addOnePerLine(s, items, col)
  else: addCompact(s, n)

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
    result.add (if style == rsPretty and not checked(st).isComment and i < stmts.high: "\n\n" else: "\n")
