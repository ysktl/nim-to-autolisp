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

```sh
./dev test            # テスト
./dev examples        # 例をすべて作り、JSON と Nim の出力の一致、プレビュー画像の一致を確かめる
./dev check out/*.lsp # 生成した .lsp が AutoCAD の読める形か
```

1. `main` から枝を切ります。
2. 振る舞いを変えたら、それを確かめるテストを `tests/` に足します。
3. 描くものが変わり `./dev examples` がプレビューの不一致を報告したら、絵を見て正しいことを確かめてから `out/<名前>.svg` を `docs/gallery/` にコピーします。
4. 仕様の項目を足したら、JSON Schema（`autolispc schema` の出力、`schema/drawing-spec.schema.json`）、説明書 `docs/agents/drawing-spec.md`、`CHANGELOG.md` も合わせます。
5. AutoCAD でしか確かめられない変更は、確認の手順を `docs/design/` の該当文書に書き、Pull Request に「実機確認待ち」と書いてください。

## 方針

- **同じ仕様からは同じ `.lsp`。** 出力に時刻・乱数・環境の値を混ぜないでください。
- **`.lsp` は `entmake` で描く。** AutoCAD のコマンドに頼ると、版や設定で結果が変わります。例外は寸法の結び付け（`docs/design/0004-dims-hatch-blocks.md`）だけです。
- **JIS の本文は引用しない。** リポジトリに置くのは数値と規則だけです。値には出典の規格番号を添えてください。
- **エラーの `code` と `path` は変えない。** エージェントがこれで直し方を判断します。メッセージの文言は変えて構いません。
- 設計を変えるときは `docs/design/` に記録を足します。

## ライセンス

貢献したものは [MIT License](./LICENSE) で公開されます。
