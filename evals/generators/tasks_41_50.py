"""Eval tasks 41-50: each uses fields or parts added for the schema gaps.

python3 tasks_41_50.py OUT_DIR   writes OUT_DIR/<task>/{prompt.md,checks.json,reference.json}

The checks are written from the drawing's own geometry, computed here in
Python, not read back from the tool, so a wrong tool and a wrong check do not
agree by accident.
"""
import json, math, os, sys

def r6(x): return round(x * 1e6) / 1e6
def P(x, y): return [r6(x), r6(y)]

TASKS = []
def task(name, prompt, spec, checks):
    TASKS.append((name, prompt.strip() + "\n", spec, checks))

NOWARN = {"id": "no-warnings", "what": "検証の警告が 0 件", "type": "WARNING", "count": 0}
def title(name, number):
    return [{"id": "sheet-title", "what": f"表題欄の図名「{name}」", "type": "TEXT", "layer": "TITLE", "text_contains": name},
            {"id": "sheet-number", "what": f"表題欄の図番 {number}", "type": "TEXT", "layer": "TITLE", "text_contains": number}]
def seg(id, what, a, b, layer=None):
    c = {"id": id, "what": what, "type": "LINE|LWPOLYLINE", "segment": [P(*a), P(*b)]}
    if layer: c["layer"] = layer
    return c

# --- 41 flange with an angular dimension and a polar hole pattern ---------------
cx, cy = -60.0, 10.0
holes = [(cx + 45 * math.cos(math.radians(60 * i)), cy + 45 * math.sin(math.radians(60 * i))) for i in range(6)]
task("41-flange-angular-pcd", """
フランジの正面図を、JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 中心を (-60, 10) に置く。外径 ⌀120、中央の穴 ⌀40（どちらも `OUTLINE` の円）。
- ピッチ円直径 90 の円を `CENTER` に描き、その上の 0°・60°・120°・180°・240°・300° に ⌀11 のキリ穴を 6 個、等配で置く。0° の穴に 6 個分の穴の指示を記入する。穴ごとの中心線も描く。
- 0° の穴と 60° の穴の中心のなす角 60° を、フランジの中心を頂点とする角度寸法で記入する。寸法の円弧は中心から 70 の所を通す。
- 品物全体の縦横の中心線を、外形から 3 mm はみ出させて `CENTER` に描く。
- 寸法（画層 `THIN`）: 外径 ⌀120、穴 ⌀40 にはめあい H7、ピッチ円直径 ⌀90（いずれも直径寸法）。
- 寸法はすべて図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「フランジ」、図番「E-041」、材質「S45C」。
- コマンド名は `FLANGE41`。
""", {
  "specVersion": 1, "command": "FLANGE41",
  "sheet": {"size": "A3", "scale": "1:1", "title": {"name": "フランジ", "number": "E-041", "material": "S45C"}},
  "entities": [
    {"type": "circle", "layer": "OUTLINE", "center": [cx, cy], "radius": 60},
    {"type": "circle", "layer": "OUTLINE", "center": [cx, cy], "radius": 20},
    {"type": "line", "layer": "CENTER", "from": [cx - 63, cy], "to": [cx + 63, cy]},
    {"type": "line", "layer": "CENTER", "from": [cx, cy - 63], "to": [cx, cy + 63]},
    {"type": "hole", "center": P(*holes[0]), "dia": 11, "callout": {"angle": {"deg": 30}},
     "pattern": {"type": "polar", "center": [cx, cy], "count": 6, "pitchCircle": True}},
    {"type": "dim-angular", "layer": "THIN", "center": [cx, cy], "from": P(*holes[0]), "to": P(*holes[1]),
     "at": P(cx + 70 * math.cos(math.radians(30)), cy + 70 * math.sin(math.radians(30)))},
    {"type": "dim-diameter", "layer": "THIN", "center": [cx, cy], "radius": 60, "angle": {"deg": 135}},
    {"type": "dim-diameter", "layer": "THIN", "center": [cx, cy], "radius": 20, "angle": {"deg": 225}, "tolerance": {"fit": "H7"}},
    {"type": "dim-diameter", "layer": "THIN", "center": [cx, cy], "radius": 45, "angle": {"deg": 160}}]},
  [{"id": "outer", "what": "外径 ⌀120", "type": "CIRCLE", "layer": "OUTLINE", "radius": 60, "centers": [[cx, cy]]},
   {"id": "bore", "what": "穴 ⌀40", "type": "CIRCLE", "layer": "OUTLINE", "radius": 20, "centers": [[cx, cy]]},
   {"id": "pcd", "what": "ピッチ円 ⌀90", "type": "CIRCLE", "layer": "CENTER", "radius": 45, "centers": [[cx, cy]]},
   {"id": "holes", "what": "⌀11 の穴 6 個を 60° おきに", "type": "CIRCLE", "layer": "OUTLINE", "radius": 5.5, "count": 6, "centers": [P(*h) for h in holes]},
   {"id": "callout", "what": "6×⌀11キリ", "type": "DIMENSION", "layer": "THIN", "text_contains": "6×", "measures": 11},
   {"id": "angle", "what": "角度寸法 60°", "type": "DIMENSION", "layer": "THIN", "measures": 60},
   {"id": "dim-120", "what": "⌀120", "type": "DIMENSION", "layer": "THIN", "measures": 120},
   {"id": "dim-h7", "what": "⌀40H7", "type": "DIMENSION", "layer": "THIN", "measures": 40, "text_contains": "H7"},
   {"id": "dim-90", "what": "⌀90", "type": "DIMENSION", "layer": "THIN", "measures": 90},
   seg("center-h", "横の中心線", (cx - 63, cy), (cx + 63, cy), "CENTER"),
   seg("center-v", "縦の中心線", (cx, cy - 63), (cx, cy + 63), "CENTER"),
   NOWARN] + title("フランジ", "E-041"))

