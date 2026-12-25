# nim-to-autolisp: Freehand / Codex 作業ガイド

## 最初に読む

- 開発・互換性: `CONTRIBUTING.md`, `docs/design/0006-compatibility.md`
- 図面 JSON: `docs/agents/drawing-spec.md`, `docs/agents/error-codes.md`
- エージェント運用: `docs/agents/agent-workflow.md`
- PR17 の方針: `docs/design/0007-generative-ui-agent-workflow.md`〜`0010-agent-integration-verification.md`

## 変更の境界

- 図面の入力は DrawingSpec v1 JSON。図面生成のために任意の AutoLISP、Nim、shell を生成・実行しない。
- 同じ入力から同じ出力。CLI/MCP/schema、診断 code、golden を維持する。
- 未指定の必須寸法・単位などは質問する。公差・材質を勝手に確定せず、未確定事項は JSON の外に記録する。
- validate の成功は要求充足ではない。独立チェックと人の同版プレビュー確認が必要。
- MCP は transport / `isError` だけで判定しない。`validate_spec` の content 内 JSON の `ok` と `errors` も確認する。
- Freehand は生成役、別セッションの Codex は独立レビュー役。モデルの自己申告を検証証跡にしない。
- 評価時、`checks.json` と `reference.json` は判定側だけが保持する。リポジトリ全体をモデルに見せた評価は非盲検と明記する。
- MCP 設定、認証、外部モデル呼出、公開、マージ、CAD 起動を無断で行わない。Freehand 自体を sandbox とみなさない。
- PR17 の実装は段階別。現在は P2 の全20課題・明示opt-inの隔離backendまで実装。実モデル比較/採用は未確認。UIはMDRのゲート判定後。

## 検証

```sh
./dev test
./dev examples
./dev check out/*.lsp
./dev agent-test  # optional: Linux/WSL host Python 3.10+; offline mock + real CLI/MCP
```

`./dev` は podman 内の Nim 2.4 を使う。Python は任意 runner のホスト側だけで使い、本体には追加しない。
runner は `python3 -m integrations.runner --task 01-base-plate --mock`。
`fixture_passed` はモデル評価・人の承認・JIS 適合・製造可能・AutoCAD 実機合格を意味しない。

変更には関連テストを加え、実行したコマンドと未確認事項を報告する。

P2の評価手順・live許可/課金/隔離の条件は `evals/backends/README.md`。既定はmockであり、実モデルの呼出は明示承認・モデルID・provider側上限の確認後のみ。
