"""Tasks 31-35."""
import math
from lib import Spec, check, title_checks, P, polar, r6

TASKS = []


def task(fn):
    TASKS.append(fn)
    return fn


def meta(name, num, mat):
    return {"name": name, "number": num, "material": mat, "drawnBy": "eval", "date": "2026-12-28"}


@task
def t31():
    name, num = "リンク", "E-031"
    s = Spec("LINK31", "A4", title=meta(name, num, "S45C"))
    for a0, a1 in ((90, 180), (180, 270)):
        s.arc((-60, 0), 15, a0, a1)
    for a0, a1 in ((-90, 0), (0, 90)):
        s.arc((20, 0), 15, a0, a1)
    s.line((-60, 15), (20, 15), "OUTLINE")
    s.line((-60, -15), (20, -15), "OUTLINE")
    s.circle((-60, 0), 6)
    s.circle((20, 0), 5)
    s.line((-78, 0), (38, 0), "CENTER")
    s.line((-60, -18), (-60, 18), "CENTER")
    s.line((20, -18), (20, 18), "CENTER")
    s.dim((-60, 0), (20, 0), (-20, -30), "horizontal", tol={"plusMinus": 0.05})
    s.dim((-75, 0), (35, 0), (-20, 30), "horizontal")
    s.ddia((-60, 0), 6, 45, tol={"fit": "H7"})
    s.ddia((20, 0), 5, 135, tol={"upper": 0.015, "lower": 0})
    s.drad((20, 0), 15, 45, tol={"upper": 0, "lower": -0.1})
    s.text("t10", (-75, 40), 3.5)
    prompt = f"""リンクの正面図に、いろいろな形の許容差を記入した図面を、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 左の穴の中心を (-60, 0)、右の穴の中心を (20, 0) に置く。両端は R15 の半円で、上下を y = ±15 の直線で結ぶ。外形は線と円弧で `OUTLINE` に描き、円弧は真左（180°）と真右（0°）の点で分けて 4 つにする（全長を測る点を図形の端にするため）。
- 左の穴 ⌀12、右の穴 ⌀10（`OUTLINE` の円）。
- 中心線（`CENTER`）: 両穴を通る横の線を外形から 3 mm 出し、各穴の縦の線を外形から 3 mm 出す。
- 寸法（画層 `THIN`）と許容差:
  - 穴の中心間 80 に ±0.05。
  - 全長 110（許容差なし）。
  - 左の穴 ⌀12 にはめあい H7。
  - 右の穴 ⌀10 に上の許容差 +0.015、下の許容差 0。
  - 右端の R15 に上の許容差 0、下の許容差 -0.1。
- 板の厚さ 10 を、図の左上 (-75, 40) に JIS の板厚の書き方で記入する（`text`、`THIN`、用紙上 3.5 mm）。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S45C」。
- コマンド名は `LINK31`。
"""
    checks = [
        check("end-left", "左端の R15（上半分）", "ARC", layer="OUTLINE", radius=15, centers=[(-60, 0)]),
        check("ends", "R15 の円弧 4 つ", "ARC", layer="OUTLINE", radius=15, count=4),
        check("side", "上の直線", "LINE", layer="OUTLINE", endpoints=[(-60, 15), (20, 15)]),
        check("hole-12", "⌀12 の穴", "CIRCLE", layer="OUTLINE", radius=6, centers=[(-60, 0)]),
        check("hole-10", "⌀10 の穴", "CIRCLE", layer="OUTLINE", radius=5, centers=[(20, 0)]),
        check("dim-80", "中心間 80±0.05", "DIMENSION", layer="THIN", measures=80, text_contains="%%p0.05"),
        check("dim-110", "全長 110", "DIMENSION", layer="THIN", measures=110),
        check("dim-h7", "⌀12H7", "DIMENSION", layer="THIN", measures=12, text_contains="H7"),
        check("dim-10", "⌀10 の上下の許容差 +0.015 / 0", "DIMENSION", layer="THIN", measures=10,
              text_contains="\\S+0.015^0;"),
        check("dim-r15", "R15 の上下の許容差 0 / -0.1", "DIMENSION", layer="THIN", measures=15,
              text_contains="\\S0^-0.1;"),
        check("thickness", "板厚 t10", "TEXT", layer="THIN", text_contains="t10"),
    ] + title_checks(name, num)
    return "31-link-tolerances", prompt, s, checks