# --- 42 bushing in a half section: half dimensions and chamfers ------------------
x0, x1 = -150.0, -70.0
upper = [(x0, 15), (x0, 24), (x0 + 1, 25), (x1 - 1, 25), (x1, 24), (x1, 15)]
lower = [(x0, 0), (x0, -24), (x0 + 1, -25), (x1 - 1, -25), (x1, -24), (x1, 0)]
task("42-bushing-half-section", """
ブシュ（外径 ⌀50、内径 ⌀30、長さ 80）を、軸線を水平にした半断面図で JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 軸線は y = 0、品物は x = -150 から -70。軸線より上を断面、下を外形図とする。
- 外周の両端の角は C1 の面取り。
- 上半分: 切り口（内径から外径までの肉の部分、面取りを含む）の外形を `OUTLINE` の閉じたポリラインで描き、ハッチングする。穴の奥に見える両端の線（軸線から内径まで）も `OUTLINE` で描く。
- 下半分: 外形を `OUTLINE` で描き、面取りでできる稜線（x = -149 と -71、外周から軸線まで）も描く。かくれ線は描かない。
- 軸線を、品物から 3 mm はみ出させて `CENTER` に描く。
- ビューを 1 つ宣言する（半断面の断面図、範囲は [-170, -45] から [-40, 45]）。
- 寸法（画層 `THIN`）: 外径 ⌀50 と内径 ⌀30 は、軸線から断面側だけに寸法線を引く片側寸法（値は直径）で、外径は x = -55、内径は x = -165 に寸法線を置く。長さ 80 は外形図の側に置く。
- 面取りは 2 か所まとめて「2×C1」と、右上の面取りから引出線で記入する。
- 寸法はすべて図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「ブシュ」、図番「E-042」、材質「CAC406」。
- コマンド名は `BUSH42`。
""", {
  "specVersion": 1, "command": "BUSH42",
  "sheet": {"size": "A3", "scale": "1:1", "title": {"name": "ブシュ", "number": "E-042", "material": "CAC406"}},
  "views": [{"name": "half", "kind": "section", "box": [[-170, -45], [-40, 45]], "section": {"type": "half"}}],
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "closed": True, "vertices": [list(p) for p in upper]},
    {"type": "hatch", "layer": "THIN", "boundaries": [[list(p) for p in upper]]},
    {"type": "line", "layer": "OUTLINE", "from": [x0, 0], "to": [x0, 15]},
    {"type": "line", "layer": "OUTLINE", "from": [x1, 0], "to": [x1, 15]},
    {"type": "polyline", "layer": "OUTLINE", "vertices": [list(p) for p in lower]},
    {"type": "line", "layer": "OUTLINE", "from": [x0 + 1, -24], "to": [x0 + 1, 0]},
    {"type": "line", "layer": "OUTLINE", "from": [x1 - 1, -24], "to": [x1 - 1, 0]},
    {"type": "line", "layer": "CENTER", "from": [x0 - 3, 0], "to": [x1 + 3, 0]},
    {"type": "dim-linear", "layer": "THIN", "from": [x1 - 1, 0], "to": [x1 - 1, 25], "at": [-55, 0],
     "direction": "vertical", "half": True, "text": "%%c<>"},
    {"type": "dim-linear", "layer": "THIN", "from": [x0, 0], "to": [x0, 15], "at": [-165, 0],
     "direction": "vertical", "half": True, "text": "%%c<>"},
    {"type": "dim-linear", "layer": "THIN", "from": [x0, -24], "to": [x1, -24], "at": [x0, -38], "direction": "horizontal"},
    {"type": "chamfer", "corner": [x1, 25], "edges": [[x0, 25], [x1, 15]], "size": 1, "draw": False,
     "callout": {"at": [-55, 38], "count": 2}}]},
  [{"id": "cut-face", "what": "切り口の外形（面取りを含む）", "type": "LWPOLYLINE", "layer": "OUTLINE", "closed": True, "vertices": [list(p) for p in upper]},
   {"id": "hatch", "what": "切り口のハッチング", "type": "HATCH", "layer": "THIN", "name": "ANSI31"},
   seg("bore-end-left", "穴の奥の左端の線", (x0, 0), (x0, 15), "OUTLINE"),
   seg("bore-end-right", "穴の奥の右端の線", (x1, 0), (x1, 15), "OUTLINE"),
   seg("chamfer-lower", "外形図の面取りの稜線", (x0 + 1, -24), (x0 + 1, 0), "OUTLINE"),
   seg("chamfer-edge", "外形図の面取り", (x1 - 1, -25), (x1, -24), "OUTLINE"),
   {"id": "no-hidden", "what": "かくれ線を描かない", "type": "LINE|LWPOLYLINE", "layer": "HIDDEN", "count": 0},
   {"id": "dia-50", "what": "外径 ⌀50（片側寸法）", "type": "DIMENSION", "layer": "THIN", "measures": 50, "text_contains": "%%c"},
   {"id": "dia-30", "what": "内径 ⌀30（片側寸法）", "type": "DIMENSION", "layer": "THIN", "measures": 30, "text_contains": "%%c"},
   {"id": "len-80", "what": "長さ 80", "type": "DIMENSION", "layer": "THIN", "measures": 80},
   {"id": "chamfer-note", "what": "2×C1", "type": "TEXT|MTEXT", "text_contains": "2×C1"},
   seg("axis", "軸線", (x0 - 3, 0), (x1 + 3, 0), "CENTER"),
   NOWARN] + title("ブシュ", "E-042"))

# --- 43 plate with baseline and chain dimensions --------------------------------
hx = [-160, -130, -80, -40]
task("43-plate-baseline-chain", """
4 個の穴がある板（160 × 80、厚さは描かない）の正面図を、JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 板の外形は (-180, -60) から (-20, 20) の長方形（`OUTLINE` の閉じたポリライン）。
- ⌀10 のキリ穴を、y = -20 の線上の x = -160、-130、-80、-40 に置く（中心線つき）。-160 の穴に 4 個分の穴の指示を記入する。
- 穴の横の位置を、板の左下の角を基準にした並列寸法で、板の下に記入する。最も短い寸法線を y = -70 に置き、外側へ JIS の寸法スタイルの間隔（用紙上 7 mm）で重ねる。
- 穴どうしの間隔を、板の上に直列寸法で記入する（寸法線は y = 30）。
- 板の高さ 80 を右側（寸法線 x = -5）に、穴の高さの位置 40 を左側（寸法線 x = -195）に記入する。
- 寸法（画層 `THIN`）はすべて図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「穴あき板」、図番「E-043」、材質「SS400」。
- コマンド名は `PLATE43`。
""", {
  "specVersion": 1, "command": "PLATE43",
  "sheet": {"size": "A3", "scale": "1:1", "title": {"name": "穴あき板", "number": "E-043", "material": "SS400"}},
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "closed": True, "vertices": [[-180, -60], [-20, -60], [-20, 20], [-180, 20]]},
    {"type": "hole", "center": [hx[0], -20], "dia": 10, "callout": {"count": 4, "angle": {"deg": 135}}},
    {"type": "hole", "center": [hx[1], -20], "dia": 10},
    {"type": "hole", "center": [hx[2], -20], "dia": 10},
    {"type": "hole", "center": [hx[3], -20], "dia": 10},
    {"type": "dim-baseline", "points": [[-180, -60]] + [[x, -20] for x in hx], "at": [-180, -70], "direction": "horizontal"},
    {"type": "dim-chain", "points": [[x, -20] for x in hx], "at": [-160, 30], "direction": "horizontal"},
    {"type": "dim-linear", "layer": "THIN", "from": [-20, -60], "to": [-20, 20], "at": [-5, -60], "direction": "vertical"},
    {"type": "dim-linear", "layer": "THIN", "from": [-180, -60], "to": [hx[0], -20], "at": [-195, -60], "direction": "vertical"}]},
  [{"id": "outline", "what": "板の外形", "type": "LWPOLYLINE", "layer": "OUTLINE", "closed": True, "vertices": [[-180, -60], [-20, -60], [-20, 20], [-180, 20]]},
   {"id": "holes", "what": "⌀10 の穴 4 個", "type": "CIRCLE", "layer": "OUTLINE", "radius": 5, "count": 4, "centers": [[x, -20] for x in hx]},
   {"id": "callout", "what": "4×⌀10キリ", "type": "DIMENSION", "layer": "THIN", "text_contains": "4×", "measures": 10},
   {"id": "base-20", "what": "並列寸法 20", "type": "DIMENSION", "layer": "THIN", "measures": 20},
   {"id": "base-50", "what": "並列寸法 50", "type": "DIMENSION", "layer": "THIN", "measures": 50, "count": 2},
   {"id": "base-100", "what": "並列寸法 100", "type": "DIMENSION", "layer": "THIN", "measures": 100},
   {"id": "base-140", "what": "並列寸法 140", "type": "DIMENSION", "layer": "THIN", "measures": 140},
   {"id": "chain-30", "what": "直列寸法 30", "type": "DIMENSION", "layer": "THIN", "measures": 30},
   {"id": "chain-40", "what": "直列寸法 40（と高さの位置 40）", "type": "DIMENSION", "layer": "THIN", "measures": 40, "count": 2},
   {"id": "height", "what": "高さ 80", "type": "DIMENSION", "layer": "THIN", "measures": 80},
   {"id": "dims", "what": "寸法は 10 個", "type": "DIMENSION", "count": 10},
   NOWARN] + title("穴あき板", "E-043"))

