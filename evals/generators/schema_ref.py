"""Writes schema-reference-ja.md from the repository's JSON Schema, so every
field the schema has gets a line (and a field the Japanese table forgot
stops the script).

usage: python3 schema_ref.py SCHEMA OUT   (OUT: docs/agents/drawing-spec-ja.md)
"""
import json
import sys

# JIS references: numbers and editions from nim-to-autolisp-jis/jis-standards.md
# (checked on JSA Webdesk 2026-12-22). [要原文確認] marks values the repository
# itself marks [to verify]: the standard's text was not read.
ENTITY = {
    "line": ("直線（LINE）", "JIS Z 8312（線）"),
    "circle": ("円（CIRCLE）", "JIS Z 8312"),
    "arc": ("円弧（ARC）。`start` から `end` へ反時計回り", "JIS Z 8312"),
    "polyline": ("ポリライン（LWPOLYLINE）。閉じた外形は 1 本で", "JIS Z 8312"),
    "text": ("1 行の文字（TEXT）。`at` は左下の基準点", "JIS Z 8313-0/-1/-10（文字）"),
    "mtext": ("複数行の文字（MTEXT）。`\\P` で改行", "JIS Z 8313-0/-1/-10"),
    "point": ("点（POINT）", "―"),
    "insert": ("ブロックの配置（INSERT）", "―"),
    "dim-linear": ("長さ寸法（水平・垂直・平行）。AutoCAD の寸法オブジェクト", "JIS Z 8317-1:2008、JIS B 0001:2019"),
    "dim-diameter": ("直径寸法。値に ⌀ が付く", "JIS Z 8317-1、JIS B 0001"),
    "dim-radius": ("半径寸法。値に R が付く", "JIS Z 8317-1、JIS B 0001"),
    "hatch": ("断面のハッチング（ANSI31）か塗りつぶし（SOLID）", "JIS Z 8316:1999（図形の表し方）"),
    "gtol": ("幾何公差の記入枠（AutoCAD の TOLERANCE）", "JIS B 0021:1998"),
    "leader": ("引出線（細線）と注記", "JIS Z 8317-1、JIS B 0001"),
    "hole": ("穴（端面から見た形）。キリ・ボルト穴・めねじ、座ぐり・皿ザグリ、JIS の穴の指示", "JIS B 1001:1985、JIS B 0002-1/-3、JIS B 0001（穴の指示）[要原文確認]"),
    "thread": ("おねじの側面の略画法", "JIS B 0002-1:1998、JIS B 0002-3:2023、JIS B 0205（並目ねじ）[要原文確認]"),
    "keyway": ("平行キーのキー溝（軸の断面か、ハブの穴）", "JIS B 1301:1996＋追補1:2009 [要原文確認]"),
    "surface": ("表面性状の図示記号", "JIS B 0031:2003＋追補1:2022 [記号の比率は要原文確認]"),
    "datum": ("データム記号（塗りつぶした三角形と文字の枠）", "JIS B 0021（データムは B 0022 でなく B 0021 側を基準に）"),
    "dim-angular": ("角度寸法（3 点の DIMENSION）。頂点と両側の点、`at` の側の角度を度で", "JIS Z 8317-1、JIS B 0001"),
    "datum-target": ("データムターゲット（点）。×印、引出線、上下に分けた円に大きさと記号", "JIS B 0021 [要原文確認]"),
    "chamfer": ("45° の面取り C。面取りの線と、引出線つきの C1 の指示", "JIS B 0001（C の記入）"),
    "dim-chain": ("直列寸法。隣り合う点どうしを 1 本の寸法線上に", "JIS Z 8317-1"),
    "dim-baseline": ("並列寸法。最初の点（基準）から各点まで、寸法線を用紙上 7 mm ずつ外へ", "JIS Z 8317-1"),
    "section-line": ("切断線。細い一点鎖線で、両端と曲がり角を太く、見る向きの矢印と記号", "JIS Z 8316、JIS B 0001 [太い部分の長さは要原文確認]"),
    "break-line": ("破断線（細線、フリーハンドかジグザグ）", "JIS Z 8312、JIS Z 8316"),
    "slot": ("長穴（端面から見た形）。直線 2 本と半円 2 つ、中心線つき", "JIS B 0001"),
    "hole-side": ("穴を側面・断面から見た形。キリ・ボルト穴・めねじ、止まり穴の先端 120°、座ぐり。かくれ線か、断面では外形線", "JIS B 0001、JIS B 0002-1/-3 [要原文確認]"),
    "keyseat-side": ("軸のキー溝を側面から見た形（`side`）と上から見た形（`plan`）", "JIS B 1301 [要原文確認]"),
    "outline": ("ボスを接線でつないだ外形。接点を計算する（凸形だけ）", "―"),
}

