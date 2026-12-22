# 0005: JIS parts and symbols

Status: implemented for milestone 0.7, part 1 (see `docs/roadmap.md`). The
real-machine check below is pending. Part 2 is the evaluation set of 20
tasks, the milestone's gate.

## Decision

A part is a spec entity that expands into the entities the spec already
has. `spec/parts.nim` replaces each part with lines, circles, arcs,
polylines, text, hatches and dimensions before building. Building, the
preview, the dimension links and the grader then see only ordinary
entities, so none of them needs code for a part. A part is a feature or a
symbol that JIS defines by a few numbers. The expansion supplies the sizes
from tables, the layers and the centre lines.

- **Parts need a `sheet`.** Their paper sizes (lettering 3.5 mm, arrows 3 mm,
  centre lines 3 mm past the outline) are multiplied by the scale factor.
  Their layers are the standard ones. A part has no `layer`, `color` or
  `linetype`, and cannot go in a block. Without a sheet the error is
  `part.needs_sheet`.
- **`hole`**, seen end-on: a drilled hole (`dia`), a bolt clearance hole
  (`bolt`, JIS B 1001 class 2), or a tapped hole (`thread`). JIS B 0002
  draws a tapped hole as a thick circle at the minor diameter and a thin
  3/4 circle at the major diameter, with the gap at the top right. A
  counterbore or countersink adds a circle. `counterbore: {}` with `bolt`
  takes the cap-screw sizes. `callout` adds a diameter dimension on the
  drill circle or the major arc, carrying the note (`4×⌀9キリ
  ⌀14深ザグリ深さ8.6`, `M10深さ15`). That dimension is tied to the drawn
  circle like any other.
- **`thread`**, an external thread seen from the side: thin lines at the
  minor diameter and a thick thread-end line. The major diameter is the
  part's outline, which the spec draws anyway.
- **`keyway`**, a shaft or hub section with a JIS B 1301 parallel-key keyway
  sized from the shaft diameter. The outline is the long arc and an open
  polyline for the notch. A shaft section can be hatched; its boundary
  follows the arc in 48 chords.
- **`surface`, `datum`, `leader`** are drawn on `THIN` as lines, polylines,
  text and SOLID hatches. A datum letter is always upright.
- **`gtol`** is an AutoCAD TOLERANCE entity, so the frame stays editable.
  Its text uses the gdt.shx codes (`{\Fgdt;j}%%v{\Fgdt;n}0.2%%v%%vA`), and the
  JIS dimension style gives its size. Its optional `leader` expands like a
  `leader`, with the arrow at the last point.
- **Dimension tolerances** are a `tolerance` field on every dimension,
  written into the text override after the value: stacked deviations
  `{\H0.7x;\S+0.1^-0.05;}`, `%%p0.05`, or a fit class such as `H7`.
- **HATCH** gains `"pattern": "SOLID"` for the filled arrows, dots and datum
  triangles.

New checks: `part.needs_sheet`, `part.size` (exactly one of `dia`, `bolt`,
`thread`), `part.invalid`, `part.out_of_range` (no key for that shaft),
`tolerance.form`, `value.fit`, and the warning `jis.gtol_datum`. A part
outside the border gives `jis.outside_frame`, judged by what it draws.

### Not chosen

- **Parts as blocks.** A block per hole size would keep the drawing small,
  but a dimension tied into a block reference was the least certain item of
  the 0.6 check, and the callout must reach the circle. Expanded entities
  keep each part as plain geometry that can be edited.
- **LEADER / MLEADER entities.** Their `entmake` form depends on the
  annotation scale and the leader style. Lines and solid fills draw the same
  thing with no version risk.
- **Unicode GD&T symbols in TEXT.** MS Gothic lacks several of them, and the
  frame would not be one object.

## Values to verify

