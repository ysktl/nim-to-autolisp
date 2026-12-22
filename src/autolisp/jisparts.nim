## JIS data for parts and symbols: metric threads, bolt holes and
## counterbores, parallel keys, and the sizes of the surface texture, datum
## and geometric tolerance symbols. `spec/parts.nim` draws with them.
##
## Sources, marked as in `jis.nim`: [to verify] values follow the ISO standard
## the JIS is said to adopt, or common Japanese practice, and must be checked
## against the JIS text before 1.0. [choice] is a drawing decision of ours.
## No JIS text is quoted here.

import std/[options, strutils]

type
  MetricThread* = object
    name*: string                  ## "M8"
    major*, pitch*: float          ## nominal (major) diameter and coarse pitch
  BoltHole* = object
    thread*: string
    clearance*: float              ## drill for the bolt to pass
    cboreDia*, cboreDepth*: float  ## counterbore that sinks a hex socket head cap screw
  KeySize* = object
    above*, upTo*: float           ## shaft diameters in (above, upTo]
    width*, height*: float         ## key b × h
    shaftDepth*, hubDepth*: float  ## keyway depths t1 (shaft) and t2 (hub)
  GtolSymbol* = object
    name*: string                  ## the spec's name, e.g. "position"
    gdt*: char                     ## the character for it in AutoCAD's gdt.shx
    datum*: bool                   ## needs a datum (orientation, location, run-out)
    glyph*: string                 ## a Unicode stand-in, for the preview

const
  # JIS B 0205 (= ISO 261/724) [to verify]: metric coarse threads.
  metricCoarse* = [
    MetricThread(name: "M3", major: 3, pitch: 0.5),
    MetricThread(name: "M4", major: 4, pitch: 0.7),
    MetricThread(name: "M5", major: 5, pitch: 0.8),
    MetricThread(name: "M6", major: 6, pitch: 1.0),
    MetricThread(name: "M8", major: 8, pitch: 1.25),
    MetricThread(name: "M10", major: 10, pitch: 1.5),
    MetricThread(name: "M12", major: 12, pitch: 1.75),
    MetricThread(name: "M16", major: 16, pitch: 2.0),
    MetricThread(name: "M20", major: 20, pitch: 2.5),
    MetricThread(name: "M24", major: 24, pitch: 3.0)]
  # Clearance: JIS B 1001 class 2 [to verify]. Counterbore diameter and depth
  # for JIS B 1176 cap screws: common practice [to verify].
  boltHoles* = [
    BoltHole(thread: "M3", clearance: 3.4, cboreDia: 6.5, cboreDepth: 3.3),
    BoltHole(thread: "M4", clearance: 4.5, cboreDia: 8.0, cboreDepth: 4.4),
    BoltHole(thread: "M5", clearance: 5.5, cboreDia: 9.5, cboreDepth: 5.4),
    BoltHole(thread: "M6", clearance: 6.6, cboreDia: 11.0, cboreDepth: 6.5),
    BoltHole(thread: "M8", clearance: 9.0, cboreDia: 14.0, cboreDepth: 8.6),
    BoltHole(thread: "M10", clearance: 11.0, cboreDia: 17.5, cboreDepth: 10.8),
    BoltHole(thread: "M12", clearance: 13.5, cboreDia: 20.0, cboreDepth: 13.0),
    BoltHole(thread: "M16", clearance: 17.5, cboreDia: 26.0, cboreDepth: 17.5),
    BoltHole(thread: "M20", clearance: 22.0, cboreDia: 32.0, cboreDepth: 21.5),
    BoltHole(thread: "M24", clearance: 26.0, cboreDia: 39.0, cboreDepth: 25.5)]
  # JIS B 1301 parallel keys, normal type [to verify]: the shaft diameter
  # ranges are the old reference column, still the usual way to pick a key.
  parallelKeys* = [
    KeySize(above: 6, upTo: 8, width: 2, height: 2, shaftDepth: 1.2, hubDepth: 1.0),
    KeySize(above: 8, upTo: 10, width: 3, height: 3, shaftDepth: 1.8, hubDepth: 1.4),
    KeySize(above: 10, upTo: 12, width: 4, height: 4, shaftDepth: 2.5, hubDepth: 1.8),
    KeySize(above: 12, upTo: 17, width: 5, height: 5, shaftDepth: 3.0, hubDepth: 2.3),
    KeySize(above: 17, upTo: 22, width: 6, height: 6, shaftDepth: 3.5, hubDepth: 2.8),
    KeySize(above: 22, upTo: 30, width: 8, height: 7, shaftDepth: 4.0, hubDepth: 3.3),
    KeySize(above: 30, upTo: 38, width: 10, height: 8, shaftDepth: 5.0, hubDepth: 3.3),
    KeySize(above: 38, upTo: 44, width: 12, height: 8, shaftDepth: 5.0, hubDepth: 3.3),
    KeySize(above: 44, upTo: 50, width: 14, height: 9, shaftDepth: 5.5, hubDepth: 3.8),
    KeySize(above: 50, upTo: 58, width: 16, height: 10, shaftDepth: 6.0, hubDepth: 4.3),
    KeySize(above: 58, upTo: 65, width: 18, height: 11, shaftDepth: 7.0, hubDepth: 4.4),
    KeySize(above: 65, upTo: 75, width: 20, height: 12, shaftDepth: 7.5, hubDepth: 4.9),
    KeySize(above: 75, upTo: 85, width: 22, height: 14, shaftDepth: 9.0, hubDepth: 5.4),
    KeySize(above: 85, upTo: 95, width: 25, height: 14, shaftDepth: 9.0, hubDepth: 5.4),
    KeySize(above: 95, upTo: 110, width: 28, height: 16, shaftDepth: 10.0, hubDepth: 6.4),
    KeySize(above: 110, upTo: 130, width: 32, height: 18, shaftDepth: 11.0, hubDepth: 7.4)]
  # JIS B 0021 (= ISO 1101) [to verify]: the characteristics, and the gdt.shx
  # characters AutoCAD's TOLERANCE uses for them.
  gtolSymbols* = [
    GtolSymbol(name: "straightness", gdt: 'u', glyph: "⏤"),
    GtolSymbol(name: "flatness", gdt: 'c', glyph: "⏥"),
    GtolSymbol(name: "circularity", gdt: 'e', glyph: "○"),
    GtolSymbol(name: "cylindricity", gdt: 'g', glyph: "⌭"),
    GtolSymbol(name: "line-profile", gdt: 'k', glyph: "⌒"),
    GtolSymbol(name: "surface-profile", gdt: 'd', glyph: "⌓"),
    GtolSymbol(name: "parallelism", gdt: 'f', datum: true, glyph: "∥"),
    GtolSymbol(name: "perpendicularity", gdt: 'b', datum: true, glyph: "⊥"),
    GtolSymbol(name: "angularity", gdt: 'a', datum: true, glyph: "∠"),
    GtolSymbol(name: "position", gdt: 'j', glyph: "⊕"),
    GtolSymbol(name: "concentricity", gdt: 'r', datum: true, glyph: "◎"),
    GtolSymbol(name: "symmetry", gdt: 'i', datum: true, glyph: "⌯"),
    GtolSymbol(name: "circular-runout", gdt: 'h', datum: true, glyph: "↗"),
    GtolSymbol(name: "total-runout", gdt: 't', datum: true, glyph: "⌰")]
  gdtDiameter* = 'n'               ## ⌀ in gdt.shx
  # Symbol sizes, in multiples of the lettering height h (3.5 mm on paper).
  # Surface texture, JIS B 0031 (= ISO 1302) [to verify]: legs at 60° to the
  # surface, the short one H1 = 10/7 h high, the long one H2 = 3 h.
  surfaceShortLeg* = 10.0 / 7.0
  surfaceLongLeg* = 3.0
  datumTriangle* = 1.0             ## [choice] side of the filled triangle
  datumStem* = 1.0                 ## [choice] line from the triangle to the frame
  datumFrame* = 2.0                ## [choice] side of the square with the letter
  centreLineOverrun* = 3.0         ## [choice] mm on paper a centre line runs past the outline

