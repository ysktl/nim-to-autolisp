## A Model Context Protocol server over the drawing spec: the same checks and
## outputs as `autolispc`, as tools an agent calls. `handle` maps one JSON-RPC
## message to its response (nil for a notification) and does no I/O except
## writing files a tool is asked to write; `serve` runs it over stdio.
##
## Both protocol eras are served: the stateless one (`server/discover`, the
## version in each request's `_meta`) and the legacy `initialize` handshake.

import std/[json, options, os, strutils]
import ./[diagnostics, program, preview, spec, version]

const
  serverName = "nim-to-autolisp"
  serverVersion = autolispVersion
  modernVersions = ["2026-07-28"]
  legacyVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
  versionKey = "io.modelcontextprotocol/protocolVersion"
  guide* = staticRead("../../docs/agents/drawing-spec.md") & "\n" &
    staticRead("../../docs/agents/error-codes.md")
  instructions = "Draws 2D parts for AutoCAD from a JSON spec. Call describe_schema " &
    "first, then validate_spec until it reports ok, then preview_svg to look at the " &
    "result, then build_lsp. Every validation error has a path, code and hint: fix " &
    "them all before validating again."

proc specArg(): JsonNode =
  %*{"description": "The drawing spec as a JSON object.",
     "type": "object"}

proc outputArg(what: string): JsonNode =
  %*{"type": "string", "description": "Optional file path to also write the " & what & " to."}

proc tools(): JsonNode =
  %*[
    {"name": "describe_schema", "title": "Describe the drawing spec",
     "description": "The spec-writing guide and the JSON Schema of a drawing spec. Read it before writing a spec.",
     "inputSchema": {"type": "object", "properties": {}, "additionalProperties": false},
     "annotations": {"readOnlyHint": true}},
    {"name": "list_parts", "title": "List placeable items",
     "description": "Every item type a spec can place (entities, JIS parts and symbols), with its fields, defaults and meaning.",
     "inputSchema": {"type": "object", "properties": {}, "additionalProperties": false},
     "annotations": {"readOnlyHint": true}},
    {"name": "validate_spec", "title": "Validate a drawing spec",
     "description": "Checks a spec and returns {ok, errors, warnings}. Each error has path, code, message and hint. Returns every problem at once.",
     "inputSchema": {"type": "object", "properties": {"spec": specArg()}, "required": ["spec"]},
     "annotations": {"readOnlyHint": true}},
    {"name": "preview_svg", "title": "Preview a drawing spec as SVG",
     "description": "Validates the spec and returns an SVG picture of exactly what the .lsp will draw (+Y up, drawing units). Fails with the validation report if the spec has errors.",
     "inputSchema": {"type": "object", "properties": {"spec": specArg(), "output_path": outputArg("SVG")},
                     "required": ["spec"]}},
    {"name": "build_lsp", "title": "Build the AutoLISP file",
     "description": "Validates the spec and returns the .lsp source. Load it in AutoCAD and run the spec's command. Fails with the validation report if the spec has errors.",
     "inputSchema": {"type": "object", "properties": {"spec": specArg(), "output_path": outputArg(".lsp")},
                     "required": ["spec"]}}]

proc textResult(text: string, isError = false): JsonNode =
  %*{"resultType": "complete", "content": [{"type": "text", "text": text}], "isError": isError}

proc rpcResult(id, res: JsonNode): JsonNode = %*{"jsonrpc": "2.0", "id": id, "result": res}

proc rpcError(id: JsonNode, code: int, message: string, data: JsonNode = nil): JsonNode =
  result = %*{"jsonrpc": "2.0", "id": id, "error": {"code": code, "message": message}}
  if not data.isNil: result["error"]["data"] = data

proc compileArg(args: JsonNode): Compiled =
  let s = args{"spec"}
  if s.isNil:
    result.diags.add Diagnostic(severity: sevError, path: "", code: schemaRequired,
      message: "the tool call has no \"spec\" argument", hint: "pass the spec as \"spec\"")
  elif s.kind == JString: result = compileSpec(s.str)
  else: result = compileSpec(s)