@task
def t32():
    name, num = "六角フランジ", "E-032"
    s = Spec("HEX32", "A4", title=meta(name, num, "S25C"))
    c = (-40, 10)
    R = 60 / math.sqrt(3)
    hexv = [polar(c, R, a) for a in range(0, 360, 60)]
    s.poly(hexv)
    s.circle(c, 8)
    s.circle(c, 20, "CENTER")
    s.centre_cross(c, R)
    for i, a in enumerate((90, 210, 330)):
        kw = {"callout": {"count": 3, "angle": {"deg": 45}}} if i == 0 else {}
        s.part(type="hole", center=polar(c, 20, a), dia=6.6, countersink={"dia": 13}, centerLines=False, **kw)
    mid = ((hexv[0][0] + hexv[1][0]) / 2, (hexv[0][1] + hexv[1][1]) / 2)
    s.dim(hexv[0], hexv[1], polar(mid, 12, 30), "aligned")
    s.dim(hexv[1], hexv[5], (c[0] + R + 15, c[1]), "vertical")
    s.dim(hexv[3], hexv[0], (c[0], c[1] - 48), "horizontal")
    s.ddia(c, 8, 225)
    s.ddia(c, 20, 150)
    prompt = f"""六角形のフランジの正面図を、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 中心を (-40, 10) に置く。正六角形で二面幅 60（上下の辺が水平、左右の端が頂点）。外形は閉じたポリライン 1 本で `OUTLINE`。
- 中央に ⌀16 の穴（`OUTLINE`）。品物の縦横の中心線を、左右の頂点から 3 mm 外まで `CENTER` で描く（縦も同じ長さ）。
- ピッチ円直径 40（`CENTER` の円）上の 90°・210°・330° に、⌀6.6 のキリ穴と ⌀13 の 90° 皿ザグリを 3 組。穴ごとの中心線は描かず、90° の穴に 3 個分の指示（キリと皿ザグリ）を記入する。
- 寸法（画層 `THIN`）: 右上の辺の長さ（辺に平行な寸法）、二面幅 60（縦）、対角距離（横、右と左の頂点の間）、中央の穴 ⌀16、ピッチ円直径 ⌀40。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S25C」。
- コマンド名は `HEX32`。
"""
    checks = [
        check("hex", "二面幅 60 の六角形", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=hexv),
        check("bore", "⌀16 の穴", "CIRCLE", layer="OUTLINE", radius=8, centers=[c]),
        check("drill", "⌀6.6 のキリ穴 3 個", "CIRCLE", layer="OUTLINE", radius=3.3, count=3,
              centers=[polar(c, 20, a) for a in (90, 210, 330)]),
        check("csink", "⌀13 の皿ザグリ 3 個", "CIRCLE", layer="OUTLINE", radius=6.5, count=3,
              centers=[polar(c, 20, a) for a in (90, 210, 330)]),
        check("callout", "3 個分の皿ザグリの指示", "DIMENSION", layer="THIN", text_contains="3×", measures=6.6),
        check("callout-csink", "⌀13皿ザグリ", "DIMENSION", layer="THIN", text_contains="%%c13皿ザグリ"),
        check("dim-side", "辺の長さ（平行寸法）", "DIMENSION", layer="THIN", measures=R),
        check("dim-60", "二面幅 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-corners", "対角距離", "DIMENSION", layer="THIN", measures=2 * R),
        check("dim-16", "⌀16", "DIMENSION", layer="THIN", measures=16),
        check("dim-40", "⌀40", "DIMENSION", layer="THIN", measures=40),
    ] + title_checks(name, num)
    return "32-hex-flange-aligned", prompt, s, checks


