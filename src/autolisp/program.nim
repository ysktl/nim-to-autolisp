## Accumulate statements, wrap them as a `c:` command, write a `.lsp` file.

import std/os
import ./[errors, sexp, render, forms, entities, geom, dxf]

type Program* = object
  ## A list of top-level forms, nothing more. Build the body of a command in
  ## one `Program`, turn it into a single `defun` form with `asCommand`, and
  ## add that to the `Program` you write to a file. `render` and
  ## `writeLspFile` emit the forms as they stand.
  stmts*: seq[LispNode]

proc add*(p: var Program, n: LispNode) =
  if n.isNil: raiseAutoLisp("cannot add a nil LispNode to a program")
  p.stmts.add n

proc draw*(p: var Program, e: Entity) =
  ## Appends `(entmake '(...))` for the entity.
  p.add entmake(e)

proc ensureBlock*(name: string, base: Point3d, body: Program): LispNode =
  ## Defines block `name` from the entities `body` draws, unless the drawing
  ## already has it: `BLOCK`, each entity, `ENDBLK`, all through `entmake`.
  ## Coordinates in `body` are relative to the block; `base` is its insertion base.
  if not isValidTableName(name): raiseAutoLisp("block name \"" & name & "\" is not one AutoCAD accepts")
  if body.stmts.len == 0: raiseAutoLisp("block " & name & " has no entities")
  var forms = @[call("entmake", quote(toLisp([pair(gcType, "BLOCK"), pair(gcName, name),
                                                pair(gcFlags, 0), pair(gcPoint, base)])))]
  forms.add body.stmts
  forms.add call("entmake", quote(toLisp([pair(gcType, "ENDBLK")])))
  ifx(call("not", call("tblsearch", str("BLOCK"), str(name))), progn(forms))

proc asCommand*(p: Program, name: string,
                locals: openArray[string] = []): LispNode =
  ## `(defun c:NAME (/ locals) stmts... (princ))`.
  defunBody("c:" & name, [], locals, p.stmts & princ())

proc render*(p: Program, style = rsPretty): string =
  renderForms(p.stmts, style)

proc writeLspFile*(p: Program, path: string) =
  ## Writes UTF-8 text, creating the parent directory if needed.
  let dir = parentDir(path)
  if dir.len > 0: createDir(dir)
  writeFile(path, render(p))