COMMON = {
    "type": "種類の名前。この表の見出しの語を書く。",
    "layer": "描く画層。`\"0\"`、`layers` で宣言した画層、`sheet` があれば標準画層（OUTLINE・THIN・HIDDEN・CENTER・PHANTOM・FRAME・TITLE・SPECIAL）。省略すると今の画層（`sheet` ありでは警告 `jis.no_layer`）。",
    "color": "AutoCAD の色番号（ACI）。0 は ByBlock、256 は ByLayer。省略で ByLayer。色は画層で持たせ、図形ごとには付けない。",
    "linetype": "線種の名前。省略で ByLayer。`sheet` なしでは `Continuous` 以外は図面に読み込み済みである必要がある。",
    "lineweight": "線の太さ（1/100 mm）。-1 ByLayer、-2 ByBlock、-3 既定。画層と違う太さにしたいときだけ使う（特殊指定線は画層 `SPECIAL` で足りる）。",
    "symbol": "値の前に書く寸法補助記号: `square`（□、長さ寸法）、`sphere-dia`（S⌀、直径寸法）、`sphere-r`（SR、半径寸法）、`thickness`（t、板厚）。",
    "reference": "参考寸法。値をかっこで囲む `(<>)`。",
    "basic": "理論的に正確な寸法。値を枠で囲む（DIMGAP を負にする上書き [要実機確認]）。許容差とは一緒に使えない。",
}

