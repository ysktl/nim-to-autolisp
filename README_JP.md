# nim-to-autolisp

[English](README.md)

ドキュメント: <https://ysktl.github.io/nim-to-autolisp/>

JSON で書いた図面仕様を検証し、JIS に沿った 2D の機械部品図を描く AutoLISP（`.lsp`）にします。
仕様は人が書いても、AI エージェントが書いても構いません。
誤りは場所（JSON のパス）と直し方つきで全件返り、AutoCAD を開く前に SVG で絵を確かめられます。

![カバープレートのプレビュー](docs/gallery/cover_plate_a3.svg)

`examples/cover_plate_a3.json`（約 40 行）から出したプレビューです。
同じ仕様から作った `.lsp` を AutoCAD で実行すると、図枠・表題欄・寸法・穴の指示・幾何公差まで、この絵のとおりに描かれます。

## できること

- **JIS の図面の約束を既定にする。** `sheet` を書けば、図枠・中心マーク・表題欄、線種（かくれ線・中心線・想像線）と太さつきの標準画層、文字スタイル、寸法スタイル、尺度が入ります。外れた文字高や尺度は警告で返します。
- **部品と記号を 1 行で置く。** 座ぐり・皿ザグリ・めねじの穴（JIS の穴の指示つき）、おねじ、キー溝、表面性状、データム、幾何公差の枠、引出線。
- **寸法は AutoCAD の寸法オブジェクト。** 図形に結び付いた関連寸法なので、AutoCAD で形を直すと寸法が追従します。許容差・はめあい記号も書けます。
- **検証してから出す。** エラーは `path` `code` `message` `hint` の JSON で全件まとめて返るので、AI がそれだけで直せます。
- **同じ仕様からは同じ `.lsp`。** バイト単位で一致します。出力は `entmake` だけで、AutoCAD 側の設定に左右されません。
- **MCP サーバー。** Claude Code などのエージェントから、検証・プレビュー・生成を道具として呼べます。

## はじめかた

