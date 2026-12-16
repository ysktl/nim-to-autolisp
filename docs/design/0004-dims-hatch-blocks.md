# 0004: Dimensions, hatching and block definitions

Status: implemented for milestone 0.6 (see `docs/roadmap.md`); the
real-machine check is pending.

## Decision

All three are made with `entmake`, like every other entity, so the `.lsp`
does not depend on command prompts, OSNAP settings or the AutoCAD version's
command options, and the preview and grader can read them back.

- **Dimensions** are DIMENSION entities (`dim-linear` with `direction`
  horizontal / vertical / aligned, `dim-diameter`, `dim-radius`). The spec
  gives the measured points and where the dimension line goes; AutoCAD
  builds the arrows, extension lines and value from the DIMSTYLE when the
  entity is made (group 2, the anonymous block, is left out). Text is the
  measured value unless `text` overrides it, with `<>` standing for the value.
- **DIMSTYLE `JIS`** comes with a `sheet`, after the `JIS` text style. Sizes
  are on paper and `DIMSCALE` is the scale factor, as with `LTSCALE`. Its text
  style is a handle (group 340), which only the running drawing knows, so the
  record is `(entmake (append '(...) (list (cons 340 (tblobjname "STYLE" "JIS")))))`.
  `readback` reads the quoted part.
- **Hatching** is a HATCH of closed polyline boundary paths with the ANSI31
  pattern (thin lines at 45°, JIS section lining), non-associative. The
  pattern line is written out (angle, offset `(0, 3.175 × scale)` turned by
  the line angle) so it does not rely on reading `acadiso.pat`. Boundaries
  fill by odd parity: a loop inside another is a hole, a separate loop is
  filled too. With a `sheet` the scale defaults to the scale factor.
- **Blocks** are defined in a top-level `blocks` array: `BLOCK`, the
  entities, `ENDBLK`, only if the drawing lacks the block. Blocks hold
  geometry, text and hatches; dimensions and nested inserts stay at the top
  level. An `insert` of a block not in `blocks` is a warning, not an error,
  because the drawing may already have it.

New checks: `geom.degenerate` for a dimension that measures 0 and for a
boundary with no area, `block.unsupported_entity`, `ref.duplicate_block`,
and the warnings `ref.unknown_block` and `jis.layer_use` (dimensions and
hatching belong on `THIN`).

## What "associative" means here

The 0.6 gate in the roadmap says the dimensions must be editable as
associative dimensions. These are true DIMENSION objects: their grips,
DIMSTYLE, text override and measured value all work in AutoCAD, and moving a
definition point updates the value. They are not tied to the geometry
(`DIMASSOC` 2): that link is made by AutoCAD's dimension commands with object
snaps, or afterwards by `DIMREASSOCIATE`, and cannot be written with
`entmake`. If geometry links are required, the next step is a
`(command "_.DIMREASSOCIATE" ...)` pass, at the cost of depending on the
command line.

## Values to verify

`jis.nim` marks them. Against JIS Z 8317-1: the arrow length (3 mm), the gap
between the feature and the extension line (1 mm), how far the extension line
runs past the dimension line (2 mm). The hatch spacing of 3.175 mm on paper is
ANSI31's; JIS asks only for thin lines, preferably at 45°.

## Real-machine check (the 0.6 gate)

Build `examples/bushing_a3.json` (`./dev examples` writes
`out/bushing_a3.spec.lsp`), load it in a new drawing, run `BUSHING`, then
confirm:

- No error, and running `BUSHING` a second time gives none either.
- `DIMSTYLE`: a `JIS` style exists with text style `JIS`, text 3.5 and
  closed filled arrows. The values read ⌀80, ⌀30, ⌀50, 10, 40, 4-⌀9 and ⌀65.
- Select a dimension: it is one DIMENSION object (not lines). Drag a
  definition-point grip and the value changes. `PROPERTIES` shows the
  dimension style `JIS` and lets you edit it.
- The section shows 45° hatching inside the four regions only, not in the
  bore or the holes, and `LIST` on it says pattern ANSI31.
- `INSERT` lists block `HOLE9`; the four holes are block references, and
  each shows its circle and short centre lines.
- The title block text shows in MS Gothic without setting the font by hand
  (the fix from the 0.5 check).
