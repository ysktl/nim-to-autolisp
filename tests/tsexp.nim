import std/unittest
import autolisp

suite "smart constructors":
  test "num accepts exactly the 32-bit range":
    check $num(2147483647) == "2147483647"
    check $num(-2147483648) == "-2147483648"

  test "num outside the 32-bit range raises AutoLispError":
    expect AutoLispError: discard num(2147483648)
    expect AutoLispError: discard num(-2147483649)
    expect AutoLispError: discard num(high(int))

  test "real rejects values AutoLISP has no literal for":
    expect AutoLispError: discard real(Inf)
    expect AutoLispError: discard real(-Inf)
    expect AutoLispError: discard real(NaN)

  test "sym rejects every character AutoLISP cannot read in a symbol":
    for bad in ["", "a b", "a\tb", "a\nb", "a(b", "a)b", "a'b", "a\"b", "a;b", "a.b", "9lives", "1abc"]:
      expect AutoLispError: discard sym(bad)

  test "sym accepts ordinary and operator symbols, and the 1+ / 1- builtins":
    for ok in ["setq", "c:FLOOR", "A-WALL", "*error*", "<=", "/", "1+", "1-", "x1"]:
      check $sym(ok) == ok

  test "symbol comparison is case-insensitive, string contents are not":
    check symEq("setq", "SETQ")
    check isSym(sym("Setq"), "SETQ")
    check not isSym(str("setq"), "setq")
    check $str("a") != $str("A")

  test "nil and () are different nodes":
    check $nilNode() == "nil"
    check $lst() == "()"

  test "arity is enforced by the signature, not the node type":
    check not compiles(ifx(num(1), num(2), num(3), num(4)))
    check compiles(ifx(num(1), num(2)))
    check not compiles(defun(num(1)))

  test "a nil reference is refused instead of crashing later":
    expect AutoLispError: discard lst(num(1), nil)
    expect AutoLispError: discard dotted(nil, num(1))
    expect AutoLispError: lst().add(nil)
    expect AutoLispError: discard quote(nil)
    expect AutoLispError: discard comment("x").quote

  test "only a list can be appended to":
    let l = call("princ")
    l.add str("x")
    check $l == "(princ \"x\")"
    expect AutoLispError: num(1).add(num(2))
