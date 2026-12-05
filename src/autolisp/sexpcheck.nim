## An s-expression re-reader for the text this library emits. It reports the
## first thing AutoLISP could not read: unbalanced parens, an unterminated
## string, a bad escape, an atom that is neither a number nor a symbol, a
## misplaced dot. `readSexps` returns the parsed forms and raises `SexpError`;
## `checkSexps` answers the same question without raising.

import std/[options, strutils]

type
  SexpErrorKind* = enum
    seUnexpectedClose, seUnclosedParen, seUnterminatedString, seBadEscape,
    seUnterminatedComment, seBadAtom, seBadDot, seDanglingQuote
  SexpError* = object of CatchableError
    kind*: SexpErrorKind
    offset*: int

  SKind* = enum skInt, skReal, skStr, skSym, skList, skQuote
  SNode* = ref object
    case kind*: SKind
    of skInt, skReal, skSym: text*: string
    of skStr: value*: string   ## the string with escapes decoded
    of skList: items*: seq[SNode]
    of skQuote: quoted*: SNode

proc fail(kind: SexpErrorKind, offset: int, msg: string) {.noreturn.} =
  var e = newException(SexpError, msg & " (at offset " & $offset & ")")
  e.kind = kind
  e.offset = offset
  raise e

proc isNumberStart(t: string): bool =
  t.len > 0 and (t[0] in Digits or
    (t.len > 1 and t[0] in {'+', '-', '.'} and t[1] in Digits))

proc allDigits(s: string): bool =
  s.len > 0 and s.allCharsInSet(Digits)

proc classify(tok: string, at: int): SNode =
  ## An atom that looks numeric must be a number AutoLISP reads: a 32-bit
  ## integer, or a real with digits on both sides of the point.
  var body = tok
  if body.len > 0 and body[0] in {'+', '-'}: body = body[1 .. ^1]
  if allDigits(body):
    let v = parseBiggestInt(tok)
    if v < int32.low.int64 or v > int32.high.int64:
      fail(seBadAtom, at, "integer " & tok & " is outside the 32-bit range")
    return SNode(kind: skInt, text: tok)
  if isNumberStart(tok) and tok != "1+" and tok != "1-":
    let e = body.find({'e', 'E'})
    let mant = if e < 0: body else: body[0 ..< e]
    let ex = if e < 0: "" else: body[e + 1 .. ^1]
    let dot = mant.find('.')
    var ok = dot > 0 and allDigits(mant[0 ..< dot]) and allDigits(mant[dot + 1 .. ^1])
    if e >= 0:
      ok = ok and ex.len > 0 and allDigits(ex.strip(chars = {'+', '-'}, trailing = false)) and
           ex.count({'+', '-'}) <= 1 and (ex[0] in Digits or ex.len > 1)
    if not ok: fail(seBadAtom, at, "unreadable number \"" & tok & "\"")
    return SNode(kind: skReal, text: tok)
  SNode(kind: skSym, text: tok)

proc readSexps*(text: string): seq[SNode] =
  ## Every top-level form in `text`.
  var i = 0
  var forms: seq[SNode]
  var stack: seq[tuple[node: SNode, open: int]]
  var quoteDepth: seq[int]           # pending quote marks per open list level
  var pendingQuotes = 0

  proc emit(n: SNode) =
    var n = n
    while pendingQuotes > 0:
      n = SNode(kind: skQuote, quoted: n)
      dec pendingQuotes
    if stack.len == 0: forms.add n else: stack[^1].node.items.add n

  while i < text.len:
    let c = text[i]
    case c
    of ' ', '\t', '\n', '\r', '\f': inc i
    of ';':
      if i + 1 < text.len and text[i + 1] == '|':
        let close = text.find("|;", i + 2)
        if close < 0: fail(seUnterminatedComment, i, "unterminated ;| block comment")
        i = close + 2
      else:
        while i < text.len and text[i] != '\n': inc i
    of '(':
      quoteDepth.add pendingQuotes
      pendingQuotes = 0
      stack.add (SNode(kind: skList), i)
      inc i
    of ')':
      if stack.len == 0: fail(seUnexpectedClose, i, "unexpected ')' with no open '('")
      if pendingQuotes > 0: fail(seDanglingQuote, i, "quote mark before ')'")
      let (node, _) = stack.pop
      pendingQuotes = quoteDepth.pop
      # a dot may only appear as the second-to-last item of a list
      for k, it in node.items:
        if it.kind == skSym and it.text == "." and (k == 0 or k != node.items.high - 1):
          fail(seBadDot, i, "misplaced '.' in a list")
      emit node
      inc i
    of '\'':
      inc pendingQuotes
      inc i
    of '"':
      let start = i
      var decoded = ""
      inc i
      var closed = false
      while i < text.len:
        let d = text[i]
        if d == '\\':
          if i + 1 >= text.len: break
          case text[i + 1]
          of '\\': decoded.add '\\'
          of '"': decoded.add '"'
          of 'n': decoded.add '\n'
          of 'r': decoded.add '\r'
          of 't': decoded.add '\t'
          of 'e': decoded.add '\e'
          else: fail(seBadEscape, i, "unknown escape \\" & text[i + 1])
          i += 2
        elif d == '"':
          closed = true
          inc i
          break
        else:
          decoded.add d
          inc i
      if not closed: fail(seUnterminatedString, start, "unterminated string")
      emit SNode(kind: skStr, value: decoded)
    else:
      let start = i
      while i < text.len and text[i] notin {' ', '\t', '\n', '\r', '\f', '(', ')', '"', ';', '\''}:
        inc i
      let tok = text[start ..< i]
      emit(if tok == ".": SNode(kind: skSym, text: ".") else: classify(tok, start))
  if stack.len > 0:
    fail(seUnclosedParen, stack[^1].open,
         $stack.len & " unclosed '(' , the innermost opened")
  if pendingQuotes > 0: fail(seDanglingQuote, text.len, "quote mark with nothing after it")
  forms

type SexpProblem* = object
  kind*: SexpErrorKind
  offset*: int
  message*: string

proc checkSexps*(text: string): Option[SexpProblem] =
  ## `none` when `text` is well formed, otherwise the first problem found.
  try:
    discard readSexps(text)
    none(SexpProblem)
  except SexpError as e:
    some(SexpProblem(kind: e.kind, offset: e.offset, message: e.msg))
