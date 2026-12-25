import std/[json, os, strutils, unittest]
import autolisp

proc diagnose(text: string): seq[Diagnostic] =
  let spec = parseSpec(text, result)
  if not spec.isNil: result.add validateSpec(spec)

proc wrap(entities: string, layers = """[{"name": "L"}]"""): string =
  """{"specVersion": 1, "command": "T", "layers": """ & layers &
    """, "entities": [""" & entities & "]}"

# Each broken spec must produce exactly these (path, code) errors, in order.
# This table grows toward the 0.3 gate: 30 broken specs, every error at the
# right place.
const broken: seq[tuple[name, spec: string, expected: seq[(string, string)]]] = @[
  ("not json", "{bad", @{"": "json.syntax"}),
  ("not an object", "[1]", @{"": "schema.type"}),
  ("missing everything", "{}", @{"specVersion": "schema.required",
    "command": "schema.required", "entities": "schema.required"}),
  ("wrong version", """{"specVersion": 2, "command": "T", "entities": []}""",
    @{"specVersion": "spec.version"}),
  ("bad command", """{"specVersion": 1, "command": "c:T", "entities": []}""",
    @{"command": "name.invalid"}),
  ("unknown root key", """{"specVersion": 1, "command": "T", "entites": []}""",
    @{"entites": "schema.unknown_field", "entities": "schema.required"}),
  ("unknown type", wrap("""{"type": "circel", "center": [0, 0], "radius": 1}"""),
    @{"entities[0].type": "schema.enum"}),
  ("missing type", wrap("""{"center": [0, 0]}"""), @{"entities[0].type": "schema.required"}),
  ("zero radius", wrap("""{"type": "circle", "center": [0, 0], "radius": 0}"""),
    @{"entities[0].radius": "value.not_positive"}),
  ("missing radius", wrap("""{"type": "circle", "center": [0, 0]}"""),
    @{"entities[0].radius": "schema.required"}),
  ("bare angle", wrap("""{"type": "arc", "center": [0, 0], "radius": 1, "start": 0, "end": {"deg": 90}}"""),
    @{"entities[0].start": "angle.unit"}),
  ("string number", wrap("""{"type": "circle", "center": ["0", 0], "radius": 1}"""),
    @{"entities[0].center[0]": "schema.type"}),
  ("1d point", wrap("""{"type": "point", "at": [1]}"""), @{"entities[0].at": "schema.type"}),
  ("3d vertex", wrap("""{"type": "polyline", "vertices": [[0, 0], [1, 1, 1]]}"""),
    @{"entities[0].vertices[1]": "schema.type"}),
  ("one vertex", wrap("""{"type": "polyline", "vertices": [[0, 0]]}"""),
    @{"entities[0].vertices": "geom.too_few_vertices"}),
  ("degenerate line", wrap("""{"type": "line", "from": [1, 1], "to": [1, 1, 0]}"""),
    @{"entities[0].to": "geom.degenerate"}),
  ("undeclared layer", wrap("""{"type": "point", "at": [0, 0], "layer": "X"}"""),
    @{"entities[0].layer": "ref.unknown_layer"}),
  ("bad layer name", wrap("", """[{"name": "A/B"}]"""), @{"layers[0].name": "name.invalid"}),
  ("duplicate layer", wrap("", """[{"name": "A"}, {"name": "A"}]"""),
    @{"layers[1].name": "ref.duplicate_layer"}),
  ("layer color 0", wrap("", """[{"name": "A", "color": 0}]"""),
    @{"layers[0].color": "value.out_of_range"}),
  ("real colour", wrap("""{"type": "point", "at": [0, 0], "color": 3.0}"""),
    @{"entities[0].color": "schema.type"}),
  ("typo field", wrap("""{"type": "point", "at": [0, 0], "layr": "L"}"""),
    @{"entities[0].layr": "schema.unknown_field"}),
  ("bad attachment", wrap("""{"type": "mtext", "text": "a", "at": [0, 0], "height": 1, "attachment": "center"}"""),
    @{"entities[0].attachment": "schema.enum"}),
  ("negative width", wrap("""{"type": "mtext", "text": "a", "at": [0, 0], "height": 1, "width": -1}"""),
    @{"entities[0].width": "value.negative"}),
  ("lineweight out of range", wrap("""{"type": "point", "at": [0, 0], "lineweight": 300}"""),
    @{"entities[0].lineweight": "value.out_of_range"}),
  ("closed as a string", wrap("""{"type": "polyline", "vertices": [[0, 0], [1, 1]], "closed": "yes"}"""),
    @{"entities[0].closed": "schema.type"}),
  ("comment not a string", """{"specVersion": 1, "command": "T", "comment": 1, "entities": []}""",
    @{"comment": "schema.type"}),
  ("entities not an array", """{"specVersion": 1, "command": "T", "entities": {}}""",
    @{"entities": "schema.type"}),
  ("angle with two units", wrap("""{"type": "text", "text": "a", "at": [0, 0], "height": 1, "rotation": {"deg": 1, "rad": 1}}"""),
    @{"entities[0].rotation": "angle.unit"}),
  ("every error collected", wrap("""{"type": "circle", "center": [0, 0], "radius": -1},
                                   {"type": "text", "text": 1, "at": [0, 0], "height": 0}"""),
    @{"entities[0].radius": "value.not_positive", "entities[1].text": "schema.type",
      "entities[1].height": "value.not_positive"})]

