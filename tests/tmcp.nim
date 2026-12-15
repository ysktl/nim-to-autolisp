import std/[json, os, strutils, unittest]
import autolisp
import autolisp/mcp

proc req(id: int, meth: string, params = newJObject()): JsonNode =
  %*{"jsonrpc": "2.0", "id": id, "method": meth, "params": params}

proc call(name: string, args: JsonNode): JsonNode =
  handle(req(1, "tools/call", %*{"name": name, "arguments": args}))["result"]

const validSpec = """{"specVersion": 1, "command": "T",
  "entities": [{"type": "circle", "center": [0, 0], "radius": 5}]}"""

suite "MCP lifecycle":
  test "legacy initialize echoes a version it supports":
    let r = handle(req(1, "initialize", %*{"protocolVersion": "2025-06-18"}))["result"]
    check r["protocolVersion"].getStr == "2025-06-18"
    check r["capabilities"].hasKey("tools")
    check r["serverInfo"]["name"].getStr == "nim-to-autolisp"

  test "legacy initialize with an unknown version offers the newest legacy one":
    let r = handle(req(1, "initialize", %*{"protocolVersion": "2099-01-01"}))["result"]
    check r["protocolVersion"].getStr == "2025-11-25"

  test "server/discover lists the supported versions":
    let r = handle(req(1, "server/discover"))["result"]
    check "2026-07-28" in r["supportedVersions"].to(seq[string])
    check r["resultType"].getStr == "complete"

  test "a modern request with an unsupported version gets -32022":
    let r = handle(req(1, "tools/list", %*{"_meta": {
      "io.modelcontextprotocol/protocolVersion": "1900-01-01"}}))
    check r["error"]["code"].getInt == -32022
    check r["error"]["data"]["requested"].getStr == "1900-01-01"

  test "notifications get no response; unknown methods get -32601":
    check handle(%*{"jsonrpc": "2.0", "method": "notifications/initialized"}).isNil
    check handle(req(7, "nope"))["error"]["code"].getInt == -32601

  test "ping answers an empty result":
    check handle(req(3, "ping"))["result"] == newJObject()

suite "MCP tools":
  test "tools/list names the roadmap's five tools":
    var names: seq[string]
    for t in handle(req(1, "tools/list"))["result"]["tools"]: names.add t["name"].getStr
    check names == @["describe_schema", "list_parts", "validate_spec", "preview_svg", "build_lsp"]

  test "describe_schema returns the guide and the schema":
    let c = call("describe_schema", newJObject())["content"]
    check c[0]["text"].getStr == guide
    check parseJson(c[1]["text"].getStr) == specSchema()

  test "validate_spec reports problems as a result the agent can read, not a protocol error":
    let r = call("validate_spec", %*{"spec": {"specVersion": 1, "command": "T",
      "entities": [{"type": "circle", "center": [0, 0], "radius": 0}]}})
    check r["isError"].getBool == false
    let report = parseJson(r["content"][0]["text"].getStr)
    check report["ok"].getBool == false
    check report["errors"][0]["path"].getStr == "entities[0].radius"

  test "build_lsp matches the CLI's build, from an object or a string":
    let expected = render(buildSpec(parseJson(validSpec)))
    check call("build_lsp", %*{"spec": parseJson(validSpec)})["content"][0]["text"].getStr == expected
    check call("build_lsp", %*{"spec": validSpec})["content"][0]["text"].getStr == expected

  test "build_lsp on a broken spec fails with the validation report":
    let r = call("build_lsp", %*{"spec": {"specVersion": 1}})
    check r["isError"].getBool
    check "schema.required" in r["content"][0]["text"].getStr

  test "preview_svg writes the file when asked":
    let path = getTempDir() / "tmcp-preview.svg"
    let r = call("preview_svg", %*{"spec": parseJson(validSpec), "output_path": path})
    check r["content"][0]["text"].getStr == "wrote " & path
    check readFile(path).startsWith("<svg")
    removeFile(path)

  test "a missing spec argument is a diagnostic, not a crash":
    let report = parseJson(call("validate_spec", newJObject())["content"][0]["text"].getStr)
    check report["errors"][0]["code"].getStr == "schema.required"

  test "an unknown tool is a protocol error":
    let r = handle(req(1, "tools/call", %*{"name": "draw_everything", "arguments": {}}))
    check r["error"]["code"].getInt == -32602
