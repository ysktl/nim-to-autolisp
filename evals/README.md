# 評価セット（課題図面）

AI が図面仕様を書いて検証を通せるかを測る課題です。「安定して」を数字で追うためにあります。

## 課題の形

`tasks/<番号>-<名前>/` に 3 つのファイルを置きます。

- `prompt.md`: エージェントに渡す依頼文（日本語）。原点の位置と画層名まで決めておく。
- `checks.json`: 合否の判定。.lsp が実際に描くものを読み戻して確かめる（書式は `src/autolisp/grade.nim` の先頭）。
- `reference.json`: 全項目を通る模範の仕様。`tests/tgrade.nim` が CI で確かめる。

1 件の判定は `autolispc grade tasks/<課題>/checks.json 仕様.json` で出せます。

## 回し方

```sh
./dev build
scripts/run-evals.sh sonnet            # 全課題
scripts/run-evals.sh opus 03-flange    # 1 課題だけ
```

Claude Code をヘッドレスで動かし、MCP サーバー経由で仕様を書かせ、採点します。
合格は「判定が全項目通る」かつ「検証の失敗が 3 回以内」です。
結果は `results/<時刻>-<モデル>.jsonl` に追記されるので、コミットして推移を追います。
会話の記録は `runs/`（git 管理外）に残ります。

## Freehand / Codex P1（モデルなし）

既存の Claude runner は維持します。任意の `./dev agent-test` と
`python3 -m integrations.runner --task 01-base-plate --mock` は、代表3課題の
**合成fixture** を既存CLI/MCPで検証する別入口です。実モデルの生成能力を測るものではなく、
過去の sonnet の成績と比較できません。ログ/manifest は `runs/p1/`（gitignored）に保存します。
操作と制限は [agent-workflow](../docs/agents/agent-workflow.md)、
結果と未確認事項は [P1検証記録](../docs/agents/p1-verification.md) を参照。
P2で全20課題・明示opt-inの隔離backend・比較/中断集計入口を追加しました。[評価backendガイド](backends/README.md)を参照。実モデル比較・採用判断は未実施です。

## 今の課題（50 枚）

01〜05 は図形だけで描ける易しい課題（0.4）、06〜20 は JIS の図面（図枠・寸法・断面・部品・記号）です。
判定は図面が実際に描くものを読み戻して見るので、部品（`hole` など）を使っても、線と円で描いても、結果が同じなら合格です。

| 課題 | 内容 |
| --- | --- |
| 01-base-plate | 100 × 60 の板、φ9 の穴 4 個、中心線 |
| 02-washer | 平座金（外径 20、内径 10.5）、中心線、注記 |
| 03-flange | 円形フランジ、PCD 90 上の φ11 × 6 |
| 04-l-bracket | L 形ブラケットの側面、R6 の補助円弧 |
| 05-stepped-shaft | 段付き軸、段の線、軸線、材質の注記 |
| 06-plate-dims | A4 の図枠と表題欄、板の寸法 2 つ |
| 07-washer-2to1 | 尺度 2:1 の平座金、直径寸法 |
| 08-collar-section | カラーの断面図、ハッチング、⌀ 付きの寸法 |
| 09-counterbore-plate | M8 座ぐり穴 4 個、穴の指示（深ザグリ）、穴の間隔 |
| 10-tapped-pcd | PCD 上の M6 めねじ 3 個（略画法）、指示 |
| 11-keyseat-section | 軸 ⌀40 のキー溝の断面、ハッチング、12N9 |
| 12-hub-keyway | ハブ ⌀25 のキー溝、8Js9 |
| 13-threaded-stud | M12 おねじの側面（谷の径の細線、完全ねじ部の太線） |
| 14-fit-spindle | 段付き軸のはめあい k6、上下の許容差、± |
| 15-surface-symbols | 表面性状の図示記号 2 つ（上面と側面） |
| 16-datum-perpendicularity | データム A、直角度の枠と引出線 |
| 17-position-tolerance | 2 穴の位置度 ⌀0.1 A B、データム 2 つ |
| 18-flange-section | フランジの正面図と断面図、キリ穴 4 個、断面のハッチング |
| 19-countersink-cover | 皿ザグリ穴 4 個、引出線と注記 |
| 20-gear-blank | 歯車素材: ハブのキー溝、はめあい、データム、円周振れ、表面性状 |

0.7 の通過条件は、20 枚の合格率 80% 以上です。

