"""Tasks 26-30."""
import math
from lib import Spec, check, title_checks, P, polar, r6

TASKS = []


def task(fn):
    TASKS.append(fn)
    return fn


def meta(name, num, mat):
    return {"name": name, "number": num, "material": mat, "drawnBy": "eval", "date": "2026-12-28"}


@task
def t26():
    name, num = "カバー", "E-026"
    s = Spec("COVER26", "A4", title=meta(name, num, "ADC12"))
    c = (-40, 10)
    s.circle(c, 45)
    s.circle(c, 15)
    s.circle(c, 35, "CENTER")
    s.centre_cross(c, 45)
    taps = [polar(c, 35, a) for a in (30, 90, 150, 210, 270, 330)]
    for i, t in enumerate(taps):
        kw = {"callout": {"count": 6, "angle": {"deg": 30}}} if i == 0 else {}
        s.part(type="hole", center=t, thread="M5", depth=10, centerLines=False, **kw)
    s.part(type="datum", at=(-40, -5), angle={"deg": 90}, letter="A")
    tip = (taps[0][0] + 2.5 * math.cos(math.radians(60)), taps[0][1] + 2.5 * math.sin(math.radians(60)))
    s.add({"type": "gtol", "layer": "THIN", "at": P(20, 45), "symbol": "position", "diameter": True,
           "value": "0.1", "datums": ["A"], "leader": [P(8, 45), P(*tip)]})
    s.ddia(c, 45, 135)
    s.ddia(c, 15, 225, tol={"fit": "H7"})
    s.ddia(c, 35, 160)
    s.text("t15", (-95, 50), 3.5)
    prompt = f"""鋳造のカバー（円板）の正面図を、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 中心を (-40, 10) に置く。外径 ⌀90、中央の穴 ⌀30（どちらも `OUTLINE` の円）。
- ピッチ円直径 70 の円を画層 `CENTER` に描き、その上の 30°・90°・150°・210°・270°・330° に M5 のめねじ（深さ 10）を JIS の略画法で 6 個置く。めねじごとの中心線は描かず、30° のめねじに 6 個分の指示を記入する。
- 品物全体の縦横の中心線を、外形から 3 mm はみ出させて `CENTER` に描く。
- 中央の穴をデータム A とし、データム記号の三角形を穴の下端 (-40, -5) に置いて上向きに描く。
- めねじの位置度 ⌀0.1（データム A）の公差記入枠を、枠の左端中央を (20, 45) に置き、30° のめねじの呼び径の円（細線）上で、めねじの中心から 60° の方向の点を指す引出線を (8, 45) を経由して引く。
- 寸法（画層 `THIN`）: 外径 ⌀90、穴 ⌀30 にはめあい H7、ピッチ円直径 ⌀70（いずれも直径寸法）。
- 板の厚さ 15 を、図の左上 (-95, 50) に JIS の板厚の書き方で記入する（`text`、画層 `THIN`、用紙上 3.5 mm）。
- 表題欄: 図名「{name}」、図番「{num}」、材質「ADC12」。
- コマンド名は `COVER26`。
"""
    checks = [
        check("outer", "外径 ⌀90", "CIRCLE", layer="OUTLINE", radius=45, centers=[c]),
        check("bore", "穴 ⌀30", "CIRCLE", layer="OUTLINE", radius=15, centers=[c]),
        check("pcd", "ピッチ円 ⌀70", "CIRCLE", layer="CENTER", radius=35, centers=[c]),
        check("tap-minor", "M5 の谷の径の円 6 個", "CIRCLE", layer="OUTLINE", radius=2.067, count=6,
              centers=taps),
        check("tap-major", "M5 の呼び径の 3/4 円 6 個", "ARC", layer="THIN", radius=2.5, count=6),
        check("callout", "6×M5深さ10", "DIMENSION", layer="THIN", text_contains="6×M5深さ10"),
        check("frame", "位置度 ⌀0.1 A の枠", "TOLERANCE", layer="THIN",
              text_contains="{\\Fgdt;j}%%v{\\Fgdt;n}0.1%%v%%vA"),
        check("datum", "データム文字 A", "MTEXT", layer="THIN", text_contains="A"),
        check("dim-90", "⌀90", "DIMENSION", layer="THIN", measures=90),
        check("dim-h7", "⌀30H7", "DIMENSION", layer="THIN", measures=30, text_contains="H7"),
        check("dim-70", "⌀70", "DIMENSION", layer="THIN", measures=70),
        check("thickness", "板厚 t15", "TEXT", layer="THIN", text_contains="t15"),
    ] + title_checks(name, num)
    return "26-cover-pcd-taps", prompt, s, checks