@task
def t33():
    name, num = "クランプレバー", "E-033"
    s = Spec("CLAMP33", "A3", title=meta(name, num, "S45C"))
    s.rect(-100, -20, 40, 0)
    pivot = (-60, 30)
    lever = [(-70, 22), (30, 22), (30, 38), (-70, 38)]
    s.poly(lever)
    s.circle(pivot, 5)
    s.centre_cross(pivot, 5)
    s.rect(0, 0, 40, 22, "PHANTOM")
    t = math.radians(30)

    def rot(p):
        dx, dy = p[0] - pivot[0], p[1] - pivot[1]
        return (pivot[0] + dx * math.cos(t) - dy * math.sin(t), pivot[1] + dx * math.sin(t) + dy * math.cos(t))
    up = [rot(p) for p in lever]
    s.poly(up, True, "PHANTOM")
    s.line((-60, 0), (-60, 22), "OUTLINE")
    s.dim((-100, -20), (40, -20), (-30, -40), "horizontal")
    s.dim((-70, 38), (30, 38), (-20, 52), "horizontal")
    s.dim((-100, 0), (-60, 30), (-110, 15), "vertical")
    s.dim((0, 0), (0, 22), (-8, 11), "vertical")
    s.part(type="leader", points=[P(*up[2]), P(10, 105), P(30, 105)], text="上げ位置（30°）")
    s.part(type="leader", points=[P(40, 11), P(55, 30), P(70, 30)], text="工作物")
    prompt = f"""クランプの正面図に、相手の部品と可動の限界位置を想像線で示した図面を、JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 台: 140 × 20 の長方形（左下 (-100, -20)）を閉じたポリラインで `OUTLINE`。
- 支柱: x = -60 の縦線 1 本（y = 0〜22、`OUTLINE`）。
- レバー: 長さ 100 × 幅 16 の長方形（x = -70〜30、y = 22〜38）を閉じたポリラインで `OUTLINE`。支点のピン ⌀10 を (-60, 30) に（`OUTLINE` の円と、3 mm 出る縦横の中心線）。
- 工作物（相手の部品）: 40 × 22 の長方形（x = 0〜40、y = 0〜22）を想像線（画層 `PHANTOM`）の閉じたポリラインで描く。
- レバーを支点のまわりに反時計回りに 30° 上げた位置を、同じ大きさの長方形として想像線（`PHANTOM`）の閉じたポリラインで描く。
- 寸法（画層 `THIN`）: 台の長さ 140、レバーの長さ 100、支点の高さ 30（台の上面から）、工作物の高さ 22。
- 引出線で、上げた位置のレバーの右上の角に「上げ位置（30°）」、工作物の右側面に「工作物」と書く。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S45C」。
- コマンド名は `CLAMP33`。
"""
    checks = [
        check("base", "台", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-100, -20), (40, -20), (40, 0), (-100, 0)]),
        check("lever", "レバー", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=lever),
        check("pin", "支点のピン ⌀10", "CIRCLE", layer="OUTLINE", radius=5, centers=[pivot]),
        check("work", "工作物（想像線）", "LWPOLYLINE", layer="PHANTOM", closed=True,
              vertices=[(0, 0), (40, 0), (40, 22), (0, 22)]),
        check("raised", "30° 上げたレバー（想像線）", "LWPOLYLINE", layer="PHANTOM", closed=True, vertices=up),
        check("dim-140", "台の長さ 140", "DIMENSION", layer="THIN", measures=140),
        check("dim-100", "レバーの長さ 100", "DIMENSION", layer="THIN", measures=100),
        check("dim-30", "支点の高さ 30", "DIMENSION", layer="THIN", measures=30),
        check("dim-22", "工作物の高さ 22", "DIMENSION", layer="THIN", measures=22),
        check("note-raised", "「上げ位置」の注記", "MTEXT", layer="THIN", text_contains="上げ位置"),
        check("note-work", "「工作物」の注記", "MTEXT", layer="THIN", text_contains="工作物"),
    ] + title_checks(name, num)
    return "33-clamp-phantom-lines", prompt, s, checks


