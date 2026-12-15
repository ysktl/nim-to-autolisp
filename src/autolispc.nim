## autolispc: the command-line entry point for JSON drawing specs.
##
##   autolispc validate SPEC          report problems as JSON; exit 1 if any error
##   autolispc build SPEC [-o OUT]    write the .lsp to OUT (or stdout)
##   autolispc preview SPEC [-o OUT]  write an SVG preview to OUT (or stdout)
##   autolispc schema                 print the spec's JSON Schema
##
## SPEC is a path, or - for stdin. Reports go to stdout as
## {"ok": ..., "errors": [...], "warnings": [...]}. Exit codes: 0 ok,
## 1 the spec has errors, 2 usage or I/O error.

import std/[json, os]
import autolisp/[diagnostics, program, spec, preview]

const usage = """usage:
  autolispc validate SPEC
  autolispc build SPEC [-o OUT]
  autolispc preview SPEC [-o OUT]
  autolispc schema
SPEC is a JSON file, or - for stdin."""

proc die(msg: string): int =
  stderr.writeLine "autolispc: ", msg
  2

proc load(path: string, diags: var seq[Diagnostic]): JsonNode =
  let text = if path == "-": stdin.readAll() else: readFile(path)
  result = parseSpec(text, diags)
  if not result.isNil: diags.add validateSpec(result)

proc main(): int =
  let args = commandLineParams()
  if args.len == 0: return die(usage)
  case args[0]
  of "schema":
    echo pretty(specSchema())
  of "validate", "build", "preview":
    if args.len < 2: return die(usage)
    var output = ""
    var i = 2
    while i < args.len:
      if args[i] in ["-o", "--output"] and i + 1 < args.len:
        output = args[i + 1]
        i += 2
      else: return die("unexpected argument " & args[i] & "\n" & usage)
    if args[0] == "validate" and output.len > 0: return die("validate takes no -o")
    var diags: seq[Diagnostic]
    var spec: JsonNode
    try:
      spec = load(args[1], diags)
    except IOError, OSError:
      return die("cannot read " & args[1])
    if diags.hasErrors or args[0] == "validate":
      echo pretty(report(diags))
      return (if diags.hasErrors: 1 else: 0)
    let p = buildSpec(spec)
    let text = if args[0] == "preview": previewSvg(p) else: render(p)
    if output.len == 0:
      stdout.write text
    else:
      try:
        let dir = parentDir(output)
        if dir.len > 0: createDir(dir)
        writeFile(output, text)
      except IOError, OSError:
        return die("cannot write " & output)
      var r = report(diags)
      r["output"] = %output
      echo pretty(r)
  of "-h", "--help", "help":
    echo usage
  else:
    return die("unknown command " & args[0] & "\n" & usage)

quit main()
