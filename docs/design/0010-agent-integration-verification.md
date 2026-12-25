# 0010: エージェント連携・生成UIの契約と検証仕様

- 状態: 受入仕様・P2オフライン部分実装（live性能/UI等は未検証）
- 参照: [導入計画 0007](0007-generative-ui-agent-workflow.md)、[ADR 0008](0008-adr-agent-integration.md)、[MDR 0009](0009-mdr-agent-integration.md)

## P1 実行追記（2026-12-26）

[検証記録](../agents/p1-verification.md) に実行コマンド、対象版、21テストとV-IDの対応、
合成3課題の結果、未確認点を記録した。契約全体の実装完了ではない。
runner は合成fixtureに限った `fixture_passed` を返し、人の APPROVED は実装しない。
下記のUI/承認token/並行操作は後続段階の受入仕様として維持する。

## 1. 状態遷移と成果物

1. CREATED: run_id、確定要求（未確定項目を別記）、要求hashを保存。
2. CANDIDATE: server側が新revisionとspecのSHA-256を保存。型/サイズ/深さ制限、JSON重複キー・非有限値・不正文字コードを拒否する。ファイルはサーバー所有のrun領域に原子的に作成する。
3. VALIDATED: 固定bin/autolispcでvalidateを実行しexit 0、ok=true、errors空をすべて照合。警告は別保存。MCP transport成功だけで通さない。
4. PREVIEWED: 同じrevision、要求hash、CLI実行ファイルhashのSVGを生成。artifact hashを保存、安全に表示できない場合は未確認。検証報告と要求との差分を表示する。
5. REVIEWED: 独立実行のgradeまたは要求チェック、警告・未確定のレビューを記録。確定していない必須要求を残さない。評価用の合成fixtureに限って事前定義checkと固定スコープによりテスト成果物を自動生成できるが、実利用者の承認とは別。
6. APPROVED: ユーザーの同一revisionの明示確認をホストが記録（実利用者向け）。確認をモデルに委任しない。previewとrevisionの紐付けが古い、または実行バイナリが変われば失効。
7. BUILT: run専用のサーバー管理パスでbuildし、再照合後に成果物hashとともに保存し、同じsessionのみに配布。CAD自動起動なし。
8. REJECTED / UNVERIFIED / STOPPED: 不正、意図不一致、未実行、証跡欠落、上限停止を区別して出力。決して成功状態に昇格しない。

同じrevisionでは並行操作を排他し、確定/生成の二重操作はidempotentに扱う。新しい仕様は新revisionとなり、古い結果は紐付いた旧状態のみ更新可能。新しいrevisionの承認を維持しない。承認tokenの寿命・競合制御と処理timeoutは実装PRに明記し、両方を偽造/再利用テストで検証する。

## 2. 必須証跡の例（提案形式）

```json
{
  "manifestVersion": 1,
  "runId": "example-fixture",
  "revisionId": "rev-002",
  "parentRevisionId": "rev-001",
  "specVersion": 1,
  "specSha256": "<sha256 of stored UTF-8 JSON bytes>",
  "requirementsSha256": "<sha256 of separate requirements>",
  "cliVersion": "<observed>",
  "cliSha256": "<observed>",
  "checksSha256": "<evaluation only>",
  "validation": {"status": "unverified"},
  "preview": {"status": "not_run"},
  "independentReview": {"status": "not_run"},
  "humanApproval": {"status": "not_approved"},
  "build": {"status": "not_run"},
  "outcome": "unverified"
}
```

これは未完了のmanifest例。実装時にschemaを確定する。成功の場合は各段階に同一入力のhash、開始/終了時刻、子プロセスの終了値、診断/結果hashが必要。必須結果ゼロ件、結果欠落、hash不一致、時間切れはunverified。古い成功レポートを貼っても通らない。SHA-256は対象の同一性であり、証跡の真正性や外部システムの挙動の証明ではない。

