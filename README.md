# nim-to-autolisp

[日本語](README_JP.md)

Documentation: <https://ysktl.github.io/nim-to-autolisp/>

Turn a JSON drawing spec into an AutoLISP (`.lsp`) file that draws a 2D
mechanical part drawing to the JIS conventions. A person can write the spec,
or an AI agent can. Every mistake comes back at once with its JSON path and
a fix, and an SVG preview shows the drawing before you open AutoCAD.

![Preview of the cover plate](docs/gallery/cover_plate_a3.svg)

This preview comes from `examples/cover_plate_a3.json`, about 40 lines. The
`.lsp` built from the same spec draws exactly this in AutoCAD: sheet, title
block, dimensions, hole callouts and the tolerance frame.

## What it does

- **JIS conventions by default.** Add a `sheet` and you get the border,
  centre marks and title block, standard layers with JIS line types and
  weights, the text and dimension styles, and the scale. Off-series text
  heights and scales come back as warnings.
- **Parts and symbols in one line each.** Counterbored, countersunk and
  tapped holes with JIS hole callouts, external threads, keyways, surface
  texture symbols, datums, geometric tolerance frames and leaders.
- **Real AutoCAD dimensions.** They are associative, so they follow the
  geometry when you edit the part in AutoCAD. Tolerances and fit classes
  included.
- **Checked before it is built.** Errors come back as JSON with `path`,
  `code`, `message` and `hint`, all of them at once, so an agent can fix them
  on its own.
- **Same spec, same bytes.** The output uses `entmake` only, so AutoCAD's own
  settings do not change the result.
- **MCP server.** Claude Code and other agents can validate, preview and build
  as tools.

## Getting started

