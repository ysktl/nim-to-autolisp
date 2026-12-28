# Writing a drawing spec

You describe a 2D drawing as JSON. The tool checks it, tells you exactly what
is wrong, and turns a valid spec into an AutoLISP `.lsp` file that draws it
in AutoCAD. You never write AutoLISP or Nim.

Every field of the schema, in Japanese: [drawing-spec-ja.md](drawing-spec-ja.md).

## A spec at a glance

```json
{"specVersion": 1, "command": "PLATE",
 "sheet": {"size": "A4", "scale": "1:1", "title": {"name": "プレート", "number": "A-001"}},
 "entities": [
   {"type": "polyline", "layer": "OUTLINE", "closed": true,
    "vertices": [[-50, -30], [50, -30], [50, 30], [-50, 30]]},
   {"type": "dim-linear", "layer": "THIN", "from": [-50, -30], "to": [50, -30],
    "at": [0, -45], "direction": "horizontal"}]}
```

`specVersion` (always 1), `command` and `entities` are required.

## Workflow

1. Read the schema (`describe_schema`, or `autolispc schema`).
2. Write the spec.
3. Validate it (`validate_spec`). Every problem comes back at once, each with
   a `path` (`entities[3].radius`), a `code`, a `message` and a `hint`. Fix
   all of them, then validate again. Do not guess: the `hint` says what to do.
4. Preview it (`preview_svg`) and look at the picture. Validation proves the
   spec is well formed, not that it draws the right part.
5. Build it (`build_lsp`). The same spec always gives the same bytes.

## Conventions

- Units are millimetres. +X is right, +Y is up. Put the part's datum (a
  centre or a corner) at the origin; it makes the numbers easy to check.
- Points are `[x, y]` (or `[x, y, z]`, z defaults to 0). Polyline vertices
  are `[x, y]` only.
- Angles always carry their unit: `{"deg": 90}` or `{"rad": 1.5708}`. A bare
  number is an error. Angles are measured counter-clockwise from +X.
- An arc runs counter-clockwise from `start` to `end`. A quarter arc in the
  upper-right quadrant is `start: {"deg": 0}`, `end: {"deg": 90}`.
- `text` is placed by its left baseline point. `mtext` is placed by
  `attachment` (default `top-left`) and breaks lines at `\P`.
- A closed outline is one `polyline` with `"closed": true`, not four lines.
- Every layer an entity uses must be declared in `layers`, except `"0"`.
  Colour on the layer, not on each entity, unless one entity must differ.
- The spec runs as one AutoCAD command; `command` is its name (letters,
  digits, `_`, `-`).

## A JIS drawing sheet

For a part drawing, add a `sheet`. It gives you the JIS conventions for free:

```json
"sheet": {"size": "A3", "scale": "1:2",
          "title": {"name": "段付き軸", "number": "A-001", "material": "S45C",
                    "drawnBy": "...", "date": "2026-12-16"}}
```

- Draw the part **full size** in millimetres, centred on the origin (or on
  `sheet.center`). The border, centre marks and title block are drawn around
  it, enlarged by the scale denominator: at 1:2 the A3 sheet is 840 × 594 in
  model units. Pick the scale so the part fits; a `jis.outside_frame` warning
  tells you it does not.
- Use the standard layers; they need no declaration and carry the JIS line
  type and thickness:

  | Layer | For | Line |
  | --- | --- | --- |
  | `OUTLINE` | visible outlines | thick continuous |
  | `THIN` | dimension, extension and leader lines, notes, hatching | thin continuous |
  | `HIDDEN` | hidden outlines | thin dashed |
  | `CENTER` | centre lines, pitch circles, axes | thin long-dash dot |
  | `PHANTOM` | imaginary lines, adjacent parts, extreme positions | thin long-dash double-dot |

  `FRAME` and `TITLE` belong to the sheet; do not draw the part on them.
- Text heights are on paper: 2.5, 3.5, 5, 7, 10, 14 or 20 mm. In the spec,
  multiply by the scale denominator: 3.5 mm at 1:2 is `"height": 7`. The
  `jis.text_height` warning names the nearest correct value.
- Prefer a recommended scale: 1:1, 1:2, 1:5, 1:10, 2:1, 5:1 (and 1:20, 10:1 ...).
- Warnings (`jis.*`) do not block the build, but a finished drawing should
  have none.

## Dimensions