### 21〜50

21〜40 は JIS の約束ごとを自分で当てはめる課題（2026-12-28）、41〜50 はそのとき足した項目（角度寸法、片側寸法、直列・並列寸法、面取り、切断線、部分拡大図、側面の穴とめねじ、接線の外形、注記と普通公差、データムターゲットなど）を使う課題です。
21〜50 には「検証の警告が 0 件」（`{"type": "WARNING", "count": 0}`）の判定があり、図形を 1 つ取り除くとどれかの判定が落ちるようにしてあります（22・30 の寸法 4 つと 40 の引出線 1 本を除く）。01〜20 は過去の成績と比べられるよう変えていません。

| 課題 | 内容 |
| --- | --- |
| 21-bearing-block-3view | 軸受ブロックの三面図、かくれ線 |
| 22-shaft-keyseat-section | 段付き軸、M20、C1、キー溝の断面 |
| 23-pin-5to1 | 5:1 のピン、文字の高さ |
| 24-machine-base-1to5 | 1:5 の機械ベース、穴、注記 |
| 25-l-bracket-portrait | 縦置きの L 形ブラケット、曲げの R |
| 26-cover-pcd-taps | PCD 上の M5 × 6、位置度 |
| 27-sleeve-full-section | スリーブの全断面 |
| 28-gtol-surface-plate | 平面度・平行度・直角度、表面性状 |
| 29-slotted-plate-blocks | ブロックで定義した長穴 4 か所 |
| 30-pocket-blind-hole-2view | ポケットと止まり穴、先端 120° |
| 31-link-tolerances | 許容差 4 種 |
| 32-hex-flange-aligned | 六角形、平行寸法、皿ザグリ |
| 33-clamp-phantom-lines | 想像線 |
| 34-pulley-hub-section | プーリの断面、全振れ |
| 35-large-flange-1to2 | 1:2 のフランジ、8 穴 |
| 36-surface-texture-faces | 面ごとの表面性状 |
| 37-lever-tangent-arcs | 接線でつながるボス |
| 38-hardening-notes | 特殊指定線、焼入れ、普通公差 |
| 39-groove-detail-view | 止め輪溝の部分拡大図 |
| 40-gear-case-cover | 総合課題 |
| 41-flange-angular-pcd | 6 穴の等配（`pattern`）、角度寸法 60° |
| 42-bushing-half-section | 半断面、片側寸法 ⌀50・⌀30、2×C1 |
| 43-plate-baseline-chain | 並列寸法と直列寸法 |
| 44-block-section-aa | 切断線 A と A-A 断面、ザグリ穴の断面 |
| 45-groove-detail-5to1 | 部分拡大図 5:1、拡大図の寸法を実寸で |
| 46-tapped-blind-section | めねじと止まり穴の断面 |
| 47-lever-outline | 接線の外形（接点を計算） |
| 48-pin-sheet-notes | 第一角法、普通公差、表面性状の簡略指示、注記、改訂欄、特殊指定線 |
| 49-shaft-keyseat-break | 破断線、キー溝の側面と平面、長穴 |
| 50-plate-datum-targets | データムターゲット、2 段の位置度、理論的に正確な寸法、参考寸法 |

## 結果

| 日付 | モデル | 合格 | 修正 | 記録 |
| --- | --- | --- | --- | --- |
| 2026-12-15 | sonnet | 5/5 | 0 回 | `results/20261215T152220Z-sonnet.jsonl` |
| 2026-12-18 | sonnet | 20/20 | 計 5 回（最大 1 回） | `results/20261218T085219Z-sonnet.jsonl` |

2026-12-18 の修正 5 回のうち 4 回は、図枠のない 01〜05 で標準画層 `OUTLINE` を宣言せずに使ったもの、1 回は 15 で未知のフィールドを書いたもの。
同じ日の 1 回目の実行は記録していない。採点スクリプトが個々の判定の `"passed": true` を課題の合格と読み違え、6/7 の課題 16 を合格としていたため。


## サブスク実比較（2026-12-26）

[公開集計](results/20261226-subscription-comparison.json): 同じ20課題・model指定gpt-6.1-solで、単独Freehand18/20、単独Codex18/20、二役12/20。二役の認証更新障害による未実行も分母に含む。[採否](../docs/design/0013-local-workbench-and-adoption.md)に従い単独を基本とする。以後の厳格egress追加前の測定であり、CAD/JIS/製造保証ではない。
