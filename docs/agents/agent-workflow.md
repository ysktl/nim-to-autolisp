# Freehand + Codex 操作手順（P1 / P2）

PR17 の [設計 0007](../design/0007-generative-ui-agent-workflow.md)、[ADR](../design/0008-adr-agent-integration.md)、[MDR](../design/0009-mdr-agent-integration.md)、[検証契約](../design/0010-agent-integration-verification.md) に従う任意の入口です。
**P1 の3課題入口を維持し、P2で全20課題と明示opt-inの隔離backendを追加しました。実モデル比較と任意ローカルUIを追加しました。現行の採否は[設計0013](../design/0013-local-workbench-and-adoption.md)、操作は[ワークベンチ](workbench.md)を参照。**
P2の現行手順・課金/隔離の条件は [評価backendガイド](../../evals/backends/README.md)、[P2検証記録](p2-verification.md) を優先してください。以下のP1記録にあるmock入口は引き続き利用できます。 既存の CLI/MCP と Claude Code の評価 runner は変えません。

## 1. 準備・接続

Nim は従来どおり podman、任意 runner はホスト側 Python 3.10+ の標準ライブラリだけを使います。

```sh
./dev build
CLI="$(pwd)/bin/autolispc"
"$CLI" version
./dev agent-test
```

MCP の登録は利用者が設定先・既存サーバー・実行ファイルを確認して行います。このリポジトリのスクリプトは設定や認証情報を変更しません。

```sh
freehand --version
freehand mcp --help
freehand mcp add --help
codex --version
codex mcp add --help
codex exec --help
# 同名 autolisp があれば先に内容を確認。必要な利用者だけ登録する。
freehand mcp list
codex mcp list
freehand mcp add autolisp -- "$CLI" mcp
codex mcp add autolisp -- "$CLI" mcp
freehand mcp tools autolisp
freehand mcp call autolisp describe_schema '{}'
# stdin で仕様を渡す。output_path は使わない。
python3 -c 'import json; print(json.dumps({"spec": json.load(open("examples/cover_plate_a3.json"))}))' \
  | freehand mcp call autolisp validate_spec -
```

Codex の手動 TOML 例（`~/.codex/config.toml`。絶対パスは各自で置換）:

```toml
[mcp_servers.autolisp]
command = "/absolute/path/nim-to-autolisp/bin/autolispc"
args = ["mcp"]
```