suite "spec validation":
  for c in broken:
    test c.name:
      var got: seq[(string, string)]
      for d in diagnose(c.spec):
        check d.severity == sevError
        check d.message.len > 0
        check d.hint.len > 0
        got.add (d.path, $d.code)
      check got == c.expected

  test "a valid spec has no diagnostics":
    check diagnose(wrap("""{"type": "line", "layer": "L", "from": [0, 0], "to": [1, 0]}""")).len == 0

  test "an unknown field suggests the closest name":
    let d = diagnose(wrap("""{"type": "circle", "center": [0, 0], "radus": 1}"""))
    check d[0].hint.startsWith("did you mean \"radius\"?")

  test "buildSpec refuses a spec with errors":
    expect AutoLispError: discard buildSpec(parseJson("{}"))

suite "spec build":
  test "omitted fields take their defaults":
    let p = buildSpec(parseJson(wrap(
      """{"type": "mtext", "text": "a", "at": [1, 2], "height": 3}""", "[]")))
    check render(p, rsCompact) ==
      "(defun c:T () (entmake '((0 . \"MTEXT\") (100 . \"AcDbEntity\") (100 . \"AcDbMText\") " &
      "(10 1.0 2.0 0.0) (40 . 3.0) (71 . 1) (1 . \"a\") (50 . 0.0))) (princ))\n"

  test "degrees and radians reach the same angle":
    let a = render(buildSpec(parseJson(wrap(
      """{"type": "text", "text": "a", "at": [0, 0], "height": 1, "rotation": {"deg": 180}}""", "[]"))))
    let b = render(buildSpec(parseJson(wrap(
      """{"type": "text", "text": "a", "at": [0, 0], "height": 1, "rotation": {"rad": 3.141592653589793}}""", "[]"))))
    check a == b

  test "the same spec always renders the same bytes":
    for f in walkFiles("examples/*.json"):
      let spec = readFile(f)
      check render(buildSpec(parseJson(spec))) == render(buildSpec(parseJson(spec)))

  test "every example spec is valid":
    for f in walkFiles("examples/*.json"):
      checkpoint f
      check diagnose(readFile(f)).len == 0

suite "spec schema":
  test "the committed schema file matches the generated one":
    check readFile("schema/drawing-spec.schema.json") == pretty(specSchema()) & "\n"

  test "the schema lists every entity type":
    let defs = specSchema()["$defs"]
    for t in entityTypeNames():
      check defs.hasKey(t)
      check defs[t]["properties"]["type"]["const"].getStr == t

  test "coordinate arrays do not collide with the POINT entity definition":
    let defs = specSchema()["$defs"]
    check defs["coordinate"]["type"].getStr == "array"
    check defs["coordinate"]["minItems"].getInt == 2
    check defs["coordinate"]["maxItems"].getInt == 3
    check defs["coordinate"]["items"]["type"].getStr == "number"
    check defs["line"]["properties"]["from"]["$ref"].getStr == "#/$defs/coordinate"
    check defs["circle"]["properties"]["center"]["$ref"].getStr == "#/$defs/coordinate"
    check defs["point"]["type"].getStr == "object"
    check defs["point"]["properties"]["type"]["const"].getStr == "point"
    check defs["point"]["properties"]["at"]["$ref"].getStr == "#/$defs/coordinate"