Dimension the part with dimension objects, not lines and text. Put them on
`THIN`. With a `sheet` they use the `JIS` dimension style: 3.5 mm text above
the line, closed arrows, sizes scaled with the sheet.

```json
{"type": "dim-linear", "layer": "THIN", "from": [0, 0], "to": [60, 0], "at": [30, -15],
 "direction": "horizontal"},
{"type": "dim-linear", "layer": "THIN", "from": [60, 20], "to": [60, -20], "at": [75, 0],
 "direction": "vertical", "text": "%%c<>"},
{"type": "dim-diameter", "layer": "THIN", "center": [0, 0], "radius": 5.5, "text": "4-<>"},
{"type": "dim-radius", "layer": "THIN", "center": [20, 0], "radius": 3, "angle": {"deg": 135}}
```

- `from` and `to` are points on the part; `at` is any point the dimension
  line should pass through, about 10 mm (on paper) away from the outline.
  Keep a dimension out of the views and away from other dimensions: place
  the smaller ones nearer the part.
- `direction` is required: `horizontal` measures X, `vertical` measures Y,
  `aligned` measures the true distance.
- `text` replaces the value; `<>` stands for it. In a side view a diameter
  is a `dim-linear` with `"text": "%%c<>"` (⌀). `dim-diameter` and
  `dim-radius` add ⌀ and R themselves: `"4-<>"` reads 4-⌀11.
- Dimension each size once, in the view that shows it best.
- Each dimension is tied to the geometry it measures, so it follows when the
  part is edited in AutoCAD. For that, `from` and `to` must be exactly a line
  end, polyline vertex, arc end or circle centre the spec draws, and the
  `center` and `radius` of a `dim-diameter` or `dim-radius` those of a drawn
  circle or arc (in an inserted block counts). Otherwise you get the warning
  `dim.unattached`: the dimension is drawn but stays loose. Copy the
  coordinates from the geometry rather than retyping them.

## Hatching

A cut face in a section gets a `hatch` on `THIN`, plus its outline on
`OUTLINE`:

```json
{"type": "hatch", "layer": "THIN", "boundaries": [[[40, 15], [40, 28], [50, 28], [50, 25], [80, 25], [80, 15]]]}
```

- Each boundary is the list of corners, without repeating the first. Loops
  fill by odd parity: a loop inside another is a hole; separate loops are all
  filled. Leave bores, holes and the space between two cut faces out.
- `angle` turns the 45° lines: use `{"deg": 90}` for an adjacent part.

## Blocks

A feature repeated several times (a hole with its centre lines) can be a
block, defined once in `blocks` and placed with `insert`:

```json
"blocks": [{"name": "HOLE9", "entities": [
  {"type": "circle", "layer": "OUTLINE", "center": [0, 0], "radius": 4.5},
  {"type": "line", "layer": "CENTER", "from": [-7, 0], "to": [7, 0]}]}],
"entities": [{"type": "insert", "layer": "OUTLINE", "block": "HOLE9", "at": [45, 0]}]
```

Block entities are in block coordinates around `base` (default `[0, 0]`).
A block holds geometry, text and hatches; dimensions and inserts go in the
top-level `entities`.

## Tolerances on dimensions

Any dimension takes a `tolerance`, written after the value:

```json
{"type": "dim-linear", "layer": "THIN", "from": [40, 15], "to": [40, -15], "at": [105, 0],
 "direction": "vertical", "text": "%%c<>", "tolerance": {"upper": 0, "lower": -0.021}}
```

- `{"upper": 0.1, "lower": -0.05}` stacks the deviations (write `0` for a
  zero one), `{"plusMinus": 0.05}` reads ±0.05, `{"fit": "H7"}` appends a
  fit class: upper case for a hole, lower case for a shaft.
- Give exactly one of the three.

## JIS parts

Parts draw a feature the JIS way from a few numbers, on the right layers,
with centre lines. They need a `sheet` and take no `layer`, `color` or
`linetype`. Use them instead of drawing the circles yourself.

```json
{"type": "hole", "center": [-45, 25], "bolt": "M8", "counterbore": {},
 "callout": {"count": 4, "angle": {"deg": 135}}},
{"type": "hole", "center": [0, 0], "thread": "M10", "depth": 15, "callout": {}},
{"type": "keyway", "center": [150, 0], "dia": 25, "on": "shaft", "hatch": true},
{"type": "thread", "from": [-60, 0], "to": [-43, 0], "size": "M16"}
```

