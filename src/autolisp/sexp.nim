## The one node type every AutoLISP program is built from, and its smart
## constructors. Arity and lexical validity are enforced here, in the
## constructor signatures, so the node type itself stays open.

import std/strutils
import ./errors

type
  LispNode* = ref object
    ## Build nodes with the smart constructors below, which check what the
    ## branch constructors cannot; read them with `case`.
    case
    of LispInt:      intVal*: int32
    of LispReal:     realVal*: float
    of LispStr:      strVal*: string
    of LispSym:      symName*: string
    of LispList:     items*: seq[LispNode]
    of LispDotted:   car*, cdr*: LispNode
    of LispQuote:    quoted*: LispNode
    of LispComment:  text*: string
    of LispRaw:      raw*: string
    of LispNil, LispT: discard

const symbolForbidden = {'(', ')', '\'', '"', ';', '.'}

proc isValidSymbol*(name: string): bool =
  ## AutoLISP cannot read a symbol that is empty, contains whitespace, a
  ## control character or one of `( ) ' " ; .`, or starts with a digit. The
  ## built-ins `1+` and `1-` are the two legitimate exceptions to the digit rule.
  if name.len == 0: return false
  if name[0] in Digits and name != "1+" and name != "1-": return false
  for c in name:
    if c <= ' ' or c == '\x7f' or c in symbolForbidden: return false
  true

proc symEq*(a, b: string): bool =
  ## AutoLISP upcases symbols, so `Foo` and `FOO` are the same symbol.
  cmpIgnoreCase(a, b) == 0

proc nilNode*(): LispNode = LispNil()
proc tNode*(): LispNode = LispT()

proc num*(i: int): LispNode =
  ## AutoLISP integers are 32-bit; a wider literal would silently read as a real.
  if i < int(int32.low) or i > int(int32.high):
    raiseAutoLisp("integer " & $i & " is outside the 32-bit range AutoLISP reads as an integer")
  LispInt(intVal: int32(i))

proc real*(f: float): LispNode =
  if f != f or f == Inf or f == -Inf:
    raiseAutoLisp("AutoLISP has no literal for the non-finite real " & $f)
  LispReal(realVal: f)

proc str*(s: string): LispNode = LispStr(strVal: s)

proc sym*(name: string): LispNode =
  if not isValidSymbol(name):
    raiseAutoLisp("not a valid AutoLISP symbol: \"" & name & "\"")
  LispSym(symName: name)

proc isSym*(n: LispNode, name: string): bool =
  if n.isNil: return false
  case n
  of LispSym(s): symEq(s, name)
  else: false

proc isComment*(n: LispNode): bool =
  if n.isNil: return false
  case n
  of LispComment: true
  else: false

proc requireNode(n: LispNode, what: string): LispNode =
  if n.isNil: raiseAutoLisp("nil reference where " & what & " was expected")
  n

proc lstFrom*(items: openArray[LispNode]): LispNode =
  ## `()` — distinct from `nilNode()`, which renders `nil`.
  var checked = newSeqOfCap[LispNode](items.len)
  for it in items: checked.add requireNode(it, "a list element")
  LispList(items: checked)

proc lst*(items: varargs[LispNode]): LispNode = lstFrom(items)

proc add*(list, item: LispNode) =
  ## Appends `item` to a list built by `lst` or `call`.
  case requireNode(list, "a list")
  of LispList(items): items.add requireNode(item, "a list element")
  else: raiseAutoLisp("only a list can be appended to")

proc dotted*(car, cdr: LispNode): LispNode =
  discard requireNode(car, "the car of a dotted pair")
  discard requireNode(cdr, "the cdr of a dotted pair")
  if car.isComment or cdr.isComment:
    raiseAutoLisp("a comment cannot be half of a dotted pair")
  LispDotted(car: car, cdr: cdr)

proc quote*(n: LispNode): LispNode =
  if requireNode(n, "a quoted form").isComment:
    raiseAutoLisp("a comment cannot be quoted")
  LispQuote(quoted: n)

proc comment*(text: string): LispNode = LispComment(text: text)

proc raw*(s: string): LispNode =
  ## Escape hatch for anything unmodelled. The text is emitted verbatim.
  LispRaw(raw: s)

proc call*(fn: string, args: varargs[LispNode]): LispNode =
  ## `(fn arg ...)` for any function, builtin or user-defined.
  var items = @[sym(fn)]
  for a in args: items.add requireNode(a, "an argument to " & fn)
  LispList(items: items)
