# 0001 — The shape of the AutoLISP AST

Goal: build AutoLISP programs as a typed AST in Nim and emit `.lsp` source, so
drawing automation is written in a language with a compiler instead of in
hand-edited parentheses.

## Two shapes considered

| | A — one s-expression union | B — one node type per form |
|---|---|---|
| Core type | a single `LispNode` variant: atom, list, dotted pair, quote | `Expr` plus `Stmt`, with cases for `setq`, `defun`, `if`, `while`, … and a typed `Entity` record set |
| Catches | every lexical error: float formatting, string escaping, symbol charset, integer range | the above, plus wrong arity and missing mandatory fields |
| Misses | arity and semantics | every AutoLISP builtin it does not model; needs an escape hatch per gap |
| Cost | one type, ~120 lines | two parallel ASTs, a closed world, and `Stmt` vs `Expr` is a lie in a language where everything is an expression |

## Chosen: A for the core, B's typing where typing pays

B's safety is worth paying for in exactly one place — **geometry and
entities** — where a mandatory field really can be missing (a LINE without its
second point, a DXF list without code 0) and the value set is small and closed.
It is not worth paying for in **generic LISP forms**, where AutoLISP has
hundreds of builtins and any closed world is wrong within a week.

So arity is enforced **in the constructor signature, not in the node type**:

```nim
proc defun*(name: string, params, locals: openArray[string],
            body: varargs[LispNode]): LispNode
proc ifx*(test, then: LispNode, otherwise: LispNode = nil): LispNode
```

`defun` cannot be built without a name, and `ifx` cannot be built with four
branches, yet both return a plain `LispNode`. Illegal forms are unrepresentable
*through the API* while the node type stays open, and `raw()` remains for
anything unmodelled. This is the **model-the-domain** trade: a union plus
constructors removes the branches a second AST would have added.

## Module map

| Module | Owns |
|---|---|
| `src/autolisp/errors.nim` | `AutoLispError`, `raiseAutoLisp` (written) |
| `src/autolisp/sexp.nim` | `LispNode` and every smart constructor |
| `src/autolisp/render.nim` | `LispNode` → text, compact and pretty |
| `src/autolisp/forms.nim` | special forms and the small builtin set the emitter needs |
| `src/autolisp/geom.nim` | `Point3d`, `Radians`, `Degrees`, vector and polar maths |
| `src/autolisp/dxf.nim` | `DxfValue`, `DxfPair`, named group-code constants |
| `src/autolisp/entities.nim` | typed entities and `LayerDef` → `seq[DxfPair]` → `entmake` |
| `src/autolisp/program.nim` | accumulate statements, wrap as `c:` command, render a `.lsp` file |
| `src/autolisp.nim` | re-export everything |

Each module imports only the ones above it. No cycles.

## Core type

```nim
type
  LispNode* = ref object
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
```

`LispNil` is its own case rather than an empty `LispList`, because AutoLISP
prints the empty list as `nil` and the two must not render differently by
accident.

`LispNode` is a Nim 2.4 sum type (2026-12-24; it was a case object with a
`kind: LispKind` discriminator before). A branch's fields are read only in a
`case` that matches the branch, so reading the wrong one is a compile error
rather than a `FieldDefect`, and a `case` that misses a branch does not
compile. Nodes are still built with the smart constructors, which check what
a branch constructor such as `LispSym(symName: ...)` cannot; `add` appends to
a list.

## Invariants the renderer owes the user

These are the bug classes this library exists to remove. Each gets a test that
asserts the emitted text.

1. **A real always carries a decimal point.** `10.0`, never `10`. In AutoLISP
   `(setq r 10)` is an integer and `(setq r 10.0)` is a real, and DXF codes 10,
   40 and 41 must receive reals. The renderer must also round-trip: the text it
   emits must read back as the same `float`.
2. **No exponent notation that AutoLISP cannot read.** If a magnitude cannot be
   written in plain decimal at round-trip precision, write it as `1.0e-7`
   form — mantissa with a decimal point — never `1e-07`.
3. **Integers are 32-bit.** `num(i: int)` raises `AutoLispError` outside
   `int32.low .. int32.high` instead of emitting a literal AutoLISP would
   silently read as a real.
4. **Strings are escaped.** `\` → `\\`, `"` → `\"`, and the control characters
   with named escapes (`\n`, `\r`, `\t`, `\e`). Every other byte passes through
   verbatim, UTF-8 included, so Japanese text survives to AutoCAD.
5. **Symbols are validated.** `sym()` raises on whitespace, `( ) ' " ; .`, an
   empty name, or a leading digit. AutoLISP upcases symbols, so comparison
   helpers must be case-insensitive while string contents stay case-sensitive.
6. **`nil` and `()` never swap.**

## Angles: the one place branding is mandatory

`entget` and `entmake` present DXF codes 50 and 51 **in radians**, even though
a DXF *file* stores those angles in degrees; AutoCAD converts at the AutoLISP
boundary. Verified against the sources listed at the bottom of this file.

Users think in degrees. The emitter must write radians. Two `float`s that mean
different things get different types (**type-system-discipline**):

```nim
type
  Radians* = distinct float
  Degrees* = distinct float

proc rad*(x: float): Radians
proc deg*(x: float): Degrees
proc toRadians*(d: Degrees): Radians
proc toDegrees*(r: Radians): Degrees
```

Only `Radians` has a `DxfValue` conversion. A `Degrees` reaching an entity
field is a compile error, not a drawing that is wrong by a factor of 57.3.

## Entities

```nim
type
  CommonProps* = object
    layer*: string                 ## "" means: leave it on the current layer
    color*: Option[int]            ## ACI 1..255, or 256 = ByLayer
    linetype*: Option[string]
    lineweight*: Option[int]
```

