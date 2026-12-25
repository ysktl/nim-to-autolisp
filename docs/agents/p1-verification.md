# P1 検証記録 — Freehand + Codex 用のオフライン入口

- 日付: 2026-12-26 JST（2026-12-25 UTC）
- 対象: main `edc1215`（PR17）を基点とする P1 作業差分
- 結論: **オフライン契約・代表3課題の CLI/MCP 試験は合格。live 連携/隔離・単独/二役比較は未検証。P2 は Hold。**
- 実装: `integrations/runner/`、[操作ガイド](agent-workflow.md)、[検証仕様 0010](../design/0010-agent-integration-verification.md)

## 環境と公式 CLI usage の確認

Linux x86_64 / WSL2、ホスト Python 3.13.5、podman 内 Nim 2.4.0、autolispc 0.1.0。
CLI SHA-256: `34a959579491e0b34c5712f9f828406be8215dc979ca5dda3b8b544ad05cebb5`。
これは本環境で観測した実行ファイルの同一性であり、他環境のビルド結果や真正性を保証しない。

次をローカル実行して usage を確認した。モデル呼出、認証確認、MCP のユーザー設定への登録・変更はしていない。

| 対象 | 観測版 | 確認した help と構文 |
| --- | --- | --- |
| Microsoft FreeHand | `freehand 0.1.3` | `freehand --help`, `freehand mcp --help`, `freehand mcp add --help`。`-p -` は stdin、`--json` は JSONL。`mcp add NAME -- COMMAND [ARGS...]`、`mcp call NAME TOOL -` は JSON stdin |
| OpenAI Codex | `codex-cli 0.179.0` | `codex exec --help`, `codex mcp --help`, `codex mcp add --help`。`exec --json --sandbox read-only -`、`mcp add NAME -- COMMAND...` |
| Nim | `2.4.0` | `./dev exec nim --version` |
| compiler | `0.1.0` | `./dev cli version`（再コンパイル）、`bin/autolispc version` |