- `hole` is a hole seen end-on. Give exactly one size:
  - `dia`: a drilled hole of that diameter;
  - `bolt`: a clearance hole for that bolt (M8 gives ⌀9);
  - `thread`: a tapped hole, drawn as a thick minor-diameter circle and a
    thin 3/4 circle at the major diameter.

  `counterbore` (`{}` with `bolt` takes the cap-screw sizes: M8 gives ⌀14
  deep 8.6; with `dia` give `{"dia": ..., "depth": ...}`) or `countersink`
  (`{"dia": ...}`) add the seat. `callout` writes the JIS note on a diameter
  dimension: `{"count": 4}` reads 4×⌀9キリ ⌀14深ザグリ深さ8.6. Draw one
  `hole` per hole and put the callout on one of them.
- `thread` is an external thread seen from the side: thin lines at the minor
  diameter from `from` (the shaft end, on the axis) to `to`, and a thick line
  across the major diameter at `to`. Draw the shaft outline at the major
  diameter yourself.
- `keyway` is a shaft section (`"on": "shaft"`) or a hub bore (`"on": "hub"`)
  with the JIS B 1301 parallel-key keyway, sized from `dia`, facing `angle`
  (default up). `"hatch": true` hatches the shaft section.

Sizes the parts use (mm; JIS values still to be checked against the
standard text):

| Thread | M3 | M4 | M5 | M6 | M8 | M10 | M12 | M16 | M20 | M24 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Pitch | 0.5 | 0.7 | 0.8 | 1 | 1.25 | 1.5 | 1.75 | 2 | 2.5 | 3 |
| Minor ⌀ | 2.459 | 3.242 | 4.134 | 4.917 | 6.647 | 8.376 | 10.106 | 13.835 | 17.294 | 20.752 |
| Bolt hole ⌀ | 3.4 | 4.5 | 5.5 | 6.6 | 9 | 11 | 13.5 | 17.5 | 22 | 26 |
| Counterbore ⌀ × depth | 6.5 × 3.3 | 8 × 4.4 | 9.5 × 5.4 | 11 × 6.5 | 14 × 8.6 | 17.5 × 10.8 | 20 × 13 | 26 × 17.5 | 32 × 21.5 | 39 × 25.5 |

| Shaft ⌀ over … up to | 6–8 | 8–10 | 10–12 | 12–17 | 17–22 | 22–30 | 30–38 | 38–44 | 44–50 | 50–58 | 58–65 | 65–75 | 75–85 | 85–95 | 95–110 | 110–130 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Key b × h | 2×2 | 3×3 | 4×4 | 5×5 | 6×6 | 8×7 | 10×8 | 12×8 | 14×9 | 16×10 | 18×11 | 20×12 | 22×14 | 25×14 | 28×16 | 32×18 |
| t1 (shaft) | 1.2 | 1.8 | 2.5 | 3 | 3.5 | 4 | 5 | 5 | 5.5 | 6 | 7 | 7.5 | 9 | 9 | 10 | 11 |
| t2 (hub) | 1 | 1.4 | 1.8 | 2.3 | 2.8 | 3.3 | 3.3 | 3.3 | 3.8 | 4.3 | 4.4 | 4.9 | 5.4 | 5.4 | 6.4 | 7.4 |

To dimension a keyway, the notch corners are at ±b/2 across the keyway, at
`dia/2 - t1` from the centre (shaft) or `dia/2 + t2` (hub): a shaft ⌀25 at
`[150, 0]` facing up has its keyseat floor from `[146, 8.5]` to `[154, 8.5]`.

## Symbols

```json
{"type": "surface", "at": [0, 15], "value": "Ra 1.6"},
{"type": "datum", "at": [-20, -40], "letter": "A"},
{"type": "gtol", "layer": "THIN", "at": [-30, -60], "symbol": "position",
 "diameter": true, "value": "0.2", "datums": ["A"]},
{"type": "leader", "points": [[10, 0], [25, 12], [35, 12]], "arrow": "dot", "text": "焼入れ"}
```

- `surface` is the surface texture symbol with its point on the surface;
  `angle` is the direction it stands out (default 90, up from a top face;
  0 for a right-hand face). `process` is `removal` (default, the bar),
  `any`, or `no-removal` (the circle).
- `datum` puts a filled triangle on the feature at `at` and the letter in a
  square in the direction `angle` (default -90, below a bottom face).
