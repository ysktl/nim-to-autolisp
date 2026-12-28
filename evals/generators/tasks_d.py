"""Tasks 36-40."""
import math
from lib import Spec, check, title_checks, P, polar, r6

TASKS = []


def task(fn):
    TASKS.append(fn)
    return fn


def meta(name, num, mat):
    return {"name": name, "number": num, "material": mat, "drawnBy": "eval", "date": "2026-12-28"}


@task
def t36():
    name, num = "段付きブロック", "E-036"
    s = Spec("STEP36", "A4", title=meta(name, num, "FC200"))
    v = [(-100, -20), (20, -20), (20, 10), (0, 30), (-40, 30), (-40, 20), (-100, 20)]
    s.poly(v)
    s.part(type="surface", at=(-20, 30), value="Ra 1.6")
    s.part(type="surface", at=(-70, 20), process="no-removal")
    s.part(type="surface", at=(20, -5), angle={"deg": 0}, value="Ra 3.2")
    s.part(type="surface", at=(10, 20), angle={"deg": 45}, process="any", value="Ra 6.3")
    s.dim((-100, -20), (20, -20), (-40, -40), "horizontal")
    s.dim((20, -20), (0, 30), (45, 5), "vertical")
    s.dim((-100, -20), (-100, 20), (-115, 0), "vertical")
    s.dim((-100, 20), (-40, 20), (-70, 45), "horizontal")
    s.dim((-40, 30), (0, 30), (-20, 52), "horizontal")
    s.part(type="leader", points=[P(10, 20), P(28, 40), P(40, 40)], text="C20")
    prompt = f"""段付きの鋳物ブロックの正面図に、面ごとに違う表面性状を指示した図面を、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 外形は閉じたポリライン 1 本（`OUTLINE`）で、頂点は順に (-100, -20)、(20, -20)、(20, 10)、(0, 30)、(-40, 30)、(-40, 20)、(-100, 20)。右上は C20 の面取り（45°）。
- 表面性状の図示記号を 4 つ:
  - 上の段の上面 (-20, 30) に、上向きで除去加工の `Ra 1.6`。
  - 下の段の上面 (-70, 20) に、上向きで除去加工をしない面（鋳肌）の記号。値は書かない。
  - 右側面 (20, -5) に、右向きで除去加工の `Ra 3.2`。
  - 面取りの面の中点 (10, 20) に、面と直角の向き（45°）で、加工方法を問わない記号の `Ra 6.3`。
- 寸法（画層 `THIN`）: 全幅 120、全高 50、下の段の高さ 40、下の段の幅 60、上の段の幅 40。
- 面取りに引出線で `C20` を記入する（矢印は面取りの面の中点）。
- 表題欄: 図名「{name}」、図番「{num}」、材質「FC200」。
- コマンド名は `STEP36`。
"""
    h1 = 10 / 7 * 3.5
    checks = [
        check("outline", "外形", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=v),
        check("ra-1.6", "Ra 1.6", "TEXT", layer="THIN", text_contains="Ra 1.6"),
        check("ra-3.2", "Ra 3.2", "TEXT", layer="THIN", text_contains="Ra 3.2"),
        check("ra-6.3", "Ra 6.3", "TEXT", layer="THIN", text_contains="Ra 6.3"),
        check("no-removal", "除去加工をしない記号の円", "CIRCLE", layer="THIN", radius=h1 / 3, count=1,
              centers=[(-70, 20 + 2 * h1 / 3)]),
        check("dim-120", "全幅 120", "DIMENSION", layer="THIN", measures=120),
        check("dim-50", "全高 50", "DIMENSION", layer="THIN", measures=50),
        check("dim-60", "下の段の幅 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-40", "高さ 40 と上の段の幅 40", "DIMENSION", layer="THIN", measures=40, count=2),
        check("chamfer", "C20 の指示", "MTEXT", layer="THIN", text_contains="C20"),
    ] + title_checks(name, num)
    return "36-surface-texture-faces", prompt, s, checks


