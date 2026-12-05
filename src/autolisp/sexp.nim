## The one node type every AutoLISP program is built from, and its smart
## constructors. Arity and lexical validity are enforced here, in the
## constructor signatures, so the node type itself stays open.

import std/strutils
import ./errors

type
  LispKind* = enum
    lkNil, lkT, lkInt, lkReal, lkStr, lkSym, lkList, lkDotted, lkQuote,
    lkComment, lkRaw

  LispNode* = ref LispNodeObj
  LispNodeObj* = object
    case kind*: LispKind
    of lkInt:      intVal*: int32
    of lkReal:     realVal*: float
    of lkStr:      strVal*: string
    of lkSym:      symName*: string
    of lkList:     items*: seq[LispNode]
    of lkDotted:   car*, cdr*: LispNode
    of lkQuote:    quoted*: LispNode
    of lkComment:  text*: string
    of lkRaw:      raw*: string
    of lkNil, lkT: discard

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

proc nilNode*(): LispNode = LispNode(kind: lkNil)
proc tNode*(): LispNode = LispNode(kind: lkT)

proc num*(i: int): LispNode =
  ## AutoLISP integers are 32-bit; a wider literal would silently read as a real.
  if i < int(int32.low) or i > int(int32.high):
    raiseAutoLisp("integer " & $i & " is outside the 32-bit range AutoLISP reads as an integer")
  LispNode(kind: lkInt, intVal: int32(i))

proc real*(f: float): LispNode =
  if f != f or f == Inf or f == -Inf:
    raiseAutoLisp("AutoLISP has no literal for the non-finite real " & $f)
  LispNode(kind: lkReal, realVal: f)

proc str*(s: string): LispNode = LispNode(kind: lkStr, strVal: s)

proc sym*(name: string): LispNode =
  if not isValidSymbol(name):
    raiseAutoLisp("not a valid AutoLISP symbol: \"" & name & "\"")
  LispNode(kind: lkSym, symName: name)

proc isSym*(n: LispNode, name: string): bool =
  not n.isNil and n.kind == lkSym and symEq(n.symName, name)

proc requireNode(n: LispNode, what: string): LispNode =
  if n.isNil: raiseAutoLisp("nil reference where " & what & " was expected")
  n

proc lstFrom*(items: openArray[LispNode]): LispNode =
  ## `()` — distinct from `nilNode()`, which renders `nil`.
  result = LispNode(kind: lkList)
  for it in items: result.items.add requireNode(it, "a list element")

proc lst*(items: varargs[LispNode]): LispNode = lstFrom(items)

proc dotted*(car, cdr: LispNode): LispNode =
  discard requireNode(car, "the car of a dotted pair")
  discard requireNode(cdr, "the cdr of a dotted pair")
  if car.kind == lkComment or cdr.kind == lkComment:
    raiseAutoLisp("a comment cannot be half of a dotted pair")
  LispNode(kind: lkDotted, car: car, cdr: cdr)

proc quote*(n: LispNode): LispNode =
  if requireNode(n, "a quoted form").kind == lkComment:
    raiseAutoLisp("a comment cannot be quoted")
  LispNode(kind: lkQuote, quoted: n)

proc comment*(text: string): LispNode = LispNode(kind: lkComment, text: text)

proc raw*(s: string): LispNode =
  ## Escape hatch for anything unmodelled. The text is emitted verbatim.
  LispNode(kind: lkRaw, raw: s)

proc call*(fn: string, args: varargs[LispNode]): LispNode =
  ## `(fn arg ...)` for any function, builtin or user-defined.
  result = LispNode(kind: lkList, items: @[sym(fn)])
  for a in args: result.items.add requireNode(a, "an argument to " & fn)