- `gtol` is a geometric tolerance frame (an AutoCAD TOLERANCE): `at` is the
  middle of its left edge. `symbol` is one of straightness, flatness,
  circularity, cylindricity, line-profile, surface-profile, parallelism,
  perpendicularity, angularity, position, concentricity, symmetry,
  circular-runout, total-runout. Orientation, run-out, concentricity and
  symmetry need `datums`; form tolerances take none. `leader` draws a line
  from `at` through its points to the arrow at the last one, on the feature:
  `"leader": [[40, 30], [30, 10]]`.
- `leader` is a thin leader line: the arrow at the first point (`dot` when
  it starts inside a face), the `text` at the last.

## More dimensions, lines, views and parts

Added on 2026-12-28 from the gaps found while writing eval tasks 21-40. All
are optional: a spec that does not use them draws as before.

### Dimensions

```json
{"type": "dim-angular", "layer": "THIN", "center": [0, 0], "from": [45, 0],
 "to": [22.5, 38.97], "at": [60.6, 35]},
{"type": "dim-linear", "layer": "THIN", "from": [-71, 0], "to": [-71, 25], "at": [-55, 0],
 "direction": "vertical", "half": true, "text": "%%c<>"},
{"type": "dim-chain", "points": [[-160, -20], [-130, -20], [-80, -20]], "at": [-160, 30],
 "direction": "horizontal"},
{"type": "dim-baseline", "points": [[-180, -60], [-160, -20], [-130, -20]], "at": [-180, -70],
 "direction": "horizontal"},
{"type": "chamfer", "corner": [60, 0], "edges": [[0, 0], [60, 40]], "size": 1,
 "callout": {"at": [75, -10], "count": 2}}
```

- `dim-angular` measures the angle at `center` between `from` and `to`, on
  the side of the vertex where `at` is; the arc passes through `at`. Its
  tolerance is in degrees (`plusMinus`, or `upper` and `lower`).
- `half: true` on a `dim-linear` is the one-sided dimension of a half
  section: `from` on the axis, `to` on the feature. It shows the whole
  width and draws only the `to` side.
- `symbol` writes □ (`square`), S⌀ (`sphere-dia`), SR (`sphere-r`) or t
  (`thickness`) before the value. `reference: true` puts the value in
  parentheses; `basic: true` frames it (a theoretically exact dimension, no
  tolerance).
- `dim-chain` dimensions neighbouring points on one line; `dim-baseline`
  measures every point from the first and steps the lines 7 mm (on paper)
  away from the part. A loose point warns at `points[i]`.
- `chamfer` is a 45° chamfer C of a right-angled corner: the edge on OUTLINE
  (`"draw": false` when your outline already has it) and C1 or 2×C1 on a
  leader. Draw the outline round the cut corner yourself.

### Lines, symbols and the sheet

- `SPECIAL` is a layer for the special-purpose line (thick long-dash dot):
  it exists with a `sheet` and is made only when an entity uses it.
- `section-line` draws a cutting line: thin chain line, thick at the ends and
  bends, arrows in the `view` direction, the letter at each end, and `A-A` at
  `label`.
- `break-line` is a thin `freehand` (default) or `zigzag` break line.
- `surface` takes a `leader` like `gtol`: the symbol stands at `at`.
- `gtol` takes `second` (a second row: `value`, `diameter`, `datums`, and a
  `symbol` if it differs) and `common: true` (CZ after the value).
  `datum-target` draws the X, the leader and the split circle with the size
  and the letter (A1).
- `sheet.projection` (`third` or `first`) names the method in the title block
  and draws its symbol. `sheet.generalTolerance` (`{"linear": "m"}`),
  `sheet.notes` (numbered), and `sheet.surface` (`{"value": "Ra 6.3",
  "except": ["Ra 1.6"]}`) are written above the title block;
  `sheet.revisions` (`[{"mark": "A", "date": ..., "note": ...}]`) is a table
  in the top right corner. Keep the part out of these: `jis.overlaps_title`
  warns when something runs into the title block or them.

### Views

```json
"views": [
  {"name": "front", "kind": "front", "box": [[-190, -40], [-60, 60]]},
  {"name": "top", "kind": "top", "box": [[-190, 70], [-60, 130]], "projectedFrom": "front"},
  {"name": "A", "kind": "section", "box": [[0, -40], [100, 40]], "section": {"type": "full"}},
  {"name": "B", "kind": "detail", "box": [[0, 60], [80, 130]], "scale": "5:1",
   "detail": {"of": "front", "center": [-70, 0], "radius": 6, "letter": "B"}}]
```