# --- 44 cutting line A and section A-A ----------------------------------------
# plan view (top): block 100 x 60, a counterbored M8 hole and a drilled 6 hole
# section A-A (front position): thickness 20, the holes cut
yt, yb = -20.0, -40.0
cb, cbd, dr = 7.0, 8.6, 4.5          # M8 counterbore radius, depth, clearance radius
h1, h2 = -120.0, -90.0
regions = [
  [(-170, yb), (h1 - dr, yb), (h1 - dr, yt - cbd), (h1 - cb, yt - cbd), (h1 - cb, yt), (-170, yt)],
  [(h1 + dr, yb), (h2 - 3, yb), (h2 - 3, yt), (h1 + cb, yt), (h1 + cb, yt - cbd), (h1 + dr, yt - cbd)],
  [(h2 + 3, yb), (-70, yb), (-70, yt), (h2 + 3, yt)]]
task("44-block-section-aa", """
ブロック（100 × 60、厚さ 20）の平面図と A-A 断面図を、JIS の A3 図面（横置き、尺度 1:1、第三角法）に描いてください。

- 平面図: 外形 (-170, 40) から (-70, 100) の長方形（`OUTLINE`）。中心 (-120, 70) に M8 の六角穴付きボルト用のザグリ穴（ボルト穴 ⌀9、ザグリは JIS の表の寸法）、中心 (-90, 70) に ⌀6 のキリ穴（どちらも貫通、中心線つき）。それぞれに穴の指示を記入する。
- 平面図に、y = 70 を通る切断線を x = -180 から -60 まで引く。記号は A、手前（下）から見るので矢印は上向き。
- A-A 断面図: 平面図の真下に、上面 y = -20、下面 y = -40 で描く。穴の位置で外形の線を切り、穴の壁（ザグリと段を含む）を `OUTLINE` で描く。切り口を 3 つの領域に分けてハッチングする。断面図の上（(-120, -12)）に「A-A」と書く。
- ビューを 2 つ宣言する: 断面図（範囲 [-185, -50] から [-55, -5]、全断面）と、それから投影した平面図（範囲 [-185, 30] から [-55, 110]）。
- 寸法（画層 `THIN`）: 断面図の左に厚さ 20（寸法線 x = -180）。
- 寸法は図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「ブロック」、図番「E-044」、材質「S50C」。
- コマンド名は `BLOCK44`。
""", {
  "specVersion": 1, "command": "BLOCK44",
  "sheet": {"size": "A3", "scale": "1:1", "projection": "third", "title": {"name": "ブロック", "number": "E-044", "material": "S50C"}},
  "views": [{"name": "A", "kind": "section", "box": [[-185, -50], [-55, -5]], "section": {"type": "full"}},
            {"name": "top", "kind": "top", "box": [[-185, 30], [-55, 110]], "projectedFrom": "A"}],
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "closed": True, "vertices": [[-170, 40], [-70, 40], [-70, 100], [-170, 100]]},
    {"type": "hole", "center": [h1, 70], "bolt": "M8", "counterbore": {}, "callout": {"angle": {"deg": 45}}},
    {"type": "hole", "center": [h2, 70], "dia": 6, "callout": {"angle": {"deg": 60}}},
    {"type": "section-line", "points": [[-180, 70], [-60, 70]], "letter": "A", "view": {"deg": 90}, "label": [-120, -12]},
    {"type": "line", "layer": "OUTLINE", "from": [-170, yb], "to": [-170, yt]},
    {"type": "line", "layer": "OUTLINE", "from": [-70, yb], "to": [-70, yt]},
    {"type": "line", "layer": "OUTLINE", "from": [-170, yb], "to": [h1 - dr, yb]},
    {"type": "line", "layer": "OUTLINE", "from": [h1 + dr, yb], "to": [h2 - 3, yb]},
    {"type": "line", "layer": "OUTLINE", "from": [h2 + 3, yb], "to": [-70, yb]},
    {"type": "line", "layer": "OUTLINE", "from": [-170, yt], "to": [h1 - cb, yt]},
    {"type": "line", "layer": "OUTLINE", "from": [h1 + cb, yt], "to": [h2 - 3, yt]},
    {"type": "line", "layer": "OUTLINE", "from": [h2 + 3, yt], "to": [-70, yt]},
    {"type": "hole-side", "from": [h1, yt], "dir": {"deg": -90}, "bolt": "M8", "counterbore": {}, "depth": 20, "through": True, "section": True},
    {"type": "hole-side", "from": [h2, yt], "dir": {"deg": -90}, "dia": 6, "depth": 20, "through": True, "section": True},
    {"type": "hatch", "layer": "THIN", "boundaries": [[list(p) for p in regions[0]]]},
    {"type": "hatch", "layer": "THIN", "boundaries": [[list(p) for p in regions[1]]]},
    {"type": "hatch", "layer": "THIN", "boundaries": [[list(p) for p in regions[2]]]},
    {"type": "dim-linear", "layer": "THIN", "from": [-170, yb], "to": [-170, yt], "at": [-180, yb], "direction": "vertical"}]},
  [{"id": "plan", "what": "平面図の外形", "type": "LWPOLYLINE", "layer": "OUTLINE", "closed": True, "vertices": [[-170, 40], [-70, 40], [-70, 100], [-170, 100]]},
   {"id": "cbore-plan", "what": "平面図のザグリ ⌀14 と穴 ⌀9", "type": "CIRCLE", "layer": "OUTLINE", "centers": [[h1, 70], [h1, 70]]},
   {"id": "cbore-note", "what": "ザグリ穴の指示", "type": "DIMENSION", "layer": "THIN", "text_contains": "深ザグリ深さ8.6"},
   {"id": "cut-line", "what": "切断線（細い一点鎖線）", "type": "LINE|LWPOLYLINE", "layer": "CENTER", "segment": [[-180, 70], [-60, 70]]},
   seg("cut-end-left", "切断線の左端の太い線", (-180, 70), (-175, 70), "OUTLINE"),
   seg("cut-end-right", "切断線の右端の太い線", (-65, 70), (-60, 70), "OUTLINE"),
   {"id": "arrows", "what": "見る向きの矢印 2 本", "type": "HATCH", "name": "SOLID", "count": 2},
   {"id": "name", "what": "断面図の名前 A-A", "type": "TEXT|MTEXT", "text_contains": "A-A"},
   seg("cbore-wall", "ザグリの壁", (h1 - cb, yt), (h1 - cb, yt - cbd), "OUTLINE"),
   seg("cbore-step", "ザグリの段", (h1 - cb, yt - cbd), (h1 - dr, yt - cbd), "OUTLINE"),
   seg("bolt-wall", "ボルト穴の壁", (h1 + dr, yt - cbd), (h1 + dr, yb), "OUTLINE"),
   seg("drill-wall", "⌀6 の穴の壁", (h2 + 3, yt), (h2 + 3, yb), "OUTLINE"),
   {"id": "hatches", "what": "切り口のハッチング 3 か所", "type": "HATCH", "layer": "THIN", "name": "ANSI31", "count": 3},
   {"id": "thickness", "what": "厚さ 20", "type": "DIMENSION", "layer": "THIN", "measures": 20},
   NOWARN] + title("ブロック", "E-044"))

