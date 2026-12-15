# Writing a drawing spec

You describe a 2D drawing as JSON. The tool checks it, tells you exactly what
is wrong, and turns a valid spec into an AutoLISP `.lsp` file that draws it
in AutoCAD. You never write AutoLISP or Nim.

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

## Limits today

- Without a `sheet`, only `Continuous` is safe as a linetype: other
  linetypes must already be loaded in the drawing, or AutoCAD will not
  create the layer. With a `sheet`, the standard layers bring their own
  linetypes.
- There are no dimension objects, hatches or block definitions yet. Draw a
  dimension as a line plus a `text` value if the task needs one.
- `insert` places a block that must already exist in the drawing.

## Common mistakes

- Writing an angle as a bare number (`"start": 90`): use `{"deg": 90}`.
- Drawing a circle by diameter: `radius` is half the diameter.
- Using a layer without declaring it: add `{"name": "..."}` to `layers`.
- A real where an integer is required (`"color": 3.0`): write `3`.
- Placing a mirrored or rotated copy by hand and slipping a sign: check the
  preview, and keep features symmetric about the origin when the part is.
