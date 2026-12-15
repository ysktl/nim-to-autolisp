## Structured problems with a drawing spec. A validator collects every
## `Diagnostic` it finds instead of stopping at the first, so an agent can fix
## them all in one pass. `path` is a JSON path like `entities[3].radius`
## (empty for the document root); `code` is a stable dotted identifier an
## agent or a test can match on; `hint` says how to fix it.

import std/json

type
  Severity* = enum sevError = "error", sevWarning = "warning"
  Diagnostic* = object
    severity*: Severity
    path*: string
    code*: string
    message*: string
    hint*: string

proc hasErrors*(ds: openArray[Diagnostic]): bool =
  for d in ds:
    if d.severity == sevError: return true
  false

proc `%`*(d: Diagnostic): JsonNode =
  result = %*{"severity": $d.severity, "path": d.path, "code": d.code,
              "message": d.message}
  if d.hint.len > 0: result["hint"] = %d.hint

proc report*(ds: openArray[Diagnostic]): JsonNode =
  ## `{"ok": bool, "errors": [...], "warnings": [...]}`, the shape the CLI prints.
  var errors = newJArray()
  var warnings = newJArray()
  for d in ds:
    if d.severity == sevError: errors.add %d else: warnings.add %d
  %*{"ok": not hasErrors(ds), "errors": errors, "warnings": warnings}