FIELDS = {
    ("root", "$schema"): "スキーマの場所（任意。ツールは読まない）。",
    ("root", "specVersion"): "仕様の版。今は必ず `1`。",
    ("root", "command"): "AutoCAD のコマンド名（`c:` は付けない）。英字で始め、英数字・`_`・`-`。",
    ("root", "comment"): ".lsp の先頭に書くコメント。",
    ("root", "sheet"): "JIS の用紙。図枠・中心マーク・表題欄、標準画層・線種・文字スタイル・寸法スタイルが付く。部品と記号を使うには必須。",
    ("root", "layers"): "コマンドが作る画層の一覧（図面にまだなければ作る）。",
    ("root", "blocks"): "コマンドが定義するブロックの一覧。",
    ("root", "entities"): "描くもの。下の種類の配列。",
    ("sheet", "size"): "用紙の大きさ A0〜A4。",
    ("sheet", "orientation"): "横置き `landscape` か縦置き `portrait`。",
    ("sheet", "scale"): "尺度 `\"描いた大きさ:実物\"`。品物は原寸で描き、図枠の側を尺度で拡大縮小する。推奨尺度以外は警告 `jis.scale_not_recommended`。",
    ("sheet", "center"): "用紙の中心に来るモデル上の点。",
    ("sheet", "title"): "表題欄に書く項目。どれも省略できる。尺度と投影法（第三角法）は自動で入る。",
    ("title", "name"): "図名。",
    ("title", "number"): "図番。",
    ("title", "material"): "材質（例 `S45C`）。",
    ("title", "drawnBy"): "作成者。",
    ("title", "date"): "日付（例 `2026-12-16`）。",
    ("layer", "name"): "画層名。",
    ("layer", "color"): "画層の色（ACI 1〜255）。",
    ("layer", "linetype"): "画層の線種。図面に読み込み済みの線種（`sheet` があれば JIS_HIDDEN・JIS_CENTER・JIS_PHANTOM も使える）。",
    ("block", "name"): "ブロック名。",
    ("block", "base"): "挿入の基点（ブロック座標）。",
    ("block", "entities"): "ブロックが描くもの（図形・文字・ハッチングだけ。寸法と配置は最上位の `entities` へ）。",
    ("line", "from"): "始点。", ("line", "to"): "終点（始点と違う点）。",
    ("circle", "center"): "中心。", ("circle", "radius"): "半径（直径の半分）。",
    ("arc", "center"): "中心。", ("arc", "radius"): "半径。",
    ("arc", "start"): "始めの角度（+X から反時計回り、単位つき）。", ("arc", "end"): "終わりの角度。",
    ("polyline", "vertices"): "2 点以上の `[x, y]`。", ("polyline", "closed"): "最後の点を最初の点に結ぶ。",
    ("text", "text"): "文字列。", ("text", "at"): "左下の基準点。",
    ("text", "height"): "文字の高さ（モデル単位）。用紙上 2.5・3.5・5・7・10・14・20 mm に尺度の分母を掛けた値。外れると警告 `jis.text_height`。",
    ("text", "rotation"): "回転角。", ("text", "style"): "文字スタイル。`sheet` があれば既定は `JIS`。",
    ("mtext", "text"): "文字列（`\\P` で改行）。", ("mtext", "at"): "`attachment` が示す箱の点。",
    ("mtext", "height"): "文字の高さ（`text` と同じ規則）。", ("mtext", "width"): "折り返しの幅（0 は折り返さない）。",
    ("mtext", "rotation"): "回転角。", ("mtext", "attachment"): "`at` が文字の箱のどの点か。",
    ("mtext", "style"): "文字スタイル。",
    ("point", "at"): "位置。",
    ("insert", "block"): "ブロック名（`blocks` にないと警告）。", ("insert", "at"): "挿入点。",
    ("insert", "scale"): "一様な倍率。", ("insert", "rotation"): "回転角。",
    ("dim-linear", "from"): "測る 1 点目（図形の端点・頂点・円の中心と正確に同じ座標にすると図形に結び付く）。",
    ("dim-linear", "to"): "測る 2 点目。",
    ("dim-linear", "at"): "寸法線が通る点。品物から用紙上 10 mm ほど離す。",
    ("dim-linear", "direction"): "`horizontal`（X）、`vertical`（Y）、`aligned`（2 点を結ぶ向きの実長）。",
    ("dim-linear", "text"): "表示を置き換える文字。`<>` が測った値。`%%c<>` で ⌀ を付ける。拡大図では実寸の値をここに書く。",
    ("dim-linear", "dimstyle"): "寸法スタイル。`sheet` があれば既定は `JIS`。",
    ("dim-linear", "tolerance"): "寸法許容差。下の表。",
    ("dim-diameter", "center"): "円の中心。", ("dim-diameter", "radius"): "円の半径。",
    ("dim-diameter", "angle"): "寸法線の向き。", ("dim-diameter", "text"): "表示を置き換える文字（例 `6-<> キリ`）。",
    ("dim-diameter", "dimstyle"): "寸法スタイル。", ("dim-diameter", "tolerance"): "寸法許容差。",
    ("dim-radius", "center"): "円弧の中心。", ("dim-radius", "radius"): "円弧の半径。",
    ("dim-radius", "angle"): "中心から円弧へ向かう向き。", ("dim-radius", "text"): "表示を置き換える文字。",
    ("dim-radius", "dimstyle"): "寸法スタイル。", ("dim-radius", "tolerance"): "寸法許容差。",
    ("tolerance", "upper"): "上の寸法許容差（例 0.1、0）。`lower` と組で使う。",
    ("tolerance", "lower"): "下の寸法許容差（例 -0.05、0）。`upper` より大きくしない。",
    ("tolerance", "plusMinus"): "両側の許容差。0.05 で ±0.05。",
    ("tolerance", "fit"): "はめあいの記号。穴は大文字（`H7`）、軸は小文字（`g6`）。",
    ("hatch", "boundaries"): "境界の頂点の列の配列（最初の点は繰り返さない）。奇偶で塗るので、内側の輪は穴になり、離れた輪はどれも塗られる。",
    ("hatch", "scale"): "模様の倍率（線の間隔は 3.175 × 倍率）。`sheet` があれば既定は尺度（用紙上 3.175 mm）。",
    ("hatch", "angle"): "45° に足す角度。隣の部品は `{\"deg\": 90}` で向きを変える。",
    ("hatch", "pattern"): "`ANSI31`（断面）か `SOLID`（塗りつぶし）。",
    ("gtol", "at"): "枠の左辺の中点。",
    ("gtol", "symbol"): "幾何特性: straightness（真直度）、flatness（平面度）、circularity（真円度）、cylindricity（円筒度）、line-profile（線の輪郭度）、surface-profile（面の輪郭度）、parallelism（平行度）、perpendicularity（直角度）、angularity（傾斜度）、position（位置度）、concentricity（同軸度・同心度）、symmetry（対称度）、circular-runout（円周振れ）、total-runout（全振れ）。",
    ("gtol", "value"): "公差の値（文字列、例 `\"0.05\"`）。",
    ("gtol", "diameter"): "値の前に ⌀ を付ける（公差域が円筒。穴の位置度など）。",
    ("gtol", "datums"): "データムの文字（優先順、3 つまで）。姿勢・振れ・同軸度・対称度には必須、形状公差には付けない（違うと警告 `jis.gtol_datum`）。",
    ("gtol", "leader"): "枠から形体への引出線。`at` から出て、最後の点に矢印。",
    ("leader", "points"): "形体上の先端から線の端まで。",
    ("leader", "arrow"): "`filled`（外形に当てる）、`dot`（面の内側に当てる）、`none`。",
    ("leader", "text"): "線の端に書く注記（用紙上 3.5 mm、MTEXT）。",
    ("hole", "center"): "穴の中心。",
    ("hole", "dia"): "キリ穴の径。`dia`・`bolt`・`thread` のどれか 1 つ。",
    ("hole", "bolt"): "このボルト用のボルト穴（JIS B 1001 の 2 級。M8 → ⌀9）。",
    ("hole", "thread"): "めねじ。谷の径を太い円、呼び径を細い 3/4 円で描く。",
    ("hole", "counterbore"): "座ぐり。`bolt` と組なら寸法の省略で六角穴付きボルト用（M8 → ⌀14 深さ 8.6）。`dia` と組なら径と深さが必須。",
    ("counterbore", "dia"): "座ぐりの径。", ("counterbore", "depth"): "座ぐりの深さ。",
    ("hole", "countersink"): "90° の皿ザグリ。", ("countersink", "dia"): "表面での径。",
    ("hole", "depth"): "止まり穴・めねじの深さ（指示に書く）。",
    ("hole", "centerLines"): "縦横の中心線を描く（穴から用紙上 3 mm 出す）。",
    ("hole", "callout"): "JIS の穴の指示を直径寸法で書く（例 `4×⌀9キリ ⌀14深ザグリ深さ8.6`）。並んだ穴の 1 つにだけ付ける。",
    ("callout", "count"): "指示がまとめる穴の数。", ("callout", "angle"): "寸法線の向き。",
    ("thread", "from"): "ねじの始まりの軸上の点（軸の端）。", ("thread", "to"): "完全ねじ部の終わりの軸上の点。",
    ("thread", "size"): "メートル並目ねじの呼び（M3〜M24）。",
    ("keyway", "center"): "軸か穴の中心。", ("keyway", "dia"): "軸（穴）の径。6 を超え 130 以下。",
    ("keyway", "on"): "`shaft`（軸のキー溝）か `hub`（ハブの穴のキー溝）。",
    ("keyway", "angle"): "中心からキー溝への向き。", ("keyway", "hatch"): "軸の断面にハッチング（軸だけ）。",
    ("keyway", "centerLines"): "縦横の中心線を描く。",
    ("surface", "at"): "記号の先端（面か寸法補助線の上）。",
    ("surface", "angle"): "面から記号が立つ向き（90 で上面から上へ、0 で右側面から右へ）。",
    ("surface", "value"): "要求事項（例 `Ra 1.6`）。",
    ("surface", "process"): "`removal`（除去加工）、`any`（問わない）、`no-removal`（除去加工をしない）。",
    ("datum", "at"): "三角形の底辺の中点（形体か寸法補助線の上）。",
    ("datum", "angle"): "形体から文字への向き。", ("datum", "letter"): "データムの文字（例 `A`）。",
    # 2026-12-28 に足した項目
    ("root", "views"): "ビュー（正面図・平面図・断面図・部分拡大図など）の一覧。図形は `entities` のままで、`box` の中にあるものがそのビューに属する。",
    ("sheet", "projection"): "投影法 `third`（第三角法）か `first`（第一角法）。表題欄に書き、記号も描く。省略すると今まで通り「第三角法」の文字だけ。",
    ("sheet", "generalTolerance"): "普通公差。表題欄の上に「普通公差 JIS B 0405-m」のように書く。",
    ("generalTolerance", "linear"): "JIS B 0405 の等級（長さ・角度）: f・m・c・v。",
    ("generalTolerance", "geometric"): "JIS B 0419 の等級（幾何公差）: H・K・L。",
    ("sheet", "notes"): "注記。番号を付けて表題欄の上に書く（1 番が上）。",
    ("sheet", "surface"): "表面性状の簡略指示。大部分の面の要求事項を表題欄の上に書き、図中のほかの要求事項をかっこの中に並べる。",
    ("surface", "except"): "かっこの中に並べる、図中のほかの要求事項（例 `[\"Ra 1.6\"]`）。",
    ("sheet", "revisions"): "改訂欄。図枠の内側の右上に表を描く。",
    ("revisions", "mark"): "改訂の記号（例 `A`）。", ("revisions", "date"): "改訂の日付。", ("revisions", "note"): "改訂の内容。",
    ("view", "name"): "ビューの名前（ほかのビューから `projectedFrom` や `detail.of` で指す）。",
    ("view", "kind"): "ビューの種類。front・top・bottom・left・right・rear は投影法で置き場所が決まる。section（断面図）、detail（部分拡大図）、auxiliary（補助投影図）。",
    ("view", "box"): "ビューの範囲（向かい合う 2 つの角）。この中に入る図形がこのビューに属する。",
    ("view", "projectedFrom"): "top などの投影元のビュー（ふつう正面図）。置き場所や外形の位置がそろわないと警告 `jis.view_projection`。",
    ("view", "scale"): "ビューだけの尺度（例 `\"5:1\"`）。図形はその倍率で自分で描き、中の寸法は実寸の値を表示する（DIMLFAC）。",
    ("view", "detail"): "部分拡大図の元の範囲。元のビューに細い円と文字を描く。",
    ("detail", "of"): "元のビューの名前。", ("detail", "center"): "元のビューでの範囲の中心。",
    ("detail", "radius"): "範囲を示す細い円の半径。", ("detail", "letter"): "部分拡大図の記号（例 `B`）。",
    ("view", "section"): "断面図の種類。ハッチングがない、全断面・半断面にかくれ線がある、部分断面に破断線がないと警告 `jis.view_section`。",
    ("section", "type"): "`full`（全断面）、`half`（半断面）、`partial`（部分断面）、`revolved`（回転図示断面）。",
    ("view", "label"): "ビューの上に書く名前（用紙上 5 mm、例 `A-A`）。部分拡大図は省略すると `B (5:1)` を書く。",
    ("dim-linear", "half"): "片側寸法（半断面・対称図示）。`from` は対称の軸上、`to` は形体上。値は直径（`to` を軸で折り返した幅）で、`to` の側だけに寸法補助線と矢印を描く。",
    ("dim-angular", "center"): "角の頂点（円の中心か線の端）。", ("dim-angular", "from"): "1 辺目の上の点。",
    ("dim-angular", "to"): "2 辺目の上の点。", ("dim-angular", "at"): "寸法の円弧が通る点。頂点から見てこの点の側の角度を測る。",
    ("dim-angular", "text"): "表示を置き換える文字。", ("dim-angular", "dimstyle"): "寸法スタイル。",
    ("dim-angular", "tolerance"): "角度の許容差（度）。`plusMinus` か `upper`・`lower`。",
    ("gtol", "common"): "共通公差域。値の後に CZ を付ける。",
    ("gtol", "second"): "2 段目の枠（複合の公差記入枠）[要実機確認]。",
    ("second", "symbol"): "2 段目の幾何特性。省略すると 1 段目と同じ。", ("second", "value"): "2 段目の公差の値。",
    ("second", "diameter"): "2 段目の値の前に ⌀。", ("second", "datums"): "2 段目のデータムの文字。",
    ("surface", "leader"): "記号を引出線に乗せる（下面・狭い面など）。記号は `at` に立ち、引出線は `at` から各点を通り最後の点に矢印。",
    ("hole", "pattern"): "穴の繰り返し。`polar`（`center` のまわりに等配か `step` おき）、`linear`（`offset` ずつ）。自分の `center` が 1 つ目で、指示は 1 つ目にだけ付き、数は自動。",
    ("pattern", "type"): "`polar`（円周上）か `linear`（直線上）。", ("pattern", "count"): "1 つ目を含めた穴の数。",
    ("pattern", "center"): "polar: ピッチ円の中心。", ("pattern", "step"): "polar: 隣どうしの角度（省略で 360° を等分）。",
    ("pattern", "offset"): "linear: 隣への `[dx, dy]`。", ("pattern", "pitchCircle"): "polar: ピッチ円を `CENTER` に描く。",
    ("datum-target", "at"): "ターゲットの点（形体の上、×印を描く）。", ("datum-target", "label"): "円の中心。",
    ("datum-target", "letter"): "データムの文字と番号（例 `A1`）。", ("datum-target", "size"): "円の上半分に書くターゲットの大きさ（例 `⌀5`）。点のターゲットは省略。",
    ("chamfer", "corner"): "面取りで落とす角の点。", ("chamfer", "edges"): "角で交わる 2 辺の上の点を 1 つずつ（角から離れた点）。2 辺は直角であること。",
    ("chamfer", "size"): "面取りの大きさ C（各辺を落とす長さ）。", ("chamfer", "draw"): "面取りの線を描く。外形にもう含めてあり指示だけ欲しいときは false。",
    ("chamfer", "callout"): "面取りの線の中点からの引出線に C1（2×C1）を書く。",
    ("callout", "at"): "引出線の終わりで、指示を書く点。",
    ("dim-chain", "points"): "測る点を寸法の向きに順に。", ("dim-chain", "at"): "寸法線が通る点。",
    ("dim-chain", "direction"): "`dim-linear` と同じ。`aligned` は最初の点から最後の点の向き。",
    ("dim-baseline", "points"): "基準の点を最初に、測る点を近い順に。", ("dim-baseline", "at"): "いちばん短い寸法の寸法線が通る点。ほかは品物から離れる側へ並ぶ。",
    ("dim-baseline", "direction"): "`dim-linear` と同じ。",
    ("section-line", "points"): "切断線の端から端まで。内側の点で折れる。", ("section-line", "letter"): "切断面の記号（例 `A`）。",
    ("section-line", "view"): "矢印の向き（見る向き）。", ("section-line", "label"): "断面図の名前 `A-A` を書く点（用紙上 5 mm）。",
    ("break-line", "from"): "一方の端。", ("break-line", "to"): "他方の端。", ("break-line", "style"): "`freehand`（波線）か `zigzag`（ジグザグ）。",
    ("slot", "center"): "長穴の中央。", ("slot", "length"): "両端の円の中心間の距離。", ("slot", "width"): "長穴の幅（端の円の直径）。",
    ("slot", "angle"): "長手の向き。", ("slot", "centerLines"): "長手と両端の中心線を描く。",
    ("hole-side", "from"): "穴の入口の軸上の点。", ("hole-side", "dir"): "穴が品物に入る向き。",
    ("hole-side", "dia"): "キリ穴の径。`dia`・`bolt`・`thread` のどれか 1 つ。", ("hole-side", "bolt"): "このボルト用のボルト穴。",
    ("hole-side", "thread"): "めねじ。下穴（谷の径）を太く、山の径を細くねじ深さまで、ねじの終わりを太く（断面のとき）。",
    ("hole-side", "depth"): "全径の深さ（めねじはねじ深さ）。貫通なら板の厚さ。",
    ("hole-side", "drillDepth"): "めねじの下穴の深さ。省略でねじ深さ + 3 ピッチ [要原文確認]。",
    ("hole-side", "through"): "貫通穴（先端なし）。", ("hole-side", "counterbore"): "入口の座ぐり（`hole` と同じ）。",
    ("hole-side", "section"): "切断面が穴を通る。かくれ線の代わりに外形線（と細線）で描く。", ("hole-side", "centerLine"): "軸線を描く（穴から用紙上 3 mm 出す）。",
    ("keyseat-side", "from"): "キー溝の一方の端の軸上の点。", ("keyseat-side", "to"): "他方の端の軸上の点。",
    ("keyseat-side", "dia"): "軸の径（6 を超え 130 以下）。", ("keyseat-side", "view"): "`plan`（キー溝を上から）か `side`（横から、溝の底と端）。",
    ("keyseat-side", "toward"): "side: 軸からキー溝の側への向き。省略で from→to の左。",
    ("outline", "circles"): "ボス（か角）を外形に沿って反時計回りに。", ("circles", "center"): "ボスの中心。", ("circles", "radius"): "ボスの半径（0 は角）。",
    ("outline", "layer"): "外形の画層。",
}