# --- 45 groove detail view at 5:1 --------------------------------------------------
gx0, gx1, gy = -81.6, -80.0, 54.3
outline45 = [(-170, 25), (gx0, 25), (gx0, 25.7), (gx1, 25.7), (gx1, 25), (-50, 25), (-50, 55),
             (gx1, 55), (gx1, gy), (gx0, gy), (gx0, 55), (-170, 55)]
dc = (-80.8, 55.0)
def D(x, y): return P((x - dc[0]) * 5 + 50, (y - 54.65) * 5 + 70)
detail45 = [D(-86, 55), D(gx0, 55), D(gx0, gy), D(gx1, gy), D(gx1, 55), D(-75.6, 55)]
task("45-groove-detail-5to1", """
止め輪溝のある軸（⌀30、長さ 120）の側面図と、溝の部分拡大図（5:1）を、JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 軸線は y = 40、軸は x = -170 から -50。外形を `OUTLINE` の閉じたポリラインで描く（溝を含む）。
- 溝は x = -81.6 から -80（幅 1.6）、溝の底の直径 ⌀28.6。溝の両側の面の線を、溝の底から底まで（上下の溝をつなぐ縦の線）`OUTLINE` で描く。
- 軸線を、軸から 3 mm はみ出させて `CENTER` に描く。
- 上側の溝のまわりを、中心 (-80.8, 55)、半径 5 の細い円と文字 B で部分拡大図の範囲として示す。
- 部分拡大図: 範囲 (-80.8, 54.65) を (50, 70) に移して 5 倍にし、x = -86 から -75.6 までの上側の外形（溝を含む）を `OUTLINE` のポリラインで描く。図の上に「B (5:1)」と書く。
- ビューを 2 つ宣言する: 軸の正面図（範囲 [-190, 10] から [-40, 80]）と、部分拡大図（範囲 [0, 50] から [100, 100]、尺度 5:1、正面図の中心 (-80.8, 55)、半径 5 の範囲を拡大）。
- 寸法（画層 `THIN`）: 正面図に軸径 ⌀30（寸法線 x = -185）、溝の底の径 ⌀28.6（寸法線 x = -60）、左端から溝までの 88.4（寸法線 y = 70）。部分拡大図に溝の幅 1.6（寸法線 y = 85）と深さ 0.7（寸法線 x = 65）。拡大図の寸法も実寸の値を示すこと（文字の上書きで数字を書かない）。
- 寸法はすべて図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「軸」、図番「E-045」、材質「S45C」。
- コマンド名は `GROOVE45`。
""", {
  "specVersion": 1, "command": "GROOVE45",
  "sheet": {"size": "A3", "scale": "1:1", "title": {"name": "軸", "number": "E-045", "material": "S45C"}},
  "views": [{"name": "front", "kind": "front", "box": [[-190, 10], [-40, 80]]},
            {"name": "B", "kind": "detail", "box": [[0, 50], [100, 100]], "scale": "5:1",
             "detail": {"of": "front", "center": list(dc), "radius": 5, "letter": "B"}}],
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "closed": True, "vertices": [list(p) for p in outline45]},
    {"type": "line", "layer": "OUTLINE", "from": [gx0, 25.7], "to": [gx0, gy]},
    {"type": "line", "layer": "OUTLINE", "from": [gx1, 25.7], "to": [gx1, gy]},
    {"type": "line", "layer": "CENTER", "from": [-173, 40], "to": [-47, 40]},
    {"type": "polyline", "layer": "OUTLINE", "vertices": detail45},
    {"type": "dim-linear", "layer": "THIN", "from": [-170, 25], "to": [-170, 55], "at": [-185, 25], "direction": "vertical", "text": "%%c<>"},
    {"type": "dim-linear", "layer": "THIN", "from": [gx1, 25.7], "to": [gx1, gy], "at": [-60, 25.7], "direction": "vertical", "text": "%%c<>"},
    {"type": "dim-linear", "layer": "THIN", "from": [-170, 55], "to": [gx0, 55], "at": [-170, 70], "direction": "horizontal"},
    {"type": "dim-linear", "layer": "THIN", "from": detail45[1], "to": detail45[4], "at": [50, 85], "direction": "horizontal"},
    {"type": "dim-linear", "layer": "THIN", "from": detail45[3], "to": detail45[4], "at": [65, 70], "direction": "vertical"}]},
  [{"id": "outline", "what": "軸の外形（溝を含む）", "type": "LWPOLYLINE", "layer": "OUTLINE", "closed": True, "vertices": [list(p) for p in outline45]},
   seg("groove-side", "溝の側面の線", (gx0, 25.7), (gx0, gy), "OUTLINE"),
   {"id": "mark", "what": "拡大範囲の細い円 R5", "type": "CIRCLE", "layer": "THIN", "radius": 5, "centers": [list(dc)]},
   {"id": "label", "what": "拡大図の名前 B (5:1)", "type": "TEXT|MTEXT", "text_contains": "(5:1)"},
   {"id": "detail", "what": "拡大図の外形", "type": "LWPOLYLINE", "layer": "OUTLINE", "vertices": detail45},
   {"id": "width", "what": "溝の幅 1.6（実寸で）", "type": "DIMENSION", "layer": "THIN", "measures": 1.6},
   {"id": "depth", "what": "溝の深さ 0.7（実寸で）", "type": "DIMENSION", "layer": "THIN", "measures": 0.7},
   {"id": "dia-30", "what": "⌀30", "type": "DIMENSION", "layer": "THIN", "measures": 30},
   {"id": "dia-28.6", "what": "⌀28.6", "type": "DIMENSION", "layer": "THIN", "measures": 28.6},
   {"id": "pos", "what": "溝の位置 88.4", "type": "DIMENSION", "layer": "THIN", "measures": 88.4},
   seg("axis", "軸線", (-173, 40), (-47, 40), "CENTER"),
   NOWARN] + title("軸", "E-045"))

# --- 46 tapped blind holes in a section --------------------------------------------
t46 = {"minor": 8.376 / 2, "major": 5.0, "pitch": 1.5}
xs46 = [-140.0, -80.0]
drill46 = 15 + 3 * 1.5
tip = lambda r: r * math.tan(math.radians(30))
def tapped(x):
    r1 = t46["minor"]
    return [(x + r1, 20), (x + r1, 20 - drill46), (x, 20 - drill46 - tip(r1)), (x - r1, 20 - drill46), (x - r1, 20)]
def drilled(x, r, depth):
    return [(x + r, 20), (x + r, 20 - depth), (x, 20 - depth - tip(r)), (x - r, 20 - depth), (x - r, 20)]
