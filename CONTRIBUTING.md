# 貢献の手引き

Issue も Pull Request も日本語か英語で歓迎します。

## 不具合を報告する

[Issue](https://github.com/ysktl/nim-to-autolisp/issues/new/choose) の「不具合」テンプレートを使ってください。
次の 4 つがあれば、たいてい手元で再現できます。

- 図面仕様（JSON）。社外に出せない形なら、同じ症状が出る最小の仕様。
- 生成した `.lsp`、または `autolispc validate` の出力。
- AutoCAD の版と言語（例: AutoCAD 2024 日本語版）。
- コマンドラインに出たエラーの全文と、期待した図と違う点（スクリーンショットがあると早い）。

## 開発の流れ

必要なのは podman だけです。
`./dev test` は標準ライブラリだけを使う全 Nim テストを直接コンパイル・実行し、Nimble のパッケージ一覧取得を必要としません。

```sh
./dev test            # テスト
./dev examples        # 例をすべて作り、JSON と Nim の出力の一致、プレビュー画像の一致を確かめる
./dev check out/*.lsp # 生成した .lsp が AutoCAD の読める形か
```

1. `main` から枝を切ります。
2. 振る舞いを変えたら、それを確かめるテストを `tests/` に足します。
3. 出力が変わると `./dev examples` が `examples/golden/` の `.lsp` や `docs/gallery/` の絵との不一致を報告します。意図した変更なら、絵を見て正しいことを確かめてから `out/<名前>.spec.lsp` を `examples/golden/<名前>.lsp` に、`out/<名前>.svg` を `docs/gallery/` にコピーし、`CHANGELOG.md` の「Output changes」に 1 行書きます。
4. 仕様の項目を足したら、JSON Schema（`autolispc schema` の出力、`schema/drawing-spec.schema.json`）、説明書 `docs/agents/drawing-spec.md`、`CHANGELOG.md` も合わせます。
5. AutoCAD でしか確かめられない変更は、確認の手順を `docs/design/` の該当文書に書き、Pull Request に「実機確認待ち」と書いてください。

## Freehand / Codex を使う場合

最初に [AGENTS.md](AGENTS.md) と [操作手順](docs/agents/agent-workflow.md) を読んでください。
任意 runner を変更したら `./dev agent-test`（ホスト Python 3.10+、モデル不要）も実行します。
既存の Nim テスト・作例とは独立しており、本体だけの開発に Python は不要です。

## 方針

- **同じ仕様からは同じ `.lsp`。** 出力に時刻・乱数・環境の値を混ぜないでください。
- **`.lsp` は `entmake` で描く。** AutoCAD のコマンドに頼ると、版や設定で結果が変わります。例外は寸法の結び付け（`docs/design/0004-dims-hatch-blocks.md`）だけです。
- **JIS の本文は引用しない。** リポジトリに置くのは数値と規則だけです。値には出典の規格番号を添えてください。
- **仕様の互換性を守る。** 同じ `specVersion` の中では、項目の追加だけができます。項目の削除・改名、既定値や意味の変更、通っていた仕様を通さなくすることは、`specVersion` を上げる変更です（`docs/design/0006-compatibility.md`）。
- **エラーの `code` は変えない。** エージェントがこれで直し方を判断します。新しいコードは `DiagCode`（`src/autolisp/diagnostics.nim`）と `docs/agents/error-codes.md` の両方に足します。メッセージの文言は変えて構いません。
- 設計を変えるときは `docs/design/` に記録を足します。

## ライセンス

貢献したものは [MIT License](./LICENSE) で公開されます。
