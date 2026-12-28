# Changelog

The version in `autolisp.nimble` stays 0.1.0 until the first release; the
milestones below are recorded by date. Details and the reasons are in
`docs/roadmap.md` (Japanese) and `docs/design/`.

## Unreleased

### Schema gaps from eval tasks 21-40 (2026-12-28)

New optional fields, entity types and warnings within `specVersion` 1 (no
accepted spec changes meaning; the golden files and the previews are
unchanged):

- Dimensions: `dim-angular`; `half` (one-sided, DIMSE1/DIMSD1), `symbol`
  (□, S⌀, SR, t), `reference` and `basic` on dimensions; `dim-chain` and
  `dim-baseline` parts; the `chamfer` part (C, with a note on a leader).
- Lines and symbols: the `SPECIAL` layer (made only when used),
  `section-line`, `break-line`, `datum-target`; `leader` on `surface`;
  `second` (a second row) and `common` (CZ) on `gtol`.
- Sheet: `projection` (names the method and draws its symbol),
  `generalTolerance`, `notes`, `surface` (simplified indication) and
  `revisions`.
- `views`: named areas of the sheet. Projected views are checked against
  the projection method; a view's `scale` sets the length factor of its
  dimensions; a `detail` marks its area and labels itself; a `section`
  view's hatching and hidden lines are checked.
- Parts: `pattern` on `hole` (polar or linear), `hole-side`, `keyseat-side`,
  `slot`, `outline` (bosses joined by tangents).
- Codes: `ref.unknown_view`, `ref.duplicate_view`, and the warnings
  `jis.overlaps_title`, `jis.view_projection`, `jis.view_section`.
- `hole.callout.count` now defaults to the pattern's count with a `pattern`;
  without one it is still 1 (the schema no longer states the default).
- Grading: `type` may list several DXF names (`LINE|LWPOLYLINE`); filters
  `height` (paper mm) and `lineweight` (the layer's when ByLayer); the
  `segment` assert (a line, or an edge of a polyline); `WARNING` checks over
  the validator's warnings; `measures` reads angles in degrees and applies a
  dimension's length factor.
- Eval tasks 21-50 (21-40 written the same day; 41-50 use the new items).
  21-50 require no warnings, and each entity of their reference specs is
  judged by some check (except four dimensions of 22 and 30 and one leader
  of 40). `tests/tgrade.nim` counts 50 tasks.
- Not verified in AutoCAD: the 3-point angular DIMENSION and its
  DIMREASSOCIATE prompts, the per-dimension DSTYLE overrides, the two-row
  TOLERANCE (`^J`), and the projection symbol's orientation (ISO 5456-2;
  JIS Z 8315 not read). No JIS text was read for the new sizes ([choice]
  in the code).

### Bench drill press example (2026-12-27)

- Add an A2, 1:5 three-view bench drill press envelope study (300 × 500 × 800 mm),
  using DrawingSpec v1 only. Material, tolerances and machining capacity remain
  unspecified; this is not a manufacturing drawing.
- Pin its generated LSP and SVG; test the envelopes, measured dimensions and
  cross-view registration. Record user-reported normal drawing in AutoCAD 2027
  against the unchanged R02 LSP hash, without extending compatibility claims.
- Existing examples, CLI/MCP/schema, diagnostics and compiler output are unchanged.

### Offline Nim unit tests (2026-12-27)

- Run the standard-library-only Nim suite directly through a shared script in
  `./dev test` and CI. A fresh Nimble cache otherwise tries to fetch the package
  registry (even with `--offline`), which can fail before any tests run.
- Check discovery, compiler-option forwarding, failure propagation and missing
  tests; run CI unit tests in a fresh container with networking disabled.

### Workbench OpenUI fixture error handling fix (2026-12-26)

- `@openuidev/react-lang` calls `onError([])` when no errors remain; the workbench
  treated that as a failure and replaced the OpenUI fixture with the fallback
  alert right after it rendered, which made the browser test fail on slower CI
  runners. Only a non-empty error list now switches to the fixed form.
- The browser test now checks that the fixture stays shown and no failure alert
  appears after it renders.

### Automated workbench bundle verification (2026-12-26)

