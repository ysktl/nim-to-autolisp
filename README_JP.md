# nim-to-autolisp

[English](README.md) · [ドキュメント](https://ysktl.github.io/nim-to-autolisp/)

JSON の図面仕様から、2D 機械部品図を描く AutoLISP（`.lsp`）を生成します。
AutoCAD を開く前に仕様を検証し、SVG でプレビューできます。

![カバープレートのプレビュー](docs/gallery/cover_plate_a3.svg)

作例: [cover_plate_a3.json](examples/cover_plate_a3.json)

追加作例: [卓上ボール盤（A2・三面図）](docs/examples/drill-press-a2.md)。配置検討用の概略図で、AutoCAD 2027 での正常作図の利用者報告があります。

## できること

- 図形・寸法・ハッチ・ブロックに加え、穴・ねじ・キー溝・幾何公差などを配置。
- JIS の慣例に沿った図枠・表題欄・画層・線種・尺度を設定。
- 誤りの場所と修正ヒントを JSON で返し、同じ仕様から同じ `.lsp` を生成。
- CLI と MCP を通じて、人からも AI エージェントからも利用可能。

## はじめかた

ソースから使うには [Podman](https://podman.io/) が必要です（Linux / macOS / WSL）。
Windows 向けバイナリの入手・ビルドは [Windows ガイド](docs/windows.md)を参照してください。

```sh
git clone https://github.com/ysktl/nim-to-autolisp.git
cd nim-to-autolisp
./dev build
./dev cli validate examples/cover_plate_a3.json
./dev cli preview examples/cover_plate_a3.json -o out/cover_plate.svg
```

`out/cover_plate.svg` を開き、仕様・要求との一致と警告を確認したら生成します。

```sh
./dev cli build examples/cover_plate_a3.json -o out/cover_plate.lsp
```

AutoCAD の新規図面で `APPLOAD` から `.lsp` を読み込み、`COVERPLATE` を実行します。
自分の図面は作例の JSON をコピーして編集してください。

## AI エージェントから使う

Freehand・Codex・Claude Code から、JSON 仕様の作成・修正、検証、SVG プレビュー、
LSP 生成まで利用できます。AutoCAD の操作は自動化しません。

- **接続とツール:** [MCP ガイド](docs/mcp.md)
- **Freehand / Codex:** [設定・操作手順](docs/agents/agent-workflow.md)。基本は Codex 単独＋決定的 runner、二役は任意です。
- **評価・制約:** [評価ガイド](evals/backends/README.md)。Freehand/Codex のモデル利用は正規サブスク枠のみ、live 呼出は明示承認が必要です。

## 注意点

- 対象は 2D 部品図です。AutoCAD 2024 / 2027 の一部作例で確認済みですが、2018 は未確認、LT・互換 CAD は対象外です。
- JIS 表値・注記の原文照合は未完了です。JIS 適合や製造可能性を保証しません。
- 検証成功だけでは要求充足を保証しません。独立した要求チェックと、人による同じ版のプレビュー確認が必要です。

## 詳しい使い方

- [図面仕様ガイド](docs/agents/drawing-spec.md) / [JSON Schema](schema/drawing-spec.schema.json) / [エラーコード](docs/agents/error-codes.md)
- [作例](examples/) / [Nim ライブラリの例](examples/hello_line.nim)
- [ローカル製図 UI（任意）](docs/agents/workbench.md)
- [変更履歴](CHANGELOG.md) / [ロードマップ・確認記録](docs/roadmap.md)

## 開発

```sh
./dev test
./dev examples
./dev check out/*.lsp
```

開発手順は [CONTRIBUTING.md](CONTRIBUTING.md)、エージェント向けの方針は [AGENTS.md](AGENTS.md) を参照してください。

## ライセンス

[MIT](LICENSE)
