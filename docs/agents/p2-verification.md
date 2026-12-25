# P2 検証記録（2026-12-26）

## PR18 と継続実装

[P1 の PR18](https://github.com/ysktl/nim-to-autolisp/pull/18) は、Nim・作例・新規runner・
Actions lock・Windows build/実行のCI成功後、利用者の指示でマージした。
merge commit: `3599f6c108db54e3501d632c8473b192bbfb289e`。

同じ指示によりP2の共通runner・全20課題・隔離backend・比較集計を実装した。
**コード/オフライン試験の完了と、実モデルによるゲート達成・採用は別。**
P1記録の未実測項目を実測済みに読み替えない。

## 実行結果

環境はP1と同じLinux/WSL、Python 3.13.5、Nim 2.4.0。bubblewrapを追加の任意OS依存として使用。

| 実行 | 観測 |
| --- | --- |
| `./dev agent-test` | **32 tests OK、skipなし** |
| `python3 -m integrations.runner.evaluate --backend mock` | **20/20 fixture_passed、livePassed=0、gate=hold** |
| `./dev test` | 既存Nim全件合格（20課題referenceを含む） |
| `./dev examples` / `./dev check out/*.lsp` | parity/golden/SVG一致、8 LSP well formed |
| `gh actions-lock --verify` | 全4 workflow valid、uses変更なし |
| `ruff check integrations/runner` / `ruff format --check integrations/runner` | 合格 |
| `git diff --check` / `bash -n dev scripts/test-agent-workflow.sh` | 合格 |
| 本物のFreehand/CodexをSandboxのnetwork OFFで `--version` | `freehand 0.1.3`、`codex-cli 0.179.0`、両方exit0 |

本物harnessの確認は**ネットワークなしの起動だけ**。credentialの読取・マウント、モデル呼出、
ユーザー設定変更はしていない。新しいP2のGitHub CIジョブ内容はローカルで試験したが、GitHub上では未実行。
PR18のWindows CI成功はP2のnative Windows runner対応を意味せず、P2 runnerはLinux/WSL用。

private suite: `evals/runs/p2/suite-54236bdee09a4bc3b1219928041beb95/summary.json`。
stdout/stderr・revision・manifest・model起動記録はsuite内（gitignored）。
ローカル検証ログは `.cache/p1-verification/p2-*.log`。
これらを公開成績として自動コミットしない。再現手順は[backendガイド](../../evals/backends/README.md)。

## 追加試験の対象

- 全20課題で実CLI/MCPのdiagnostics、SVG/LSP、grade全check IDを照合。
- **偽harness**を実bubblewrapで動かし、Freehand単独/Codex単独/二役をモデル通信なしで試験。
  ホストの既知ファイル・checks・reference・.gitが不可視、公開入力がreadonly、秘密環境変数が非継承であることをassert。
- versioned完了イベント、usage欠落、failedイベント、最終結果重複、不正JSON、モデル/hash不一致を拒否。
- レビュー拒否から新revisionへの修正、同一拒否で早期停止、質問/レビュー欠落時のbuild禁止。
- 起動回数上限、試行wall-time上限、timeoutの停止。料金を未取得の0にしない。
- failure/missingを分母に残す集計、重複試行・mockのlive合格偽装を拒否。
- 中断後の未実行試行の記録、保存済みprotocol/resultだけからの欠落再集計（モデル再開なし）。

偽harnessの単体試験で用いた `eval_passed` は契約のエミュレーションであり、実モデルの成績ではない。
本検証のモデル使用量/料金/実モデル所要時間は**未計測**。全20referenceのmock合格を18/20の採用基準へ流用しない。

## 残り・ゲート

**P2採用判定とP3以降はHold。** 以下の準備と実測が必要。

1. 利用するFreehand/Codexの正規model ID・認証/利用枠・provider側の費用上限を利用者が指定/確認する。
2. 明示auth.jsonと専用VM/OSユーザー、宛先制限egress等を実環境で確認する。
   bubblewrapのnetwork許可は宛先フィルタではなく、harness内部API回数/課金額のハード上限もない。
3. 代表3課題、続いて全20課題で単独/二役を同一予算・同じ入力/採点で測定する。
   18/20、重大false green 0、時間/利用量/保守負担から二役の価値を判断する。
4. ゲート達成後にのみ、P3の固定UI/local adapterとOpenUI fixtureを別実装として開始。
   P4のモデル生成UI/ユーザー比較、P5の配布はさらに各ゲートを満たしてから判断する。

実図面・企業情報の外部送信、モデルサービスへの自動ログイン、CADの自動起動、JIS適合・製造保証は行っていない。
