# 0009: MDR — Freehand/Codex モデル・実行方式とマイルストーン判断記録

- 日付: 2026-12-25
- 状態: PoC方針採択・モデル/依存版/本採用は未決定
- 決定対象: 生成役・独立レビュー役・UI生成モデルと各段階での導入採否
- 関連: [ADR 0008](0008-adr-agent-integration.md)、[導入計画 0007](0007-generative-ui-agent-workflow.md)、[検証仕様 0010](0010-agent-integration-verification.md)

## モデル・ハーネス選定

モデル名をハーネス名と同一視しない。Freehand と Codex は実行環境・ツール利用方式を含む候補であり、どのモデル/版が最適かは未測定である。ChatGPT の契約・利用枠をAPI利用と同一視しない。モデルの正式ID、ハーネス版、認証方式（秘密値は記録しない）、設定、実行環境、実行時刻、入出力token、実測時間、停止理由を記録する。

| ID | 選択肢 | 状態 | 決め手 |
|---|---|---|---|
| MDR-01 | 既存Claude Code評価runner | 対照・維持 | 既存20課題を保存。過去20/20は参考で同時比較ではない |
| MDR-02 | 単独Freehand（生成・修正） | PoC候補 | 既存CLI/MCPと連携、隔離可能か、採点・時間・利用量 |
| MDR-03 | 単独Codex（生成・修正） | PoC候補 | 同じゲートと同じ入力で比較 |
| MDR-04 | Freehand生成＋Codex独立レビュー | 条件付き候補 | 単独方式より要求違反検出/手戻り/総時間のいずれかに明確な優位。余分な利用量・維持負担が見合うこと |
| MDR-05 | OpenUI固定fixture → モデル生成UI | 段階評価 | 固定フォームとの比較で確認漏れ、完成時間、費用、アクセス性を改善。モデル/サービス未選定 |

## 公平な評価プロトコル

- モデルの具体名は利用可能な正規の接続・認証・利用枠を確認した上で記録し、未確認セルを推測で補完しない。
- 代表3課題（01-base-plate、09-counterbore-plate、16-datum-perpendicularity）、次に全20課題で比較する。各方式の入力は同じ prompt.md と同じ schema/guide。reference.json と checks.json は判定側のみに保持し、生成者・レビュー者に正解仕様を渡さない。
- 全方式について、同じ固定バイナリ/判定プログラム、max 3 corrections（初回生成＋最大3回の修正）、同一上限時間・予算を事前に定める。追加のモデル呼出・準備/待ち/例外処理時間も総時間に含める。
- gradeのTop-level valid/passed、期待チェックID、件数、欠落/重複、exitと要求hashを照合する。未完・認証失敗・予算超過は別分類で分母から除外しない。
- 少数試行の速度や成功率を一般化しない。比較条件・生データ/集計の出典・欠損理由を記録。必要に応じて複数回実行してばらつきも記録する。
- 人の図面レビュー/実CAD/JIS原文確認は別の判定。自動評価を製造保証と扱わない。

## マイルストーン意思決定

| Gate | 次段階を許す根拠 | Hold/Stop 条件 | 現在 |
|---|---|---|---|
| P0→P1 | ADR、MDR、要求・検証仕様をレビューして文書化 | 保証範囲に矛盾 | 文書承認段階 |
| P1→P2 | 合成fixture3件、mock/CLI/MCP試験、異常入力とfail-closed、版・証跡照合 | 未知プロトコル、未隔離、結果が欠落 | オフライン部分合格、live接続・隔離確認はHold（[記録](../agents/p1-verification.md)） |
| P2→P3 | 全20課題、18/20以上が3修正以内に独立採点合格、重大なfalse green 0、集計と維持負担の確認。単独/併用の判断 | 単独と同等なら二役を縮小、基準未達/接続不能ならHold | 未実施 |
| P3→P4 | modelなしのOpenUI fixtureと固定UIで版、アクション、XSS/パス境界・回帰テスト合格 | 固定UIで十分ならP4は実施せず停止 | 未実施 |
| P4→P5 | 誤版/未確定生成0、同等の正しさを前提に中央値20%以上の時間削減、または確認漏れの実質低減。明示の利用費・運用負担許容 | 費用未確認・改善なし・安全/権限不足ならHold/Stop | 未実施 |
| P5 | 対応環境で設定・配布と成果物の検証、互換性、ライセンス、人の承認 | 自動公開やCAD自動実行はしない | 未実施 |

各Gateは採用判断の基準であり、将来の実装PRの承認・公開の承認とは別。PoCが成立しなければ現行CLI/MCPを維持し、過去の判断や記録を書き換えない。

## 結果記録（後続PRで追記）

各試行で run_id / task_id / variant / revision / model_id / harness_version / toolchain_hash / request_hash / checks_hash / elapsed_ms / token_usage / estimated_cost（実請求と区別）/ validation_corrections / grade_valid / grade_passed / outcome / reason / artifact_hash / evidence を保存する。生成ログは非公開・gitignored、公開するのは機密を除いた集計と合成fixtureだけ。

現時点は設計・公式資料確認であり、モデル実測、採用判定、OpenUIランタイム、AutoCAD実機は未確認。結果が得られた時点でこの記録に追記・改訂し、選択した理由と撤退条件を残す。

### P1 オフライン試験（2026-12-26）

[検証記録](../agents/p1-verification.md): 合成3fixture、21件のmock/実CLI/MCP試験、
既存Nim/golden回帰に合格。モデルID・利用量・料金・live性能は未計測。
単独/二役の採否は未決定であり、過去のClaude評価と比較しない。P1→P2はlive接続・
OS隔離・実行条件の確認待ちでHold。1.0条件および本MDRの採用基準は変更しない。
