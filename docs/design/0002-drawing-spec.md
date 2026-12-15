# 0002: the JSON drawing spec and `autolispc`

Status: implemented for milestone 0.2 (see `docs/roadmap.md`).

## Problem

The only way in was Nim code. An AI agent writing Nim has to compile to find
its mistakes, and a compile error does not say where in the drawing the
mistake is. The roadmap decided (2026-12-15) that agents write a declarative
JSON spec instead, and that the library validates it, returns every problem
in a structured form, and only then emits `.lsp`.

## Shape

```json
{"specVersion": 1, "command": "HELLO", "comment": "...",
 "layers": [{"name": "HELLO", "color": 3}],
 "entities": [{"type": "line", "layer": "HELLO", "from": [0, 0], "to": [100, 50]}]}
```

- `specVersion` is required and separate from the package version. A breaking
  change to the spec bumps it; `validateSpec` rejects versions it does not read.
- Points are `[x, y]` or `[x, y, z]`; LWPOLYLINE vertices are `[x, y]` only.
- Angles are `{"deg": n}` or `{"rad": n}`. A bare number is an error
  (`angle.unit`): the unit is never implied, mirroring `Radians`/`Degrees`.
- An entity's `layer` must be `"0"` or declared in `layers` (`ref.unknown_layer`).
  `entmake` would create a missing layer silently with default properties,
  which is never what a drawing standard wants.
- The command becomes `(defun c:COMMAND () ...)`: layers first, entities in
  order. The output is the same text the Nim API produces for the same
  calls; `scripts/check-spec-parity.sh` enforces that byte for byte against
  every `examples/*.nim` that has a `.json` twin.

0.2 covers the entity level only. Sheets, scale, views and JIS parts
(roadmap 0.5 onward) will be added as new top-level keys and new item
types, without changing what existing keys mean.

## One table, three readers

`src/autolisp/spec/model.nim` describes every field once: kind, required,
numeric rule, range, default, doc. Three things read it:

- `validate.nim` checks a spec against it,
- `build.nim` takes defaults from it (`field`),
- `schema.nim` generates the JSON Schema from it.

A field added to the table appears in all three. Rules a JSON Schema cannot
state (distinct line points, declared layers, duplicate layers) live only in
`validate.nim`. `tests/tspec.nim` fails if the committed
`schema/drawing-spec.schema.json` differs from the generated one.

## Diagnostics

`validateSpec` never stops at the first problem. Each `Diagnostic` has
`severity`, `path` (`entities[3].radius`, empty for the root), a stable dotted
`code` (`schema.*`, `value.*`, `geom.*`, `ref.*`, `name.*`, `angle.unit`,
`spec.version`, `json.syntax`), `message`, and `hint`. The checker's `err`
takes `hint` as a required argument, so a diagnostic without a fix cannot be
written. An unknown field or type suggests the nearest valid name (edit
distance ≤ 2).

Messages stay English until after 1.0.0 (decided 2026-12-16); a refactor
after 1.0.0 may localise them. `code` is the contract, so that change will
not break an agent that matches on codes.

A spec with no error diagnostics is safe to build: `buildSpec` re-validates
and raises `AutoLispError` otherwise, so the smart constructors never raise
on a validated spec.

## CLI

```
autolispc validate SPEC          # JSON report; exit 1 if any error
autolispc build SPEC [-o OUT]    # .lsp to OUT or stdout; report on failure
autolispc preview SPEC [-o OUT]  # SVG preview to OUT or stdout
autolispc schema                 # the JSON Schema
```

`SPEC` may be `-` for stdin. Exit codes: 0 ok, 1 the spec has errors, 2 usage
or I/O. In this repo: `./dev cli validate examples/hello_line.json`.

## Preview

`previewSvg(p: Program)` (`src/autolisp/preview.nim`) reads the
`(entmake '(...))` forms back out of the finished program, so the preview
shows exactly what the `.lsp` draws, and a Nim-built program previews the
same way as a JSON one. Drawing units become SVG user units with +Y up
(y is negated); strokes do not scale. ByLayer colour and linetype resolve
through the LAYER records the program makes. ACI 7 draws black on the white
sheet. Text width is estimated (0.6 × height per character) and drawn in a
generic font; INSERT shows a cross, since block contents live in the drawing.
Linetypes are drawn by name: HIDDEN/DASHED dashed, CENTER/DASHDOT dash-dot,
PHANTOM dash-dot-dot. `scripts/check-spec-parity.sh` writes `out/<name>.svg`
for every example spec.
