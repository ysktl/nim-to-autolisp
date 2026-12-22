## The error codes are a promise to agents: within one specVersion a code is
## never renamed or removed (docs/design/0006-compatibility.md). The published
## list in docs/agents/error-codes.md and the `DiagCode` enum must agree, so
## renaming or dropping a code shows up as a change to that document.

import std/[sets, strutils, unittest]
import autolisp/diagnostics

const doc = staticRead("../docs/agents/error-codes.md")

proc documented(): seq[(string, string)] =
  ## (code, kind) for each table row.
  for line in doc.splitLines:
    if line.startsWith("| `"):
      let cells = line.split('|')
      result.add (cells[1].strip.strip(chars = {'`'}), cells[2].strip)

suite "error codes":
  test "every code in the enum is documented, and nothing else is":
    var inEnum, inDoc: HashSet[string]
    for c in DiagCode: inEnum.incl $c
    for (c, _) in documented(): inDoc.incl c
    check inEnum - inDoc == initHashSet[string]()
    check inDoc - inEnum == initHashSet[string]()

  test "codes are unique and dotted":
    var seen: HashSet[string]
    for c in DiagCode:
      check $c notin seen
      seen.incl $c
      check ($c).count('.') == 1

  test "the documented kind is error or warning":
    for (_, kind) in documented():
      check kind in ["error", "warning"]
