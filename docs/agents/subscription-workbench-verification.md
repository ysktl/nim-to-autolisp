# サブスク限定・実比較・ワークベンチ最終検証（2026-12-26）

## 変更の基点と採否

PR19はCI全件成功後にマージ済み（`2164253df5d9ce3343628dff44f108227cc2a6a2`）。
その後の利用者指示により、サブスク限定、実比較、不具合修正、任意UI・ローカルbundleを実装した。
[採否0013](../design/0013-local-workbench-and-adoption.md) のとおり単独Codexを任意の基本方式とし、
二役標準化・モデル生成UI（P4）は見送る。P4を実装/実測済みと偽らず、固定UIへの縮小分岐を選ぶ。

## 実モデル評価（合成データ・サブスクOAuthだけ）

[60試行の公開集計](../../evals/results/20261226-subscription-comparison.json)。
同じ20課題、model指定gpt-6.1-sol、120秒/試行・最大8harness起動・初回+3修正。
Freehand 0.1.3、Codex 0.179.0、Linux/WSL2、Nim 2.4.0、compiler 0.1.0。
Freehandは最終イベントのmodel値を照合、CodexはCLI指定model値で実model確認とは区別する。

| 方式 | 独立採点合格 | 未検証 | 停止/未実行 | 分母 |
| --- | --- | --- | --- | --- |
| Freehand単独 | 18 | 2 | 0 | 20 |
| Codex単独 | 18 | 2 | 0 | 20 |
| Freehand生成+Codexレビュー | 12 | 3 | 5 | 20 |

02/05は各方式が不足条件を質問して未検証。二役13は同じ失敗で停止、16でFreehandの認証更新時にOSErrorとなり、
17〜20は未実行として分母に残した。欠落や認証失敗を合格にしない。
単独の観測中央値は13,813.5ms / 9,349.5ms、各課題1試行なので一般的な性能保証ではない。
二役は時間/usage欠測があり、改善率を算出しない。tokenはharness観測であり料金明細ではない。

privateの元suite: `evals/runs/p2/suite-ba510d42c12b4d849715f90d3631898c/`。
公開集計には要求/checks/schema/guide/bin/spec/artifactのhashを残し、account ID、token、auth path、privateイベントを含めない。
認証更新を無断で迂回・再試行せず、APIキー課金・追加購入・他providerへのfallbackは行っていない。

### 評価で見つけた既存不具合

1. ツールを禁止しつつ公開入力をファイル参照だけで渡していたため、モデルが読めなかった。
   公開要求/schema/guideだけをプロンプト本文へ直接埋め込み、隠しchecks/referenceは引き続き渡さない。
2. 公開JSON Schemaの `$defs.point` が座標helperとPOINT entityで衝突していた。
   helperを `$defs.coordinate` に分離し、XY/XYZの既存CLIの意味に揃えた。Nim回帰試験を追加。
   DrawingSpecのフィールド・意味、診断code、LSP/goldenは変更しない。

失敗した初期smokeもprivate runとして残し、60試行の成績に合算して成功率を水増ししない。

## 現行実装のローカル検証

| コマンド/試験 | 結果・範囲 |
| --- | --- |
| `scripts/test-agent-workflow.sh --no-build` | **50 tests OK、skipなし**（モデル通信なし） |
| `./dev test` | 既存Nim全件とschema衝突の回帰に合格 |
| `./dev examples` / `./dev check out/*.lsp` | JSON/Nim parity、golden/SVG一致、8 LSP well formed |
| `npm ci --ignore-scripts` / `npm run build`（integrations/openui） | 固定lockfileからTypeScript・Viteビルド成功 |
| `npm test` | **Chromium 3 tests OK**（通常、遅延応答、悪意ある注記） |
| axe WCAG A/AA / keyboard | 自動検査の違反0、差分領域のfocusabilityを修正 |
| `npm audit --audit-level=high` | 依存監査0 findings（実行時点） |
| `scripts/package-workbench.sh --no-build` | Linux/WSL bundle生成、同じ入力で同じtar.gzを再生成 |
| 展開bundleを `WORKBENCH_ROOT` で指定したbrowser試験 | **3 tests OK**、配布runtimeだけから起動 |
| bundle manifest / allowlist検査 | 全格納fileのhash一致、path traversal/symlink・credential/private runの混入なし |
| `ruff check` / `ruff format --check` / frontend Prettier | 合格 |
| `gh actions-lock --verify` / `--verify-local` | 全4 workflow合格、新jobのsetup-nodeもlock済み |
| `bash -n` / `git diff --check` / Markdown相対リンク | 合格 |