- Inspect tar.gz contents without extracting or executing them: require the exact
  manifest file set/hashes, runtime/tasks/direct dependency licenses, canonical
  paths, regular files, private permissions and bounded archive sizes/counts.
- Refuse packaging when direct dependency LICENSE files are unavailable, including
  `--no-build`. Verify a staged archive before replacing an existing distribution.
- Check two independently generated archives for byte equality in CI; add nine
  offline regression tests for malformed bundles and missing license inputs.
- Hash verification is a consistency check, not a signature or release approval.

### Workbench revision and preview confirmation fixes (2026-12-26)

- Preserve the server's saved parent when input is edited during a save, without
  applying the outdated response to the edited form. Ignore outdated error
  diagnostics as well as successful responses.
- Remove old previews on edit and require a successfully loaded same-revision
  image before visual confirmation or approval. Show image failures persistently,
  even after independent requirement review.
- Discard downloads that finish after an edit and drop the in-memory build token
  when the server reports that human approval is no longer active.
- Add seven browser regressions; DrawingSpec, CLI/MCP and LSP/golden output are unchanged.

### Optional local workbench and distribution preparation (2026-12-26)

- A loopback-only fixed React shell with an optional OpenUI fixture, strict
  revision/hash checks, independent requirement review, expiring human approval,
  allowlisted SVG image delivery and download-only LSP artifacts.
- A reproducible Linux/WSL bundle with Python runtime sources, fixed compiler,
  built frontend, file hashes and third-party license notices; no automatic publication.
- CONNECT-only subscription egress through an isolated network namespace, with
  bounded relay concurrency and parent-death cleanup. No host-network fallback.
- Record 60 subscription trials: single Freehand 18/20, single Codex 18/20,
  dual 12/20 including stopped/missing trials. Prefer single Codex optionally;
  do not adopt dual-by-default or model-generated UI without demonstrated value.

### JSON Schema coordinate definition fix (2026-12-26)

- Rename the coordinate-array helper to `$defs.coordinate` so the POINT entity
  cannot overwrite it. Scalar coordinates accept the same XY/XYZ arrays as the
  CLI; the schema no longer makes line/circle/point coordinates recursively
  require POINT objects. DrawingSpec fields, diagnostics and LSP output do not change.

### Subscription-only Freehand / Codex policy (2026-12-26)

- Require Plus-or-higher ChatGPT subscription OAuth for live harness backends;
  reject API-key credentials and mixed API-key/OAuth stores, with no paid-API fallback.
- Pin Freehand's isolated configuration to ChatGPT auth; replace the external
  spend-cap acknowledgment with `--ack-subscription-quota`.
- Deliver public drawing inputs in the headless prompt itself instead of asking
  tool-disabled models to read files. Hidden checks/reference stay outside.

### Optional P2 evaluation backends (2026-12-26)

- Extend the deterministic runner to all 20 synthetic tasks; retain the P1 entry point.
- Add opt-in, bubblewrap-isolated Freehand/Codex/dual backends, hash-bound reviews,
  invocation/wall-time limits and versioned terminal-event/usage checks.
- Add private suite protocols, comparison summaries and read-only interrupted-run
  summaries. Keep failures/missing trials in the denominator and fixture/live passes separate.
- Live model performance, provider costs, network egress policy and UI adoption
  remain unverified; no change to the Nim CLI/MCP/schema or Claude eval runner.

### Optional Freehand / Codex P1 workflow (2026-12-26)

- `AGENTS.md`, the agent workflow guide and separate generation/review prompts.
- An optional, standard-library Python runner for three synthetic tasks only:
  immutable snapshots, fail-closed CLI/grade/MCP gates, bounded execution and
  private manifests. `./dev agent-test` runs offline mocks and real CLI/MCP smoke.
- No live model backend, user approval service, OpenUI or CAD automation;
  DrawingSpec, the Nim CLI/MCP, generated output and the Claude eval runner stay unchanged.

### Nim 2.4 sum types (2026-12-24)

- The library needs Nim 2.4.0 or later (`autolisp.nimble`), the version CI
  already tests with.
