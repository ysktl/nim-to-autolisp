# 0003: JIS sheet, linetypes, text style and standard layers

Status: implemented for milestone 0.5 (see `docs/roadmap.md`). The
real-machine check passed on 2026-12-16, with one caveat: the Japanese text
showed only after the font of the `JIS` style was set by hand in AutoCAD.

## Decision

A spec with `sheet` follows the JIS conventions. The `.lsp` brings everything
it needs, so it draws the same way on any AutoCAD 2018 or later, whatever is
installed or already loaded:

1. `(setvar "LTSCALE" k)`, where `k` is the scale denominator over numerator.
2. `JIS_HIDDEN`, `JIS_CENTER`, `JIS_PHANTOM` as LTYPE records, defined in the
   `.lsp` (not loaded from `acadiso.lin`, whose contents and units differ by
   install), each only if absent.
3. A `JIS` text style on `msgothic.ttc`, only if absent.
4. Standard layers with colour, linetype and lineweight (OUTLINE, THIN,
   HIDDEN, CENTER, PHANTOM, FRAME, TITLE), only if absent.
5. The user's layers, then the sheet: paper edge, border, centre marks, title
   block. Then the entities; text defaults to the `JIS` style.

The part is drawn full size; the sheet is enlarged by `k` around
`sheet.center`. This keeps every coordinate in the spec a real part
dimension, which is what dimensions (0.6) will measure.

Everything is in `src/autolisp/jis.nim`, usable from Nim too
(`addStandards`, `addSheet`). JIS rules that do not block a build are
warnings: `jis.scale_not_recommended`, `jis.text_height`, `jis.no_layer`,
`jis.outside_frame`.

## Sources and what is still to verify

`jis.nim` marks each value. Confirmed from public summaries (2026-12-16):
A-series sizes and the 20 / 10 mm border (JIS Z 8311 = ISO 5457), centre marks,
the 0.13–2 mm line series used thin : thick = 1 : 2 (JIS Z 8312 = ISO 128-20),
the usage of line types, and the A:B scale notation (JIS Z 8314).

To verify against the JIS text before 1.0: the dash/gap/dot lengths (taken
from ISO 128-20: dash 12d, gap 3d, long dash 24d, with d = 0.25 mm), the
lettering heights (JIS Z 8313), the full list of recommended scales, how far a
centre mark reaches inside the border, and the title block layout (ISO 7200
limits its width to 180 mm; ours is 140 mm). The third-angle projection
symbol is written as text until its geometry is verified.

## The text style's font

The first version wrote only the font file, `(3 . "msgothic.ttc")`. A `.ttc`
holds several faces (MS Gothic, MS PGothic, MS UI Gothic), and AutoCAD stores
the face of a TrueType style as the family name in the style's `ACAD` xdata,
`(1000 . family)` and `(1071 . flags)` (bold `0x2000000`, italic `0x1000000`,
charset in bits 8–15, pitch and family in bits 0–7). Without it the 0.5 check
needed the font set by hand. The style now carries
`(-3 ("ACAD" (1000 . "MS Gothic") (1071 . 32817)))`: Shift-JIS charset
(128), fixed pitch, modern family. Whether AutoCAD matches the English
family name or needs the localised `ＭＳ ゴシック` is to be confirmed on the
next real-machine check. A drawing that already has a `JIS` style keeps it:
purge or rename it before checking.

## Choices that may change

- Thick 0.5 mm / thin 0.25 mm. Larger sheets may want 0.7 / 0.35.
- `msgothic.ttc`: present on Japanese Windows. An `.shx` font with a big
  font would avoid the TrueType dependency.
- `LTSCALE` is a drawing-wide setting; the `.lsp` overwrites it.

## Real-machine check (the 0.5 gate)

Build `examples/flange_a3.json` (`./dev examples` writes
`out/flange_a3.spec.lsp`), load it in AutoCAD, run `FLANGE`, then confirm:

- `LAYER`: the seven standard layers with their colours, linetypes and
  lineweights; with `LWDISPLAY` on, outlines are visibly thicker.
- `LINETYPE`: `JIS_CENTER` etc. exist; the pitch circle and centre lines show
  long-dash dot.
- The border measures 400 × 277 (`DIST` across its corners) and the paper
  edge 420 × 297.
- The title block text is in MS Gothic and the Japanese reads correctly.
- Running `FLANGE` a second time in the same drawing gives no errors.