ローカルログは `.cache/subscription-verification/`、画像は
`integrations/openui/test-results/workbench.png`（どちらもgitignored）。
追加CI jobは同じCLI toolchain、固定Node、npm lockからbuildし、browserと展開bundleを試験する。
上表はローカル試験の記録であり、新jobのGitHub実行結果は後続PRのChecksで別に確認する。

## V-IDと保証範囲

- V-01: 全20fixtureのCLI/MCP一致、同じspec bytesのUI/compiler LSP一致、SVGは検査だけでbytesを書き換えない。
- V-02: strict UTF-8/重複キー/非有限値/サイズ/深さ、exit/report/grade全件、timeout/欠落をfail-closed。
- V-03: 穴中心の誤りを独立gradeで拒否。未確定事項・未確認checkboxのまま承認不可。
  自由仕様の要求一致は人の独立確認であり、自動保証ではない。
- V-04: 親revision・spec/preview/bin hash、古い遅延応答、期限切れ/偽造token、改変/欠落でbuild不可。
  同版build再試行は同じartifactでidempotent。承認tokenはmanifestへ保存しない。
- V-05: Host/Origin/session、cross-session artifact、path/symlink/未知action/output_path拒否。
  サブスクAPIキー拒否、CONNECTのhost/port/method拒否、namespace外host loopback不可視、relay上限/親終了cleanup。
- V-06: script/event/foreignObject/style/外部参照/DTD等を拒否し、注記はtextのまま。browserの外部requestなし。
- V-07: 最大3修正・同一失敗・認証/プロトコル障害後の停止、未実行分母維持、モデルなしmock回帰。
- V-08: 既存Nim/golden/CLI/MCPを維持。P5 bundleはLinux x86_64/WSL2のみ。
- V-09: keyboard・semantic labels・axe自動検査。**人のscreen reader試用は未確認**。
- V-10: 単独/二役の60試行・欠測/usage/時間を記録。**UIの人による完成時間比較は未実測**。

## なお未確認・実施しないこと

比較後にegressをshared host networkから固定CONNECT relayへ強化した。
厳格egress下のstub/許可拒否/双方向relay、両本物harnessの `--version` は確認したが、
**その下で全20課題を再測定してはいない**。旧ネットワーク条件の成績を新条件の保証として使わない。

サブスク残枠、paid tier、token有効性をローカルファイルだけで証明しない。利用権は利用者、tokenは公式サービスが確認する。
readonly credentialのrefreshが必要になれば停止し、利用者が通常の公式harnessで再認証を確認してから新runにする。

JIS原文、AutoCAD 2018〜実機、設計強度・製造安全性、Windows native/macOS bundle、実利用者試用は未検証。
モデル生成UIは未実装のまま採用を見送り、速度改善等を捏造しない。
Release/upload、クラウド資源、認証設定の自動登録、プラン変更、追加クレジット購入、自動CAD実行は行わない。

## 追補: 版競合と画像読込の回帰（2026-12-26）

PR20マージ後の継続作業。実モデル呼出・認証更新・公開・CAD起動は行っていない。
現行固定UIのV-04/V-06を補強し、DrawingSpec/CLI/MCP/schema/goldenは変更しない。

- 保存中に編集された場合、保存成功したserver側の親revisionだけを保持する。
  その古い成功応答や失敗診断は編集後の画面に反映せず、続けて新revisionを保存できる。
- 編集時は旧画像と目視確認を取り除く。画像取得・正常な画像読込・同版照合が
  揃うまで目視確認/承認を許可しない。画像失敗は要求確認の成功で隠さない。
- 編集後に届いたLSPのdownloadを破棄する。serverが承認失効を返したら、
  ブラウザ内の旧confirmation tokenを維持しない。
- browser試験を3件から10件へ拡張。追加7件のうち失効通知試験だけは公開応答を注入し、
  server側の期限切れ拒否は既存Python試験と区別する。

| 実行コマンド/試験 | 今回の結果 |
| --- | --- |
| `./dev agent-test` | **50 tests OK、skipなし**。CLIを再ビルド、モデル通信なし |
| `./dev test` / `./dev examples` / `./dev check out/*.lsp` | Nim全件、parity/golden/SVG一致、8 LSP well formed |
| `npm ci --ignore-scripts` / `npm run build`（integrations/openui） | 固定lockfileからビルド成功 |
| `CHROMIUM_PATH=… npm test` | **10 tests OK**、通常フローのaxe違反0、外部requestなし |
| `scripts/package-workbench.sh --no-build`（2回） | tar.gzのbytes一致。154 fileのmanifest hash一致、path/type/0700系の権限検査合格 |
| 展開先を `WORKBENCH_ROOT` に指定した同じbrowser試験 | **10 tests OK**、展開runtimeから起動 |
| `npx prettier --check src tests package.json tsconfig.json index.html` | 合格 |
| `npm audit --audit-level=high` | 0 vulnerabilities（実行時点） |

