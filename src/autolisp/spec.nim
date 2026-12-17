## The JSON drawing spec: the entry point an AI agent writes instead of Nim.
## `parseSpec` → `validateSpec` (every problem, as `Diagnostic`s) →
## `buildSpec` (a `Program`). `specSchema` is the JSON Schema to hand the agent.
## `compileSpec` runs the whole chain; the CLI and the MCP server use it.

import std/[json, options]
import ./[diagnostics, program]
import ./spec/[model, validate, build, schema, attach]
export model, validate, build, schema, attach

type Compiled* = object
  diags*: seq[Diagnostic]
  program*: Option[Program]          ## none when `diags` has an error

proc compileSpec*(spec: JsonNode): Compiled =
  result.diags = validateSpec(spec)
  if not result.diags.hasErrors: result.program = some(buildSpec(spec))

proc compileSpec*(text: string): Compiled =
  let spec = parseSpec(text, result.diags)
  if not spec.isNil: result = compileSpec(spec)