Freehand の手動設定形式はインストール版の公式 [config](https://github.com/microsoft/FreeHand/blob/main/docs/config.md) を確認してください。Claude Code の `.mcp.json` を Freehand/Codex に流用しません。

**MCP 境界:** `validate_spec` は `isError=false` でも content の JSON が `ok=false` のことがあります。`ok=true`、`errors=[]` を確認し、警告は別に読む必要があります。preview/build は失敗時 `isError=true`。正常時は SVG/LSP の text で、画像ハンドルではありません。`output_path` は書込権限を持つため外部公開やレビュー役への無制限公開をしません。

## 2. モデルなしの一巡

```sh
python3 -m integrations.runner --task 01-base-plate --mock
python3 -m integrations.runner --task 09-counterbore-plate --mock
python3 -m integrations.runner --task 16-datum-perpendicularity --mock
```

`--mock` は既存 reference を合成 fixture として配送するだけです。**エージェントの生成能力を採点していません。** 結果は JSON 1件（outcome / reason / manifest パス）。終了値は 0=fixture_passed、1=未検証/停止、2=起動・usage エラーです。

手で用意した合成課題の案を検証する場合:

```sh
python3 -m integrations.runner --task 01-base-plate \
  --candidate out/candidate.json --candidate out/candidate-revised.json
```

`--candidate` は初回＋最大3修正の順に渡します。成功した時点で後続案は使いません。同じ code/path または失敗 check ID の再発で早期停止します。JSON 不正・プロトコル不整合・欠落・timeout は修正継続せず未検証として停止します。新しい試行は必ず新 run になり、旧ファイルを上書き・再利用しません。

対象は指定した合成課題の要求だけです。任意の実図面をこの3課題の checks で「検証済み」にしてはいけません。要求が未確定なら案を提出せず、質問と未確定事項を別ファイルに記録します。

## 3. 生成役・独立レビュー役への引き渡し

1. 隔離 OS ユーザー/コンテナ/VM に、`prompt.md`、公開 schema、drawing-spec/error-codes ガイドだけを置く。Freehand の作業領域は判定領域と分離する。home 全体・SSH/GitHub token・顧客図面・判定用 checks/reference・リポジトリの `.git` は渡さない。ネットワークは承認済みモデル接続だけに限定する。
2. [生成テンプレート](prompts/generate.md) に確定要求と出力場所を追記。Freehand は JSON と未確定事項を作る。判定 runner へは利用者が candidate bytes を渡す。このP1入口はモデルを起動しない（P2のopt-in入口は別）。
3. 別の読み取り専用領域に、要求、candidate、前版との差分、実際の診断をコピーし、[レビュー用テンプレート](prompts/review.md) で新しい Codex セッションに渡す。checks/reference は渡さない。隠し checks の出力をモデルへ渡すなら非盲検の修正試行として記録する。
4. Codex の所見はテキストで保存し、人が確認。モデルの「合格」は runner の grade の代わりにも、人の承認にもならない。P1 の `MockReview` は接続試験用のみ。P2のdual backendでは同版hash付きの実Codexレビューを別セッションで扱う。
5. 修正は新 candidate。初回＋3修正、同じ失敗の反復、時間・利用費上限、認証不足、要求不明で停止。予算・モデル正式ID・版・開始/終了時刻・token・例外処理も記録。ライブモデルの公平な単独/二役比較はP2のopt-in入口で実測する（現時点は未実測）。

公式 headless 入口の例（**利用者が権限・認証・費用を確認した隔離環境でのみ**）:

```sh
freehand -p - --json < generation-prompt.md > freehand.events.jsonl 2> freehand.stderr.log
codex exec --json --sandbox read-only - < review-prompt.md > codex.events.jsonl 2> codex.stderr.log
```

Freehand には sandbox がありません。Codex の read-only も、外部 MCP の副作用や広い読み取り権限を自動的に制限するものではありません。レビュー環境で不要な MCP は登録しないでください。プロンプトの禁止事項は OS のアクセス制御の代わりになりません。イベントログの grep、モデルの自己申告、終了値0だけで成功にしません。

## 4. runner の実装契約

実装: `integrations/runner/`。**ローカル・単一プロセスの fixture runner であり、悪意ある同一 OS ユーザーや任意実行ファイルを隔離する sandbox ではありません。** 信頼した本リポジトリとビルド済み `bin/autolispc` だけを使います。CLI を agent が差し替えられる環境は対象外です。

- run は `evals/runs/p2/<random-id>/`（P1の過去runは `evals/runs/p1/`）（gitignored、0700）。各 revision に spec bytes・親ID・hash、要求/checks、validation/preview/grade/build/MCP の stdout/stderr・exit・時刻・hash を保存。manifestVersion=1。外部へ自動配布せずログは非公開。
- UTF-8、1 MiB、深さ64、重複キー・非有限数・不正 Unicode をチェック。DrawingSpec の schema/意味検証は既存 CLI に委譲し、Python に図面仕様の実装を複製しない。
- 固定 argv の `version`, `validate -`, `preview -`, `grade checks.json candidate.json`, `build -`, `mcp` だけ。shell、任意引数、MCP `output_path` は使わない。入力ファイル名を引数へ展開しない。
- 子プロセスの環境は PATH=/usr/bin:/bin、run 内 HOME/TMPDIR、LANG/LC_ALL=C.UTF-8 のみ。モデル鍵・proxy・PYTHONPATH 等は引き継がない。
- 1コマンド15秒、CPU30秒、stdout/stderr各8 MiB、core dump 禁止。timeout/終了時は process group を kill。子プロセス全体のメモリ・通信制限は OS 隔離側の責務。runner 自身はネットワークを使わない。
- snapshot は排他的に作成、manifest は原子的に置換。symlink（親含む）、非通常ファイルを拒否。毎段階の前後で spec/要求/checks/binary/既存成果物・ログの hash を再照合する。
- validate は exit0 + ok=true + errors空。grade は最上位 valid/passed、exit、score、期待check ID の全件・重複・欠落を確認。valid だけの誤設計を通さない。
- 合成課題に限り独立grade後に build を試し、CLI/MCP 同版一致まで確認して `fixture.lsp` を保存。`build.stdout` を含む中間出力は未検証であり利用者向け配布物ではない。
- 結果は `fixture_passed` / `unverified` / `stopped`。manifest の humanApproval は常に not_approved、modelReview は not_run。未完の manifest は outcome=unverified のまま。SIGKILL/電源断後の自動再開・承認流用はない。
- 同一runを外部に編集させず、同一revisionを並行実行しない。再実行は別run。Web session/token、期限付き承認、並行UIの競合解決は未実装（P3）。

SVG はファイルとして保存するだけで、安全化や表示はしません。`<svg` の確認は XSS 対策ではありません。未信頼 SVG を HTML に挿入しないでください。人は同一版の要求・警告・プレビュー・レビューを確認し、実図面の build と AutoCAD 新規図面での実行は別の明示判断で行います。

## 5. 試験と未確認

```sh
./dev agent-test  # compiler を再ビルドし、mock と実 CLI/MCP を両方実行
# Python だけで mock 契約テスト（実 CLI の試験は skip と明示）
python3 -m unittest discover -s integrations/runner/tests -v
```

[実行記録・V-ID対応](p1-verification.md) を参照。P1/P2のfixture合格は単独/二役の実モデル採用ゲートを満たしません。Windows ネイティブ runner、モデル接続、MCP のユーザー設定への登録、AutoCAD/JIS 原文、UI は別の検証です。過去 Claude Code 20/20 と同条件のモデル比較はまだできません。

不要になった private run は利用者が内容を確認して削除してください。自動GC・公開用集計は P1 では行いません。顧客情報・ログ・認証値を Git に加えないでください。

現行のモデル接続は[サブスク限定0012](../design/0012-subscription-only-model-policy.md)と[実測・採否0013](../design/0013-local-workbench-and-adoption.md)に従う。P1当時の未実測記述はその時点の記録であり、現状の検証範囲は[最終記録](subscription-workbench-verification.md)を参照。
