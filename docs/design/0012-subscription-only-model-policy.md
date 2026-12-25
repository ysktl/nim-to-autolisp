# 0012: Freehand / Codex は Plus 以降のサブスクリプションだけを使う

- 日付: 2026-12-26
- 状態: 利用者決定・接続前チェック実装
- 関連: [MDR 0009](0009-mdr-agent-integration.md)、[評価設計0011](0011-agent-evaluation-p2.md)

## 決定

利用者指示に従い、Freehand/Codex のモデル利用は **ChatGPT/Codex Plus 以降の正規サブスクリプションの利用枠だけ**とする。
API keyによる従量課金、別provider・gateway・ローカルモデルへの暗黙fallbackはしない。
サブスクの認証を一般APIやブラウザからの直接モデル呼出に流用しない。
任意のUIもモデルが必要なら、この契約を守る公式harnessのheadless入口だけを経由する。
本決定は既存のClaude Code評価runnerを改変・起動するものではない。

## 実装

- liveは明示のOAuth auth.json必須。Codexは `auth_mode=chatgpt`、Freehandはactive accountの
  `plan_usage=true` とOAuth token形式を接続前・各起動前にチェックする。
- truthyな `OPENAI_API_KEY` / `api_keys` が混在しても拒否。ホストのAPI-key環境変数は引き継がない。
- Freehandは隔離内の固定設定で `auth=chatgpt` / `provider=openai-responses` を指定する。
  Codexはユーザーconfig/rulesを読まず、ChatGPT OAuth認証だけを渡す。
- tokenを表示・公開metadataへ格納・独自復号/検証しない。認証ファイルはreadonly。
- `--ack-external-spend-cap` を廃し、`--ack-subscription-quota` で有料プランの利用権と利用枠の確認を求める。
- manifestのbillingに `chatgpt_plus_or_higher_subscription_only`、`apiKeyFallback=forbidden` を保存。
  サブスク利用でも料金欄のnullを0円の証拠とはしない。

ローカルの認証ファイル形式だけでは、現在の契約tier・残枠・token有効性を証明できない。
有料プランの利用権は利用者、token/entitlement/usage limitは公式サービスが確認する。
期限切れ・上限・モデル未対応なら停止し、API課金や別providerへ切り替えない。

## 通信先の限定

networkを許可してもhostのnetwork namespaceは共有せず、隔離内proxyからUnix socketで
server所有relayへ渡す。CONNECT先は `chatgpt.com:443` / `auth.openai.com:443` のみ。
任意host/port、通常HTTP、別provider、host loopbackへの直接接続は拒否する。
TLSを復号/終端しない。認証や上限の障害後はsuiteの残りを未実行として停止する。

## 制約

サブスクは無制限/追加購入不要を意味しない。時間・harness起動回数上限を維持し、追加クレジット購入や
プラン変更は自動で行わない。モデル正式IDは利用可能なサブスクの設定から選び記録する。
合成データのみを使い、モデル評価の成功と設計/製造保証は区別する。