**On Windows, a published binary does not require a local build.** Check
[Releases](https://github.com/ysktl/nim-to-autolisp/releases) for a release with
`autolispc-<version>-windows-x64.zip`. If no release asset is available yet,
build the Windows zip from source with `./dev windows` (Podman on Linux or WSL).
See [docs/windows.md](./docs/windows.md) (Japanese) for both paths. The
steps below run from source (Linux, macOS, or WSL on Windows).

### 1. What you need

- [podman](https://podman.io/). The Nim toolchain lives only inside a
  container; nothing is installed on the host.
- AutoCAD (2018 or later is the target; see
  [verified releases](#verified-releases)).

```sh
git clone https://github.com/ysktl/nim-to-autolisp.git
cd nim-to-autolisp
./dev build        # the first run builds the toolchain image (a few minutes); writes bin/autolispc
```

### 2. Validate, preview and build an example

```sh
./dev cli validate examples/cover_plate_a3.json
./dev cli preview  examples/cover_plate_a3.json -o out/cover_plate.svg
./dev cli build    examples/cover_plate_a3.json -o out/cover_plate.lsp
```

`validate` prints `{"ok": true, ...}`. Open `out/cover_plate.svg` in a
browser to see the picture above.

### 3. Draw it in AutoCAD

In a new drawing, load `out/cover_plate.lsp` with `APPLOAD` and run
`COVERPLATE`. The command name is the spec's `command`.

### 4. Draw your own part

Copy an example spec, edit it, and repeat `validate` and `preview`. The guide
is [docs/agents/drawing-spec.md](./docs/agents/drawing-spec.md) (it doubles
as the guide an agent reads); every field is in the JSON Schema
[schema/drawing-spec.schema.json](./schema/drawing-spec.schema.json). Put
`"$schema": "../schema/drawing-spec.schema.json"` at the top of the spec for
completion in your editor.

A mistake comes back like this:

```json
{"ok": false, "errors": [{"severity": "error", "path": "entities[0].radius",
  "code": "value.not_positive", "message": "radius must be greater than 0, got 0.0",
  "hint": "use a positive radius"}], "warnings": []}
```

## Using it from an AI agent (MCP)

After `./dev build`, register the server with Claude Code:

```sh
claude mcp add autolisp -- /absolute/path/nim-to-autolisp/bin/autolispc mcp
```

Then ask for a part, for example "a 100 × 60 plate with four M8 counterbored
holes, A4, 1:1". The agent writes the spec, fixes it from the validation and
the preview, and builds the `.lsp`. Tools and setup:
[docs/mcp.md](./docs/mcp.md) (Japanese).

Twenty JIS task drawings measure how reliably an agent draws
([evals/README.md](./evals/README.md), Japanese). On 2026-12-18 sonnet passed
20/20, with at most one fix per task.

## What a spec can hold

| Group | `type` |
| --- | --- |
| Geometry | `line` `circle` `arc` `polyline` `text` `mtext` `point` `insert` |
| Dimensions | `dim-linear` (horizontal, vertical, aligned) `dim-diameter` `dim-radius`; `tolerance` for limits, ± and fit classes |
| Sections and blocks | `hatch` (ANSI31, SOLID), block definitions in `blocks` |
| JIS parts | `hole` (drill, clearance, tapped; counterbore, countersink; callout), `thread` (external), `keyway` (JIS B 1301) |
| JIS symbols | `surface` (surface texture), `datum`, `gtol` (tolerance frame), `leader` |
| Sheet | `sheet`: A0 to A4, scale, title block (name, number, material, author, date) |

Parts and symbols expand into plain geometry and dimensions before the build,
so the drawing stays editable in AutoCAD.

## Gallery

| | Spec | Command |
| --- | --- | --- |
| ![Cover plate](docs/gallery/cover_plate_a3.svg) | [cover_plate_a3.json](./examples/cover_plate_a3.json): counterbores, tapped hole, position tolerance, surface texture, tolerances | `COVERPLATE` |
| ![Shaft](docs/gallery/shaft_a3.svg) | [shaft_a3.json](./examples/shaft_a3.json): external thread, keyseat section, fits | `SHAFT` |
| ![Flanged bushing](docs/gallery/bushing_a3.svg) | [bushing_a3.json](./examples/bushing_a3.json): section hatching, blocks, associative dimensions | `BUSHING` |

`./dev examples` rebuilds every example and checks that each preview still
matches the picture here (CI does too, on every push).

## Verified releases

| AutoCAD | Checked | Date |
| --- | --- | --- |
| 2024 | `hello_line` and `floor_plan` load and run; Japanese text shows | 2026-12-16 |
| not recorded | `flange_a3` (sheet, line types, title block), `bushing_a3` (dimensions, hatch, blocks, associativity) | 2026-12-16 to 18 |
| 2027 | `cover_plate_a3` (JIS parts and symbols), `shaft_a3` (thread, keyseat section, fits), `bushing_a3` again | 2026-12-22 |
| 2018 | not yet (a 1.0 requirement) | — |

Output is UTF-8 without a BOM; Japanese text did not garble in the releases
above. AutoCAD LT and compatible CADs are out of scope until after 1.0.

## Known weaknesses

- **The JIS table values are not yet checked against the standards.** The
  thread, clearance hole, counterbore and key tables and the callout wording
  are marked in `src/autolisp/jisparts.nim` for that check
  (`docs/design/0005-jis-parts.md`).
- **Error messages are in English** until 1.0.0. The codes are stable and
  listed in [docs/agents/error-codes.md](./docs/agents/error-codes.md).
- **Encoding.** An old setup that reads `.lsp` in the system ANSI code page may
  garble Japanese text. Add a BOM or convert to Shift-JIS there.
- The scope is 2D part drawings. Assembly drawings and parts lists come after
  1.0.

## Using the Nim library

Under the spec sits a Nim library that builds AutoLISP as a typed AST. Use it
directly to draw what the spec cannot express, or to build your own tool.

```nim
import autolisp

var body: Program
body.add ensureLayer(newLayer("HELLO", color = 3))
body.draw newLine(pt(0.0, 0.0, 0.0), pt(100.0, 50.0, 0.0), onLayer("HELLO"))
body.draw newArc(pt(0.0, 0.0, 0.0), 25.0, rad(0.0), toRadians(deg(90.0)), onLayer("HELLO"))

var file: Program
file.add body.asCommand("HELLO")
file.writeLspFile("out/hello_line.lsp")
```

Constructors guard real notation, string escapes, 32-bit integers and the
required DXF codes. `Degrees` and `Radians` are distinct types, and passing
degrees to an entity is a compile error (`entmake` takes radians). Reach
AutoLISP the library does not model with `call("command", str("_.ZOOM"),
str("_E"))`, or with the unchecked `raw(...)`.

| Stage | What it does |
| --- | --- |
| `sexp` `forms` | The S-expression AST and forms such as `defun`, `setq`, `if` |
| `geom` `dxf` `entities` | Point and angle types, DXF group codes, typed entities emitted with `entmake` |
| `program` | Collects statements, wraps them as a `c:` command, writes the file |
| `spec` `diagnostics` | Reads and validates the JSON spec (every problem, structured) and builds the AST |
| `readback` `preview` `dimassoc` | Reads back what the `.lsp` draws, the SVG preview, tying dimensions to geometry |
| `jis` `jisparts` | Sheet, layers, line types, text and dimension styles; expanding JIS parts and symbols |
| `sexpcheck` | Reads the emitted `.lsp` back and reports what AutoCAD cannot read (`./dev check`) |

Examples are `examples/hello_line.nim` and `examples/floor_plan.nim`; design
records are in `docs/design/`.

## Freehand + Codex / local workbench (optional)

The [workflow guide](docs/agents/agent-workflow.md) covers MCP setup, separate
creation/review roles, and an offline runner for three synthetic tasks.
Run `./dev agent-test` with host Python 3.10+ to check mocks and the real CLI/MCP.
Opt-in isolated backends and all-20-task summaries are available; see the
[evaluation guide](evals/backends/README.md). Subscription-only [live trials](evals/results/20261226-subscription-comparison.json) favor a single-agent workflow.
The [local workbench](docs/agents/workbench.md) adds same-revision human approval,
an optional OpenUI fixture and a local Linux/WSL bundle. Model-generated UI and CAD automation are not adopted.
`fixture_passed` is not human approval or a manufacturing guarantee.

## Development

```sh
./dev test            # tests
./dev examples        # build every example; check it against examples/golden/ and the gallery previews
./dev check out/*.lsp # check that AutoCAD can read the generated .lsp
./dev windows         # build the Windows zip into dist/
./dev help            # every command
```

See [CONTRIBUTING.md](./CONTRIBUTING.md) to contribute,
[CHANGELOG.md](./CHANGELOG.md) for changes, and
[docs/roadmap.md](./docs/roadmap.md) (Japanese) for the plan.

## License

[MIT License](./LICENSE)