@task
def t27():
    name, num = "スリーブ", "E-027"
    s = Spec("SLEEVE27", "A3", title=meta(name, num, "S45C"))
    up = [(-30, 15), (15, 15), (15, 20), (30, 20), (30, 24), (29, 25), (-29, 25), (-30, 24)]
    lo = [(x, -y) for (x, y) in up]
    s.poly(up)
    s.poly(lo)
    s.hatch([up, lo])
    s.line((15, -15), (15, 15), "OUTLINE")
    s.line((-33, 0), (33, 0), "CENTER")
    # right side view
    for r in (25, 24, 20, 15):
        s.circle((80, 0), r)
    s.centre_cross((80, 0), 25)
    s.dim((-29, 25), (-29, -25), (-52, 0), "vertical", text="%%c<>", tol={"fit": "g6"})
    s.dim((-30, 15), (-30, -15), (-40, 0), "vertical", text="%%c<>", tol={"fit": "H7"})
    s.dim((30, 20), (30, -20), (42, 0), "vertical", text="%%c<>")
    s.dim((15, 20), (30, 20), (22.5, 34), "horizontal")
    s.dim((-30, 24), (30, 24), (0, 42), "horizontal")
    s.part(type="leader", points=[P(-29.5, 24.5), P(-36, 31), P(-44, 31)], text="2×C1")
    prompt = f"""スリーブを、JIS の A3 図面（横置き、尺度 1:1）に、全断面図（正面図）と右側面図で描いてください。

- 軸線を X 軸に、長さの中央を原点に置く。全長 60（x = -30〜30）、外径 ⌀50、貫通穴 ⌀30。
- 右端に ⌀40 深さ 15 の座ぐり（段付きの穴、x = 15〜30）。外周の両端に C1 の面取り。
- 正面図は軸線を含む面で切った全断面図。上下の切り口をそれぞれ閉じたポリライン（面取りを含む）で `OUTLINE` に描き、2 つの切り口を 1 つのハッチングで埋める（画層 `THIN`）。穴の部分にはハッチングしない。
- 切り口の奥に見える段の線（x = 15、穴の範囲 y = -15〜15）を `OUTLINE` の線で描く。
- 軸線を両端から 3 mm はみ出させて `CENTER` に描く。
- 右側面図は中心を (80, 0) に置き、右から見える円（外径、面取り、座ぐり、穴）を `OUTLINE` で描く。縦横の中心線は外形から 3 mm 出す。
- 寸法（画層 `THIN`、直径には ⌀）: 外径 ⌀50 にはめあい g6、穴 ⌀30 にはめあい H7、座ぐり ⌀40、座ぐりの深さ 15、全長 60。
- 面取りに引出線で `2×C1` を記入する。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S45C」。
- コマンド名は `SLEEVE27`。
"""
    checks = [
        check("cut-upper", "上の切り口", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=up),
        check("cut-lower", "下の切り口", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=lo),
        check("hatch", "切り口のハッチング", "HATCH", layer="THIN", name="ANSI31"),
        check("step", "奥に見える段の線", "LINE", layer="OUTLINE", endpoints=[(15, -15), (15, 15)]),
        check("side-outer", "右側面図の外径", "CIRCLE", layer="OUTLINE", radius=25, centers=[(80, 0)]),
        check("side-chamfer", "右側面図の面取りの円", "CIRCLE", layer="OUTLINE", radius=24, centers=[(80, 0)]),
        check("side-cbore", "右側面図の座ぐりの円", "CIRCLE", layer="OUTLINE", radius=20, centers=[(80, 0)]),
        check("side-bore", "右側面図の穴の円", "CIRCLE", layer="OUTLINE", radius=15, centers=[(80, 0)]),
        check("dim-g6", "⌀50g6", "DIMENSION", layer="THIN", measures=50, text_contains="g6"),
        check("dim-h7", "⌀30H7", "DIMENSION", layer="THIN", measures=30, text_contains="H7"),
        check("dim-40", "座ぐり ⌀40", "DIMENSION", layer="THIN", measures=40),
        check("dim-15", "座ぐりの深さ 15", "DIMENSION", layer="THIN", measures=15),
        check("dim-60", "全長 60", "DIMENSION", layer="THIN", measures=60),
        check("chamfer", "2×C1 の指示", "MTEXT", layer="THIN", text_contains="2×C1"),
    ] + title_checks(name, num)
    return "27-sleeve-full-section", prompt, s, checks