holes46 = sorted([tapped(xs46[0]), tapped(xs46[1]), drilled(-110, 4, 20)], key=lambda h: -h[0][0])
loop = [(-170, -20), (-50, -20), (-50, 20)]
for h in holes46: loop += h
loop += [(-170, 20)]
task("46-tapped-blind-section", """
めねじと止まり穴のあるブロック（120 × 40）の断面図を、JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 断面の外形は (-170, -20) から (-50, 20)。穴はすべて上面 y = 20 から下向き。
- x = -140 と -80 に M10 のめねじ（ねじ深さ 15、下穴は深さ 19.5、先端 120°）。断面なので、下穴（谷の径）を太線、山の径を細線、ねじの終わりを太線で描く。
- x = -110 に ⌀8 の止まり穴（深さ 20、先端 120°）。
- 各穴の軸線を `CENTER` で、穴から 3 mm はみ出させて描く。
- 上面の外形の線は、穴の所（下穴の径の幅）で切る。
- 切り口を 1 つのハッチングにする。境界は外形と穴の下穴の形をたどる 1 つの閉じた輪郭。
- めねじの指示「2×M10深さ15」を、右のめねじの上面の点 (-75, 20) から引出線で (-55, 35) に向けて記入する。
- ビューを 1 つ宣言する（全断面の断面図、範囲 [-180, -30] から [-40, 45]）。かくれ線は描かない。
- 寸法（画層 `THIN`）: ⌀8 の穴の深さ 20 を、穴の右の壁で（寸法線 x = -98）。
- 寸法は図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「ブロック」、図番「E-046」、材質「S45C」。
- コマンド名は `TAP46`。
""", {
  "specVersion": 1, "command": "TAP46",
  "sheet": {"size": "A3", "scale": "1:1", "title": {"name": "ブロック", "number": "E-046", "material": "S45C"}},
  "views": [{"name": "A", "kind": "section", "box": [[-180, -30], [-40, 45]], "section": {"type": "full"}}],
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "vertices": [[-170, 20], [-170, -20], [-50, -20], [-50, 20]]},
    {"type": "line", "layer": "OUTLINE", "from": [-170, 20], "to": [-140 - t46["minor"], 20]},
    {"type": "line", "layer": "OUTLINE", "from": [-140 + t46["minor"], 20], "to": [-114, 20]},
    {"type": "line", "layer": "OUTLINE", "from": [-106, 20], "to": [-80 - t46["minor"], 20]},
    {"type": "line", "layer": "OUTLINE", "from": [-80 + t46["minor"], 20], "to": [-50, 20]},
    {"type": "hole-side", "from": [xs46[0], 20], "dir": {"deg": -90}, "thread": "M10", "depth": 15, "section": True},
    {"type": "hole-side", "from": [xs46[1], 20], "dir": {"deg": -90}, "thread": "M10", "depth": 15, "section": True},
    {"type": "hole-side", "from": [-110, 20], "dir": {"deg": -90}, "dia": 8, "depth": 20, "section": True},
    {"type": "hatch", "layer": "THIN", "boundaries": [[P(*p) for p in loop]]},
    {"type": "leader", "points": [[-75, 20], [-62, 35], [-55, 35]], "text": "2×M10深さ15"},
    {"type": "dim-linear", "layer": "THIN", "from": [-106, 20], "to": [-106, 0], "at": [-98, 20], "direction": "vertical"}]},
  [seg("drill-left", "左のめねじの下穴（太線）", (-140 - t46["minor"], 20), (-140 - t46["minor"], 20 - drill46), "OUTLINE"),
   seg("point-left", "下穴の先端 120°", (-140 - t46["minor"], 20 - drill46), (-140, 20 - drill46 - tip(t46["minor"])), "OUTLINE"),
   seg("major-left", "左のめねじの山の径（細線）", (-145, 20), (-145, 5), "THIN"),
   seg("thread-end", "ねじの終わり（太線）", (-85, 5), (-75, 5), "OUTLINE"),
   seg("drill-8", "⌀8 の穴の壁", (-106, 20), (-106, 0), "OUTLINE"),
   seg("point-8", "⌀8 の穴の先端", (-106, 0), (-110, -tip(4)), "OUTLINE"),
   seg("axis-8", "⌀8 の穴の軸線", (-110, 23), (-110, -tip(4) - 3), "CENTER"),
   {"id": "hatch", "what": "切り口のハッチング 1 つ", "type": "HATCH", "layer": "THIN", "name": "ANSI31", "count": 1},
   {"id": "note", "what": "2×M10深さ15", "type": "TEXT|MTEXT", "text_contains": "2×M10深さ15"},
   {"id": "depth", "what": "深さ 20", "type": "DIMENSION", "layer": "THIN", "measures": 20},
   {"id": "no-hidden", "what": "かくれ線を描かない", "type": "LINE|LWPOLYLINE", "layer": "HIDDEN", "count": 0},
   NOWARN] + title("ブロック", "E-046"))

# --- 47 lever: two bosses joined by tangents --------------------------------------
c1, r1, c2, r2 = (-60.0, 0.0), 20.0, (40.0, 0.0), 12.0
cos_p = (r1 - r2) / 100.0
sin_p = math.sqrt(1 - cos_p ** 2)
tb = [(c1[0] + r1 * cos_p, -r1 * sin_p), (c2[0] + r2 * cos_p, -r2 * sin_p)]
tt = [(c1[0] + r1 * cos_p, r1 * sin_p), (c2[0] + r2 * cos_p, r2 * sin_p)]
task("47-lever-outline", """
レバー（ボス 2 つを接線でつないだ板）の正面図を、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 大きいボス: 中心 (-60, 0)、外形 R20、穴 ⌀20。小さいボス: 中心 (40, 0)、外形 R12、穴 ⌀10。
- 外形は、2 つのボスの外側の円弧と、両方に接する上下 2 本の直線（`OUTLINE`）。接点は自分で求めること。
- 各ボスの縦横の中心線と、2 つの中心を結ぶ中心線を `CENTER` で描く（外形から 3 mm はみ出させる）。
- 寸法（画層 `THIN`）: 中心距離 100（寸法線 y = 30）、R20 と R12（半径寸法）、穴 ⌀20 にはめあい H7、⌀10 にはめあい H8。
- 寸法はすべて図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「レバー」、図番「E-047」、材質「SS400」。
- コマンド名は `LEVER47`。
""", {
  "specVersion": 1, "command": "LEVER47",
  "sheet": {"size": "A4", "scale": "1:1", "title": {"name": "レバー", "number": "E-047", "material": "SS400"}},
  "entities": [
    {"type": "outline", "circles": [{"center": list(c1), "radius": r1}, {"center": list(c2), "radius": r2}]},
    {"type": "circle", "layer": "OUTLINE", "center": list(c1), "radius": 10},
    {"type": "circle", "layer": "OUTLINE", "center": list(c2), "radius": 5},
    {"type": "line", "layer": "CENTER", "from": [-83, 0], "to": [55, 0]},
    {"type": "line", "layer": "CENTER", "from": [-60, -23], "to": [-60, 23]},
    {"type": "line", "layer": "CENTER", "from": [40, -15], "to": [40, 15]},
    {"type": "dim-linear", "layer": "THIN", "from": list(c1), "to": list(c2), "at": [-60, 30], "direction": "horizontal"},
    {"type": "dim-radius", "layer": "THIN", "center": list(c1), "radius": r1, "angle": {"deg": 135}},
    {"type": "dim-radius", "layer": "THIN", "center": list(c2), "radius": r2, "angle": {"deg": 45}},
    {"type": "dim-diameter", "layer": "THIN", "center": list(c1), "radius": 10, "angle": {"deg": 225}, "tolerance": {"fit": "H7"}},
    {"type": "dim-diameter", "layer": "THIN", "center": list(c2), "radius": 5, "angle": {"deg": 315}, "tolerance": {"fit": "H8"}}]},
  [seg("tangent-bottom", "下の接線（接点は計算）", tb[0], tb[1], "OUTLINE"),
   seg("tangent-top", "上の接線（接点は計算）", tt[0], tt[1], "OUTLINE"),
   {"id": "boss-1", "what": "大きいボスの円弧 R20", "type": "ARC", "layer": "OUTLINE", "radius": 20, "centers": [list(c1)]},
   {"id": "boss-2", "what": "小さいボスの円弧 R12", "type": "ARC", "layer": "OUTLINE", "radius": 12, "centers": [list(c2)]},
   {"id": "bores", "what": "穴 ⌀20 と ⌀10", "type": "CIRCLE", "layer": "OUTLINE", "count": 2, "centers": [list(c1), list(c2)]},
   {"id": "pitch", "what": "中心距離 100", "type": "DIMENSION", "layer": "THIN", "measures": 100},
   {"id": "r20", "what": "R20（と ⌀20H7 で 2 つ）", "type": "DIMENSION", "layer": "THIN", "measures": 20, "count": 2},
   {"id": "r12", "what": "R12", "type": "DIMENSION", "layer": "THIN", "measures": 12},
   {"id": "h7", "what": "⌀20H7", "type": "DIMENSION", "layer": "THIN", "text_contains": "H7"},
   {"id": "h8", "what": "⌀10H8", "type": "DIMENSION", "layer": "THIN", "text_contains": "H8"},
   seg("axis", "中心を結ぶ中心線", (-83, 0), (55, 0), "CENTER"),
   NOWARN] + title("レバー", "E-047"))