`jisparts.nim` marks these values: the thread table (JIS B 0205), the
clearance holes (JIS B 1001), the counterbore sizes (common practice for
JIS B 1176 screws), the key table (JIS B 1301), the gdt.shx characters, and
the surface symbol proportions (JIS B 0031). The callout wording also needs
checking against JIS B 0001: キリ, 深ザグリ, 皿ザグリ, 深さ and the × for the
count.

## Real-machine check

Build the examples (`./dev examples`). In a new drawing, load
`out/cover_plate_a3.spec.lsp` and run `COVERPLATE`. Then in another new
drawing, load `out/shaft_a3.spec.lsp` and run `SHAFT`. Confirm:

- No error, and a second run of each command gives none either.
- Cover plate: the four counterbored holes show two circles each, with
  centre lines. The callout reads `4×⌀9キリ ⌀14深ザグリ深さ8.6`. The M10
  hole shows a thick inner circle and a thin 3/4 outer circle, with the
  callout `M10深さ15`.
- The position frame is one TOLERANCE object showing the position symbol,
  `⌀0.2` and `A`, and double-clicking it opens the frame editor. The datum
  triangle is filled.
- `120±0.1` and `80±0.1` show ±. The 50 dimension shows `+0.05` over `-0.02`
  in smaller text.
- The surface symbol `Ra 3.2` stands on the top edge with its bar. The
  leader `焼入れ` ends in a dot.
- Shaft: the M16 thread shows thin minor-diameter lines and a thick end
  line. The A-A section shows the keyseat, 8 wide, hatched outside the
  keyseat. The dimensions read `⌀30 0/-0.021`, `⌀25h7` and `8N9`.
- `LIST` on the hole callouts says Associative: Yes.

The least certain items are the TOLERANCE entity (the `entmake` form and
the gdt.shx codes) and the stacked tolerance text.

### Cover plate: passed 2026-12-22 (AutoCAD 2027)

`COVERPLATE` drew with no error, and the screenshot showed every cover-plate
item above: the four counterbored holes with centre lines and the
`4×⌀9キリ ⌀14深ザグリ深さ8.6` callout, the M10 hole with `M10深さ15`, the
position frame with the symbol, `⌀0.2` and `A`, the filled datum triangle,
`120±0.1` and `80±0.1`, the stacked `+0.05`/`-0.02` on 50, `Ra 3.2` on the top
edge and the `焼入れ` leader. The same session reloaded `bushing_a3` (0.6)
and it still drew as before.

### Shaft: passed 2026-12-22 (AutoCAD 2027)

`SHAFT` drew with no error. The screenshot showed the M16 thread with its
minor-diameter lines and end line, the A-A section hatched with the 8 wide
keyseat left open, `⌀30` with the stacked `0`/`-0.021`, `⌀25h7`, `8N9`, `M16`,
`80`, `140`, `Ra 1.6` on the top edge and the title block.

A second and later run of `COVERPLATE` and `SHAFT` gave no error. `LIST` on
the shaft's `⌀25h7` dimension showed `自動調整: はい` (the Japanese UI's
"Associative: Yes"), style `JIS` and the override `%%c<>h7`.

`LIST` on the `4×⌀9` hole callout showed `自動調整: はい` and the override
`4×<>キリ %%c14深ザグリ深さ8.6`.

Double-clicking the position frame opened the 幾何公差 dialog, and it showed
a bug: `A` sat in 公差 2, not in 1次データム. AutoCAD reads the TOLERANCE
string as fixed `%%v` fields (symbol, tolerance 1, tolerance 2, datums 1 to
3), and the string skipped tolerance 2. The frame looked right because an
empty field draws no box. Fixed by writing an empty tolerance 2 before the
datums (`{\Fgdt;j}%%v{\Fgdt;n}0.2%%v%%vA`). With the new `.lsp` the dialog
shows `⌀ 0.2` in 公差 1, 公差 2 empty and `A` in 1次データム.

Every item of the check has now held.