@task
def t37():
    name, num = "レバー", "E-037"
    s = Spec("LEVER37", "A4", title=meta(name, num, "S45C"))
    a, b = (-60, 0), (40, 0)
    th = math.degrees(math.acos((20 - 12) / 100))
    s.arc(a, 20, th, 360 - th)
    s.arc(b, 12, -th, th)
    ua, ub = polar(a, 20, th), polar(b, 12, th)
    la, lb = polar(a, 20, -th), polar(b, 12, -th)
    s.line(ua, ub, "OUTLINE")
    s.line(la, lb, "OUTLINE")
    s.circle(a, 8)
    s.circle(b, 5)
    s.line((-83, 0), (55, 0), "CENTER")
    s.line((-60, -23), (-60, 23), "CENTER")
    s.line((40, -15), (40, 15), "CENTER")
    s.dim(a, b, (-10, -35), "horizontal", tol={"plusMinus": 0.1})
    s.drad(a, 20, 135)
    s.drad(b, 12, 45)
    s.ddia(a, 8, 225, tol={"fit": "H7"})
    s.ddia(b, 5, 300)
    prompt = f"""レバーの正面図を、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 大きいボスの中心を (-60, 0)、小さいボスの中心を (40, 0) に置く。大きいボスは R20、小さいボスは R12。
- 2 つのボスの外側を、両方の円に接する上下 2 本の直線で結ぶ。外形は接点で区切った円弧 2 つと直線 2 本（`OUTLINE`）で描く。接点の位置は自分で計算する。
- 大きいボスに ⌀16、小さいボスに ⌀10 の穴（`OUTLINE` の円）。
- 中心線（`CENTER`）: 両ボスを通る横の線を外形から 3 mm 出し、各ボスの縦の線を外形から 3 mm 出す。
- 寸法（画層 `THIN`）: 中心間 100 に ±0.1、R20 と R12（半径寸法）、⌀16 にはめあい H7、⌀10。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S45C」。
- コマンド名は `LEVER37`。
"""
    checks = [
        check("boss-a", "R20 の円弧", "ARC", layer="OUTLINE", radius=20, centers=[a]),
        check("boss-b", "R12 の円弧", "ARC", layer="OUTLINE", radius=12, centers=[b]),
        check("tangent-upper", "上の接線（両円に接する）", "LINE", layer="OUTLINE", endpoints=[ua, ub]),
        check("tangent-lower", "下の接線", "LINE", layer="OUTLINE", endpoints=[la, lb]),
        check("hole-a", "⌀16 の穴", "CIRCLE", layer="OUTLINE", radius=8, centers=[a]),
        check("hole-b", "⌀10 の穴", "CIRCLE", layer="OUTLINE", radius=5, centers=[b]),
        check("dim-100", "中心間 100±0.1", "DIMENSION", layer="THIN", measures=100, text_contains="%%p0.1"),
        check("dim-r20", "R20", "DIMENSION", layer="THIN", measures=20),
        check("dim-r12", "R12", "DIMENSION", layer="THIN", measures=12),
        check("dim-h7", "⌀16H7", "DIMENSION", layer="THIN", measures=16, text_contains="H7"),
        check("dim-10", "⌀10", "DIMENSION", layer="THIN", measures=10),
    ] + title_checks(name, num)
    return "37-lever-tangent-arcs", prompt, s, checks


