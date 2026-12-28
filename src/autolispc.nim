## autolispc: the command-line entry point for JSON drawing specs.
##
##   autolispc validate SPEC          report problems as JSON; exit 1 if any error
##   autolispc build SPEC [-o OUT]    write the .lsp to OUT (or stdout)
##   autolispc preview SPEC [-o OUT]  write an SVG preview to OUT (or stdout)
##   autolispc schema                 print the spec's JSON Schema
##   autolispc mcp                    serve the same as MCP tools over stdio
##   autolispc grade CHECKS SPEC      grade a spec against an eval task's checks
##   autolispc version                print the release number
##
## SPEC is a path, or - for stdin. Reports go to stdout as
## {"ok": ..., "errors": [...], "warnings": [...]}. Exit codes: 0 ok,
## 1 the spec has errors, 2 usage or I/O error.

import std/[json, options, os]
import autolisp/[diagnostics, program, spec, preview, mcp, grade, version]

const usage = """usage:
  autolispc validate SPEC
  autolispc build SPEC [-o OUT]
  autolispc preview SPEC [-o OUT]
  autolispc schema
  autolispc mcp
  autolispc grade CHECKS SPEC
  autolispc version
SPEC is a JSON file, or - for stdin."""

proc die(msg: string): int =
  stderr.writeLine "autolispc: ", msg
  2

proc main(): int =
  let args = commandLineParams()
  if args.len == 0: return die(usage)
  case args[0]
  of "version", "--version":
    echo autolispVersion
  of "schema":
    echo pretty(specSchema())
  of "mcp":
    serve()
  of "grade":
    # {"valid": bool, "passed": bool, "score": "k/n", "results": [...], "diagnostics"?: report}
    if args.len != 3: return die(usage)
    var checks: JsonNode
    var c: Compiled
    try:
      checks = parseFile(args[1])
      c = compileSpec(readFile(args[2]))
    except IOError, OSError, JsonParsingError:
      return die("cannot read " & args[1] & " or " & args[2])
    if c.program.isNone:
      echo pretty(%*{"valid": false, "passed": false, "diagnostics": report(c.diags)})
      return 1
    var g = grade(c.program.get, checks, c.diags, validated = true)
    g["valid"] = %true
    echo pretty(g)
    return (if g["passed"].getBool: 0 else: 1)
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
    var c: Compiled
    try:
      c = compileSpec(if args[1] == "-": stdin.readAll() else: readFile(args[1]))
    except IOError, OSError:
      return die("cannot read " & args[1])
    if c.program.isNone or args[0] == "validate":
      echo pretty(report(c.diags))
      return (if c.diags.hasErrors: 1 else: 0)
    let p = c.program.get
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
      var r = report(c.diags)
      r["output"] = %output
      echo pretty(r)
  of "-h", "--help", "help":
    echo usage
  else:
    return die("unknown command " & args[0] & "\n" & usage)

quit main()