モデルID・認証方式・token・料金・実モデルの所要時間は未計測。help の確認は Freehand/Codex からの実接続成功を意味しない。
公式資料は [Freehand usage](https://github.com/microsoft/FreeHand/blob/main/docs/usage.md)、
[Freehand config](https://github.com/microsoft/FreeHand/blob/main/docs/config.md)、
[Codex MCP](https://learn.chatgpt.com/docs/extend/mcp)、[Codex CLI](https://learn.chatgpt.com/docs/cli/reference)。
実行版の help を優先し、今後の版に構文を無条件に流用しない。

## 実行した検証

| コマンド | 結果 |
| --- | --- |
| `./dev agent-test` | **21 tests OK、skip なし**。mock generation/review/compiler と実 CLI/MCP の両方 |
| `scripts/test-agent-workflow.sh --no-build` | **21 tests OK、skip なし**。CI と同じテスト入口 |
| `./dev test` | 既存 Nim テスト全件合格（既存20課題の reference 採点を含む） |
| `./dev examples` | 既存全作例の JSON/Nim parity、golden .lsp、SVG 一致 |
| `./dev check out/*.lsp` | 生成8ファイルすべて well formed |
| `gh actions-lock --verify-local` | 全4 workflow の依存 coverage 合格 |
| `gh actions-lock --verify` | 全4 workflow valid。`uses:` の変更なし、lockfile変更不要 |
| `ruff check integrations/runner` | 合格（開発時の任意ツール。runner/CI に Ruff 依存は追加しない） |
| `ruff format --check integrations/runner` | 合格 |
| `bash -n dev scripts/test-agent-workflow.sh`、`git diff --check` | 合格 |

CI は既存と同じ digest 固定 Nim イメージを Docker で使い、ホスト Python で runner を試験するジョブを追加。
ローカルでは podman `--network none` による CLI build 後に `--no-build` を実行して確認した。
**GitHub 上の新ジョブの実行は未確認**。Windows ネイティブ runner/今回の Windows ビルドも未実行で、既存 Windows workflow は変更していない。

## 代表3課題の証跡

各課題で `python3 -m integrations.runner --task <課題> --mock` 相当を実行。
同一保存bytesと実行ファイルを CLI/MCP に渡し、diagnostics、SVG、LSP の一致を照合した。
`--mock` は既存 reference を配送するので、**モデルの性能・独立生成能力の評価ではない**。

| 課題 | 独立 grade | 修正 | 結果 | private run ID |
| --- | --- | --- | --- | --- |
| 01-base-plate | 6/6 | 0 | fixture_passed、CLI/MCP一致 | `b9f50fea7d574c8a9fefd98e7605c9b8` |
| 09-counterbore-plate | 10/10 | 0 | fixture_passed、CLI/MCP一致 | `cf1f64d134214444b7b642659e533fa7` |
| 16-datum-perpendicularity | 7/7 | 0 | fixture_passed、CLI/MCP一致 | `47205fe0317e4bf98c8132dcd6e132e7` |

manifest は `evals/runs/p1/<run-id>/manifest.json`、revision の bytes/診断/画像/LSP/実行証跡は同じ run 内。
ローカルの実行ログは `.cache/p1-verification/` に保存した。両方とも gitignored であり配布物ではない。
永続的な再現方法は上表のコマンドとコミット対象の合成fixture・テスト。再実行の run ID/時刻は変わる。

観測した LSP SHA-256（各実行で MCP text の hash と一致）:

```text
01-base-plate             5524be95d4cb7b9653c851da68602e5a0d5ff52c25204173f968c6e95ce17ca8
09-counterbore-plate      bdb64c680872b55e5755daf35664ade4def67937e73f53e5a7969cb5eb02585b
16-datum-perpendicularity ddc9846cd739bd9e21f892b0649733c96eb336f4173d8b26a27a751356906cba
```

## V-ID と試験の対応（P1 に該当する部分だけ）

`integrations/runner/tests/test_contracts.py` / `test_runner.py` の test 名に V-ID を記した。

| ID | 実行・観測 | 範囲と残り |
| --- | --- | --- |
| V-01 / FR-01 | 3 fixture の CLI/MCP diagnostics と SVG/LSP bytes一致。異常specのdiagnosticsも一致 | UIは未実装 |
| V-02 / FR-02 | 実 MCP `isError=false + ok=false`、非0、invalid JSON、重複キー/非有限値/不正UTF-8/過大/深いJSON、timeout、出力上限、欠落/重複MCP応答、grade結果欠落/重複IDを拒否 | 任意モデルの未知イベント形式は扱わない |
| V-03 / FR-03 | valid だが穴中心を1mmずらした実specをgradeで拒否。nested passedのみ・score/exit不整合も拒否 | checks が検査しない条件の保証はない。未確定条件の対話検出はlive未確認 |
| V-04 / FR-04 | spec/checks/binary改変・診断ログ削除を検出。修正は親付き新revision。新runは旧成果物を流用しない | UI遅延応答、並行操作、承認token/期限は未実装 |
| V-05 / FR-05 | 固定argv、shell文字入りファイル名の非実行、環境allowlist、symlink（親含む）/FIFO拒否、run内限定の書込 | 同一OSユーザーによる競合攻撃のsandboxではない。session/URL/HTTP/tokenはP3 |
| V-07 / FR-07 / NFR-02 | 初回＋3修正、同一失敗の早期停止、未配送candidate、mock review欠落/拒否、KeyboardInterruptで未検証を保存 | SIGKILL後の自動再開なし。未完manifestはunverified。認証/費用上限はlive backend未実装 |
| V-08 / NFR-01 | Nim test / 全作例 / golden / SVG / lspcheck 合格 | 今回の Windows/AutoCAD 実機は未検証 |

V-06（SVGの安全な表示）、V-09（アクセシビリティ）、V-10（モデル/操作方式比較）は未実施。
`<svg` prefix のチェックは sanitizer ではなく、runner は画像を表示しない。

## 次 Gate・停止判断

**P1 のオフライン部分のみ完了。P2 への進行判断は Hold。**

- Freehand/Codex の正規接続・モデル正式ID・認証/利用枠・費用を利用者が確認する。
- checks/reference/binary を生成役の書込・読取対象から外した OS 隔離を実環境で確認する。
- opt-in live backend と予算・全体timeout・実測値の記録を P2 の別PRで設計する。
- 同じ20課題/同じ採点・予算/初回＋3修正で単独Freehand、単独Codex、二役を比較する。
- 18/20・重大false green 0を未計測のまま満たしたと扱わない。併用の価値がなければ単独に縮小する。
- draft PR の作成・マージ・公開はこのローカル検証では行っていない。

人の明示承認、JIS 原文照合、AutoCAD 2018〜実機、製造・設計安全性は別課題。既存1.0完成条件は変更しない。

## 後続追記

PR18は2026-12-26 JSTにCI全件成功（Windowsを含む）後にマージ済み。
以後のP2コード/オフライン試験と未確認範囲は [P2検証記録](p2-verification.md) を参照。
上記のP1試験時点の記録は実モデル検証済みへ読み替えない。