A view is a named area (`box`) of the sheet; the entities stay in `entities`
and belong to the view whose box holds them.

- A `top`, `bottom`, `left`, `right` or `rear` view with `projectedFrom`
  warns (`jis.view_projection`) when it is on the wrong side for the sheet's
  projection (third angle unless `"projection": "first"`), or when its
  outlines do not line up with the view it is projected from.
- A `section` view warns (`jis.view_section`) when it has no hatching, a full
  or half section has hidden lines, or a partial section no `break-line`.
- A view with a `scale` is drawn enlarged by it: its dimensions show the
  actual size (DIMLFAC), so never override them with typed numbers. A
  `detail` marks its area in the other view with a thin circle and the
  letter, and writes `B (5:1)` above itself; `label` names any view.

### Parts

```json
{"type": "hole", "center": [35, 0], "thread": "M5", "depth": 10, "callout": {},
 "pattern": {"type": "polar", "center": [0, 0], "count": 6, "pitchCircle": true}},
{"type": "hole-side", "from": [-140, 20], "dir": {"deg": -90}, "thread": "M10", "depth": 15,
 "section": true},
{"type": "keyseat-side", "from": [-85, 60], "to": [-60, 60], "dia": 25, "view": "side"},
{"type": "slot", "center": [40, -35], "length": 30, "width": 10},
{"type": "outline", "circles": [{"center": [-60, 0], "radius": 20}, {"center": [40, 0], "radius": 12}]}
```

- `pattern` repeats a `hole`: `polar` about `center` (`count` holes over 360°,
  or `step` apart; the hole's own `center` is the first), `linear` by
  `offset`. Only the first gets the callout, which counts them all.
- `hole-side` is a hole from the side or in a section: hidden lines, or with
  `"section": true` outlines (a tapped hole: thick drill, thin major
  diameter up to `depth`, thick thread end). A blind hole ends in a 120°
  point; `through: true` has none. The tap drill is `depth` plus three
  pitches unless `drillDepth` says otherwise.
- `keyseat-side` is a JIS B 1301 keyseat seen across the shaft (`side`: the
  floor line at `dia/2 - t1` towards `toward`, and the ends) or from above
  (`plan`: the end-milled slot). In `side`, leave the shaft's outline open
  over the keyseat.
- `slot` is a long hole with its centre lines.
- `outline` joins bosses by their outer tangents, counter-clockwise; a
  radius 0 is a sharp corner. Only convex outlines.

## Limits today

- Without a `sheet`, only `Continuous` is safe as a linetype: other
  linetypes must already be loaded in the drawing, or AutoCAD will not
  create the layer. With a `sheet`, the standard layers bring their own
  linetypes. Parts and symbols need a `sheet`.
- Dimensions are linear, aligned, angular, diameter and radius, with chains,
  baselines, half dimensions and chamfer notes; there is no arc length or
  ordinate dimension yet.
- Hatch patterns are ANSI31 (section lining) and SOLID.
- Holes, tapped holes and keyseats can be drawn end-on and from the side;
  an external thread only from the side. A revolved or half section is
  declared on its view, but the tool does not draw it for you.
- A detail view's enlarged geometry is drawn by you; the tool scales its
  dimensions and marks the area, it does not copy the geometry.
- An `insert` of a block not in `blocks` warns: the drawing must already have it.

## Common mistakes

- Writing an angle as a bare number (`"start": 90`): use `{"deg": 90}`.
- Drawing a circle by diameter: `radius` is half the diameter.
- Using a layer without declaring it: add `{"name": "..."}` to `layers`.
- A real where an integer is required (`"color": 3.0`): write `3`.
- Placing a mirrored or rotated copy by hand and slipping a sign: check the
  preview, and keep features symmetric about the origin when the part is.
- A `dim-linear` without `direction`, or `horizontal` between two points
  with the same X: it measures 0.
- Hatching the bore of a section: the hollow is not a cut face.
- Drawing a hole's circles and centre lines by hand when a `hole` part does
  it: the part gets the JIS sizes, layers and callout right.
- A callout on every hole of a pattern: put `"callout": {"count": 4}` on one.
- Retyping a thread's minor diameter or a keyway's size: they come from the
  tables above.