proc emit(args: JsonNode, text: string): JsonNode =
  ## The tool result for generated `text`, written to `output_path` if given.
  let path = args{"output_path"}.getStr
  if path.len == 0: return textResult(text)
  try:
    let dir = parentDir(path)
    if dir.len > 0: createDir(dir)
    writeFile(path, text)
  except IOError, OSError:
    return textResult("cannot write " & path, isError = true)
  %*{"resultType": "complete", "isError": false, "content": [
       {"type": "text", "text": "wrote " & path},
       {"type": "text", "text": text}]}

proc callTool*(name: string, args: JsonNode): JsonNode =
  ## A tools/call result. Spec problems are results with isError, so the
  ## agent sees them; only an unknown tool is a protocol error (nil here).
  case name
  of "describe_schema":
    %*{"resultType": "complete", "isError": false, "content": [
         {"type": "text", "text": guide},
         {"type": "text", "text": pretty(specSchema())}]}
  of "list_parts":
    var items = newJArray()
    for d in entityDescs:
      var fields = newJArray()
      for f in (if d.part: d.fields else: commonFields & d.fields):
        var fj = %*{"name": f.name, "required": f.required, "doc": f.doc}
        if f.default.len > 0: fj["default"] = parseJson(f.default)
        fields.add fj
      items.add %*{"type": d.typeName, "doc": d.doc, "fields": fields}
    textResult(pretty(items))
  of "validate_spec":
    let c = compileArg(args)
    textResult(pretty(report(c.diags)))
  of "preview_svg", "build_lsp":
    let c = compileArg(args)
    if c.program.isNone: return textResult(pretty(report(c.diags)), isError = true)
    let p = c.program.get
    emit(args, if name == "preview_svg": previewSvg(p) else: render(p))
  else: nil

proc negotiated(params: JsonNode): tuple[ok: bool, requested: string] =
  ## A modern request names its version in `_meta`; a legacy one does not.
  let v = params{"_meta", versionKey}
  if v.isNil or v.kind != JString: return (true, "")
  (v.str in modernVersions or v.str in legacyVersions, v.str)

proc handle*(msg: JsonNode): JsonNode =
  ## The response to one JSON-RPC message, or nil when none is due.
  if msg.kind != JObject or msg{"method"}.isNil or msg["method"].kind != JString:
    if msg.kind == JObject and msg.hasKey("id"):
      return rpcError(msg["id"], -32600, "Invalid Request")
    return nil
  let id = msg{"id"}
  if id.isNil: return nil                    # notifications need no answer
  let meth = msg["method"].str
  let params = if msg{"params"}.isNil: newJObject() else: msg["params"]
  let (versionOk, requested) = negotiated(params)
  if not versionOk:
    return rpcError(id, -32022, "Unsupported protocol version",
                    %*{"supported": @modernVersions & @legacyVersions, "requested": requested})
  case meth
  of "server/discover":
    rpcResult(id, %*{"resultType": "complete", "supportedVersions": @modernVersions & @legacyVersions,
      "capabilities": {"tools": {}}, "instructions": instructions,
      "_meta": {"io.modelcontextprotocol/serverInfo": {"name": serverName, "version": serverVersion}},
      "ttlMs": 3600000, "cacheScope": "public"})
  of "initialize":
    let asked = params{"protocolVersion"}.getStr
    rpcResult(id, %*{"protocolVersion": (if asked in legacyVersions: asked else: legacyVersions[0]),
      "capabilities": {"tools": {}}, "instructions": instructions,
      "serverInfo": {"name": serverName, "version": serverVersion}})
  of "ping": rpcResult(id, newJObject())
  of "tools/list":
    rpcResult(id, %*{"resultType": "complete", "tools": tools(), "ttlMs": 3600000,
                     "cacheScope": "public"})
  of "tools/call":
    let name = params{"name"}.getStr
    let args = if params{"arguments"}.isNil: newJObject() else: params["arguments"]
    let res = callTool(name, args)
    if res.isNil: rpcError(id, -32602, "Unknown tool: " & name)
    else: rpcResult(id, res)
  else: rpcError(id, -32601, "Method not found: " & meth)

proc serve*() =
  ## Newline-delimited JSON-RPC on stdin/stdout until stdin closes.
  var line: string
  while stdin.readLine(line):
    if line.strip.len == 0: continue
    var reply: JsonNode
    try:
      reply = handle(parseJson(line))
    except JsonParsingError:
      reply = rpcError(newJNull(), -32700, "Parse error")
    if not reply.isNil:
      stdout.write $reply & "\n"
      stdout.flushFile()