def typestr(p):
    if "$ref" in p:
        r = p["$ref"].split("/")[-1]
        return {"coordinate": "点 `[x, y]` か `[x, y, z]`", "point2": "点 `[x, y]`", "angle": "角度 `{\"deg\": …}` か `{\"rad\": …}`",
                "name": "名前（文字列）", "sheet": "オブジェクト"}.get(r, r)
    if "const" in p:
        return f"`{json.dumps(p['const'])}`"
    if "enum" in p:
        return " / ".join(f"`{e}`" for e in p["enum"])
    t = p.get("type", "")
    if t == "array":
        it = p.get("items", {})
        inner = typestr(it) if it else ""
        return f"配列（{inner}）" if inner else "配列"
    out = {"string": "文字列", "number": "数", "integer": "整数", "boolean": "真偽", "object": "オブジェクト"}.get(t, t)
    lim = []
    if "minimum" in p:
        lim.append(f"{p['minimum']} 以上")
    if "exclusiveMinimum" in p:
        lim.append(f"{p['exclusiveMinimum']} より大")
    if "maximum" in p:
        lim.append(f"{p['maximum']} 以下")
    return out + (f"（{'、'.join(lim)}）" if lim else "")


def table(owner, obj, out, missing):
    req = set(obj.get("required", []))
    out.append("| 項目 | 必須 | 型 | 既定値 | 説明 |")
    out.append("| --- | --- | --- | --- | --- |")
    subs = []
    for k, p in obj["properties"].items():
        desc = FIELDS.get((owner, k)) or COMMON.get(k)
        if desc is None:
            missing.append(f"{owner}.{k}")
            desc = ""
        default = json.dumps(p["default"], ensure_ascii=False) if "default" in p else ""
        out.append(f"| `{k}` | {'必須' if k in req else ''} | {typestr(p)} | {('`' + default + '`') if default else ''} | {desc} |")
        if p.get("type") == "object" and "properties" in p:
            subs.append((k, p))
        elif p.get("type") == "array" and "properties" in p.get("items", {}):
            subs.append((k, p["items"]))
    for k, p in subs:
        sub_owner = "title" if k == "title" else ("tolerance" if k == "tolerance" else k)
        out.append("")
        out.append(f"`{k}` の中身（配列なら各要素）:")
        out.append("")
        table(sub_owner, p, out, missing)