Constructors validate and then the rest of the code trusts the type
(**boundary-discipline**): `newCircle` raises on `radius <= 0`, `newPolyline`
on fewer than two vertices, `newText` on `height <= 0`, `newLine` on two equal
points.

MVP entity set, each with `toDxf*(e): seq[DxfPair]` and
`entmake*(e): LispNode`:

`Line`, `Circle`, `Arc`, `Polyline` (LWPOLYLINE), `TextEnt` (TEXT),
`MTextEnt` (MTEXT), `PointEnt`, `Insert` (block reference), and `LayerDef`
(a LAYER symbol-table record).

Group codes that are mandatory and easy to forget, so the table owns them
rather than each call site:

- code 0 first, always.
- LWPOLYLINE needs `(100 . "AcDbEntity")`, `(100 . "AcDbPolyline")`,
  `(90 . vertexCount)`, `(70 . closedFlag)`, then one code-10 pair per vertex,
  each a **2D** point.
- MTEXT needs `(100 . "AcDbEntity")` and `(100 . "AcDbMText")`.
- LAYER needs `(100 . "AcDbSymbolTableRecord")` and
  `(100 . "AcDbLayerTableRecord")`.

A point-valued pair renders as `(10 1.0 2.0 0.0)` — the car is the code and
the cdr is the point list — not as `(10 . (1.0 2.0 0.0))`.

## Program

```nim
type Program* = object
  stmts*: seq[LispNode]

proc add*(p: var Program, n: LispNode)
proc draw*(p: var Program, e: Line | Circle | Arc | ...)   ## appends entmake
proc asCommand*(p: Program, name: string,
                locals: openArray[string] = []): LispNode   ## (defun c:NAME …)
proc render*(p: Program, style = rsPretty): string
proc writeLspFile*(p: Program, path: string)
```

`asCommand` ends the body with `(princ)` so the command returns quietly.

## Verification

`tests/tsexpcheck.nim` carries a ~40-line s-expression reader used **only by
tests**: it re-reads every string this library emits and asserts balanced
parens, terminated strings, and that each atom is a token AutoLISP can read.
Every golden-output test runs its expected text through it too, so a test
cannot bless malformed output. This is the lever — one checker proves every
generated file is well-formed, instead of eyeballing each example
(**build-the-lever**).

Public API stays smaller for it: the checker is a test helper, not an export.

## Out of scope for 0.1.0, recorded so it is a decision and not an oversight

- Reading AutoLISP back into an AST (a parser). Nothing in the goal needs it.
- `(command "LINE" …)` interactive emission. `call("command", …)` covers it.
- DCL dialog generation.
- `vla-*` / ActiveX wrappers. `call()` and `raw()` cover them.
- Dimensions, hatches, blocks defined from Nim.

## Accepted deviations from this sketch

Each was proposed during implementation or review and accepted by the owner of
this document. The sketch above is updated to match; these notes say why.

1. **`sym()` accepts `1+` and `1-`.** The "a leading digit raises" rule would
   otherwise block two real AutoLISP builtins, and `call("1+", x)` is the
   obvious way to reach them. Every other leading digit still raises.
2. **`ensureLayer(LayerDef)` was added to `entities.nim`.** It wraps the layer
   `entmake` in `(if (not (tblsearch "LAYER" name)) ...)`, because `entmake`
   on a layer that already exists fails quietly and the unguarded form would
   look like it worked. `entmake(LayerDef)` is still there for callers that
   want the bare form.
3. **`Point2d` joined `Point3d` in `geom.nim`.** LWPOLYLINE vertices are 2D in
   DXF, and a 2D vertex handed a `z` would be a silently dropped coordinate.
4. **`lstFrom` and `defunBody` sit beside `lst` and `defun`.** Nim's `varargs`
   will not take a `seq`, so building a form from a computed list needs the
   `openArray` form. The pairs are three lines each.
5. **The s-expression checker is a public module, not a test helper.** The
   sketch originally kept it in `tests/` to hold the public surface down. That
   was wrong about who asks the question: a user generating a `.lsp` wants to
   know AutoCAD can read it *before* loading it, which the test suite cannot
   answer for them. It is `src/autolisp/sexpcheck.nim`, with
   `tools/lspcheck.nim` and `./dev check FILE...` over it.
   `tests/tsexpcheck.nim` stays as the unittest wrapper holding `golden`.

## Known risks carried into 0.1.0

- **File encoding.** The emitter writes UTF-8 with no BOM. AutoCAD releases
  that read `.lsp` in the system ANSI codepage will garble Japanese text.
  At design time this could not be tested against real AutoCAD, so it stays a
  risk for older releases rather than a fix; if it bites, the fix is a BOM or
  Shift-JIS output. (Subsequently, the `.lsp` files generated in `out/` were
  verified to load and run normally in AutoCAD 2024.)
- **Pretty-printer width.** `prettyWidth` counts runes, not display cells, so
  a line of wide Japanese glyphs can overrun 78 columns. Cosmetic.
- **`ifx(test, then, otherwise = nil)`.** A Nim-`nil` `LispNode` means "no
  else branch" in that one signature and is an error everywhere else. The
  renderer raises on any nil reference it meets, so the failure is loud, but
  the overloading of `nil` against `LispNil` is a wart.

## Sources

- https://techshelps.github.io/AutoLispTutorial/autolispexp_enti.html — group
  code 50 is the start angle in radians, 51 the end angle.
- http://www.jefferypsanders.com/autolispexp_enti.html — same entity-list
  reference.
- https://forums.autodesk.com/t5/visual-lisp-autolisp-and-general/assoc-50/td-p/805022
  — code 50 rotation is in radians, so a degree filter must convert.