## 3. トレーサビリティ（0007の要求ID）

各行は受入テスト計画であり合格済みではない。後続PRはケースIDと実行コマンド・証跡を追記する。

| 要求 | 検証ID | 反例または入力 | 期待結果 | 段階 |
|---|---|---|---|---|
| FR-01, NFR-01 | V-01 | 同一fixtureとbinaryでCLI/MCP/UI | diagnosticsのcode/pathとSVG/.lsp hash一致。JSON/golden回帰なし | P1/P3 |
| FR-02 | V-02 | isError=false + ok=false、invalid JSON、exit非0、timeout、JSON重複キー、結果削除 | build不可、理由を明示 | P1 |
| FR-03 | V-03 | 正常validateだが穴数/中心座標/単位違い、未確定公差 | grade/要求判定で拒否、勝手に補わない | P1/P2 |
| FR-04 | V-04 | preview中編集、old response、新親revision、改変bytes、binary変更、二重click | 版照合失敗、旧承認失効、重複成果物なし | P1/P3 |
| FR-05 | V-05 | path traversal/symlink、任意URL/shell/未知action、他session artifact ID、期限切れtoken | 拒否、外部書込や外部通信なし | P1/P3 |
| FR-06 | V-06 | script、イベント属性、foreignObject、外部参照、悪意ある注記 | JS未実行、外部通信なし、診断/未確認表示 | P3 |
| FR-07, NFR-02 | V-07 | 失敗反復、上限超過、認証なし、kill/restart、mock | 回数上限/理由/状態保存、成功扱いなし、モデル不要 | P1 |
| NFR-01 | V-08 | 既存dev test/examples、grade既存fixture、Windows build/install済みexe | 互換性・golden/exit/stdioが維持 | P1〜P5 |
| NFR-03 | V-09 | keyboardのみ、拡大、screen reader、stream中断 | 固定操作・警告・版が認識可能。fallback可 | P3/P4 |
| NFR-04 | V-10 | 20課題単独/二役、固定フォーム対照 | [MDR](0009-mdr-agent-integration.md)の基準で定量評価、費用/保守の未計測は明示 | P2/P4 |

対照実装のない状態で削減率を算出しない。gradeのチェック期待数と実際の数、成功・失敗・未実行内訳を検証し、成功したケースだけを切り出して分母を小さくしない。

## 4. P1の実装チェックリスト

- [x] 公式Freehand/Codexの対象版・CLI helpを記録（認証値は除外）。
- [ ] runner内で許可された固定引数、環境変数allowlist、サイズ/時間上限、run dir の書込境界を設け、fixture時のネットワーク不要を確認。
- [x] Mockのgeneration/review/backend、V-01〜05・07〜08の該当部分を先にテストする。
- [x] 既存のCLI入口で実際にvalidate/preview/gradeを使い、MCP stdio の戻り値と照合する。
- [ ] 独立checkはagent書込み対象外にする。モデルが作ったJSONの成功フラグを証跡にしない。
- [x] 代表3課題の結果、エラー・未確認とログの扱い、次Gateを記録。
- [ ] 既存CLI/MCP/schema、goldenを維持して別のPRを提出。機能未実装の段階ではチェック項目を完了にしない。

未チェックの項目は固定runnerの境界テストだけでなく実agentのOS隔離・設定確認とPR提出を含むため、完了扱いにしない。

本P0の文書PRのCIは既存回帰の結果のみで、新規V-01〜V-10の実行を意味しない。

P2で全20課題、隔離backend、レビュー/予算/集計試験を追加した。適用範囲と未確認点は [P2記録](../agents/p2-verification.md)。UI承認・HTTP/session・SVG安全表示の試験合格を意味しない。

現行のP2/P3/P5で実行したV-IDと残存範囲は[最終検証](../agents/subscription-workbench-verification.md)。P4は採用しないため、未実測のユーザー時間改善を合格済みにしない。
