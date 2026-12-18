# 0004: Dimensions, hatching and block definitions

Status: implemented for milestone 0.6 (see `docs/roadmap.md`). The first
real-machine check passed on 2026-12-17; the check of the geometry links
below is pending.

## Decision

All three are made with `entmake`, like every other entity, so the preview
and grader can read them back and the drawing does not depend on command
prompts. The one exception is the pass that ties dimensions to the geometry
(below): it runs `DIMREASSOCIATE` after everything is drawn.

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
and the warnings `ref.unknown_block`, `jis.layer_use` (dimensions and
hatching belong on `THIN`) and `dim.unattached` (no drawn geometry where the
dimension measures).

## Tying dimensions to the geometry

The 0.6 gate asks for associative dimensions. The DIMENSION objects above are
editable dimensions (grips, style, override, a value that follows its
definition points), and the first check confirmed that. On top of that, each
dimension is now tied to the geometry it measures (`DIMASSOC` 2), so moving or
stretching the part updates it.

`entmake` cannot write that link: AutoCAD keeps it in an AcDbDimAssoc object
that only its dimension commands create. So the command makes every
dimension with `entmake` as before, keeps it in a local from `(entlast)`, and
once everything is drawn runs `DIMREASSOCIATE` on it, answering the prompts
with object snaps at the points the spec already gives:

- `dim-linear`: `_end` at `from` and `to` when a line end, arc end or
  polyline vertex is there; `_cen`, picked on the curve, when a circle or arc
  centre is.
- `dim-diameter`, `dim-radius`: a pick on the circle or arc with that centre
  and radius, a quarter turn away from the dimension's own line (inside the
  arc's span for an arc).

`src/autolisp/spec/attach.nim` finds that geometry in the spec: top-level
lines, polylines, arcs and circles, and those inside inserts of blocks the
spec defines (placed by the insert's point, base, scale and rotation). A
point with nothing drawn under it is the warning `dim.unattached`; that
dimension is still drawn, but left out of the pass, so a snap that cannot
find anything never reaches the command line. The sheet's border and
anything already in the drawing do not count.

The pass (`src/autolisp/dimassoc.nim`) depends on the command line, so it is
written defensively:

- Object snaps only see what is on screen: `ZOOM W` to the picks first,
  `ZOOM P` after.
- `OSMODE` 0 so running snaps do not add to the explicit ones, `OSOPTIONS`
  bit 1 so snaps ignore the hatch, which shares the section's corners, and
  `CMDECHO` 0. A local `*error*` puts all three back if the command is
  cancelled.
- Points go through `(trans pt 0 1)`: command input is in the current UCS.
- After each `DIMREASSOCIATE`, Enter until `CMDACTIVE` is 0. Enter means
  "<next>" at every one of its prompts, so a snap that finds nothing leaves
  that dimension as it was instead of feeding the rest of the input to the
  wrong prompt.

The preview and the grader read only the `entmake` records, so they do not
change. If the command line is ever unwanted, dropping the pass leaves the
same drawing with free-standing dimensions.

## Values to verify

`jis.nim` marks them. Against JIS Z 8317-1: the arrow length (3 mm), the gap
between the feature and the extension line (1 mm), how far the extension line
runs past the dimension line (2 mm). The hatch spacing of 3.175 mm on paper is
ANSI31's; JIS asks only for thin lines, preferably at 45°.

## Real-machine check (the 0.6 gate)

### First check: passed 2026-12-17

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

All six held.

### Second check: the geometry links, passed 2026-12-18

Same drawing and steps, with the new `.lsp`. Confirm:

- No error, the view and the object snap settings (`OSMODE`, `OSOPTIONS`)
  are as before `BUSHING`, and the command line shows no leftover prompt.
  Running `BUSHING` a second time gives no error either.
- `LIST` on each of the seven dimensions says "Associative: Yes" (or
  `PROPERTIES` → Misc → Associative: Yes).
- Move the small polyline at x 40 … 50, y 37 … 40 up by 5 with `MOVE`: the
  ⌀80 dimension reads ⌀85 and the 10 dimension moves up with it. (The hatch
  is non-associative and stays; undo afterwards.)
- Scale the ⌀65 pitch circle about its centre to radius 35: the dimension
  reads ⌀70.
- The 4-⌀9 dimension follows the hole block at x -37.5 when that insert is
  moved. Associating to geometry inside a block reference is the step most
  likely to differ between versions; if it fails, note what `DIMREASSOCIATE`
  printed.

All five held, with no error, including the 4-⌀9 link into the HOLE9
block reference. The 0.6 gate is met.
