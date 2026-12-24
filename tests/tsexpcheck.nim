## unittest wrapper over `autolisp/sexpcheck`. Golden tests run both the
## actual and the expected text through the checker, so a test cannot bless
## bad output.

import std/[options, unittest]
import autolisp/sexpcheck

proc assertWellFormed*(text: string): seq[SNode] {.discardable.} =
  ## Fails the current test with the checker's message if `text` is unreadable.
  try:
    result = readSexps(text)
  except SexpError as e:
    checkpoint "malformed s-expression text: " & e.msg & "\n" & text
    fail()

proc children*(n: SNode): seq[SNode] =
  ## The elements of a list read back by the checker.
  case n
  of SList(items): items
  else: raise newException(AssertionDefect, "expected a list")

proc decoded*(n: SNode): string =
  ## A string read back by the checker, escapes decoded.
  case n
  of SStr(value): value
  else: raise newException(AssertionDefect, "expected a string")

proc atomText*(n: SNode): string =
  ## The token of an integer, real or symbol read back by the checker.
  case n
  of {SInt, SReal, SSym}(text): text
  else: raise newException(AssertionDefect, "expected an integer, real or symbol")

proc isInt*(n: SNode): bool =
  case n
  of SInt: true
  else: false

proc isReal*(n: SNode): bool =
  case n
  of SReal: true
  else: false

template golden*(actual, expected: string) =
  ## Both sides must be well formed before they are compared.
  assertWellFormed(actual)
  assertWellFormed(expected)
  check actual == expected

when isMainModule:
  import std/strutils

  proc kindOf(text: string): SexpErrorKind =
    try:
      discard readSexps(text)
    except SexpError as e:
      return e.kind
    raise newException(AssertionDefect, "expected a SexpError for: " & text)

  suite "the s-expression checker is a real instrument":
    test "it accepts well-formed text of every atom kind":
      let forms = readSexps("(defun c:f (/ a) (setq a 10.0 b -3 c 1.0e-7) '(1 . 2) \"s\\n\") ; end")
      check forms.len == 1
      check forms[0].children[0].atomText == "defun"

    test "unbalanced: an extra close paren":
      check kindOf("(a b))") == seUnexpectedClose

    test "unbalanced: a missing close paren, reported with its open offset":
      expect SexpError:
        discard readSexps("(a (b c)")
      check kindOf("(a (b c)") == seUnclosedParen
      try: discard readSexps("(a (b c)")
      except SexpError as e: check e.msg.contains("1 unclosed")

    test "an unterminated string":
      check kindOf("(princ \"abc)") == seUnterminatedString
      check kindOf("\"abc\\") == seUnterminatedString

    test "an unknown escape":
      check kindOf("\"a\\qb\"") == seBadEscape

    test "an unterminated block comment":
      check kindOf("(a ;| never closed") == seUnterminatedComment

    test "numbers AutoLISP cannot read are rejected":
      check kindOf("(a 1e-07)") == seBadAtom
      check kindOf("(a 10.)") == seBadAtom
      check kindOf("(a 2147483648)") == seBadAtom
      check kindOf("(a 1.0e)") == seBadAtom

    test "a misplaced dot":
      check kindOf("(. 1)") == seBadDot
      check kindOf("(1 . 2 3)") == seBadDot

    test "a dangling quote":
      check kindOf("(a ')") == seDanglingQuote

    test "a paren inside a string or a comment is not structure":
      check readSexps("(a \")\" ; )\n b)").len == 1

    test "golden() compares only text that is well formed":
      golden("(a 1.0)", "(a 1.0)")

    test "checkSexps returns the problem instead of raising":
      check checkSexps("(a 1.0)").isNone
      let p = checkSexps("(a (b c)").get
      check p.kind == seUnclosedParen
      check p.offset == 0
      check p.message.contains("unclosed")