**Windows 向けの公開済みバイナリがあれば、ビルドは要りません。** [Releases](https://github.com/ysktl/nim-to-autolisp/releases) に `autolispc-<版>-windows-x64.zip` があるか確認してください。まだ配布されていない場合は、Linux または WSL の Podman 環境で `./dev windows` を実行して zip を作成できます。[Windows 版のはじめかた](./docs/windows.md) に両方の手順があります。
以下は、ソースから使う手順です（Linux、macOS、Windows の WSL）。

### 1. 用意するもの

- [podman](https://podman.io/)。Nim のツールチェインはコンテナの中だけにあり、ホストに入れる必要はありません。
- AutoCAD（2018 以降を対象にしています。確かめた版は[下の表](#動作を確かめた環境)）。

```sh
git clone https://github.com/ysktl/nim-to-autolisp.git
cd nim-to-autolisp
./dev build        # 初回はツールチェインのイメージを作るので数分かかる。bin/autolispc ができる
```

### 2. 例の仕様を検証し、プレビューし、.lsp にする

```sh
./dev cli validate examples/cover_plate_a3.json
./dev cli preview  examples/cover_plate_a3.json -o out/cover_plate.svg
./dev cli build    examples/cover_plate_a3.json -o out/cover_plate.lsp
```

`validate` は `{"ok": true, ...}` を返します。`out/cover_plate.svg` をブラウザで開くと上の絵が出ます。

### 3. AutoCAD で描く

新しい図面で `APPLOAD` から `out/cover_plate.lsp` を読み込み、コマンド `COVERPLATE` を打ちます。
コマンド名は仕様の `command` です。

### 4. 自分の部品を描く

例の仕様をコピーして書き換え、`validate` → `preview` を繰り返します。
書き方は [docs/agents/drawing-spec.md](./docs/agents/drawing-spec.md)（英語。AI に渡す説明書を兼ねる）、全項目は JSON Schema [schema/drawing-spec.schema.json](./schema/drawing-spec.schema.json) にあります。
エディタで仕様の先頭に `"$schema": "../schema/drawing-spec.schema.json"` を書いておくと補完が効きます。

誤りがあると、たとえば次のように返ります。

```json
{"ok": false, "errors": [{"severity": "error", "path": "entities[0].radius",
  "code": "value.not_positive", "message": "radius must be greater than 0, got 0.0",
  "hint": "use a positive radius"}], "warnings": []}
```

## AI エージェントから使う（MCP）

`./dev build` のあと、Claude Code に登録します。

```sh
claude mcp add autolisp -- /絶対パス/nim-to-autolisp/bin/autolispc mcp
```

あとは「100 × 60 の板に M8 の座ぐり穴 4 個、A4、1:1 で」のように頼めば、エージェントが仕様を書き、検証とプレビューで自分で直し、`.lsp` を出します。
ツールの一覧と設定は [docs/mcp.md](./docs/mcp.md) にあります。

AI がどれだけ安定して描けるかは、JIS の課題図面 20 枚で測っています（[evals/README.md](./evals/README.md)）。
2026-12-18 の記録は sonnet で 20/20 合格、修正は最大 1 回でした。

## 図面仕様で書けるもの

| 分類 | `type` |
| --- | --- |
| 図形 | `line` `circle` `arc` `polyline` `text` `mtext` `point` `insert` |
| 寸法 | `dim-linear`（水平・垂直・平行）`dim-diameter` `dim-radius`。`tolerance` で許容差・± ・はめあい記号 |
| 断面とブロック | `hatch`（ANSI31、SOLID）、`blocks` でのブロック定義 |
| JIS 部品 | `hole`（キリ・ボルト穴・めねじ、座ぐり・皿ザグリ、穴の指示）、`thread`（おねじ）、`keyway`（JIS B 1301 のキー溝） |
| JIS 記号 | `surface`（表面性状）、`datum`、`gtol`（幾何公差の枠）、`leader`（引出線） |
| 用紙 | `sheet`: A0〜A4、尺度、表題欄（図名・図番・材質・作成者・日付） |

部品と記号は、ビルドの前に線・円・寸法などの普通の図形に展開されます。描かれた図面は AutoCAD でそのまま編集できます。

## 作例

| | 仕様 | コマンド |
| --- | --- | --- |
| ![カバープレート](docs/gallery/cover_plate_a3.svg) | [cover_plate_a3.json](./examples/cover_plate_a3.json): 座ぐり穴、めねじ、位置度、表面性状、許容差 | `COVERPLATE` |
| ![軸](docs/gallery/shaft_a3.svg) | [shaft_a3.json](./examples/shaft_a3.json): おねじ、キー溝の断面、はめあい | `SHAFT` |
| ![フランジ付きブッシュ](docs/gallery/bushing_a3.svg) | [bushing_a3.json](./examples/bushing_a3.json): 断面のハッチング、ブロック、関連寸法 | `BUSHING` |

`./dev examples` はすべての例を作り直し、プレビューがここの画像と一致することを確かめます（CI でも毎回）。

## 動作を確かめた環境

| AutoCAD | 確かめたこと | 日付 |
| --- | --- | --- |
| 2024 | `hello_line` と `floor_plan` の読み込み・実行、日本語の表示 | 2026-12-16 |
| 版は未記録 | `flange_a3`（図枠・線種・表題欄）、`bushing_a3`（寸法・ハッチ・ブロック、関連寸法の追従） | 2026-12-16〜18 |
| 2027 | `cover_plate_a3`（JIS 部品と記号）、`shaft_a3`（ねじ・キー溝の断面・はめあい）、`bushing_a3` の再確認 | 2026-12-22 |
| 2018 | まだ確かめていない（1.0 の条件） | — |

出力は BOM なしの UTF-8 です。上の版では日本語は化けませんでした。
LT と互換 CAD は対象外です（1.0 のあと）。

## 知っている弱点

- **JIS の表の値は原文で確かめていません。** ねじ・ボルト穴・座ぐり・キーの寸法表と穴の指示の書き方は、`src/autolisp/jisparts.nim` に印をつけてあり、JIS 原文での確認待ちです（`docs/design/0005-jis-parts.md`）。
- **エラーメッセージは英語です**（1.0.0 まで）。`code` は変わらず、一覧は [docs/agents/error-codes.md](./docs/agents/error-codes.md) にあります。
- **文字コード。** `.lsp` をシステムの ANSI コードページで読む古い環境では日本語が化けるかもしれません。その場合は BOM を付けるか Shift-JIS に変換してください。
- 範囲は 2D の部品図です。組立図と部品表は 1.0 のあとに扱います。

## Nim のライブラリとして使う

仕様の下には、AutoLISP を型付きの AST として組み立てる Nim のライブラリがあります。
JSON で書けないものを描くときや、自分の道具に組み込むときに直接使えます。

```nim
import autolisp

var body: Program
body.add ensureLayer(newLayer("HELLO", color = 3))
body.draw newLine(pt(0.0, 0.0, 0.0), pt(100.0, 50.0, 0.0), onLayer("HELLO"))
body.draw newArc(pt(0.0, 0.0, 0.0), 25.0, rad(0.0), toRadians(deg(90.0)), onLayer("HELLO"))

var file: Program
file.add body.asCommand("HELLO")
file.writeLspFile("out/hello_line.lsp")
```

実数の小数点、文字列のエスケープ、32 ビットの整数、DXF の必須コードはコンストラクタが守ります。
角度は `Degrees` と `Radians` が別の型で、図形に度を渡すとコンパイルエラーになります（`entmake` はラジアンで受け取るため）。
モデル化していない関数は `call("command", str("_.ZOOM"), str("_E"))` か、検査なしの `raw(...)` で書けます。

| 段 | 何をするか |
| --- | --- |
| `sexp` `forms` | S 式の AST と、`defun` `setq` `if` などの構文 |
| `geom` `dxf` `entities` | 点と角度の型、DXF グループコード、型付き図形の `entmake` 出力 |
| `program` | 文を集め、`c:` コマンドに包み、ファイルに書く |
| `spec` `diagnostics` | JSON の図面仕様の読み込み・検証（全件の構造化エラー）・AST への変換 |
| `readback` `preview` `dimassoc` | `.lsp` が描くものの読み戻し、SVG プレビュー、寸法と図形の結び付け |
| `jis` `jisparts` | 図枠・画層・線種・文字と寸法のスタイル、JIS 部品と記号の展開 |
| `sexpcheck` | 出力した `.lsp` を読み直し、AutoCAD が読めない箇所を報告する（`./dev check`） |

例は `examples/hello_line.nim` と `examples/floor_plan.nim`、設計の記録は `docs/design/` にあります。

## Freehand + Codex / ローカルUI（任意）

[操作ガイド](docs/agents/agent-workflow.md) に MCP 設定例、生成/独立レビューの手順、
モデル不要の合成3課題 runner を用意しています。`./dev agent-test` で検証できます
（ホスト Python 3.10+ が追加で必要）。[P2評価ガイド](evals/backends/README.md) に全20課題と明示opt-inの隔離backendも用意しています。Plus以降のサブスクだけで[実比較](evals/results/20261226-subscription-comparison.json)を実施し、単独方式を基本としています。[ローカルUI](docs/agents/workbench.md)と同版承認・配布bundleも任意で使えます。モデル生成UI・CAD自動操作は採用しません。
`fixture_passed` は人の承認や製造可能性を意味しません。

## 開発

```sh
./dev test            # テスト
./dev examples        # 例をすべて作り、examples/golden/ の .lsp とプレビュー画像との一致を確かめる
./dev check out/*.lsp # 生成した .lsp が AutoCAD の読める形か
./dev windows         # Windows 版の zip を dist/ に作る
./dev help            # 全コマンド
```

貢献の手順は [CONTRIBUTING.md](./CONTRIBUTING.md)、変更履歴は [CHANGELOG.md](./CHANGELOG.md)、計画は [docs/roadmap.md](./docs/roadmap.md) にあります。

## ライセンス

[MIT License](./LICENSE)