@task
def t28():
    name, num = "定盤ブロック", "E-028"
    s = Spec("PLATE28", "A4", title=meta(name, num, "FC250"))
    s.rect(-100, -10, 20, 30)
    s.part(type="datum", at=(-70, -10), letter="A")
    s.part(type="datum", at=(-100, 10), angle={"deg": 180}, letter="B")
    s.add({"type": "gtol", "layer": "THIN", "at": P(-60, 50), "symbol": "flatness", "value": "0.02",
           "leader": [P(-65, 50), P(-65, 30)]})
    s.add({"type": "gtol", "layer": "THIN", "at": P(-20, 50), "symbol": "parallelism", "value": "0.03",
           "datums": ["A"], "leader": [P(-25, 50), P(-25, 30)]})
    s.add({"type": "gtol", "layer": "THIN", "at": P(40, 10), "symbol": "perpendicularity", "value": "0.05",
           "datums": ["A"], "leader": [P(20, 10)]})
    s.part(type="surface", at=(-45, 30), value="Ra 0.8")
    s.part(type="surface", at=(20, 22), angle={"deg": 0}, value="Ra 3.2")
    s.dim((-100, -10), (20, -10), (-40, -35), "horizontal")
    s.dim((20, -10), (20, 30), (70, 10), "vertical")
    prompt = f"""定盤ブロックの正面図に、幾何公差と表面性状を指示した図面を、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 120 × 40 の長方形。左下を (-100, -10) に置き、閉じたポリラインで画層 `OUTLINE`。
- 下面をデータム A（三角形の底辺の中点を (-70, -10)、文字は下へ）、左側面をデータム B（(-100, 10)、文字は左へ）とする。
- 上面に 3 つの指示をする（公差記入枠は AutoCAD の幾何公差、画層 `THIN`）:
  - 平面度 0.02。枠の左端中央を (-60, 50) に置き、(-65, 50) を経て上面の (-65, 30) を指す引出線。
  - データム A に対する平行度 0.03。枠を (-20, 50) に置き、(-25, 50) を経て (-25, 30) を指す引出線。
- 右側面に、データム A に対する直角度 0.05。枠を (40, 10) に置き、右側面の (20, 10) を指す引出線。
- 表面性状: 上面の (-45, 30) に上向きで `Ra 0.8`、右側面の (20, 22) に右向きで `Ra 3.2`（どちらも除去加工）。
- 寸法（画層 `THIN`）: 幅 120 と高さ 40。
- 表題欄: 図名「{name}」、図番「{num}」、材質「FC250」。
- コマンド名は `PLATE28`。
"""
    checks = [
        check("outline", "120 × 40 の外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-100, -10), (20, -10), (20, 30), (-100, 30)]),
        check("flatness", "平面度 0.02（データムなし）", "TOLERANCE", layer="THIN", text_contains="{\\Fgdt;c}%%v0.02"),
        check("flatness-no-datum", "平面度の枠にデータムがない", "TOLERANCE", layer="THIN",
              text_contains="{\\Fgdt;c}%%v0.02%%v", count=0),
        check("parallel", "平行度 0.03 A", "TOLERANCE", layer="THIN", text_contains="{\\Fgdt;f}%%v0.03%%v%%vA"),
        check("perp", "直角度 0.05 A", "TOLERANCE", layer="THIN", text_contains="{\\Fgdt;b}%%v0.05%%v%%vA"),
        check("frames", "公差記入枠 3 つ", "TOLERANCE", layer="THIN", count=3),
        check("datum-a", "データム文字 A", "MTEXT", layer="THIN", text_contains="A"),
        check("datum-b", "データム文字 B", "MTEXT", layer="THIN", text_contains="B"),
        check("ra-08", "Ra 0.8", "TEXT", layer="THIN", text_contains="Ra 0.8"),
        check("ra-32", "Ra 3.2", "TEXT", layer="THIN", text_contains="Ra 3.2"),
        check("dim-120", "幅 120", "DIMENSION", layer="THIN", measures=120),
        check("dim-40", "高さ 40", "DIMENSION", layer="THIN", measures=40),
    ] + title_checks(name, num)
    return "28-gtol-surface-plate", prompt, s, checks


@task
def t29():
    name, num = "長穴プレート", "E-029"
    s = Spec("SLOTPL", "A3", title=meta(name, num, "SS400"))
    s.blocks.append({"name": "SLOT10", "entities": [
        {"type": "line", "layer": "OUTLINE", "from": [-10, 5], "to": [10, 5]},
        {"type": "line", "layer": "OUTLINE", "from": [-10, -5], "to": [10, -5]},
        {"type": "arc", "layer": "OUTLINE", "center": [-10, 0], "radius": 5,
         "start": {"deg": 90}, "end": {"deg": 270}},
        {"type": "arc", "layer": "OUTLINE", "center": [10, 0], "radius": 5,
         "start": {"deg": -90}, "end": {"deg": 90}},
        {"type": "line", "layer": "CENTER", "from": [-18, 0], "to": [18, 0]},
        {"type": "line", "layer": "CENTER", "from": [-10, -8], "to": [-10, 8]},
        {"type": "line", "layer": "CENTER", "from": [10, -8], "to": [10, 8]}]})
    s.rect(-150, -40, 50, 80)
    for (x, y, rot) in [(-120, 50, 0), (20, 50, 0), (-120, -10, 90), (20, -10, 90)]:
        e = {"type": "insert", "layer": "OUTLINE", "block": "SLOT10", "at": P(x, y)}
        if rot:
            e["rotation"] = {"deg": rot}
        s.add(e)
    s.dim((-150, -40), (50, -40), (-50, -60), "horizontal")
    s.dim((50, -40), (50, 80), (70, 20), "vertical")
    s.dim((-130, 50), (30, 50), (-50, 95), "horizontal")
    s.dim((-130, 50), (-110, 50), (-120, 70), "horizontal")
    s.dim((-150, 80), (-130, 50), (-140, 95), "horizontal")
    s.drad((-130, 50), 5, 135)
    s.dim((20, -20), (20, 0), (40, -10), "vertical")
    prompt = f"""長穴が 4 つあるプレートを、JIS の A3 図面（横置き、尺度 1:1）に描いてください。長穴はブロックで定義して配置します。

- 200 × 120 の板。左下を (-150, -40) に置き、閉じたポリラインで画層 `OUTLINE`。
- 長穴（幅 10、両端の円弧の中心間 20）を、ブロック `SLOT10` として一度だけ定義する。ブロック内の座標は長穴の中心を原点とし、横向き。直線 2 本と半円 2 つ（`OUTLINE`）、長手の中心線（両端から 3 mm 出す）と 2 つの円弧の中心の縦の中心線（長穴から 3 mm 出す）を `CENTER` に描く。
- 長穴を (-120, 50) と (20, 50) に横向き、(-120, -10) と (20, -10) に 90° 回して縦向きに配置する（画層 `OUTLINE`）。
- 寸法（画層 `THIN`）: 幅 200 と高さ 120、上の 2 つの長穴の左の円弧の中心どうしの間隔 160 と、左上の長穴の円弧の中心間 20、板の左端から左上の長穴の左の円弧の中心まで 20、長穴の端の半径 R5、右下の長穴の円弧の中心間 20（縦）。どの寸法も図形に結び付くように、円弧の中心を測る。
- 表題欄: 図名「{name}」、図番「{num}」、材質「SS400」。
- コマンド名は `SLOTPL`。
"""
    checks = [
        check("outline", "200 × 120 の外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-150, -40), (50, -40), (50, 80), (-150, 80)]),
        check("inserts", "長穴ブロックの配置 4 つ", "INSERT", name="SLOT10", count=4),
        check("dim-200", "幅 200", "DIMENSION", layer="THIN", measures=200),
        check("dim-120", "高さ 120", "DIMENSION", layer="THIN", measures=120),
        check("dim-160", "長穴の間隔 160", "DIMENSION", layer="THIN", measures=160),
        check("dim-20", "円弧の中心間・端からの距離 20 が 3 つ", "DIMENSION", layer="THIN", measures=20, count=3),
        check("dim-r5", "R5", "DIMENSION", layer="THIN", measures=5),
    ] + title_checks(name, num)
    return "29-slotted-plate-blocks", prompt, s, checks


@task
def t30():
    name, num = "ブロック", "E-030"
    s = Spec("POCKET30", "A3", title=meta(name, num, "A5052"))
    # front view
    s.rect(-110, -20, -10, 40)
    s.rect(-90, 0, -50, 20)
    s.part(type="hole", center=(-30, 10), dia=10, depth=20, callout={"angle": {"deg": 45}})
    # right side view (front face on its left, x = 10)
    s.rect(10, -20, 40, 40)
    s.line((20, 0), (20, 20), "HIDDEN")
    s.line((10, 0), (20, 0), "HIDDEN")
    s.line((10, 20), (20, 20), "HIDDEN")
    tip = 30 + 5 * math.tan(math.radians(30))
    s.line((10, 15), (30, 15), "HIDDEN")
    s.line((10, 5), (30, 5), "HIDDEN")
    s.line((30, 15), (tip, 10), "HIDDEN")
    s.line((30, 5), (tip, 10), "HIDDEN")
    s.line((7, 10), (tip + 3, 10), "CENTER")
    # dimensions
    s.dim((-110, -20), (-10, -20), (-60, -40), "horizontal")
    s.dim((-110, -20), (-110, 40), (-130, 10), "vertical")
    s.dim((-90, 20), (-50, 20), (-70, 52), "horizontal")
    s.dim((-110, 40), (-90, 20), (-100, 52), "horizontal")
    s.dim((-90, 0), (-90, 20), (-98, 10), "vertical")
    s.dim((-110, -20), (-90, 0), (-120, -10), "vertical")
    s.dim((-10, -20), (-30, 10), (-20, -30), "horizontal")
    s.dim((10, -20), (40, -20), (25, -40), "horizontal")
    s.dim((10, 20), (20, 20), (15, 52), "horizontal")
    prompt = f"""ポケットと止まり穴のあるブロックを、JIS の A3 図面（横置き、尺度 1:1）に、正面図と右側面図（第三角法）で描いてください。

- 品物は幅 100 × 高さ 60 × 奥行き 30。正面図の外形は左下を (-110, -20) に、右側面図は正面図の右に 20 mm 離して（x = 10〜40）置く。どちらも閉じたポリラインで `OUTLINE`。
- 正面に深さ 10 の長方形のポケット（40 × 20、左下が品物の左下から右へ 20、上へ 20）。正面図では閉じたポリラインで `OUTLINE`。
- 正面の (-30, 10) に、⌀10 深さ 20 の止まりのキリ穴。正面図では円と中心線を描き、JIS の穴の指示（キリ・深さ）を記入する。
- 右側面図では、ポケットと穴をかくれ線（`HIDDEN`、1 本ずつ `line`）で描く。穴の先端は 120° の円すいとして、穴底の両端から軸上の先端まで 2 本の線で描く。穴の中心線（`CENTER`）は外形の左端から 3 mm 外から、先端の 3 mm 先まで。
- 寸法（画層 `THIN`）: 正面図に幅 100、高さ 60、ポケットの幅 40・高さ 20・位置 20 と 20、穴の位置（右端から 20）。右側面図に奥行き 30 とポケットの深さ 10。穴の深さは穴の指示に含めるので、寸法では重ねて書かない。
- 表題欄: 図名「{name}」、図番「{num}」、材質「A5052」。
- コマンド名は `POCKET30`。
"""
    checks = [
        check("front", "正面図の外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-110, -20), (-10, -20), (-10, 40), (-110, 40)]),
        check("pocket", "ポケット", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-90, 0), (-50, 0), (-50, 20), (-90, 20)]),
        check("hole", "⌀10 の穴", "CIRCLE", layer="OUTLINE", radius=5, centers=[(-30, 10)]),
        check("side", "右側面図の外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(10, -20), (40, -20), (40, 40), (10, 40)]),
        check("pocket-floor", "ポケットの底のかくれ線", "LINE", layer="HIDDEN", endpoints=[(20, 0), (20, 20)]),
        check("hole-wall", "穴のかくれ線（深さ 20）", "LINE", layer="HIDDEN", endpoints=[(10, 15), (30, 15)]),
        check("drill-point", "穴の先端 120°", "LINE", layer="HIDDEN", endpoints=[(30, 15), (tip, 10)]),
        check("callout", "⌀10キリ深さ20 の指示", "DIMENSION", layer="THIN", text_contains="キリ深さ20", measures=10),
        check("dim-100", "幅 100", "DIMENSION", layer="THIN", measures=100),
        check("dim-60", "高さ 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-40", "ポケットの幅 40", "DIMENSION", layer="THIN", measures=40),
        check("dim-30", "奥行き 30", "DIMENSION", layer="THIN", measures=30),
        check("dim-10", "ポケットの深さ 10", "DIMENSION", layer="THIN", measures=10),
        check("dim-20", "ポケットの高さ・位置と穴の位置 20", "DIMENSION", layer="THIN", measures=20, count=4),
    ] + title_checks(name, num)
    return "30-pocket-blind-hole-2view", prompt, s, checks
