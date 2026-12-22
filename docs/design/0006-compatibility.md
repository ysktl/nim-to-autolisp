# 0006: Compatibility

People and agents depend on three things this tool gives them: the spec
format, the codes in its error reports, and the `.lsp` it emits. This record
says what may change in each, and which check stops the changes that may not.

## Decision

### The spec format: `specVersion`

A spec names the format it is written in with `"specVersion": 1`. A tool
reads only the versions it knows and answers any other with `spec.version`.

Within one `specVersion`, a spec that a release accepts is accepted by every
later release and draws the same part. So a change may only add:

- a new optional field, entity type, part or symbol;
- a new word in an enumeration (a sheet size, a hole kind);
- a new warning, or a new error code for input that was already rejected.

These need a new `specVersion`:

- removing or renaming a field, a type or an enumeration word;
- changing a default, a unit, or what a field means;
- making an optional field required;
- rejecting a spec that used to be accepted.

The one exception is a spec that was accepted but drew something AutoCAD
rejects or that contradicts the field's documented meaning. Fixing that is a
bug fix and gets a CHANGELOG line.

An older tool reading a spec that uses a newer field answers
`schema.unknown_field` at that field's path. This is intended: the tool says
exactly what it does not know rather than drawing part of the part. The
CHANGELOG names the release that added each field.

When a `specVersion` 2 comes, the release that brings it also reads 1, and
keeps reading it for at least the whole next major release. If the move from
1 to 2 is mechanical, the release ships a converter.

### Error and warning codes

Agents fix a spec by its `code` and `path`. Within one `specVersion` a code is
never renamed or removed and its meaning never narrows; new codes may be
added. `message` and `hint` are prose and may be reworded at any time (they
stay English until 1.0.0).

The codes are the `DiagCode` enum (`src/autolisp/diagnostics.nim`), so a code
that is not in the list does not compile. The published list is
`docs/agents/error-codes.md`, which `describe_schema` also returns, and
`tests/tcodes.nim` fails when the two disagree. A rename therefore shows up
as a change to a public document in review.

### The emitted `.lsp`

The same spec on the same release always gives the same bytes: the output
holds no time, random value or path, and the golden files below would show
any that crept in.

Across releases the bytes may change: a fix (the tolerance frame's datum
field, 2026-12-22) or a better way to draw the same thing. The drawn part
(positions, sizes, layers, text) changes only as a bug fix. Every change to
the bytes is visible: `examples/golden/<name>.lsp` holds the expected output
of each example, `./dev examples` and CI compare against it, and updating a
golden file comes with a CHANGELOG line under the release's "Output changes".

### Release numbers

The tool and the library follow semantic versioning from 1.0.0. A new
`specVersion` is a major release. Before 1.0.0 the Nim library API may
change in any release; the spec format and the codes already follow the
rules above.

## What checks what

| Promise | Check |
| --- | --- |
| A code is never renamed or removed | `DiagCode` enum, `tests/tcodes.nim` against `docs/agents/error-codes.md` |
| Old specs still validate and draw the same | `examples/golden/*.lsp` and `docs/gallery/*.svg` in `./dev examples` and CI; the eval reference specs in `tests/tgrade.nim` |
| Same spec, same bytes | `scripts/check-spec-parity.sh` (JSON and Nim give the same file) and the golden files |
| Unknown input is named, not ignored | `schema.unknown_field` (`tests/tspec.nim`) |

## Not chosen

- **Accepting unknown fields silently.** An older tool would then draw part
  of a newer spec without saying so, which is worse than refusing.
- **Byte-identical output across releases.** It would freeze bugs such as the
  tolerance frame's datum field in place. Golden files keep every change
  deliberate instead.