# --- 48 notes, general tolerance, simplified surface texture, special line -------
task("48-pin-sheet-notes", """
焼入れしたピン（⌀20、長さ 100）の側面図を、JIS の A3 図面（横置き、尺度 1:1、第一角法）に描いてください。

- 軸線は y = 20、ピンは x = -150 から -50。外形を `OUTLINE` の閉じたポリラインで描き、軸線を 3 mm はみ出させて `CENTER` に描く。
- x = -120 から -70 を高周波焼入れの範囲とし、外形の上の辺から 1 だけ離した y = 31 に特殊指定線（太い一点鎖線）を引く。特殊指定線には JIS の線の太さと線種の画層を使う。範囲の長さ 50 を、その線の端どうしで寸法記入する（寸法線 y = 40）。
- ピンの直径 ⌀20（寸法線 x = -160）と長さ 100（寸法線 y = 0）を記入する（画層 `THIN`、図形に結び付け、検証の警告が出ないようにする）。
- 表題欄の投影法を第一角法とし、投影法の記号を描く。
- 普通公差を JIS B 0405 の m 級で指示する。
- 表面性状を簡略指示する: 大部分は Ra 6.3（除去加工）、図中には Ra 0.8 もある。
- 注記: 「1. 高周波焼入れ HRC 55 以上」「2. 指示なき角は C0.5」。
- 改訂欄に A「2026-12-28」「初版」を記入する。
- 表題欄: 図名「ピン」、図番「E-048」、材質「S45C」。
- コマンド名は `PIN48`。
""", {
  "specVersion": 1, "command": "PIN48",
  "sheet": {"size": "A3", "scale": "1:1", "projection": "first",
            "title": {"name": "ピン", "number": "E-048", "material": "S45C"},
            "generalTolerance": {"linear": "m"},
            "surface": {"value": "Ra 6.3", "except": ["Ra 0.8"]},
            "notes": ["高周波焼入れ HRC 55 以上", "指示なき角は C0.5"],
            "revisions": [{"mark": "A", "date": "2026-12-28", "note": "初版"}]},
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "closed": True, "vertices": [[-150, 10], [-50, 10], [-50, 30], [-150, 30]]},
    {"type": "line", "layer": "CENTER", "from": [-153, 20], "to": [-47, 20]},
    {"type": "line", "layer": "SPECIAL", "from": [-120, 31], "to": [-70, 31]},
    {"type": "dim-linear", "layer": "THIN", "from": [-120, 31], "to": [-70, 31], "at": [-120, 40], "direction": "horizontal"},
    {"type": "dim-linear", "layer": "THIN", "from": [-150, 10], "to": [-150, 30], "at": [-160, 10], "direction": "vertical", "text": "%%c<>"},
    {"type": "dim-linear", "layer": "THIN", "from": [-150, 10], "to": [-50, 10], "at": [-150, 0], "direction": "horizontal"}]},
  [{"id": "special-layer", "what": "特殊指定線の画層（太い一点鎖線）", "type": "LAYER", "linetype_note": "JIS_CENTER", "lineweight": 50, "name": "SPECIAL"},
   {"id": "special-line", "what": "焼入れ範囲の特殊指定線", "type": "LINE|LWPOLYLINE", "lineweight": 50, "segment": [[-120, 31], [-70, 31]]},
   {"id": "zone", "what": "焼入れ範囲 50", "type": "DIMENSION", "layer": "THIN", "measures": 50},
   {"id": "dia", "what": "⌀20", "type": "DIMENSION", "layer": "THIN", "measures": 20},
   {"id": "len", "what": "長さ 100", "type": "DIMENSION", "layer": "THIN", "measures": 100},
   {"id": "projection", "what": "投影法 第一角法", "type": "TEXT", "text_contains": "第一角法"},
   {"id": "projection-symbol", "what": "投影法の記号の円 2 つ", "type": "CIRCLE", "layer": "TITLE", "count": 2},
   {"id": "general", "what": "普通公差 JIS B 0405-m", "type": "TEXT|MTEXT", "text_contains": "JIS B 0405-m"},
   {"id": "surface-main", "what": "簡略指示 Ra 6.3", "type": "TEXT|MTEXT", "text_contains": "Ra 6.3"},
   {"id": "surface-other", "what": "かっこ内の Ra 0.8", "type": "TEXT|MTEXT", "text_contains": "Ra 0.8"},
   {"id": "note-1", "what": "注記 1", "type": "TEXT|MTEXT", "text_contains": "高周波焼入れ HRC 55 以上"},
   {"id": "note-2", "what": "注記 2", "type": "TEXT|MTEXT", "text_contains": "指示なき角は C0.5"},
   {"id": "revision", "what": "改訂 A 初版", "type": "TEXT|MTEXT", "text_contains": "初版"},
   NOWARN] + title("ピン", "E-048"))
del TASKS[-1][3][0]["linetype_note"]

