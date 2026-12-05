## Accumulate statements, wrap them as a `c:` command, write a `.lsp` file.

import std/os
import ./[errors, sexp, render, forms, entities]

type Program* = object
  ## A list of top-level forms, nothing more. Build the body of a command in
  ## one `Program`, turn it into a single `defun` form with `asCommand`, and
  ## add that to the `Program` you write to a file. `render` and
  ## `writeLspFile` emit the forms as they stand, so the wrapping is yours to
  ## choose and is visible at the call site.
  stmts*: seq[LispNode]

proc add*(p: var Program, n: LispNode) =
  if n.isNil: raiseAutoLisp("cannot add a nil LispNode to a program")
  p.stmts.add n

proc draw*(p: var Program, e: Entity) =
  ## Appends `(entmake '(...))` for the entity.
  p.add entmake(e)

proc asCommand*(p: Program, name: string,
                locals: openArray[string] = []): LispNode =
  ## `(defun c:NAME (/ locals) stmts... (princ))`. The trailing `(princ)` makes
  ## the command return quietly instead of echoing the last value.
  defunBody("c:" & name, [], locals, p.stmts & princ())

proc render*(p: Program, style = rsPretty): string =
  renderForms(p.stmts, style)

proc writeLspFile*(p: Program, path: string) =
  ## Writes UTF-8 text, creating the parent directory if needed.
  let dir = parentDir(path)
  if dir.len > 0: createDir(dir)
  writeFile(path, render(p))