@task
def t34():
    name, num = "平プーリ", "E-034"
    s = Spec("PULLEY34", "A3", title=meta(name, num, "FC200"))
    c = (-90, 0)
    s.circle(c, 50)
    s.circle(c, 40)
    s.circle(c, 25)
    s.part(type="keyway", center=c, dia=28, on="hub")
    up = [(-5, 17.3), (45, 17.3), (45, 25), (25, 25), (25, 40), (40, 40), (40, 50), (0, 50), (0, 40),
          (15, 40), (15, 25), (-5, 25)]
    lo = [(-5, -14), (45, -14), (45, -25), (25, -25), (25, -40), (40, -40), (40, -50), (0, -50), (0, -40),
          (15, -40), (15, -25), (-5, -25)]
    s.poly(up)
    s.poly(lo)
    s.hatch([up, lo])
    yc = math.sqrt(14 ** 2 - 4 ** 2)
    s.line((-5, yc), (45, yc), "OUTLINE")
    s.line((-8, 0), (48, 0), "CENTER")
    s.part(type="datum", at=(5, -14), angle={"deg": 90}, letter="A")
    s.add({"type": "gtol", "layer": "THIN", "at": P(60, 62), "symbol": "total-runout", "value": "0.05",
           "datums": ["A"], "leader": [P(20, 62), P(20, 50)]})
    s.part(type="surface", at=(32, 50), value="Ra 1.6")
    s.dim((40, 50), (40, -50), (58, 0), "vertical", text="%%c<>")
    s.dim((-5, 17.3), (-5, -14), (-16, 0), "vertical")
    s.ddia(c, 14, 225, tol={"fit": "H7"})
    s.dim((-94, 17.3), (-86, 17.3), (-90, 60), "horizontal", tol={"fit": "Js9"})
    s.dim((-5, -25), (45, -25), (20, -62), "horizontal")
    s.dim((0, -50), (40, -50), (20, -70), "horizontal")
    s.dim((15, 40), (25, 40), (20, 30), "horizontal")
    prompt = f"""平プーリを、JIS の A3 図面（横置き、尺度 1:1）に、正面図と、キー溝を通る面で切った全断面図（右側面図の位置）で描いてください。

- 寸法: リムの外径 ⌀100・内径 ⌀80・幅 40、ウェブの厚さ 10（リムの幅の中央）、ハブの外径 ⌀50・長さ 50（ウェブの中央から左右に 25）、穴 ⌀28。
- 穴の上側（+Y）に、JIS B 1301 の平行キー（普通形）用のハブ側キー溝（穴 ⌀28 では幅 8、t2 = 3.3、溝の底は中心から 17.3）。
- 正面図は中心を (-90, 0) に置き、リムの外径・内径とハブの外径を `OUTLINE` の円で、穴とキー溝は JIS の部品で描く。
- 断面図は軸線を X 軸に合わせ、ハブの左端を x = -5、リムの左端を x = 0 に置く。上の切り口はキー溝の底（y = 17.3）まで、下の切り口は穴（y = -14）まで。上下の切り口をそれぞれ閉じたポリラインで `OUTLINE` に描き、1 つのハッチングで埋める。
- 断面図には、キー溝の側面と穴の交わる線（y = √(14² − 4²)）を奥に見える線として `OUTLINE` で描き、軸線を両端から 3 mm 出して `CENTER` で描く。
- 断面図の穴の下側をデータム A とし、データム記号の三角形を (5, -14) に置いて上向きに描く。
- リムの外周の全振れ 0.05（データム A）の公差記入枠を (60, 62) に置き、(20, 62) を経てリムの外周 (20, 50) を指す引出線を引く。リムの外周の (32, 50) に `Ra 1.6`（除去加工）。
- 寸法（画層 `THIN`）: 断面図にリムの外径 ⌀100、穴の下側から溝の底まで 31.3、ハブの長さ 50、リムの幅 40、ウェブの厚さ 10。正面図に穴 ⌀28 にはめあい H7（直径寸法）、溝幅 8 にはめあい Js9。
- 表題欄: 図名「{name}」、図番「{num}」、材質「FC200」。
- コマンド名は `PULLEY34`。
"""
    checks = [
        check("rim", "リムの外径", "CIRCLE", layer="OUTLINE", radius=50, centers=[c]),
        check("hub", "ハブの外径", "CIRCLE", layer="OUTLINE", radius=25, centers=[c]),
        check("keyway", "正面図のキー溝（底 17.3）", "LWPOLYLINE", layer="OUTLINE",
              vertices=[(-94, yc), (-94, 17.3), (-86, 17.3), (-86, yc)]),
        check("cut-upper", "上の切り口（溝の底まで）", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=up),
        check("cut-lower", "下の切り口（穴まで）", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=lo),
        check("hatch", "切り口のハッチング", "HATCH", layer="THIN", name="ANSI31"),
        check("edge", "キー溝と穴の交わる線", "LINE", layer="OUTLINE", endpoints=[(-5, yc), (45, yc)]),
        check("runout", "全振れ 0.05 A", "TOLERANCE", layer="THIN", text_contains="{\\Fgdt;t}%%v0.05%%v%%vA"),
        check("datum", "データム文字 A", "MTEXT", layer="THIN", text_contains="A"),
        check("ra", "Ra 1.6", "TEXT", layer="THIN", text_contains="Ra 1.6"),
        check("dim-100", "⌀100", "DIMENSION", layer="THIN", measures=100, text_contains="%%c"),
        check("dim-31.3", "穴から溝の底まで 31.3", "DIMENSION", layer="THIN", measures=31.3),
        check("dim-h7", "⌀28H7", "DIMENSION", layer="THIN", measures=28, text_contains="H7"),
        check("dim-js9", "溝幅 8Js9", "DIMENSION", layer="THIN", measures=8, text_contains="Js9"),
        check("dim-50", "ハブの長さ 50", "DIMENSION", layer="THIN", measures=50),
        check("dim-40", "リムの幅 40", "DIMENSION", layer="THIN", measures=40),
        check("dim-10", "ウェブの厚さ 10", "DIMENSION", layer="THIN", measures=10),
    ] + title_checks(name, num)
    return "34-pulley-hub-section", prompt, s, checks