# --- 49 shaft with a keyseat (side and plan), broken, and a slot plate -----------
task("49-shaft-keyseat-break", """
キー溝のある長い軸（⌀25、長さ 300）と、長穴のある板を、JIS の A3 図面（横置き、尺度 1:1、第三角法）に描いてください。

- 軸の正面図: 軸線 y = 60。左の部分を x = -170 から -130、右の部分を -90 から -50 に描き、中間を破断線（フリーハンド、x = -130 と -90、外形の上から下まで）で省略する。外形は `OUTLINE` の線で描く。
- 右の部分の上側に、x = -85 から -60 の平行キー用のキー溝（JIS B 1301、軸径から大きさを選ぶ）を側面から見て描く。外形の上の線はキー溝の所で切る。
- 平面図: 正面図の真上、軸線 y = 120 に同じ軸を描き（外形は y = 107.5 と 132.5、両端は x = -170 と -50、破断は正面図と同じ）、キー溝を上から見た形（端は半円）で描く。
- ビューを 2 つ宣言する: 正面図（範囲 [-180, 40] から [-40, 85]）と、それから投影した平面図（範囲 [-180, 95] から [-40, 145]）。
- 軸の全長 300 を正面図の下に記入する（寸法線 y = 30、両端の点を測り、値は文字で 300）。
- 長穴のある板: 外形 (0, -60) から (80, -10)（`OUTLINE`）、中心 (40, -35)、中心間 30、幅 10 の長穴（中心線つき）。
- 表題欄: 図名「軸と板」、図番「E-049」、材質「S45C」。
- コマンド名は `SHAFT49`。
""", {
  "specVersion": 1, "command": "SHAFT49",
  "sheet": {"size": "A3", "scale": "1:1", "projection": "third", "title": {"name": "軸と板", "number": "E-049", "material": "S45C"}},
  "views": [{"name": "front", "kind": "front", "box": [[-180, 40], [-40, 85]]},
            {"name": "top", "kind": "top", "box": [[-180, 95], [-40, 145]], "projectedFrom": "front"}],
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "vertices": [[-130, 72.5], [-170, 72.5], [-170, 47.5], [-130, 47.5]]},
    {"type": "polyline", "layer": "OUTLINE", "vertices": [[-85, 72.5], [-90, 72.5]]},
    {"type": "polyline", "layer": "OUTLINE", "vertices": [[-90, 47.5], [-50, 47.5], [-50, 72.5], [-60, 72.5]]},
    {"type": "break-line", "from": [-130, 47.5], "to": [-130, 72.5]},
    {"type": "break-line", "from": [-90, 47.5], "to": [-90, 72.5]},
    {"type": "keyseat-side", "from": [-85, 60], "to": [-60, 60], "dia": 25, "view": "side", "toward": {"deg": 90}},
    {"type": "line", "layer": "CENTER", "from": [-173, 60], "to": [-47, 60]},
    {"type": "polyline", "layer": "OUTLINE", "vertices": [[-130, 132.5], [-170, 132.5], [-170, 107.5], [-130, 107.5]]},
    {"type": "polyline", "layer": "OUTLINE", "vertices": [[-90, 107.5], [-50, 107.5], [-50, 132.5], [-90, 132.5]]},
    {"type": "break-line", "from": [-130, 107.5], "to": [-130, 132.5]},
    {"type": "break-line", "from": [-90, 107.5], "to": [-90, 132.5]},
    {"type": "keyseat-side", "from": [-85, 120], "to": [-60, 120], "dia": 25, "view": "plan"},
    {"type": "line", "layer": "CENTER", "from": [-173, 120], "to": [-47, 120]},
    {"type": "dim-linear", "layer": "THIN", "from": [-170, 47.5], "to": [-50, 47.5], "at": [-170, 30], "direction": "horizontal", "text": "300"},
    {"type": "polyline", "layer": "OUTLINE", "closed": True, "vertices": [[0, -60], [80, -60], [80, -10], [0, -10]]},
    {"type": "slot", "center": [40, -35], "length": 30, "width": 10}]},
  [{"id": "breaks", "what": "破断線（細線）4 本", "type": "LWPOLYLINE", "layer": "THIN", "count": 4},
   seg("keyseat-bottom", "キー溝の底（深さ 4）", (-85, 68.5), (-60, 68.5), "OUTLINE"),
   seg("keyseat-end", "キー溝の端", (-85, 68.5), (-85, 72.5), "OUTLINE"),
   seg("plan-side", "平面図のキー溝の側面（幅 8）", (-81, 116), (-64, 116), "OUTLINE"),
   {"id": "plan-ends", "what": "平面図のキー溝の端の半円 R4", "type": "ARC", "layer": "OUTLINE", "radius": 4, "centers": [[-81, 120], [-64, 120]]},
   {"id": "length", "what": "全長 300（文字）", "type": "DIMENSION", "layer": "THIN", "text_contains": "300"},
   seg("slot-side", "長穴の直線部", (25, -40), (55, -40), "OUTLINE"),
   {"id": "slot-ends", "what": "長穴の端 R5", "type": "ARC", "layer": "OUTLINE", "radius": 5, "centers": [[25, -35], [55, -35]]},
   seg("slot-center", "長穴の中心線", (17, -35), (63, -35), "CENTER")] + title("軸と板", "E-049"))

# --- 50 datum targets, a two-row frame, basic and reference dimensions ------------
task("50-plate-datum-targets", """
4 個の穴がある板の正面図を、データムターゲットと複合の位置度で、JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 板の外形は (-180, -40) から (-60, 40) の長方形（`OUTLINE`）。
- ⌀8 のキリ穴を (-160, 0) から 25 おきに右へ 4 個（等間隔の直線の並び、中心線つき）。最初の穴に 4 個分の指示を記入する。
- 板の下の辺の (-160, -40) と (-80, -40) を点のデータムターゲット A1、A2 とし、ターゲットの円をそれぞれ (-170, -60)、(-70, -60) に置く。
- 穴の位置度の公差記入枠を、左端中央を (-40, 20) に置く。上の段は ⌀0.2（データム A）、下の段は ⌀0.05（データム A）。枠から (-152, 4) へ引出線を (-60, 20) と (-140, 20) を経由して引く。
- 穴の間隔 25 を、最初の 2 つの穴の中心の間に理論的に正確な寸法（枠で囲む）として記入する（寸法線 y = 15）。
- 板の幅 120 を参考寸法（かっこ）で記入する（寸法線 y = 55）。
- 下の面の表面性状 Ra 3.2 を、記号を (-100, -55) に置き、(-118, -55) を経由して下の辺の点 (-110, -40) を指す引出線で示す。
- 寸法（画層 `THIN`）は図形に結び付け、検証の警告が出ないようにする。
- 表題欄: 図名「位置決め板」、図番「E-050」、材質「SS400」。
- コマンド名は `DATUM50`。
""", {
  "specVersion": 1, "command": "DATUM50",
  "sheet": {"size": "A3", "scale": "1:1", "title": {"name": "位置決め板", "number": "E-050", "material": "SS400"}},
  "entities": [
    {"type": "polyline", "layer": "OUTLINE", "closed": True, "vertices": [[-180, -40], [-60, -40], [-60, 40], [-180, 40]]},
    {"type": "hole", "center": [-160, 0], "dia": 8, "callout": {"angle": {"deg": 225}},
     "pattern": {"type": "linear", "count": 4, "offset": [25, 0]}},
    {"type": "datum-target", "at": [-160, -40], "label": [-170, -60], "letter": "A1"},
    {"type": "datum-target", "at": [-80, -40], "label": [-70, -60], "letter": "A2"},
    {"type": "gtol", "layer": "THIN", "at": [-40, 20], "symbol": "position", "value": "0.2", "diameter": True,
     "datums": ["A"], "second": {"value": "0.05", "diameter": True, "datums": ["A"]},
     "leader": [[-60, 20], [-140, 20], [-152, 4]]},
    {"type": "dim-linear", "layer": "THIN", "from": [-160, 0], "to": [-135, 0], "at": [-160, 15], "direction": "horizontal", "basic": True},
    {"type": "dim-linear", "layer": "THIN", "from": [-180, 40], "to": [-60, 40], "at": [-180, 55], "direction": "horizontal", "reference": True},
    {"type": "surface", "at": [-100, -55], "value": "Ra 3.2", "leader": [[-118, -55], [-110, -40]]}]},
  [{"id": "holes", "what": "⌀8 の穴 4 個（25 おき）", "type": "CIRCLE", "layer": "OUTLINE", "radius": 4, "count": 4,
    "centers": [[-160, 0], [-135, 0], [-110, 0], [-85, 0]]},
   {"id": "callout", "what": "4×⌀8キリ", "type": "DIMENSION", "layer": "THIN", "text_contains": "4×"},
   {"id": "targets", "what": "データムターゲットの円 2 つ", "type": "CIRCLE", "layer": "THIN", "count": 2, "centers": [[-170, -60], [-70, -60]]},
   {"id": "target-a1", "what": "A1", "type": "TEXT|MTEXT", "text_contains": "A1"},
   {"id": "target-a2", "what": "A2", "type": "TEXT|MTEXT", "text_contains": "A2"},
   {"id": "frame", "what": "2 段の位置度 ⌀0.2 A / ⌀0.05 A", "type": "TOLERANCE", "layer": "THIN",
    "text_contains": "{\\Fgdt;j}%%v{\\Fgdt;n}0.2%%v%%vA^J{\\Fgdt;j}%%v{\\Fgdt;n}0.05%%v%%vA"},
   {"id": "pitch", "what": "穴の間隔 25", "type": "DIMENSION", "layer": "THIN", "measures": 25},
   {"id": "width", "what": "参考寸法 (120)", "type": "DIMENSION", "layer": "THIN", "measures": 120, "text_contains": "(<>)"},
   {"id": "surface", "what": "下の面 Ra 3.2", "type": "TEXT", "layer": "THIN", "text_contains": "Ra 3.2"},
   {"id": "arrows", "what": "引出線の矢印 2 つ（枠と表面性状）", "type": "HATCH", "name": "SOLID", "count": 2},
   NOWARN] + title("位置決め板", "E-050"))

