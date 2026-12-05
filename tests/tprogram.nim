import std/[unittest, os, strutils]
import autolisp
import ./tsexpcheck

suite "program":
  test "add and draw accumulate statements in order":
    var p: Program
    p.add call("setq", sym("a"), num(1))
    p.draw newPoint(pt(1.0, 2.0, 0.0))
    check p.stmts.len == 2
    golden render(p, rsCompact), "(setq a 1)\n(entmake '((0 . \"POINT\") (10 1.0 2.0 0.0)))\n"

  test "asCommand wraps the body in a c: defun ending in (princ)":
    var p: Program
    p.draw newPoint(pt(0.0, 0.0, 0.0))
    golden render(p.asCommand("MARK", ["e"]), rsCompact),
      "(defun c:MARK (/ e) (entmake '((0 . \"POINT\") (10 0.0 0.0 0.0))) (princ))"

  test "a command with no locals has an empty () signature":
    var p: Program
    p.add call("print", str("x"))
    golden render(p.asCommand("T"), rsCompact), "(defun c:T () (print \"x\") (princ))"

  test "a bad command name is refused":
    var p: Program
    expect AutoLispError: discard p.asCommand("has space")

  test "nil statements are refused":
    var p: Program
    expect AutoLispError: p.add nil

  test "pretty output is well formed and ends with a newline":
    var p: Program
    p.add comment("generated")
    p.draw newLine(pt(0.0, 0.0, 0.0), pt(10.0, 0.0, 0.0), onLayer("A"))
    let text = render(p)
    assertWellFormed(text)
    check text.startsWith("; generated\n(entmake")
    check text.endsWith("\n")

  test "writeLspFile writes UTF-8 bytes unchanged and creates the directory":
    let dir = getTempDir() / "autolisp-tprogram"
    removeDir(dir)
    let path = dir / "nested" / "t.lsp"
    var p: Program
    p.draw newText("居室", pt(0.0, 0.0, 0.0), 100.0)
    p.writeLspFile(path)
    let back = readFile(path)
    check back == render(p)
    check back.contains("\xE5\xB1\x85\xE5\xAE\xA4")
    assertWellFormed(back)
    removeDir(dir)