@task
def t38():
    name, num = "焼入れプレート", "E-038"
    s = Spec("PLATE38", "A4", title=meta(name, num, "S50C"))
    s.layers = [{"name": "SPECIAL", "linetype": "JIS_CENTER"}]
    s.rect(-50, -25, 50, 25)
    for (x, y) in [(-35, -12), (35, -12)]:
        kw = {"callout": {"count": 2, "angle": {"deg": 225}}} if x < 0 else {}
        s.part(type="hole", center=(x, y), bolt="M6", **kw)
    e = s.line((-30, 27), (30, 27), "SPECIAL")
    e["lineweight"] = 50
    s.dim((-30, 27), (30, 27), (0, 38), "horizontal")
    s.dim((-50, 25), (-30, 27), (-40, 38), "horizontal")
    s.dim((-50, -25), (50, -25), (0, -42), "horizontal")
    s.dim((50, -25), (50, 25), (65, 0), "vertical")
    s.dim((-35, -12), (35, -12), (0, -35), "horizontal")
    s.part(type="leader", points=[P(20, 27), P(35, 50), P(50, 50)], text="高周波焼入れ HRC50〜55")
    s.mtext("注記\\P1. 指示のない面取りは C0.5 とする。\\P2. 普通公差は JIS B 0405 の中級（m）とする。",
            (-130, 85), 3.5)
    prompt = f"""上面の一部に焼入れを指示したプレートを、JIS の A4 図面（横置き、尺度 1:1）に描いてください。

- 100 × 50 の板。中心を原点に置き、外形は閉じたポリラインで `OUTLINE`。
- (±35, -12) に M6 ボルト用のキリ穴（JIS B 1001 の 2 級）を 2 個。左の穴に 2 個分の指示を記入する。
- 上面の x = -30〜30 を高周波焼入れする。特殊な加工をする範囲を示す線（太い一点鎖線）として、外形から少し離した y = 27 に `line` を 1 本引く。そのための画層 `SPECIAL` を `layers` で宣言し（線種は図枠が持つ一点鎖線 `JIS_CENTER`）、線の太さは線ごとに 0.5 mm（`lineweight` 50）にする。
- 寸法（画層 `THIN`）: 焼入れ範囲の長さ 60 と、板の左端からの位置 20、幅 100、高さ 50、穴の間隔 70。
- 焼入れの線に引出線で「高周波焼入れ HRC50〜55」と書く。
- 図の左上 (-130, 85) に、用紙上 3.5 mm の MTEXT で注記を書く: 「注記」「1. 指示のない面取りは C0.5 とする。」「2. 普通公差は JIS B 0405 の中級（m）とする。」の 3 行。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S50C」。
- コマンド名は `PLATE38`。
"""
    checks = [
        check("outline", "100 × 50 の外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-50, -25), (50, -25), (50, 25), (-50, 25)]),
        check("layer", "画層 SPECIAL（一点鎖線）", "LAYER", name="SPECIAL"),
        check("special", "焼入れ範囲を示す線", "LINE", layer="SPECIAL", endpoints=[(-30, 27), (30, 27)]),
        check("holes", "⌀6.6 の穴 2 個", "CIRCLE", layer="OUTLINE", radius=3.3, count=2,
              centers=[(-35, -12), (35, -12)]),
        check("callout", "2 個分のキリの指示", "DIMENSION", layer="THIN", text_contains="2×", measures=6.6),
        check("dim-60", "焼入れ範囲 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-20", "焼入れ範囲の位置 20", "DIMENSION", layer="THIN", measures=20),
        check("dim-100", "幅 100", "DIMENSION", layer="THIN", measures=100),
        check("dim-50", "高さ 50", "DIMENSION", layer="THIN", measures=50),
        check("dim-70", "穴の間隔 70", "DIMENSION", layer="THIN", measures=70),
        check("note-hardening", "焼入れの指示", "MTEXT", layer="THIN", text_contains="高周波焼入れ"),
        check("notes", "普通公差の注記", "MTEXT", layer="THIN", text_contains="JIS B 0405"),
    ] + title_checks(name, num)
    return "38-hardening-notes", prompt, s, checks


@task
def t39():
    name, num = "止め輪溝付き軸", "E-039"
    s = Spec("GROOVE39", "A3", title=meta(name, num, "S45C"))
    v = [(-120, -8), (-120, 8), (-80, 8), (-80, 7.6), (-78.9, 7.6), (-78.9, 8), (-60, 8), (-60, -8),
         (-78.9, -8), (-78.9, -7.6), (-80, -7.6), (-80, -8)]
    s.poly(v)
    s.line((-80, 7.6), (-80, -7.6), "OUTLINE")
    s.line((-78.9, 7.6), (-78.9, -7.6), "OUTLINE")
    s.line((-123, 0), (-57, 0), "CENTER")
    s.circle((-79.45, 8), 6, "THIN")
    s.text("B", (-77, 16), 5)
    k, o = 5, (40, 40)

    def m(p):
        return (o[0] + k * (p[0] + 79.45), o[1] + k * (p[1] - 8))
    dv = [(-85, 8), (-80, 8), (-80, 7.6), (-78.9, 7.6), (-78.9, 8), (-74, 8)]
    s.poly([m(p) for p in dv], closed=False)
    s.line(m((-80, 7.6)), m((-80, 5)), "OUTLINE")
    s.line(m((-78.9, 7.6)), m((-78.9, 5)), "OUTLINE")
    s.text("B (5:1)", (25, 60), 5)
    s.dim(m((-80, 7.6)), m((-78.9, 7.6)), (o[0], o[1] - 15), "horizontal", text="1.1",
          tol={"upper": 0.14, "lower": 0})
    s.dim(m((-78.9, 8)), m((-78.9, 7.6)), (o[0] + 22, o[1]), "vertical", text="0.4")
    s.dim((-120, 8), (-120, -8), (-135, 0), "vertical", text="%%c<>", tol={"fit": "h7"})
    s.dim((-120, 8), (-60, 8), (-90, 25), "horizontal")
    s.dim((-120, -8), (-80, -8), (-100, -18), "horizontal")
    prompt = f"""止め輪の溝がある軸を、JIS の A3 図面（横置き、尺度 1:1）に描き、溝の部分を部分拡大図（5:1）で示してください。

- 軸は ⌀16 × 60。軸線を X 軸に合わせ、左端面の中心を (-120, 0) に置く。左端から 40 の位置（x = -80〜-78.9）に、幅 1.1・深さ 0.4（溝の底の径 ⌀15.2）の溝。
- 外形は溝を含めた閉じたポリライン 1 本（`OUTLINE`）。溝の両側の壁を、溝の底の径の範囲で `OUTLINE` の縦線として描く。軸線は両端から 3 mm 出して `CENTER`。
- 拡大する範囲を、上側の溝の中央 (-79.45, 8) を中心とする半径 6 の細い円（画層 `THIN`）で囲み、円の右上 (-77, 16) に文字 `B`（用紙上 5 mm、`THIN`）。
- 部分拡大図: 点 (-79.45, 8) を (40, 40) に移し、5 倍にして描く。範囲は x = -85〜-74 の上側の輪郭（開いたポリライン 1 本、`OUTLINE`）と、溝の両壁を輪郭から y = 5 まで（拡大前の座標）`OUTLINE` の線で。拡大図の上 (25, 60) に `B (5:1)`（用紙上 5 mm）。
- 拡大図の寸法は、拡大図の図形に結び付けたうえで、実際の値を文字で書く: 溝幅 `1.1` に上の許容差 +0.14・下の許容差 0、溝の深さ `0.4`。
- 軸の寸法（画層 `THIN`）: ⌀16 にはめあい h7、全長 60、溝の位置 40。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S45C」。
- コマンド名は `GROOVE39`。
"""
    checks = [
        check("outline", "溝を含む外形", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=v),
        check("detail-mark", "拡大範囲の円", "CIRCLE", layer="THIN", radius=6, centers=[(-79.45, 8)]),
        check("detail-letter", "文字 B", "TEXT", layer="THIN", text_contains="B"),
        check("detail", "5 倍の拡大図の輪郭", "LWPOLYLINE", layer="OUTLINE", closed=False,
              vertices=[m(p) for p in dv]),
        check("detail-label", "B (5:1)", "TEXT", layer="THIN", text_contains="B (5:1)"),
        check("detail-width", "拡大図の溝幅（図では 5.5、文字は 1.1）", "DIMENSION", layer="THIN",
              measures=5.5, text_contains="1.1"),
        check("detail-width-tol", "溝幅の許容差 +0.14 / 0", "DIMENSION", layer="THIN",
              text_contains="\\S+0.14^0;"),
        check("detail-depth", "拡大図の溝の深さ（図では 2、文字は 0.4）", "DIMENSION", layer="THIN",
              measures=2, text_contains="0.4"),
        check("dim-h7", "⌀16h7", "DIMENSION", layer="THIN", measures=16, text_contains="h7"),
        check("dim-60", "全長 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-40", "溝の位置 40", "DIMENSION", layer="THIN", measures=40),
    ] + title_checks(name, num)
    return "39-groove-detail-view", prompt, s, checks


@task
def t40():
    name, num = "ギヤケースカバー", "E-040"
    s = Spec("GCOVER40", "A3", title=meta(name, num, "FC250"))
    c = (-90, 10)
    v = [(-160, -40), (-20, -40), (-10, -30), (-10, 50), (-20, 60), (-160, 60), (-170, 50), (-170, -30)]
    s.poly(v)
    s.circle(c, 20)
    s.line((-173, 10), (-7, 10), "CENTER")
    s.line((-90, -43), (-90, 63), "CENTER")
    cb = [(-150, -20), (-30, -20), (-30, 40), (-150, 40)]
    for i, h in enumerate(cb):
        kw = {"callout": {"count": 4, "angle": {"deg": 135}}} if i == 3 else {}
        s.part(type="hole", center=h, bolt="M8", counterbore={}, **kw)
    for i, h in enumerate([(-130, 10), (-50, 10)]):
        kw = {"callout": {"count": 2, "angle": {"deg": 45}}} if i == 1 else {}
        s.part(type="hole", center=h, thread="M6", depth=12, centerLines=False, **kw)
    # cutting plane marks
    s.line((-90, 63), (-90, 68), "OUTLINE")
    s.line((-90, -43), (-90, -48), "OUTLINE")
    s.part(type="leader", points=[P(-98, 66), P(-90, 66)])
    s.part(type="leader", points=[P(-98, -46), P(-90, -46)])
    s.text("A", (-104, 70), 5)
    s.text("A", (-104, -56), 5)
    # section A-A on the right
    up = [(10, 30), (30, 30), (30, 60), (10, 60)]
    lo = [(10, -40), (30, -40), (30, -10), (10, -10)]
    s.poly(up)
    s.poly(lo)
    s.hatch([up, lo])
    s.line((7, 10), (33, 10), "CENTER")
    s.text("A-A", (12, 72), 5)
    s.part(type="datum", at=(20, -10), angle={"deg": 90}, letter="A")
    s.add({"type": "gtol", "layer": "THIN", "at": P(-60, 85), "symbol": "position", "diameter": True,
           "value": "0.2", "datums": ["A"], "leader": [P(-150, 85), P(-150, 47)]})
    s.add({"type": "gtol", "layer": "THIN", "at": P(45, 85), "symbol": "flatness", "value": "0.05",
           "leader": [P(5, 85), P(5, 75), P(10, 55)]})
    s.part(type="surface", at=(30, 45), angle={"deg": 0}, value="Ra 6.3")
    s.part(type="surface", at=(20, 30), angle={"deg": -90}, value="Ra 1.6")
    s.dim((-170, -30), (-10, -30), (-90, -62), "horizontal")
    s.dim((-160, -40), (-160, 60), (-188, 10), "vertical")
    s.dim((-150, -20), (-30, -20), (-90, -52), "horizontal")
    s.dim((-150, -20), (-150, 40), (-180, 10), "vertical")
    s.ddia(c, 20, 45, tol={"fit": "H7"})
    s.dim((10, -40), (30, -40), (20, -55), "horizontal")
    s.dim((-130, 10), (-50, 10), (-90, 25), "horizontal")
    s.part(type="leader", points=[P(-165, 55), P(-185, 75), P(-195, 75)], text="4×C10")
    s.mtext("注記\\P1. 指示のない鋳物の角は R3 とする。\\P2. 合わせ面は黒皮を残さない。", (-195, 130), 3.5)
    prompt = f"""ギヤケースのカバーを、JIS の A3 図面（横置き、尺度 1:1）に、正面図と A-A 断面図（右側面図の位置）で描いてください。今までの課題の要素をすべて使う総合課題です。

- 正面図: 160 × 100 の板で 4 隅に C10。中心（軸受穴の中心）を (-90, 10) に置き、外形は閉じたポリライン 1 本（`OUTLINE`）。品物の縦横の中心線は外形から 3 mm 出す（`CENTER`）。
- 中央に軸受穴 ⌀40（はめあい H7）。
- (-150, -20)、(-30, -20)、(-30, 40)、(-150, 40) に、M8 の六角穴付きボルト用の座ぐり穴（JIS の寸法）。左上の穴に 4 個分の指示。
- (-130, 10) と (-50, 10) に M6 のめねじ（深さ 12、略画法、穴ごとの中心線なし）。右の穴に 2 個分の指示。
- 切断線: 正面図の縦の中心線（x = -90）を切断面とし、両端に太い線（`OUTLINE`、y = 63〜68 と -43〜-48）、見る向き（左向き）を示す矢印（引出線、(-98, 66)→(-90, 66) と (-98, -46)→(-90, -46)、矢印は左端）、文字 `A` を (-104, 70) と (-104, -56) に（用紙上 5 mm）。
- A-A 断面図: 板厚 20 で x = 10〜30。上の切り口 y = 30〜60、下の切り口 y = -40〜-10 をそれぞれ閉じたポリラインで `OUTLINE`、1 つのハッチングで埋める。軸線を 3 mm 出して `CENTER`。断面図の上 (12, 72) に `A-A`。
- 断面図の穴の下側 (20, -10) をデータム A（三角形は上向き）。
- 座ぐり穴の位置度 ⌀0.2（データム A）の枠を (-60, 85) に置き、(-150, 85) を経て左上の座ぐり (-150, 47) を指す引出線。
- 合わせ面（断面図の左の面 x = 10）の平面度 0.05 の枠を (45, 85) に置き、(5, 85)、(5, 75) を経て (10, 55) を指す引出線。
- 表面性状: 断面図の右の面 (30, 45) に右向き `Ra 6.3`、断面図の軸受穴の面（上の切り口の下面）(20, 30) に下向き `Ra 1.6`（どちらも除去加工）。
- 寸法（画層 `THIN`）: 幅 160、高さ 100、座ぐり穴の間隔 120 と 60、軸受穴 ⌀40H7、めねじの間隔 80、断面図の板厚 20。
- 面取りに引出線で `4×C10`、図の左上 (-195, 130) に MTEXT の注記 2 行（用紙上 3.5 mm、「指示のない鋳物の角は R3 とする。」「合わせ面は黒皮を残さない。」）。
- 表題欄: 図名「{name}」、図番「{num}」、材質「FC250」。
- コマンド名は `GCOVER40`。
"""
    checks = [
        check("outline", "C10 付きの外形", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=v),
        check("bore", "軸受穴 ⌀40", "CIRCLE", layer="OUTLINE", radius=20, centers=[c]),
        check("drills", "⌀9 のキリ 4 個", "CIRCLE", layer="OUTLINE", radius=4.5, count=4, centers=cb),
        check("cbores", "⌀14 の座ぐり 4 個", "CIRCLE", layer="OUTLINE", radius=7, count=4, centers=cb),
        check("taps", "M6 の谷の径の円 2 個", "CIRCLE", layer="OUTLINE", radius=2.4585, count=2,
              centers=[(-130, 10), (-50, 10)]),
        check("cut-upper", "断面の上の切り口", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=up),
        check("cut-lower", "断面の下の切り口", "LWPOLYLINE", layer="OUTLINE", closed=True, vertices=lo),
        check("hatch", "断面のハッチング", "HATCH", layer="THIN", name="ANSI31"),
        check("cut-mark", "切断線の上端の太い線", "LINE", layer="OUTLINE", endpoints=[(-90, 63), (-90, 68)]),
        check("section-label", "A-A", "TEXT", layer="THIN", text_contains="A-A"),
        check("position", "位置度 ⌀0.2 A", "TOLERANCE", layer="THIN",
              text_contains="{\\Fgdt;j}%%v{\\Fgdt;n}0.2%%v%%vA"),
        check("flatness", "平面度 0.05", "TOLERANCE", layer="THIN", text_contains="{\\Fgdt;c}%%v0.05"),
        check("ra-6.3", "Ra 6.3", "TEXT", layer="THIN", text_contains="Ra 6.3"),
        check("ra-1.6", "Ra 1.6", "TEXT", layer="THIN", text_contains="Ra 1.6"),
        check("callout-cbore", "4 個の深ザグリの指示", "DIMENSION", layer="THIN", text_contains="深ザグリ"),
        check("callout-tap", "2×M6深さ12", "DIMENSION", layer="THIN", text_contains="2×M6深さ12"),
        check("dim-160", "幅 160", "DIMENSION", layer="THIN", measures=160),
        check("dim-100", "高さ 100", "DIMENSION", layer="THIN", measures=100),
        check("dim-120", "穴の間隔 120", "DIMENSION", layer="THIN", measures=120),
        check("dim-60", "穴の間隔 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-h7", "⌀40H7", "DIMENSION", layer="THIN", measures=40, text_contains="H7"),
        check("dim-80", "めねじの間隔 80", "DIMENSION", layer="THIN", measures=80),
        check("dim-20", "板厚 20", "DIMENSION", layer="THIN", measures=20),
        check("notes", "注記", "MTEXT", layer="THIN", text_contains="黒皮"),
    ] + title_checks(name, num)
    return "40-gear-case-cover", prompt, s, checks