proc metricThread*(name: string): Option[MetricThread] =
  for t in metricCoarse:
    if t.name == name: return some(t)

proc minor*(t: MetricThread): float =
  ## Basic minor diameter D1 = d - 1.0825 P (ISO 724), to 3 decimals.
  float(int((t.major - 1.082532 * t.pitch) * 1000 + 0.5)) / 1000

proc boltHole*(name: string): Option[BoltHole] =
  for b in boltHoles:
    if b.thread == name: return some(b)

proc keyFor*(shaftDia: float): Option[KeySize] =
  for k in parallelKeys:
    if shaftDia > k.above and shaftDia <= k.upTo: return some(k)

proc gtolSymbol*(name: string): Option[GtolSymbol] =
  for s in gtolSymbols:
    if s.name == name: return some(s)

proc threadNames*(): seq[string] =
  for t in metricCoarse: result.add t.name

proc gtolNames*(): seq[string] =
  for s in gtolSymbols: result.add s.name

proc short*(x: float): string =
  ## A number as a drawing writes it: 0.05, 12, 8.6; never 8.60 or 1e-05.
  result = formatFloat(x, ffDecimal, 4)
  result = result.strip(leading = false, chars = {'0'}).strip(leading = false, chars = {'.'})
  if result == "-0" or result.len == 0: result = "0"

proc signed*(x: float): string =
  ## A tolerance deviation: +0.1, -0.05, or 0 without a sign.
  if abs(x) < 5e-5: "0" elif x > 0: "+" & short(x) else: short(x)

proc gtolText*(symbol: GtolSymbol, value: string, diameter: bool,
               datums: openArray[string]): string =
  ## The TOLERANCE string. AutoCAD reads it as fixed fields separated by %%v:
  ## symbol, tolerance 1, tolerance 2, then the primary, secondary and
  ## tertiary datum. A frame never uses tolerance 2, so the datums follow an
  ## empty field; without it the first datum lands in tolerance 2.
  result = "{\\Fgdt;" & symbol.gdt & "}%%v"
  if diameter: result.add "{\\Fgdt;" & gdtDiameter & "}"
  result.add value
  if datums.len > 0: result.add "%%v"
  for d in datums: result.add "%%v" & d