@task
def t35():
    name, num = "大形フランジ", "E-035"
    s = Spec("FLANGE35", "A3", scale="1:2", title=meta(name, num, "SS400"))
    s.circle((0, 0), 150)
    s.circle((0, 0), 100)
    s.circle((0, 0), 75)
    s.circle((0, 0), 125, "CENTER")
    s.centre_cross((0, 0), 150)
    holes = [polar((0, 0), 125, 22.5 + 45 * i) for i in range(8)]
    for i, h in enumerate(holes):
        kw = {"callout": {"count": 8, "angle": {"deg": 22.5}}} if i == 0 else {}
        s.part(type="hole", center=h, bolt="M20", centerLines=False, **kw)
    s.ddia((0, 0), 150, 135)
    s.ddia((0, 0), 125, 160)
    s.ddia((0, 0), 100, 200)
    s.ddia((0, 0), 75, 250, tol={"upper": 0.5, "lower": 0})
    s.mtext("注記\\P1. ボルト穴は等配とする。\\P2. 黒皮のままでよい面は除去加工しない。", (-380, 250), 5)
    s.text("t30", (-150, 175), 3.5)
    prompt = f"""大きな管フランジの正面図を、JIS の A3 図面（横置き、尺度 1:2）に描いてください。

- 中心を原点に置く。外径 ⌀300、座面（ガスケット面）の外径 ⌀200、穴 ⌀150（いずれも `OUTLINE` の円）。
- ピッチ円直径 250 の円を `CENTER` に描き、その上の 22.5° から 45° おきに 8 か所、M20 ボルト用のキリ穴（JIS B 1001 の 2 級）を置く。穴ごとの中心線は描かず、22.5° の穴に 8 個分の指示を記入する。
- 品物の縦横の中心線を、外形から用紙上 3 mm はみ出させて `CENTER` に描く。
- 寸法（画層 `THIN`、直径寸法）: 外径 ⌀300、ピッチ円直径 ⌀250、座面の外径 ⌀200、穴 ⌀150 に上の許容差 +0.5・下の許容差 0。
- 図の左上に、用紙上 5 mm の文字の MTEXT で 2 行の注記（「ボルト穴は等配とする。」「黒皮のままでよい面は除去加工しない。」）。板の厚さ 30 を外形の左上 (-150, 175) に JIS の板厚の書き方で記入する（`text`、用紙上 3.5 mm）。文字の高さは尺度に合わせ、警告が出ないようにする。
- 表題欄: 図名「{name}」、図番「{num}」、材質「SS400」。
- コマンド名は `FLANGE35`。
"""
    checks = [
        check("outer", "外径 ⌀300", "CIRCLE", layer="OUTLINE", radius=150, centers=[(0, 0)]),
        check("face", "座面 ⌀200", "CIRCLE", layer="OUTLINE", radius=100, centers=[(0, 0)]),
        check("bore", "穴 ⌀150", "CIRCLE", layer="OUTLINE", radius=75, centers=[(0, 0)]),
        check("pcd", "ピッチ円 ⌀250", "CIRCLE", layer="CENTER", radius=125, centers=[(0, 0)]),
        check("holes", "⌀22 の穴 8 個（22.5° から 45° おき）", "CIRCLE", layer="OUTLINE", radius=11, count=8,
              centers=holes),
        check("axis", "横の中心線（用紙上 3 mm = 6 はみ出す）", "LINE", layer="CENTER",
              endpoints=[(-156, 0), (156, 0)]),
        check("callout", "8 個分のキリの指示", "DIMENSION", layer="THIN", text_contains="8×", measures=22),
        check("dim-300", "⌀300", "DIMENSION", layer="THIN", measures=300),
        check("dim-250", "⌀250", "DIMENSION", layer="THIN", measures=250),
        check("dim-200", "⌀200", "DIMENSION", layer="THIN", measures=200),
        check("dim-150", "⌀150 の許容差 +0.5 / 0", "DIMENSION", layer="THIN", measures=150,
              text_contains="\\S+0.5^0;"),
        check("notes", "注記", "MTEXT", layer="THIN", text_contains="等配"),
        check("thickness", "板厚 t30", "TEXT", layer="THIN", text_contains="t30"),
    ] + title_checks(name, num)
    return "35-large-flange-1to2", prompt, s, checks
