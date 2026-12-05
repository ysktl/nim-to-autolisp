import std/[unittest, strutils, random]
import autolisp
import ./tsexpcheck

proc c(n: LispNode): string = render(n, rsCompact)

suite "invariant 1: a real always carries a decimal point":
  test "whole-number reals keep their point":
    golden c(real(10.0)), "10.0"
    golden c(real(0.0)), "0.0"
    golden c(real(-3.0)), "-3.0"
    golden c(lst(sym("setq"), sym("r"), real(10.0))), "(setq r 10.0)"

  test "integers stay integers":
    golden c(num(10)), "10"

  test "the emitted text parses back to the identical float":
    var rng = initRand(20260701)
    var samples = @[0.1 + 0.2, 1.0 / 3.0, 5e-324, 1.7976931348623157e308,
                    1e-7, 123456789.125, 1e21, 2.5e-10, -0.0, 6000.0, 1.5707963267948966]
    for _ in 1 .. 2000:
      let f = cast[float](rng.next())
      if f == f and abs(f) < Inf: samples.add f
    for f in samples:
      let text = c(real(f))
      let atom = assertWellFormed(text)[0]
      check atom.kind == skReal
      check parseFloat(text) == f

suite "invariant 2: no exponent AutoLISP cannot read":
  test "exponents carry a point in the mantissa and no padding or plus":
    check c(real(1e-7)) == "0.0000001"          # plain decimal is preferred while it is exact
    check c(real(1e21)) == "1.0e21"
    check c(real(2.5e-10)) == "2.5e-10"
    check c(real(5e-324)) == "5.0e-324"
    check c(real(1.7976931348623157e308)) == "1.7976931348623157e308"

  test "never the 1e-07 form":
    for f in [1e-7, 1e-10, 1e30, 3e-100]:
      let text = c(real(f))
      check not ("e+" in text)
      check not ("e-0" in text)
      assertWellFormed(text)

suite "invariant 3: integers are 32-bit":
  test "the boundary literals render, and read back as integers":
    check assertWellFormed(c(num(2147483647)))[0].kind == skInt

suite "invariant 4: strings are escaped, UTF-8 is not":
  test "backslash, quote, and the named control characters":
    golden c(str("a\\b")), "\"a\\\\b\""
    golden c(str("say \"hi\"")), "\"say \\\"hi\\\"\""
    golden c(str("l1\nl2\r\t\e")), "\"l1\\nl2\\r\\t\\e\""

  test "a string with escapes decodes back to the original":
    let original = "tab\there \"q\" back\\slash\nnewline"
    let back = assertWellFormed(c(str(original)))[0]
    check back.value == original

  test "Japanese text survives str -> render byte for byte":
    let text = "平面図 寸法：６０００㎜"
    let out1 = c(str(text))
    check out1 == "\"" & text & "\""
    # the exact bytes, independent of how this source file is decoded
    check out1 == "\"\xE5\xB9\xB3\xE9\x9D\xA2\xE5\x9B\xB3 \xE5\xAF\xB8\xE6\xB3\x95\xEF\xBC\x9A\xEF\xBC\x96\xEF\xBC\x90\xEF\xBC\x90\xEF\xBC\x90\xE3\x8E\x9C\""
    check assertWellFormed(out1)[0].value == text
    check render(str(text), rsPretty) == out1

suite "invariant 5: symbols are validated":
  test "rendering a symbol is the identity, case preserved":
    check c(sym("Foo-Bar")) == "Foo-Bar"

suite "invariant 6: nil and () never swap":
  test "each renders as itself":
    golden c(nilNode()), "nil"
    golden c(lst()), "()"
    golden c(tNode()), "t"

  test "an empty parameter list is () and an empty argument list stays ()":
    golden c(defun("f", [], [], num(1))), "(defun f () 1)"
    golden c(call("list")), "(list)"

  test "nil as an element is nil, an empty list element is ()":
    golden c(lst(nilNode(), lst())), "(nil ())"

suite "forms":
  test "defun with parameters and locals":
    golden c(defun("c:go", ["a"], ["x", "y"], setq("x", num(1)), call("princ"))),
           "(defun c:go (a / x y) (setq x 1) (princ))"

  test "ifx with and without an else branch":
    golden c(ifx(sym("t"), num(1))), "(if t 1)"
    golden c(ifx(sym("t"), num(1), num(2))), "(if t 1 2)"

  test "loops":
    golden c(whileLoop(call("<", sym("i"), num(3)), setq("i", call("1+", sym("i"))))),
           "(while (< i 3) (setq i (1+ i)))"
    golden c(foreachLoop("p", sym("pts"), call("print", sym("p")))), "(foreach p pts (print p))"
    golden c(repeatLoop(num(3), call("print", str("x")))), "(repeat 3 (print \"x\"))"

  test "quote and dotted pairs":
    golden c(quote(lst(num(1), num(2)))), "'(1 2)"
    golden c(dotted(num(0), str("LINE"))), "(0 . \"LINE\")"

  test "raw is verbatim":
    golden c(call("f", raw("(getvar \"CLAYER\")"))), "(f (getvar \"CLAYER\"))"

suite "pretty rendering":
  test "a short form stays on one line":
    check render(call("setq", sym("a"), num(1))) == "(setq a 1)"

  test "a long form breaks, indents, and is the same program as the compact form":
    let big = defun("c:go", [], ["a"],
      setq("a", call("list", real(1.0), real(2.0), real(3.0), real(4.0), real(5.0), real(6.0), real(7.0), real(8.0), real(9.0), real(10.0), real(11.0))),
      call("princ"))
    let pretty = render(big, rsPretty)
    check pretty.contains('\n')
    check pretty.startsWith("(defun c:go (/ a)\n  (setq a")
    for line in pretty.splitLines: check line.len <= prettyWidth
    check $assertWellFormed(pretty)[0].items.len == $assertWellFormed(c(big))[0].items.len
    check pretty.splitWhitespace.join(" ").replace("( ", "(").replace(" )", ")") == c(big)

  test "a data list aligns its elements under the first":
    var pairs: seq[LispNode]
    for i in 1 .. 12: pairs.add dotted(num(i), str("some fairly long text " & $i))
    let l = quote(lstFrom(pairs))
    let pretty = render(l)
    let lines = pretty.splitLines
    check lines[0].startsWith("'((1 . ")
    check lines[1].startsWith("  (2 . ")
    assertWellFormed(pretty)

  test "comments render as comments and never swallow a closing paren":
    let n = lst(sym("progn"), comment("first\nsecond"), num(1), comment("trailing"))
    let pretty = render(n)
    check pretty == "(progn\n  ; first\n  ; second\n  1\n  ; trailing\n)"
    assertWellFormed(pretty)
    check assertWellFormed(pretty)[0].items.len == 2
    # compact form uses the block comment, which closes itself
    golden c(n), "(progn ;| first second |; 1 ;| trailing |;)"
    golden c(comment("a |; b")), ";| a | ; b |;"

  test "top-level forms: blank line between forms, comment hugs its form":
    var p: seq[LispNode] = @[comment("header"), call("a"), call("b")]
    check renderForms(p) == "; header\n(a)\n\n(b)\n"
    check renderForms(p, rsCompact) == ";| header |;\n(a)\n(b)\n"

  test "a nil reference cannot be rendered":
    expect AutoLispError: discard render(nil)
