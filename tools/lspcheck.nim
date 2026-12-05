## lspcheck FILE...  Reports whether AutoLISP can read each file.
## With no arguments it reads stdin. Exits 1 if any input is malformed or
## unreadable.

import std/[options, os, strutils]
import autolisp/sexpcheck

proc report(name, text: string): bool =
  let problem = checkSexps(text)
  if problem.isNone:
    echo name, ": well formed"
    return true
  let p = problem.get
  let offset = min(p.offset, text.len)
  let lineStart = text.rfind('\n', 0, max(offset - 1, 0)) + 1
  var lineEnd = text.find('\n', offset)
  if lineEnd < 0: lineEnd = text.len
  let lineNo = text[0 ..< lineStart].count('\n') + 1
  let col = offset - lineStart
  stderr.writeLine name, ":", lineNo, ":", col + 1, ": ", p.kind, ": ", p.message
  stderr.writeLine "  ", text[lineStart ..< lineEnd]
  stderr.writeLine "  ", spaces(col), "^"
  false

proc main(): int =
  let files = commandLineParams()
  if files.len == 0:
    return if report("<stdin>", stdin.readAll()): 0 else: 1
  for f in files:
    var text: string
    try:
      text = readFile(f)
    except IOError:
      stderr.writeLine f, ": cannot read file"
      result = 1
      continue
    if not report(f, text): result = 1

quit main()
