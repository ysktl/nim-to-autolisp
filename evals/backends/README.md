# Freehand / Codex 評価 backend（P2・opt-in）

既存 `scripts/run-evals.sh`（Claude Code）はそのまま維持する。
共通の決定的ゲートは `integrations/runner/`、本入口は `python3 -m integrations.runner.evaluate`。

## オフライン

```sh
./dev agent-test
python3 -m integrations.runner.evaluate --backend mock
# 1課題、または --task を繰り返して同じ部分集合
python3 -m integrations.runner.evaluate --backend mock --task 20-gear-blank
# 中断したsuiteの再集計だけ。モデルを再起動・再開しない。
python3 -m integrations.runner.evaluate --summarize evals/runs/p2/suite-<id>
```

全20課題で既存 reference を配送し、実CLI/MCPのvalidate/preview/grade/buildを実行する。
`fixture_passed` と `eval_passed` は別。20/20のfixture合格はモデル採用ゲートを開かない。
既存P1入口の `python3 -m integrations.runner --task <課題> --mock` も維持し、全20課題に拡張した。

## 実モデル（未実測・利用者の準備が必要）

Linux/WSL、bubblewrap、対応するインストール済み harness が必要。
対象版は Freehand 0.1.3（独立venv）、Codex CLI 0.179.0。別版は無条件に通さず、
実イベント形式と試験を更新してから対応する。Freehand/Codexユーザー設定やMCPを自動登録しない。

**サブスク専用方針:** [設計0012](../../docs/design/0012-subscription-only-model-policy.md)。APIキーが混在する認証も拒否し、別providerへfallbackしない。

**先に利用者が以下を確認すること:** 正規のモデルID・Plus以降のサブスクリプション認証/利用枠、
合成データ送信への承認、実行環境/ネットワークの隔離。APIキーの従量課金は許可しない。サブスク利用枠の上限は公式サービスが判定する。
`--allow-network` でもhost networkは共有しない。隔離内のloopback proxy→Unix socket→server所有relay経由で、
`chatgpt.com:443` と `auth.openai.com:443` のCONNECTだけを許可する。
認証・providerの利用枠・TLS内のAPI内容は公式サービス側の責務であり、実運用は専用OSユーザー/VMを使う。

認証は必要な `auth.json` だけを利用者が明示指定する（本人所有、0600、symlink禁止）。
通常のhomeや設定フォルダを渡さない。runnerは認証値を表示/公開せず、readonlyで隔離内にbindする。
期限切れtokenのrefreshがreadonlyではできない場合も未検証として停止し、元の認証ファイルは更新しない。
モデルが同一隔離内の認証ファイルを読めないことまでは保証しない。専用の最小権限の認証を使う。

利用者が上記を確認した後の例（値・パスは置換が必要。**この例は未実行**）:

```sh
python3 -m integrations.runner.evaluate --backend codex \
  --task 01-base-plate \
  --codex-model MODEL_ID --codex-auth /private/eval-codex-auth.json \
  --trial-seconds 180 --max-invocations 8 \
  --allow-live --allow-network --ack-subscription-quota

# 単独Freehand・単独Codex・Freehand生成＋Codex独立レビューを同条件で比較（全20課題、60試行）
python3 -m integrations.runner.evaluate --compare \
  --freehand-model FREEHAND_MODEL_ID --codex-model CODEX_MODEL_ID \
  --freehand-auth /private/eval-freehand-auth.json --codex-auth /private/eval-codex-auth.json \
  --trial-seconds 180 --max-invocations 8 \
  --allow-live --allow-network --ack-subscription-quota
```

初回は代表3課題（01、09、16）から始める。各試行は初回＋3修正、同一失敗で停止。
上限は**harness起動回数**であり、harness内のproviderリクエスト回数・token/サブスク利用量の上限ではない。
単独/二役の追加呼出・準備・レビュー・CLI検証を試行のwall timeに含める。
予算を超えた試行は成功にしない。請求額は未取得ならnullで、0円とみなさない。上限到達時は停止し、API課金・追加クレジット購入へ移行しない。

## 契約と証跡

- OS隔離内には公開要求・schema・guide・当該requestだけをreadonlyで渡す。
  checks/reference/.git、判定runner、ホストhome・鍵・他MCP設定は渡さない。
- HOME/TMPは隔離内の一時領域。ホスト側の環境変数/credentialを暗黙に引き継がない。
- ネットワークはSandbox単体では既定OFF。liveには明示の許可フラグとサブスクOAuthが必要。
  許可時もnamespaceを分離し、固定CONNECT allowlistだけを公開する。任意host/port/HTTPは拒否し、TLSを復号しない。
- 生成の最終応答は厳密JSON `{spec, questions}`。質問があれば未検証で止まり、勝手に補わない。
- 二役は別プロセス/新セッション。レビューは要求・candidate hash・validationのみで、grade/checks/referenceは見せない。
  `{status, specSha256, findings, questions}` を照合し、拒否は新revisionへ戻す。
- 修正feedbackはvalidation診断とgradeの不合格boolean（およびレビュー所見）。隠しcheckの正解値は渡さない。
- プロセスexit0だけでは成功にしない。最終イベント、usage、JSON、grade全ID、CLI/MCP一致が必要。
  Freehandは最終resultのmodelも照合。Codexのmodel IDはCLI指定値であり、応答側の実model確認とは区別する。
- stdout/stderrは各8 MiB、process group停止、試行全体のwall timeと最大8起動。
  CPUは子プロセス30秒、メモリ/egress上限は外側の隔離、サブスク利用枠は公式サービスの責務。
- suiteのprotocolに課題・方式・schema/guide hash、試行manifestにbin/hash/版/使用量/所要時間を保存。
  `evals/runs/p2/suite-<id>/summary.json` の集計は失敗・未実行・中断を分母から除かない。
- モデル出力/usageはharnessの観測報告であり請求明細ではない。集計値やhashは真正性の証明ではない。
- 元のモデルログはprivate/gitignored。自動公開しない。公開可能な合成fixture集計のみ人が選ぶ。
- `gate` は常にhold。18/20以上、false green 0、時間/利用量と単独/二役の価値を**人が実測結果から判断**する。
  良い20件だけを選んで比較せず、未実行は未実行と記録する。

検証済み範囲は [P2検証記録](../../docs/agents/p2-verification.md)、設計は
[0011](../../docs/design/0011-agent-evaluation-p2.md) を参照。

## 実測後の採否

[60試行の公開集計](../results/20261226-subscription-comparison.json) と [採否0013](../../docs/design/0013-local-workbench-and-adoption.md) を参照。単独Codexを基本、Freehandも任意、二役は標準採用しない。厳格egressは実比較の後で追加したため、その下の全20課題を実測済みとしない。