このホストにはPlaywrightが既定で要求するChromium headless shell 1254がなかったため、
既存の `~/.cache/ms-playwright/chromium-1259/chrome-linux64/chrome` を
`CHROMIUM_PATH` で明示した。既定ブラウザを追加取得しての試験やGitHub CIの実行結果とは区別する。
修正前は追加した最初の5試験を含む8件中4件が失敗し、修正後は全10件が合格した。
ログは `.cache/remaining-verification/`（gitignored）。

上記「なお未確認・実施しないこと」の厳格egress下の実モデル再測定、人のscreen reader/所要時間比較、
AutoCAD 2018以降の実機、JIS原文・製造安全性、他OSの確認は今回も未実施。
これらを自動試験の合格で置き換えない。

## 追補: PR21のマージと配布検査の自動化（2026-12-26）

[PR21](https://github.com/ysktl/nim-to-autolisp/pull/21)は、Nim、作例、CLI/MCP、workbench、
Windows build/実行、workflow lockの全7 check成功後にマージ済み（`b9d62cc33ee7fcd5e2f0a04ce3c45e506c6b8f39`）。
タグRelease jobは意図どおりskipであり、Release公開の成功とはしない。
GitHubのworkbench jobでは既定のPlaywright Chromiumでも10件の試験に合格した。

今回、以前は手動だったbundle検査を `python3 -m integrations.workbench.verify_bundle ARCHIVE` に移した。
archiveを展開・実行せず、strict manifest/hash/file set、必須runtime/課題/直接依存LICENSE、
内容allowlist、canonical path、通常file/dir、private mode/uid/gid、サイズ/件数上限を検査する。
`package-workbench.sh --no-build` でも直接依存LICENSEが欠ければ停止する。
検査成功した一時archiveだけをdistへ置き、失敗時は既存archiveを保持する。
CIには2回の作成結果のbytes一致を追加した。公開・署名・配布元の真正性の保証は追加しない。

| 実行コマンド/試験 | 今回の結果 |
| --- | --- |
| `./dev agent-test` | **59 tests OK、skipなし**。合成archive検査9件と既存50件、モデル通信なし |
| `CHROMIUM_PATH=… npm test` / 展開bundleの `WORKBENCH_ROOT=…` | 各**10 tests OK**、通常フローのaxe違反0、外部requestなし |
| `scripts/package-workbench.sh --no-build`（2回） | bytes一致、自動検査で**155 file**のhash/集合/必須file/パス/型/権限一致 |
| `python3 -m integrations.workbench.verify_bundle dist/autolisp-workbench-0.1.0-linux-x64.tar.gz` | `ok=true`、exit 0 |
| `ruff check` / `ruff format --check` / `bash -n` / `git diff --check` | 合格 |
| `gh actions-lock --verify` / `--verify-local` | 4 workflow合格、依存pinの変更なし |

ローカルbrowserは前追補と同じChromium 1259を明示指定。ログは `.cache/remaining-verification/`。
新しいCI変更のGitHub結果は、今回の追加PRのChecksで別に確認する。
Nim/CLI/MCP/schema/goldenには変更なし。PR21のCI/ローカル結果を今回の新規試験と混同しない。

### 現在残る条件

| 条件 | 次の実施に必要なもの | 今回の扱い |
| --- | --- | --- |
| 厳格egress下の実モデル再測定 | 明示のモデルID、readonly認証ファイル指定、正規サブスク利用権/残枠の利用者確認、合成データ送信承認 | 未実施。以前の認証障害を無断で再試行しない |
| 人のscreen reader試用（V-09） | 実利用者・screen reader・同版preview確認の記録 | 自動axe/keyboard合格で代替しない |
| AutoCAD 2018以降の実機・日本語表示と既往0.5/0.6試験の版記録 | AutoCAD実環境、利用者による起動判断、版と結果の証跡 | 未確認の版を推定しない。無断でCAD起動しない |
| JIS表値・注記の原文照合 | 正規に閲覧できる規格と版、項目別の照合記録 | 未実施。本文を転載しない |
| nimble登録・Release公開 | 対象版と公開範囲への別の明示承認、上記1.0条件の確認 | PRの作成/マージ許可をパッケージ公開許可とみなさない |

人の所要時間比較とP4モデル生成UI、Windows native/macOS用workbenchは採用/対応対象外であり、
今回「未実装の必須課題」として勝手に追加しない。現行Linux/WSL bundleの合格を他OSの保証にしない。
