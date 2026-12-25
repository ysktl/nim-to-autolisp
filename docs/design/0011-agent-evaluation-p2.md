# 0011: P2 — 共通評価runner・隔離backend

- 日付: 2026-12-26
- 状態: オフライン実装・試験完了。実モデル比較と採用ゲートはHold。
- 基点: PR18（`3599f6c`）、[ADR 0008](0008-adr-agent-integration.md)、[MDR 0009](0009-mdr-agent-integration.md)

## 判断

P1の決定的ゲートを全20合成課題へ拡張し、provider SDKやNimの変更なしで
Freehand / Codex / 二役のheadless CLIを別backendとして追加する。
入力は固定された公開要求/schema/guide。checks/referenceと判定領域はOS隔離の外に保持する。
ライブ起動は明示のmodel ID・network許可・外部課金上限の確認があるときだけ。
未計測の結果を成功扱いしない。UIの実装・採用はP2→P3の判断後に別段階で行う。

## 版・状態・予算

- `manifestVersion=1` に後方互換な任意項目を追加。DrawingSpec v1は変更しない。
- fixture_passed / eval_passed / unverified / stoppedを区別する。人の承認は常に別でnot_approved。
- 各revisionの固定CLI検証後、二役時は別セッションのCodexレビューを実行。
  拒否/質問/不正な同版hash/結果欠落を合格にしない。
- 最大3修正と同一失敗の早期停止。最大8harness起動、試行全体1〜3600秒。
  harness起動数は内部API呼出数ではないため金額上限を保証しない。
- terminalイベント・usageとexitを検査。未知/複数の最終イベントは拒否。
- 実際のusageがない試行は未検証。料金は未取得ならnullであり、0としない。
- SIGINTは残りの試行も未実行として分母に残す。SIGKILL/電源断後はprotocolと保存済みresultを
  `--summarize`で読み直して欠落を数えるだけで、自動再開やモデル呼出はしない。

## 権限・残存制約

bubblewrapのunshare-all、readonly公開入力、tmp HOME、環境allowlistでホストhome/repoから分離。
harness runtimeと必要OS runtime以外は公開しない。隔離が使えなければ非隔離へfallbackしない。
Codex read-only設定だけには頼らず、Freehandにも同じOS境界を適用する。

明示されたauth.jsonだけreadonlyで渡し、ユーザーの全設定を読み込まない。
モデルがharnessと同じ領域の認証を読み得ること、network許可時は宛先フィルタがないことは残る。
そのため合成データ・専用credentialに限定し、実運用前に外部VM/egress/provider spend capを検証する。
同一hostユーザーがrunnerやmanifestを書き換える攻撃の防御・証跡署名サービスではない。

## 検証と次段階

[手順](../../evals/backends/README.md)、[実行記録](../agents/p2-verification.md) を参照。
mock全20課題をlive比較や18/20の証拠として使わない。実モデル・費用・運用負担と隔離条件が
利用者により確認され、MDRのゲートが満たされるまでP3/P4/P5は開始しない。
