# 0007: OpenUI Generative UI と Freehand + Codex 連携

- 状態: **設計方針採択・P2実比較・P3任意UI・P5ローカルbundle実装、P4は見送り**
- 決定記録: [ADR 0008](0008-adr-agent-integration.md)、[MDR 0009](0009-mdr-agent-integration.md)、[契約・検証仕様 0010](0010-agent-integration-verification.md)
- 調査日: 2026-12-25
- 対象: 2D 機械部品図、DrawingSpec v1、autolispc CLI/MCP
- 調査対象 main: [06277d95](https://github.com/ysktl/nim-to-autolisp/commit/06277d95bbaf8b606da7e19dffde7d708f1b031a)
- OpenUI は [thesysdev/openui](https://github.com/thesysdev/openui) の OpenUI Lang、Freehand は [Microsoft FreeHand](https://github.com/microsoft/FreeHand) を指す。

## P1 実装追記（2026-12-26）

[操作手順](../agents/agent-workflow.md)、`AGENTS.md`、任意の `integrations/runner/`、
`./dev agent-test` と代表3課題のmock/CLI/MCP試験を追加した。
[実行証跡・未確認事項](../agents/p1-verification.md) を参照。これは合成fixtureの検証であり、
Freehand/Codexのlive接続・モデル比較・人の承認・P2以降の実装を意味しない。P2への判断はHold。
以下の構成/API案・段階ゲートは引き続き設計であり、実装済み範囲は追記の記録で区別する。

## P2 実装追記（2026-12-26）

利用者のPR18マージ・継続実装指示により、全20課題・明示opt-inの隔離backend・
単独/二役の比較と中断集計を実装した。[設計0011](0011-agent-evaluation-p2.md)、
[P2検証記録](../agents/p2-verification.md) を参照。実モデル比較・利用費/隔離の実運用確認は未実施で、
ゲート達成や二役/OpenUIの採用を意味しない。P3以降はゲート確認待ち。

## 実比較・ワークベンチ追記（2026-12-26）

PR19をCI成功後にマージ。サブスクだけで60試行を実測し、単独を基本、二役は標準採用しないと判断した。
P3の固定shell・任意OpenUI fixtureとP5のローカルbundleを追加し、P4は「固定UIで十分なら停止」の分岐を選択。
現状と保証範囲は[採否0013](0013-local-workbench-and-adoption.md)・[最終検証](../agents/subscription-workbench-verification.md)を優先し、下記P0の構成案/未実装記述は当時の設計記録として残す。

## 結論

**どちらか一方に特化するのではなく、まず Freehand/Codex 向けの確実な図面生成・検証パイプラインを作り、同じ契約の上に OpenUI を任意の人向けフロントエンドとして載せる。**

A. Freehand + Codex は既存 MCP/CLI を利用できるため実現可能性が高い。最初は小規模な連携と評価に限定し、Nim の変換器や独自エージェント基盤を書き直さない。

B. OpenUI は不足条件の質問、パラメータ編集、診断・SVG プレビュー・差分の表示に向く。追加のローカルホスト、モデル連携、操作権限、成果物管理が必要なため、まず合成データとモデルなしの PoC を行う。

最終像: 人にとってはレビュー可能な製図ワークベンチ、エージェントにとっては決定的な図面コンパイラ。AI は宣言的な JSON を作り、Nim が検証して SVG/.lsp を出す。OpenUI Lang を図面仕様や AutoLISP の代わりにしない。

既存の1.0完成条件を変更しない。AutoCAD 2018 の実機確認や JIS 原文での表値確認は別課題。本提案の実装は後続PRで判断する。

## 1. 現在の資産と注意点

| 資産 | 確認した事実 | 活用 |
| --- | --- | --- |
| [DrawingSpec schema](../../schema/drawing-spec.schema.json) | specVersion=1、command、entities、図枠・寸法・JIS 部品等 | 唯一の図面入力形式 |
| [CLI](../../src/autolispc.nim) | validate / preview / build / grade / schema / version / mcp、validate/build/preview はファイルまたは stdin | 固定引数で呼び出し、終了値と結果を検証 |
| [MCP docs](../mcp.md)・[実装](../../src/autolisp/mcp.nim) | stdio、describe_schema、list_parts、validate_spec、preview_svg、build_lsp | 既存エージェント連携を再利用 |
| [診断コード](../agents/error-codes.md)・[互換性](0006-compatibility.md) | path、code、message、hint、specと出力の互換性 | code/pathで修正を追跡 |
| [評価課題](../../evals/README.md)・[runner](../../scripts/run-evals.sh) | 20課題、grade による読戻し採点。Claude Code の sonnet 20/20（2026-12-18） | 同じ課題で両方式を比較 |
| [作例](../../examples/cover_plate_a3.json) | 機械部品120×80、M8座ぐり・M10めねじ・寸法/公差等 | PoC の合成fixture |

**現在のMCPの重要な境界:** validate_spec は通信に成功しても、content 内の JSON が ok=false の場合がある（isError だけでは判定不能）。preview_svg/build_lsp は検証失敗時に isError=true とレポートを返す。正常時の SVG/LSP は text 結果であり、structuredContent や画像ハンドルではない。output_path を渡すとディレクトリ作成とファイル書込みを行うため、そのまま外部 HTTP やブラウザに公開しない。

既存の source と公式資料で接続方式を確認した。Freehand/Codex/OpenUI の実行・料金・AutoCAD との連携は未検証。JIS の表値原文確認と AutoCAD 2018 は未完了。UI で「規格適合」「製造可能」と断言しない。

## 2. 対象ユーザーと価値

### A. Freehand + Codex

- 主対象: 端末と AutoCAD を使える製図者・個人開発者。部品図の初稿作成と検証を繰り返す人。
- ユーザーストーリー（例）: 100×60の板にφ9の穴4個、指定中心位置を入力し、仕様の生成・修正・検証・プレビューを一巡させたい。未指定の公差や材質は勝手に決めないでほしい。
- 成功: 既存の独立した grade や要求チェックを通過し、同じ JSON から同じ成果物を再生成できる。
- 非優先: CAD 初心者向け教育、任意 DWG 編集、設計強度・製造安全性の判定。

### B. OpenUI

- 主対象: 機械製図に慣れているが JSON/CLI は使いたくない日本語利用者。自然文から初稿を作り、見ながら条件を調整したい人。
- ユーザーストーリー（例）: 板の幅・高さ・穴位置を会話で指定し、不足条件をフォームで確認し、図面全体をSVGで見てから .lsp を取得したい。
- 画面: 固定のリビジョン・状態バー。左に質問と部品フォーム、右に固定SVGプレビュー、下に診断・差分・人による確定ボタン。生成UIに任せるのは必要な入力欄と説明の配置。確定・警告の表示はホストが制御。
- 仮説: 固定フォームより部品種別・不足条件に合わせて画面が変わると修正回数と完成時間が減る。
- 非優先: 汎用CADエディタ、企業図面の外部アップロード、既存DWGへの自動書込。アクセシビリティは維持する。

## 3. 比較と採否

| 観点 | A: Freehand/Codex | B: OpenUI + local adapter | 対照: 固定フォーム/既存CLI |
| --- | --- | --- | --- |
| 実装距離 | 近い。既存CLI/MCP | 中。Node/React、ローカルブリッジ、状態管理 | 最小 |
| 体験 | 端末・バッチ・再現に強い | 視覚的な確認・質問・編集 | 定型作業に十分 |
| 正しさ | 外部機械判定、独立レビュー | 同じ機械判定 + UIの版・操作整合性 | 比較の基準 |
| 維持費 | モデル利用量、ログ、独立レビュー | UI依存更新、モデル推論、データ保護、サーバー | 最小、モデルなしなら追加API費なし |
| 採用 | P1/P2を優先 | P2の契約安定後にPoC | Bの対照として必須 |
| 撤退 | 単独エージェントより価値がなければ二役にしない | 固定フォームで同等または負担過大なら不採用 | 柔軟な条件入力が不要なら維持 |

利用者には手戻り削減、開発者には共通コンパイラ、運営者にはローカル運用と少依存という利益が必要。費用・問い合わせ・設定確認の負担を別の人に移すだけなら縮小する。月額SaaS化は前提にせず、現段階で価格や速度を断言しない。

## 4. 共通アーキテクチャとデータ契約

```text
利用者要求・確定条件（単位、未確定事項）
         |
Freehand / Codex / OpenUIのフォーム
         |
DrawingSpec v1 JSON + immutable revision + SHA-256
         |
固定コマンドだけを実行する bounded adapter
         |
autolispc validate -> diagnostics -> 修正案 -> 新revision
         |
autolispc preview -> SVG（人が確認）
         |
独立した要求検証 / grade / Codexレビュー / 人の同版確認
         |
autolispc build -> .lsp（ダウンロードのみ）
         |
人が AutoCAD の新規図面で実行・確認
```

- DrawingSpec を変更しない。UI状態とOpenUI Langは別形式。Nim本体へNodeやモデルSDKの依存を加えない。
- revisionごとに保存済みUTF-8 JSON bytes、SHA-256、親revision、確定要求hash、schema版、CLI version/実行ファイルhash、診断、preview/build hash、独立採点・確認結果を manifest に記録する。
- validate=OK は「依頼された設計と一致」の証明ではない。寸法・穴数・位置・単位等の確定要求を別のチェックとして保持する。利用者が選んでいない設計値・公差は補わない。
- 修正は新revision。遅れて返った結果を現在版の緑表示にしない。buildの入力hashと人の確認した版を照合。再試行で前版を上書きしない。
- モデルの発言は証拠でない。出力の作成と検証の両方を外部runnerが記録する。

## 5. A: Freehand + Codex 導入

### 5.1 最小接続

Linux/WSLの信頼した作業ディレクトリを前提。Windowsネイティブ版ではパスとexeを置換する。公開済みbinaryがなければ [Windows guide](../windows.md) の source build を使う。公式のインストール・認証手順は開始時に確認する。

```sh
./dev build
CLI="$(pwd)/bin/autolispc"
"$CLI" version
"$CLI" validate examples/cover_plate_a3.json
"$CLI" preview examples/cover_plate_a3.json -o out/cover_plate.review.svg
"$CLI" build examples/cover_plate_a3.json -o out/cover_plate.review.lsp

# 既存同名サーバーと実際のインストール版を確認後に登録
freehand mcp --help
codex mcp --help
freehand mcp add autolisp -- "$CLI" mcp
codex mcp add autolisp -- "$CLI" mcp
freehand mcp tools autolisp
freehand mcp call autolisp describe_schema '{}'
# jqがある場合の合成fixture (output_pathなし)
freehand mcp call autolisp validate_spec "$(jq -c '{spec: .}' examples/cover_plate_a3.json)"
codex mcp list
```

上記は現行CLIソースと外部公式コマンド構文に基づく利用例（この環境では未実行）。長大な仕様には OS の引数長制限があるため、既存CLIのstdin/ファイル入力を優先する。

Freehand の MCP は bash ツールからコマンドとして利用する。設定は実行ユーザー側にあり、リポジトリから勝手に登録しない。Freehand 自体に sandbox がないため、専用 OS ユーザー/コンテナ/VM で権限を絞る。コードを生成する役とレビュー役を単一セッションに混在させない。Freehand から Codex を独自 MCP にして呼ぶ必要もない。

### 5.2 二役の反復

| 役割 | 入力 | 出力 |
| --- | --- | --- |
| Freehand（生成役） | 要求、schema、guide、前回診断 | candidate.json（run専用）と未確定事項 |
| deterministic runner（判定役） | candidate bytes、独立checks、固定CLI | validate.json、preview.svg、grade.json、manifest |
| Codex（独立検証役） | 要求、candidate、差分、検証レポート | 指摘箇所、具体的反例、修正提案。生成者の自己申告を信じない |
| 人 | warning、差分、preview、review | 確定/差し戻し。CAD実行は別確認 |

単独Freehand/単独Codexでも同じrunnerを使う。併用は実測で価値がある場合だけ標準化する。

公式のヘッドレス入口（隔離した run ディレクトリで利用する想定）:

```sh
freehand -p - --json < generation-prompt.md > freehand.events.jsonl 2> freehand.stderr.log
codex exec --json --sandbox read-only - < review-prompt.md > codex.events.jsonl 2> codex.stderr.log
```

Codex の stdin (-) と sandbox の利用可否は実行版のhelpで確認する。MCP経由のwrite権限も別途制限する。ログの終了やexit 0だけで成功にしない。

runnerの手順:
1. run ID/要求hashを発行。candidate.jsonを保存。サイズ・深さ・文字コード・schemaを確認。
2. autolispc validate: exit 0、report.ok=true と errors空のすべてを確認。
3. autolispc preview。評価課題では autolispc grade CHECKS SPEC を別途実行。gradeの最上位 valid/passed、exitと全結果をJSONとして検査する。任意図面では独立した要求チェックを準備する。
4. Codexへ要求、図面仕様、診断、差分を読み取り専用で渡し、指摘を保存。修正は新revisionとして Freehand または Codex に戻す。
5. 最大3修正、同じ失敗が続く、timeout、費用上限、認証不足、入力不明/要求矛盾で停止。欠けた結果を成功に読み替えない。
6. 人が確認した版のみbuild。artifactとmanifestを保存。AutoCADは自動で起動しない。

既存 scripts/run-evals.sh は Claude Code 専用。置き換えずに別backendを追加し、イベントログのgrepでpassを判定しない。修正回数はrunner自身が記録する。

## 6. B: OpenUI Generative UI の導入

### 6.1 ローカルの構成

```text
browser (loopback)
  固定shell + OpenUI Renderer + allowlisted components
             | typed action
local Node/TypeScript gateway
  revision store / allowlist / validation / artifacts
             | fixed command args; stdin or server-owned path
autolispc (isolated executable / run directory)
```

OpenUI は生成されたUI Langを登録済みコンポーネントで表示する仕組み。CADエンジンや権限管理ではない。公式React Renderer、component library、typed actionを使える。toolProviderでMCPや関数を呼べるが本PoCでは汎用ツールを公開せず、onActionで明示的に許可した操作だけを処理する。ローカルHTTPホストからCLI子プロセスを起動する方式を先に選ぶ（MCP stdioブリッジは後で検討）。ブラウザや静的GitHub Pagesだけではローカル実行ファイルを起動できない。

| Component候補 | データと境界 |
| --- | --- |
| PartForm | 幅、高さ、穴径、位置など型とmm単位。案を確定値としない |
| MissingRequirements | 未確定項目・質問・仮定 |
| DrawingPreview | サーバーが返す当該revisionのartifact ID。任意URL/HTML禁止 |
| DiagnosticsTable | 実際のpath/code/severity/hint。モデルの合否申告禁止 |
| SpecDiff | 保存版の比較をホストで算出 |
| RevisionStatus | 現版、古い結果、未確認を固定表示 |

実行・確定・警告・版表示はアプリ側に固定し、生成UILayoutが隠せない。モデルは自由なJSやshellを生成・実行しない。ストリーム未完了・古いrevisionのactionは無効。

### 6.2 導入手順

1. Node.js 20以上（公式Getting Startedの要件）、React/TypeScript を独立した integrations/openui/ に置く。OpenUIのCLI例は npx @openuidev/cli@latest create だが、採用時に版を固定しlockfileを保存。
2. @openuidev/react-lang の defineComponent/createLibrary で上記コンポーネントを定義、Zod の入力型を設定。生成プロンプトのライブラリ仕様はRendererと同一のものを利用する。依存は本体の必須要件にしない。
3. まず固定OpenUI Lang fixtureをRendererに渡し、アクション・診断・プレビュー・古い結果の処理をモデルなしで検証。OpenUIの公式プロバイダー連携は後から選ぶ。Gatewayは必須ではない。利用枠や費用を別に確認し、Freehand/CodexのChatGPT認証をブラウザへ流用しない。
4. onActionで許可されたtyped actionだけをadapterへ渡す。未知action、任意URL、パス、シェル、AutoCAD実行を拒否する。生成障害時は固定フォームへ戻せるようにする。
5. CLI/MCP/UIに同じfixtureを与え、diagnosticsと出力の一致を検証。

概念コード（公式APIのpropを使用。drawingLibrary、handlerは今後実装）:

```tsx
<Renderer
  library={drawingLibrary}
  response={generatedOpenUILang}
  isStreaming={isStreaming}
  onAction={handleAllowedDrawingAction}
/>
```

アクションのschemaは画面側だけでなくサーバーでも再検証する。Rendererに生のMCPクライアント/任意toolProviderを渡さない。外部モデル・課金・秘密情報の接続は利用者承認後。

### 6.3 adapter API（提案、未実装）

| Endpoint | 入力・出力 |
| --- | --- |
| POST /api/revisions | parentRevision, spec → 新revisionとhash。保存のみ |
| POST /api/revisions/:id/validate | expectedSpecHash → 実際のreport/版/hash |
| POST /api/revisions/:id/preview | expectedSpecHash → SVG artifact ID/hash/diagnostics |
| POST /api/revisions/:id/build | expectedSpecHash, confirmation token → 人の同版確認後のみ .lsp ID/hash |
| GET /api/artifacts/:id | server-generated ID、同一session限定、画像表示または安全なdownload |

stale=409、invalid=422、oversize=413、未承認=403、実行障害=502/504を候補とする。raw pathを受け取らずサーバー生成IDで解決。モデルの生成レイアウトやactionは認証・認可の根拠にならない。

### 6.4 セキュリティ・保守

- ローカル限定。loopback bindだけでなくorigin/host検査・session token・CSRF対策。MCP output_path の直接公開を禁止。固定run directory、symlink/path traversal・上書き・環境変数秘密流出を防止。
- SVGは未信頼データ。script、イベント属性、外部参照、foreignObject/危険URLは拒否または除去し、安全な画像コンテキストで表示。生HTMLとして挿入しない。表示不能は未確認。LSPはダウンロードのみ。自動APPLOADや任意raw AutoLISP生成は非ゴール。
- Freehandはsandboxではない。最小権限の隔離環境に合成図面だけを置き、広いhome・SSH/GitHub token・CAD実ファイルを渡さない。必要なモデル接続に通信を限定する。
- 企業図面・図番・顧客名・材質・ファイル名をモデルへ送信しないことを既定にする。明示承認、利用条件、保存期限が確認できた場合のみ範囲を広げる。API keyはサーバー内に置きログやGitへ入れない。
- OpenUI/Nodeの依存ライセンス・保守・配布を固定版で確認。一般ユーザーに追加のクラウド資源を要求しない。

## 7. 要求・受入条件

| ID | 要求 | 受入条件 |
| --- | --- | --- |
| FR-01 | JSONが唯一の図面入力 | 同一bytesのCLI/MCP/UIでcode/path、LSP/SVGハッシュが一致 |
| FR-02 | fail closed | isError=falseでもok=false、無効JSON、timeout、非0、欠落時に確定/ダウンロードしない |
| FR-03 | 意図との独立照合 | gradeまたは要求確認で穴数・位置・寸法・単位を確認。validate OKだけで合格しない |
| FR-04 | 版固定 | 編集・遅延応答・二重クリックで旧preview/承認を新revisionに流用しない |
| FR-05 | 操作制約 | 未知action、書込先指定、任意URL、CAD実行、shellを拒否 |
| FR-06 | 安全な表示 | 悪意ある画像/注記fixtureがJSや外部通信を発生させない。エラーは固定UIで表示 |
| FR-07 | 反復記録・停止 | 3修正上限、失敗の明示、再現可能manifest |
| NFR-01 | 従来互換 | ./dev test、./dev examples、既存Windows CI/golden を維持 |
| NFR-02 | オフライン再現 | モデルなしmockで成功/失敗/状態遷移をCI検証。liveモデル評価はopt-in |
| NFR-03 | アクセシビリティ | キーボード、読み上げ、警告を文字で表示、固定UI fallback |
| NFR-04 | 運用負担 | 利用量、時間、設定/保守負担を記録。費用・速度を未計測のまま保証しない |

## 8. 検証マトリクスと採用基準

| ケース | 検証 |
| --- | --- |
| 正常 | cover_plate_a3 と evals/tasks 代表3件→全20件。同一checks、出力比較 |
| 未確定 | 穴位置・公差・材質未定の依頼。質問を出し確定しない |
| 異常 | 半径0、未知フィールド/レイヤ、警告のみ、invalid JSON、isError=false + ok=false |
| 意味の違い | validなJSONでも穴数・位置・尺度違いをgrade/要求レビューで検出 |
| 競合・版 | preview中編集、旧response、二重クリック、timeout後再試行 |
| 敵対性 | prompt injection風注記、SVG/URL、output_path、symlink、過大入力、shell文字、未知action、ストリーム中断 |
| 回帰 | Windows/WSLのパス・日本語、同一版出力一致、既存CI。CAD実機は別の検証 |

Aの計測: 現行20課題で単独Freehand・単独Codex・二役構成を同じ採点/回数/予算上限で比較。過去Claude Code 20/20は参考であり同条件の測定ではない。モデル・版・日付・pass率・修正回数・使用量/時間を記録。提案ゲートは20問中18問以上が3修正以内に独立採点合格（既存1.0目標）。未合格を明示。二役は単独より手戻り・安全性・時間のいずれかで明確な価値がある時だけ採用する。

Bの計測: 固定フォームとOpenUIの順番を変えて、同じ3部品＋未確定条件を試す。少人数の試用は探索として扱う。完成時間、修正回数、確認漏れ、誤版/未確定生成、モデル費を比較。暫定Goは誤版/未確定生成0件かつ同等の正しさで中央値時間20%以上短縮、または確認漏れが明確に減ること。未達なら固定UIに縮小。

実機CADでの動作・JIS規格適合・製造の可否は別の人間による検証。UIとエージェント連携の合格が保証範囲を拡大するわけではない。

## 9. 実装フェーズ（レビュー後）

| PR | 作業 | 完了条件 |
| --- | --- | --- |
| P0（本PR） | この提案とロードマップ参照 | 採否・非ゴール・未検証点が明確 |
| P1 | docs/agents/ の操作手順、Freehand/Codex MCP設定例、runner mock、代表3課題 | CLI/MCP smokeとFR-01/02/03/07回帰テスト |
| P2 | 共通runner・評価backend・manifest・全20課題 | NFR-01/02、比較結果、二役の採否 |
| P3 | integrations/openui/ の固定UI、local adapter、fixture Renderer | FR-01〜06、正常・異常・敵対性、モデルなしで実行 |
| P4 | 選定済みモデル接続で生成UI、固定フォームとのユーザーテスト | Bの採用条件。未達で見送り |
| P5 | 必要に応じたパッケージと配布 | 対応環境の実機確認、ライセンス/運用手順 |

構成案（新規ディレクトリは今後追加）:

```text
docs/design/0007-generative-ui-agent-workflow.md
docs/agents/agent-workflow.md
integrations/
  runner/       # manifest, deterministic gate, fake backend
  openui/       # optional React/TS host + adapter + lockfile
evals/
  backends/     # 既存Claude runnerを維持、Freehand/Codexを追加
  runs/         # private/gitignored
  results/      # 公開可能な集計のみ
tests/          # 既存Nimと契約回帰
```

## 10. Freehand + Codexへの開発開始指示

> この文書、CONTRIBUTING.md、docs/design/0006-compatibility.mdを読み[ADR 0008](0008-adr-agent-integration.md)、[MDR 0009](0009-mdr-agent-integration.md)、[検証仕様 0010](0010-agent-integration-verification.md) も読み、P1だけを実装してください。NimのCLI/MCP/schema/評価を再利用し、既存互換性を壊さないでください。各ツールの版・公式usage・利用可能な権限を確認し、合成fixtureとmockを先に作る。Freehandは生成役、Codexは独立レビュー役、runnerは実際のexit/result/gradeを機械的に判定する。仕様の取り違いと検証済み範囲に注意し、失敗した要求ID・実行コマンド・成果物・次の作業を状態ファイルに保存する。修正上限・同一失敗の停止を守る。未確認の機能を成功扱いしない。単独agentとの比較も行い、二役構成の効果がなければ簡略化する。P1を別のドラフトPRとして提出し、マージ、公開、クラウド資源、自動CAD起動をしない。P2以降は結果を見て別PRにする。

## 11. 一次資料（2026-12-25確認）

- [OpenUI repository](https://github.com/thesysdev/openui)
- [OpenUI Getting Started](https://www.openui.com/docs/getting-started)
- [OpenUI Renderer](https://www.openui.com/docs/openui-lang/renderer)
- [OpenUI Actions](https://www.openui.com/docs/openui-lang/actions)
- [OpenUI Architecture](https://www.openui.com/docs/openui-lang/architecture)
- [Microsoft FreeHand Usage (MCP・headless・trust)](https://github.com/microsoft/FreeHand/blob/main/docs/usage.md)
- [Microsoft FreeHand Config](https://github.com/microsoft/FreeHand/blob/main/docs/config.md)
- [OpenAI Codex MCP](https://learn.chatgpt.com/docs/extend/mcp)
- [OpenAI Codex CLI reference](https://learn.chatgpt.com/docs/cli/reference)
- [OpenAI: Testing Agent Skills Systematically with Evals](https://developers.openai.com/blog/eval-skills)

この提案は外部資料のAPI・文法と対象リポジトリの静的調査に基づく。実環境の認証・ランタイム・依存版互換・料金・AutoCAD 実機動作は未検証。実装前に最新状況を再確認する。