- `DimLink`, `DxfValue` and the checker's `SNode` are Nim 2.4 sum types. Their
  fields are read only in a matching `case` branch, so reading the wrong
  branch is a compile error instead of a `FieldDefect` at run time.
  `DimLinkKind`, `DxfValueKind` and `SKind` are gone; build values with the
  branch names: `LinkPoints(ext1: a, ext2: b)`, `LinkCurve(onCurve: p)`,
  `DxfStr(strVal: s)` and so on.
- `LispNode` is a sum type too. `LispKind` and `LispNodeObj` are gone; the
  branches are `LispNil`, `LispT`, `LispInt`, `LispReal`, `LispStr`,
  `LispSym`, `LispList`, `LispDotted`, `LispQuote`, `LispComment` and
  `LispRaw`. Keep building nodes with the smart constructors (`num`, `sym`,
  `lst`, `call`, ...); `node.add item` replaces `node.items.add item` and
  refuses a nil item or a node that is not a list. `isComment` joins `isSym`.

### Compatibility rules (2026-12-22)

- `docs/design/0006-compatibility.md`: what may change within a
  `specVersion`, in the error codes and in the emitted `.lsp`.
- Error codes are a closed list (`DiagCode`), published in
  `docs/agents/error-codes.md` and returned by `describe_schema`.
- `examples/golden/*.lsp` pins the output of every example.

### Windows build (2026-12-22)

- `autolispc.exe` for 64-bit Windows, cross-compiled with mingw-w64 and
  linked statically (`./dev windows`, `scripts/build-windows.sh`). CI runs it
  on a Windows runner and checks it gives the golden `.lsp` bytes; a tag
  `v<version>` publishes the zip as a GitHub Release.
- `autolispc version`; the MCP server reports the same version, read from
  `autolisp.nimble`.
- `docs/windows.md`: getting started on Windows.

### Output changes

- Add `drill_press_a2.lsp` and its SVG golden for the new example only; no existing output changes.

- TOLERANCE text writes an empty tolerance 2 field before the datums, so
  AutoCAD's frame editor shows the datum as the primary datum
  (`{\Fgdt;j}%%v{\Fgdt;n}0.2%%v%%vA`). The drawn frame looks the same.

### 0.7 JIS parts and symbols (2026-12-18)

- Parts `hole` (drill, clearance, tapped; counterbore, countersink; JIS hole
  callout), `thread` (external thread, side view) and `keyway` (JIS B 1301).
- Symbols `surface` (surface texture), `datum`, `gtol` (AutoCAD TOLERANCE)
  and `leader`.
- `tolerance` on dimensions (limits, ±, fit classes); SOLID hatch.
- Parts expand into plain entities before the build, so the preview, the
  dimension links and the grading need no special cases.
- 20 JIS task drawings; sonnet passed 20/20.
- Preview gallery in `docs/gallery/`, kept in step with the tool by
  `./dev examples` and CI.

### 0.6 Dimensions, hatching and blocks (2026-12-18)

- `dim-linear`, `dim-diameter` and `dim-radius` as DIMENSION objects with a
  JIS DIMSTYLE, tied to the geometry they measure (`DIMREASSOCIATE`).
- `hatch` (ANSI31) and block definitions in `blocks`.

### 0.5 JIS basics (2026-12-16)

- `sheet`: JIS border, centre marks, title block and scale; line types
  JIS_HIDDEN, JIS_CENTER and JIS_PHANTOM; text style JIS; standard layers
  with weights; `jis.*` warnings.

### 0.4 MCP server and evaluation set (2026-12-16)

- `autolispc mcp` with `describe_schema`, `list_parts`, `validate_spec`,
  `preview_svg` and `build_lsp`.
- The spec guide for agents, five task drawings and `autolispc grade`.

### 0.3 Validation and preview (2026-12-16)

- Every problem in a spec at once, each with `path`, `code`, `message` and
  `hint`.
- SVG preview without AutoCAD (`autolispc preview`).

### 0.2 Spec and CLI (2026-12-15)

- The JSON drawing spec, its JSON Schema, and `autolispc validate`, `build`
  and `schema`. The JSON examples give the same bytes as the Nim examples.

## 0.1.0 (2026-12-15)

- The typed AutoLISP AST in Nim, `entmake` output for nine entity types,
  distinct `Degrees` and `Radians`, and `./dev check` for the emitted `.lsp`.
