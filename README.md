# nim-to-autolisp

[日本語](README_JP.md) · [Documentation](https://ysktl.github.io/nim-to-autolisp/)

Generate AutoLISP (`.lsp`) for 2D mechanical part drawings from a JSON spec.
Validate the spec and preview it as SVG before opening AutoCAD.

![Cover plate preview](docs/gallery/cover_plate_a3.svg)

Example: [cover_plate_a3.json](examples/cover_plate_a3.json)

Additional example: [bench drill press, A2 / three views](docs/examples/drill-press-a2.md) — a schematic envelope study, with user-reported normal drawing in AutoCAD 2027.

## Features

- Geometry, dimensions, hatches and blocks; holes, threads, keyways and geometric tolerances.
- Sheets, title blocks, layers, line types and scales following JIS conventions.
- JSON diagnostics with locations and fix hints; the same spec produces the same `.lsp`.
- CLI and MCP interfaces for people and AI agents.

## Quick start

Building from source requires [Podman](https://podman.io/) on Linux, macOS or WSL.
For Windows binaries and build instructions, see the [Windows guide](docs/windows.md) (Japanese).

```sh
git clone https://github.com/ysktl/nim-to-autolisp.git
cd nim-to-autolisp
./dev build
./dev cli validate examples/cover_plate_a3.json
./dev cli preview examples/cover_plate_a3.json -o out/cover_plate.svg
```

Open `out/cover_plate.svg`, check it against the spec and requirements, and review
warnings before building:

```sh
./dev cli build examples/cover_plate_a3.json -o out/cover_plate.lsp
```

In a new AutoCAD drawing, load the `.lsp` with `APPLOAD` and run `COVERPLATE`.
Copy and edit an example JSON spec to draw your own part.

## AI agents

Freehand, Codex and Claude Code can create and revise JSON specs, validate them,
preview SVGs and generate LSP files. AutoCAD operation is not automated.

- **Connection and tools:** [MCP guide](docs/mcp.md).
- **Freehand / Codex:** [Setup and workflow](docs/agents/agent-workflow.md). The default is Codex alone plus the deterministic runner; dual-agent use is optional.
- **Evaluation and limits:** [Evaluation guide](evals/backends/README.md). Freehand/Codex model use is subscription-only; live calls require explicit permission.

## Limitations

- Only 2D part drawings are in scope. Selected examples were checked in AutoCAD 2024 / 2027; 2018 is unverified, and LT / compatible CADs are out of scope.
- JIS table values and callout wording have not been fully checked against source standards. JIS compliance and manufacturability are not guaranteed.
- Validation does not prove requirement fulfillment. Independent requirement checks and human review of the same revision's preview are required.

## Guides

- [Drawing specs](docs/agents/drawing-spec.md) / [JSON Schema](schema/drawing-spec.schema.json) / [Error codes](docs/agents/error-codes.md)
- [Examples](examples/) / [Nim library example](examples/hello_line.nim)
- [Optional local drawing UI](docs/agents/workbench.md)
- [Changelog](CHANGELOG.md) / [Roadmap and verification history](docs/roadmap.md)

## Development

```sh
./dev test
./dev examples
./dev check out/*.lsp
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for development and [AGENTS.md](AGENTS.md)
for agent instructions.

## License

[MIT](LICENSE)