def main():
    schema = json.load(open(sys.argv[1]))
    d = schema["$defs"]
    out, missing = [], []
    out += ["# DrawingSpec v1 項目別リファレンス（日本語）", "",
            "`schema/drawing-spec.schema.json` の全項目を、日本語で説明したものです（2026-12-28 の項目まで）。",
            "このファイルはスキーマから `evals/generators/schema_ref.py` で作っています。スキーマに項目が増えたら作り直すと漏れが分かります（説明のない項目があると止まる）。",
            "",
            "- 単位はミリメートル、+X が右、+Y が上。品物は原寸で描き、尺度は `sheet` が持ちます。",
            "- 角度は必ず単位つき（`{\"deg\": 90}`）。数だけは誤りです。",
            "- 「JIS の根拠」は規格番号と現行版です（JSA Webdesk の書誌で 2026-12-22 に確認）。**本文は読んでいません。** 「要原文確認」は、リポジトリ自身が `[to verify]` にしている値です。",
            "",
            "## 最上位", ""]
    table("root", schema, out, missing)
    out += ["", "## `sheet`（JIS の用紙）", "", "JIS の根拠: JIS Z 8311:1998（用紙と様式）、JIS Z 8314:1998（尺度）、JIS Z 8312:1999（線）、JIS Z 8313（文字）。", ""]
    table("sheet", d["sheet"], out, missing)
    out += ["", "標準画層（`sheet` があれば宣言なしで使える）:", "",
            "| 画層 | 用途 | 線 |", "| --- | --- | --- |",
            "| `OUTLINE` | 見える外形線 | 太い実線（0.5 mm） |",
            "| `THIN` | 寸法線・寸法補助線・引出線・注記・ハッチング | 細い実線（0.25 mm） |",
            "| `HIDDEN` | かくれ線 | 細い破線（JIS_HIDDEN） |",
            "| `CENTER` | 中心線・ピッチ円・切断線 | 細い一点鎖線（JIS_CENTER） |",
            "| `PHANTOM` | 想像線（隣の部品・可動の限界位置） | 細い二点鎖線（JIS_PHANTOM） |",
            "| `FRAME` / `TITLE` | 図枠と表題欄（品物には使わない） | ― |",
            "| `SPECIAL` | 特殊指定線（焼入れの範囲など）。使ったときだけ作る | 太い一点鎖線（JIS_CENTER、0.5 mm） |",
            "", "## `layers` の要素", ""]
    table("layer", d["layer"], out, missing)
    out += ["", "## `blocks` の要素", ""]
    table("block", d["block"], out, missing)
    out += ["", "## `entities` の種類", "",
            "図形（line〜insert）、寸法（dim-*）、ハッチング・記号（hatch、gtol、leader、surface、datum、datum-target、section-line、break-line）、JIS の部品（hole、hole-side、thread、keyway、keyseat-side、slot、chamfer、outline）があります。",
            "部品と記号（`gtol` 以外）は `sheet` が要り、`layer`・`color`・`linetype` を取りません（決まった画層に描かれます。`outline` だけは `layer` を取る）。", ""]
    order = ["line", "circle", "arc", "polyline", "text", "mtext", "point", "insert", "dim-linear", "dim-angular",
             "dim-diameter", "dim-radius", "dim-chain", "dim-baseline", "hatch", "gtol", "leader", "hole", "hole-side",
             "thread", "keyway", "keyseat-side", "slot", "chamfer", "outline", "surface", "datum", "datum-target",
             "section-line", "break-line"]
    left = [k for k in ENTITY if k not in order] + [k for k in d if k not in ENTITY and k not in ("coordinate", "point2", "angle", "name", "sheet", "view", "layer", "block")]
    if left:
        sys.exit("entity types missing from the order: " + ", ".join(left))
    for name in order:
        what, jis = ENTITY[name]
        out += [f"### `{name}`", "", f"{what}。JIS の根拠: {jis}。", ""]
        table(name, d[name], out, missing)
        out.append("")
    if missing:
        sys.exit("no Japanese text for: " + ", ".join(missing))
    open(sys.argv[2], "w").write("\n".join(out).rstrip("\n") + "\n")


if __name__ == "__main__":
    main()
