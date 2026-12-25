# MCP サーバー

`autolispc mcp` は、図面仕様の検証・プレビュー・.lsp 生成を MCP のツールとして
標準入出力で提供します。中身は CLI と同じ処理です（`src/autolisp/mcp.nim`）。

## ツール

| ツール | すること |
| --- | --- |
| `describe_schema` | 仕様の書き方（`docs/agents/drawing-spec.md`）と JSON Schema を返す |
| `list_parts` | 置ける項目（図形・寸法・ハッチ・JIS 部品と記号）と各フィールドの意味・既定値 |
| `validate_spec` | 仕様を検証し、`{ok, errors, warnings}` を返す。エラーは `path` `code` `message` `hint` つきで全件 |
| `preview_svg` | 仕様を検証して SVG を返す。`output_path` を渡すとファイルにも書く |
| `build_lsp` | 仕様を検証して .lsp を返す。`output_path` を渡すとファイルにも書く |

`validate_spec` の仕様エラーは `isError: false` の text 結果内にある JSON
`{ok: false, errors: [...], warnings: [...]}` として返ります。
**通信成功や `isError` だけで合格にしないでください。** `ok=true` と `errors=[]` の両方を確認します。
`preview_svg` / `build_lsp` の検証失敗は `isError: true` と検証レポートです。
正常時の成果物は text で、`output_path` を渡すとファイル書込みも行います。

## Claude Code に登録する

先に `./dev build` で `bin/autolispc` を作ってから:

```sh
claude mcp add autolisp -- /絶対パス/nim-to-autolisp/bin/autolispc mcp
```

プロジェクトの `.mcp.json` に書く場合:

```json
{"mcpServers": {"autolisp": {"command": "/絶対パス/nim-to-autolisp/bin/autolispc", "args": ["mcp"]}}}
```

## Freehand / Codex

登録コマンド、Codex TOML 設定例、役割分離とオフライン試験は
[Freehand + Codex 操作手順](agents/agent-workflow.md) を参照してください。
ユーザー設定への自動登録や、モデルの自動起動は行いません。

## プロトコルの版

従来の `initialize` ハンドシェイク（2025-11-25、2025-06-18、2025-03-26、2024-11-05）と、
2026-07-28 版の `server/discover`（リクエストごとの `_meta` で版を指定）の両方に応えます。
知らない版を `_meta` で指定されたときは `-32022` を返します。