# Checks for the entities the first removal test found unjudged.
EXTRA = {
  "42-bushing-half-section": [seg("chamfer-lower-right", "外形図の右の面取りの稜線", (x1 - 1, -24), (x1 - 1, 0), "OUTLINE")],
  "44-block-section-aa": [
    {"id": "drill-plan", "what": "平面図の ⌀6 の穴", "type": "CIRCLE", "layer": "OUTLINE", "radius": 3, "centers": [[h2, 70]]},
    seg("side-left", "断面図の左端", (-170, yb), (-170, yt), "OUTLINE"),
    seg("side-right", "断面図の右端", (-70, yb), (-70, yt), "OUTLINE"),
    seg("bottom-1", "断面図の下面（左）", (-170, yb), (h1 - dr, yb), "OUTLINE"),
    seg("bottom-2", "断面図の下面（中）", (h1 + dr, yb), (h2 - 3, yb), "OUTLINE"),
    seg("bottom-3", "断面図の下面（右）", (h2 + 3, yb), (-70, yb), "OUTLINE"),
    seg("top-1", "断面図の上面（左）", (-170, yt), (h1 - cb, yt), "OUTLINE"),
    seg("top-2", "断面図の上面（中）", (h1 + cb, yt), (h2 - 3, yt), "OUTLINE"),
    seg("top-3", "断面図の上面（右）", (h2 + 3, yt), (-70, yt), "OUTLINE")],
  "45-groove-detail-5to1": [seg("groove-side-2", "溝の右の側面の線", (gx1, 25.7), (gx1, gy), "OUTLINE")],
  "46-tapped-blind-section": [
    seg("side-left", "左端", (-170, 20), (-170, -20), "OUTLINE"),
    seg("bottom", "下面", (-170, -20), (-50, -20), "OUTLINE"),
    seg("side-right", "右端", (-50, -20), (-50, 20), "OUTLINE"),
    seg("top-1", "上面（左）", (-170, 20), (-140 - t46["minor"], 20), "OUTLINE"),
    seg("top-2", "上面（左のねじと ⌀8 の間）", (-140 + t46["minor"], 20), (-114, 20), "OUTLINE"),
    seg("top-3", "上面（⌀8 と右のねじの間）", (-106, 20), (-80 - t46["minor"], 20), "OUTLINE"),
    seg("top-4", "上面（右）", (-80 + t46["minor"], 20), (-50, 20), "OUTLINE")],
  "47-lever-outline": [seg("center-1", "大きいボスの縦の中心線", (-60, -23), (-60, 23), "CENTER"),
                       seg("center-2", "小さいボスの縦の中心線", (40, -15), (40, 15), "CENTER")],
  "48-pin-sheet-notes": [seg("axis", "軸線", (-153, 20), (-47, 20), "CENTER")],
  "49-shaft-keyseat-break": [
    seg("left-end", "左の部分の左端", (-170, 72.5), (-170, 47.5), "OUTLINE"),
    seg("left-top", "左の部分の上の線", (-130, 72.5), (-170, 72.5), "OUTLINE"),
    seg("left-bottom", "左の部分の下の線", (-170, 47.5), (-130, 47.5), "OUTLINE"),
    seg("right-top-1", "右の部分の上の線（キー溝の左）", (-90, 72.5), (-85, 72.5), "OUTLINE"),
    seg("right-top-2", "右の部分の上の線（キー溝の右）", (-60, 72.5), (-50, 72.5), "OUTLINE"),
    seg("right-bottom", "右の部分の下の線", (-90, 47.5), (-50, 47.5), "OUTLINE"),
    seg("right-end", "右の部分の右端", (-50, 47.5), (-50, 72.5), "OUTLINE"),
    seg("axis-front", "正面図の軸線", (-173, 60), (-47, 60), "CENTER"),
    seg("plan-left-top", "平面図の左の部分", (-130, 132.5), (-170, 132.5), "OUTLINE"),
    seg("plan-left-end", "平面図の左端", (-170, 132.5), (-170, 107.5), "OUTLINE"),
    seg("plan-right-end", "平面図の右端", (-50, 107.5), (-50, 132.5), "OUTLINE"),
    seg("plan-right-top", "平面図の右の部分", (-50, 132.5), (-90, 132.5), "OUTLINE"),
    seg("axis-plan", "平面図の軸線", (-173, 120), (-47, 120), "CENTER"),
    {"id": "plate", "what": "長穴のある板", "type": "LWPOLYLINE", "layer": "OUTLINE", "closed": True,
     "vertices": [[0, -60], [80, -60], [80, -10], [0, -10]]}],
}
TASKS = [(n, pr, sp, ch + EXTRA.get(n, [])) for n, pr, sp, ch in TASKS]

if __name__ == "__main__":
    out = sys.argv[1]
    for name, prompt, spec, checks in TASKS:
        d = os.path.join(out, name)
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "prompt.md"), "w").write(prompt)
        with open(os.path.join(d, "reference.json"), "w") as f:
            json.dump(spec, f, ensure_ascii=False, indent=1)
            f.write("\n")
        with open(os.path.join(d, "checks.json"), "w") as f:
            f.write('{"tolerance": 0.01, "checks": [\n')
            f.write(",\n".join("  " + json.dumps(c, ensure_ascii=False) for c in checks))
            f.write("]}\n")
    print(len(TASKS), "tasks")
