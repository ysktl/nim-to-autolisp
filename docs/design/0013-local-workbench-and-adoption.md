# 0013: ローカルワークベンチ・段階別の実装と採否

- 日付: 2026-12-26
- 状態: P2の実比較、P3の任意UI、P5のローカルbundle実装。P4のモデル生成UIは見送り。
- 関連: [ADR 0008](0008-adr-agent-integration.md)、[MDR 0009](0009-mdr-agent-integration.md)、[サブスク方針0012](0012-subscription-only-model-policy.md)

## P2: 単独を基本にする

[公開可能な60試行の記録](../../evals/results/20261226-subscription-comparison.json) に基づき、
Codex単独を任意の基本方式とする。Freehand単独も維持し、二役はopt-inのまま標準採用しない。
単独はともに18/20が独立grade合格。二役は12/20で、認証更新の障害による未実行も分母に含む。
自動集計のgate=holdは人の採用判断と区別して維持する。これは製造・JIS原文・CAD実機の保証ではない。

同一の20課題、公開schema/guide、要求チェック、モデル指定 `gpt-6.1-sol`、120秒・最大8起動・3修正で比較した。
Freehandの最終model値を照合し、CodexのmodelはCLI指定値であることを記録。
単独の観測中央値はFreehand 13,813.5ms、Codex 9,349.5ms。各課題1試行だけで、一般的な性能差とはしない。
二役の時間/usageは欠測があるため単純な改善率を算出しない。良い試行だけ選んで比較しない。

比較時はfilesystem/PID隔離とshared host network。その後、namespace外へはUnix socket経由で
`chatgpt.com:443` / `auth.openai.com:443` のCONNECTだけを許すrelayを実装した。
TLSを復号/中継終端せず、HTTP API・他provider・任意host/portへの逃げ道を設けない。
この厳格egressはオフラインの許可/拒否/双方向relay/host loopback不可視と本物harnessの起動を確認。
厳格egress下の全20課題の再測定はまだ行っていない。過去のshared-network実測と混同しない。

認証ファイルはreadonly。今回二役はFreehandの認証更新時にOSErrorで停止した。
元の認証ファイルを書換えたり、APIキー・他provider・追加課金へfallbackして継続しない。
通常の公式harnessで利用者が再認証を確認してから新しいrunとする。未完を合格に変えない。

## P3: 固定shell + 任意のOpenUI fixture

[操作手順](../agents/workbench.md)。React/TypeScript/OpenUIをoptionalに分離し、Nimに依存を加えない。
API hostはNode gatewayの初期案に代わり、P2のPython標準ライブラリの制限付きCLI/parserを再利用する。
これにより二重bridgeとNode runtimeを配布先に要求せず、Nodeはfrontend build時だけ必要になる。

- revision/spec bytes/要求/bin/成果物のhashを照合。編集は新revision。
- Host/Origin/session、固定action、server生成artifact ID、strict JSON、時間/サイズ上限。
- 未確定条件と独立確認を残したまま承認しない。合成fixtureはgrade、自由仕様は人の明示的な独立要求確認。
- 同版preview/hash・人の明示確認・5分tokenが揃ったときだけbuild。同版二重操作はidempotent。
- SVGのallowlistと画像表示、CSP、no-referrer、no-store。モデルや生成layoutに承認権限を渡さない。
- 固定状態/警告/承認操作は生成レイアウトの外。OpenUI障害でも固定フォームを維持する。

## P4: モデル生成UIは採用しない

固定shellで要求入力→検証→preview→独立確認→同版承認→downloadを達成している。
現時点で生成layoutが追加する必要な操作はなく、UI生成の利用枠/待ち時間/依存更新を増やす実証がない。
計画0007/0009の「固定UIで十分ならP4を実施せず停止」の分岐を選ぶ。
人の利用時間が20%短縮した等の未計測の効果は主張しない。
今後必要なら利用者試用と別の採否記録を行い、サブスク以外のモデルAPIを追加しない。

## P5: 配布準備、ただし公開しない

Linux x86_64 / WSL2用の再現可能tar.gz、hash manifest、third-party LICENSE/NOTICEと起動scriptを追加。
展開後にPythonだけで起動し、実ブラウザで通常/敵対性フローを再試験する。
Release作成、クラウド公開、自動CAD実行は行わない。Windows native/macOS等の対応は未確認。

配布検査は `integrations.workbench.verify_bundle` で展開/実行せず行う。
厳密manifest/内容allowlist/必須runtime・課題・直接依存LICENSE/権限/サイズを検査し、
作成scriptは成功した一時archiveだけを配布先へ移す。CIで2回の作成結果をbytes比較する。
これは内容の同一性と再現性の検査であり、署名/配布元の真正性/公開承認の代わりにしない。

## 保証範囲

[最終検証記録](../agents/subscription-workbench-verification.md) の範囲だけを合格とする。
人のscreen reader試用・利用者の所要時間比較・JIS原文・CAD2018以降の実機・製造安全性は別。
network allowlistは接続先authorityの制限であり、TLS内のAPI内容の監査や提供者の料金明細の証明ではない。
同一OSユーザーによる悪意あるホストファイル差替えや一般公開multi-userサービスを防ぐ仕組みではない。
