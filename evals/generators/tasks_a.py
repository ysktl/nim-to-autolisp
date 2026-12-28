"""Tasks 21-25."""
from lib import Spec, check, title_checks, P

TASKS = []


def task(fn):
    TASKS.append(fn)
    return fn


@task
def t21():
    name, num = "軸受ブロック", "E-021"
    s = Spec("BRGBLOCK", "A3", title={"name": name, "number": num, "material": "FC200",
                                     "drawnBy": "eval", "date": "2026-12-28"})
    # front view
    s.rect(-120, -20, -40, 40)
    s.circle((-80, 10), 12.5)
    s.centre_cross((-80, 10), 12.5)
    for x in (-112.5, -103.5, -56.5, -47.5):
        s.line((x, -20), (x, 40), "HIDDEN")
    for x in (-108, -52):
        s.line((x, -23), (x, 43), "CENTER")
    # top view, 20 above
    s.rect(-120, 60, -40, 100)
    s.part(type="hole", center=(-108, 80), dia=9, callout={"count": 2, "angle": {"deg": 135}})
    s.part(type="hole", center=(-52, 80), dia=9)
    for x in (-92.5, -67.5):
        s.line((x, 60), (x, 100), "HIDDEN")
    s.line((-80, 57), (-80, 103), "CENTER")
    # right side view, 20 to the right
    s.rect(-20, -20, 20, 40)
    for y in (-2.5, 22.5):
        s.line((-20, y), (20, y), "HIDDEN")
    s.line((-23, 10), (23, 10), "CENTER")
    for x in (-4.5, 4.5):
        s.line((x, -20), (x, 40), "HIDDEN")
    s.line((0, -23), (0, 43), "CENTER")
    # dimensions
    s.dim((-120, -20), (-40, -20), (-80, -35), "horizontal")
    s.dim((-120, -20), (-120, 40), (-135, 10), "vertical")
    s.ddia((-80, 10), 12.5, 45)
    s.dim((-20, -20), (20, -20), (0, -35), "horizontal")
    s.dim((20, -20), (23, 10), (35, -5), "vertical")
    s.dim((-108, 80), (-52, 80), (-80, 115), "horizontal")
    s.dim((-120, 100), (-108, 80), (-114, 115), "horizontal")
    prompt = f"""軸受ブロックの三面図を、JIS の A3 図面（横置き、尺度 1:1）に第三角法で描いてください。

- 品物は幅 80（X）× 高さ 60（Y）× 奥行き 40 の直方体。正面図の外形は左下を (-120, -20) に置き、閉じたポリラインで画層 `OUTLINE`。
- 幅の中央、底面から高さ 30 の位置（中心 (-80, 10)）に、奥行き方向に貫通する ⌀25 の軸穴。正面図では円（`OUTLINE`）と、円の外へ 3 mm 出る縦横の中心線（`CENTER`）。
- 上から下へ貫通する ⌀9 のキリ穴を 2 個、左右の端面からそれぞれ 12 mm、奥行きの中央に置く。
- 平面図は正面図の上に 20 mm、右側面図は正面図の右に 20 mm 離して置く（どちらも外形は閉じたポリラインで `OUTLINE`）。
- 見えない穴の輪郭は、どのビューでもかくれ線（画層 `HIDDEN`、1 本ずつ `line`）で端から端まで描く。かくれ線になる穴には、その穴の中心線を外形から 3 mm 出して `CENTER` に描く。
- 平面図のキリ穴は円と中心線で描き、2 個分の穴の指示（2×⌀9 キリ）を記入する。
- 寸法（画層 `THIN`）: 幅 80 と高さ 60（正面図）、奥行き 40 と軸穴の高さ 30（右側面図）、軸穴 ⌀25（直径寸法）、キリ穴の間隔 56 と端からの距離 12（平面図）。
- 表題欄: 図名「{name}」、図番「{num}」、材質「FC200」。
- コマンド名は `BRGBLOCK`。
"""
    checks = [
        check("front", "正面図の外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-120, -20), (-40, -20), (-40, 40), (-120, 40)]),
        check("top", "平面図の外形（正面図の上 20）", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-120, 60), (-40, 60), (-40, 100), (-120, 100)]),
        check("side", "右側面図の外形（正面図の右 20）", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-20, -20), (20, -20), (20, 40), (-20, 40)]),
        check("bore", "⌀25 の軸穴", "CIRCLE", layer="OUTLINE", radius=12.5, centers=[(-80, 10)]),
        check("holes", "平面図の ⌀9 のキリ穴 2 個", "CIRCLE", layer="OUTLINE", radius=4.5, count=2,
              centers=[(-108, 80), (-52, 80)]),
        check("hidden-front", "正面図のキリ穴のかくれ線", "LINE", layer="HIDDEN",
              endpoints=[(-112.5, -20), (-112.5, 40)]),
        check("hidden-top", "平面図の軸穴のかくれ線", "LINE", layer="HIDDEN",
              endpoints=[(-92.5, 60), (-92.5, 100)]),
        check("hidden-side", "右側面図の軸穴のかくれ線", "LINE", layer="HIDDEN",
              endpoints=[(-20, 22.5), (20, 22.5)]),
        check("hidden-count", "かくれ線 10 本", "LINE", layer="HIDDEN", count=10),
        check("dim-80", "幅 80", "DIMENSION", layer="THIN", measures=80),
        check("dim-60", "高さ 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-40", "奥行き 40", "DIMENSION", layer="THIN", measures=40),
        check("dim-30", "軸穴の高さ 30", "DIMENSION", layer="THIN", measures=30),
        check("dim-25", "軸穴 ⌀25", "DIMENSION", layer="THIN", measures=25),
        check("dim-56", "キリ穴の間隔 56", "DIMENSION", layer="THIN", measures=56),
        check("callout", "2×⌀9 キリの指示", "DIMENSION", layer="THIN", text_contains="2×", measures=9),
    ] + title_checks(name, num)
    return "21-bearing-block-3view", prompt, s, checks


@task
def t22():
    name, num = "伝動軸", "E-022"
    s = Spec("SHAFT22", "A3", title={"name": name, "number": num, "material": "S45C",
                                    "drawnBy": "eval", "date": "2026-12-28"})
    s.poly([(-120, -9), (-120, 9), (-119, 10), (-90, 10), (-90, 15), (-81, 15), (-81, 11),
            (-49, 11), (-49, 15), (-40, 15), (-40, 20), (-20, 20), (-20, 15), (29, 15), (30, 14),
            (30, -14), (29, -15), (-20, -15), (-20, -20), (-40, -20), (-40, -15), (-90, -15),
            (-90, -10), (-119, -10)])
    s.line((-119, 10), (-119, -10), "OUTLINE")
    s.line((-90, 10), (-90, -10), "OUTLINE")
    s.line((-40, 15), (-40, -15), "OUTLINE")
    s.line((-20, 15), (-20, -15), "OUTLINE")
    s.line((29, 15), (29, -15), "OUTLINE")
    s.line((-123, 0), (33, 0), "CENTER")
    s.part(type="thread", **{"from": (-120, 0), "to": (-95, 0)}, size="M20")
    # section on the extension of the cutting line
    s.line((-65, 20), (-65, -57), "CENTER")
    s.part(type="keyway", center=(-65, -75), dia=30, on="shaft", hatch=True)
    # dimensions
    for a, b in [((-120, 9), (-90, 15)), ((-90, 15), (-40, 20)), ((-40, 20), (-20, 20)),
                 ((-20, 20), (30, 14))]:
        s.dim(a, b, ((a[0] + b[0]) / 2, 32), "horizontal")
    s.dim((-120, 9), (30, 14), (-45, 42), "horizontal")
    s.dim((-81, 11), (-49, 11), (-65, 25), "horizontal")
    s.dim((-90, 10), (-90, -10), (-132, 0), "vertical", text="M20")
    s.dim((-40, 15), (-40, -15), (-60, 0), "vertical", text="%%c<>")
    s.dim((-20, 20), (-20, -20), (-30, 0), "vertical", text="%%c<>")
    s.dim((-20, 15), (-20, -15), (8, 0), "vertical", text="%%c<>", tol={"fit": "k6"})
    s.dim((-69, -64), (-61, -64), (-65, -50), "horizontal", tol={"fit": "N9"})
    s.part(type="leader", points=[P(-119.5, 9.5), P(-128, 18), P(-136, 18)], text="C1")
    s.part(type="leader", points=[P(29.5, 14.5), P(37, 22), P(45, 22)], text="C1")
    prompt = f"""伝動軸の側面図と、キー溝の断面図を、JIS の A3 図面（横置き、尺度 1:1）に描いてください。

- 軸線を X 軸に合わせ、左端面の中心を (-120, 0) に置く。左から M20 のおねじ部 × 30、⌀30 × 50、⌀40 × 20、⌀30 × 50（軸受部、全長 150）。
- 両端に C1 の面取り。外形は面取りを含めた閉じたポリライン 1 本で画層 `OUTLINE`。面取りの稜線（x = -119 と x = 29）と 3 つの段の線を、それぞれの細い側の径の範囲で `OUTLINE` の縦線として描く。
- M20 の部分は、左端から完全ねじ部の長さ 25 を JIS の略画法で描く（谷の径の細線と、完全ねじ部の終わりの太線）。
- 2 段目（⌀30 × 50）の上側に、JIS B 1301 の平行キー（普通形）用のキー溝を、長さ 32 で 2 段目の中央に置く。側面図では外形の上辺を、溝の範囲で溝の深さ（t1）まで下げて描く。
- キー溝の中央 x = -65 で切った断面図を、切断線の延長上で軸の下に置く（中心 (-65, -75)、溝は上向き、切り口にハッチング）。切断線は軸の上端 y = 20 から断面図の中心線の上端 y = -57 まで、画層 `CENTER` の縦線 1 本で描く。
- 軸線を両端から 3 mm はみ出させて `CENTER` に描く。
- 寸法（画層 `THIN`）: 各段の長さ 30・50・20・50 と全長 150（軸の上側）、キー溝の長さ 32、おねじの呼び M20、⌀30 と ⌀40、軸受部の ⌀30 にはめあい k6、断面図の溝幅 8 にはめあい N9。
- 両端の面取りに、引出線で `C1` を記入する。
- 表題欄: 図名「{name}」、図番「{num}」、材質「S45C」。
- コマンド名は `SHAFT22`。
"""
    yc = -75 + 14.456832
    checks = [
        check("outline", "面取りとキー溝を含む外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-120, -9), (-120, 9), (-119, 10), (-90, 10), (-90, 15), (-81, 15), (-81, 11),
                        (-49, 11), (-49, 15), (-40, 15), (-40, 20), (-20, 20), (-20, 15), (29, 15), (30, 14),
                        (30, -14), (29, -15), (-20, -15), (-20, -20), (-40, -20), (-40, -15), (-90, -15),
                        (-90, -10), (-119, -10)]),
        check("thread-minor", "M20 の谷の径の細線（完全ねじ部 25）", "LINE", layer="THIN",
              endpoints=[(-120, 8.647), (-95, 8.647)]),
        check("thread-end", "完全ねじ部の終わりの太線", "LINE", layer="OUTLINE",
              endpoints=[(-95, -10), (-95, 10)]),
        check("section-notch", "断面図のキー溝（幅 8、深さ 4）", "LWPOLYLINE", layer="OUTLINE",
              vertices=[(-69, yc), (-69, -64), (-61, -64), (-61, yc)]),
        check("section-hatch", "断面のハッチング", "HATCH", layer="THIN", name="ANSI31"),
        check("cutting-line", "切断線", "LINE", layer="CENTER", endpoints=[(-65, 20), (-65, -57)]),
        check("dim-150", "全長 150", "DIMENSION", layer="THIN", measures=150),
        check("dim-32", "キー溝の長さ 32", "DIMENSION", layer="THIN", measures=32),
        check("dim-20", "⌀40 の段の長さ 20", "DIMENSION", layer="THIN", measures=20),
        check("dim-m20", "おねじの呼び M20", "DIMENSION", layer="THIN", measures=20, text_contains="M20"),
        check("dim-k6", "⌀30k6", "DIMENSION", layer="THIN", measures=30, text_contains="k6"),
        check("dim-n9", "溝幅 8N9", "DIMENSION", layer="THIN", measures=8, text_contains="N9"),
        check("dim-40", "⌀40", "DIMENSION", layer="THIN", measures=40, text_contains="%%c"),
        check("chamfers", "C1 の指示 2 か所", "MTEXT", layer="THIN", text_contains="C1", count=2),
    ] + title_checks(name, num)
    return "22-shaft-keyseat-section", prompt, s, checks


@task
def t23():
    name, num = "ピン", "E-023"
    s = Spec("PIN5", "A4", scale="5:1", center=(10, 0),
             title={"name": name, "number": num, "material": "SUS304", "drawnBy": "eval",
                    "date": "2026-12-28"})
    s.poly([(0, -2.5), (0.5, -3), (19.5, -3), (20, -2.5), (20, 2.5), (19.5, 3), (0.5, 3), (0, 2.5)])
    s.line((0.5, 3), (0.5, -3), "OUTLINE")
    s.line((19.5, 3), (19.5, -3), "OUTLINE")
    s.line((-0.6, 0), (20.6, 0), "CENTER")
    s.circle((15, 0), 1)
    s.line((15, -1.6), (15, 1.6), "CENTER")
    s.dim((0, -2.5), (20, -2.5), (10, -7), "horizontal")
    s.dim((0, -2.5), (15, 0), (7.5, -5.4), "horizontal")
    s.dim((0.5, 3), (0.5, -3), (-4, 0), "vertical", text="%%c<>", tol={"fit": "h7"})
    s.ddia((15, 0), 1, 60)
    s.part(type="leader", points=[P(19.75, 2.75), P(22, 5.4), P(24, 5.4)], text="2×C0.5")
    s.text("尺度 5:1", (-14, 14), 5)
    prompt = f"""小さなピンを、JIS の A4 図面（横置き、尺度 5:1）に描いてください。

- 用紙の中心を (10, 0) にする（`sheet.center`）。品物は原寸で描き、尺度は図枠の側で持たせる。
- ピンは ⌀6 × 20。軸線を X 軸に合わせ、左端面の中心を原点に置く。両端に C0.5 の面取り。外形は面取りを含めた閉じたポリライン 1 本で画層 `OUTLINE`、面取りの稜線（x = 0.5 と 19.5）も `OUTLINE` の縦線で描く。
- 左端から 15 の位置に、軸と直交する ⌀2 の貫通穴。正面図では円（`OUTLINE`）と、穴の外へ用紙上 3 mm 出る縦の中心線（`CENTER`）。
- 軸線を両端から用紙上 3 mm はみ出させて `CENTER` に描く。
- 寸法（画層 `THIN`）: 全長 20、穴の位置 15、外径 ⌀6 にはめあい h7、穴 ⌀2（直径寸法）。
- 右端の面取りに引出線で `2×C0.5` を記入する。
- 図の左上に、用紙上 5 mm の文字で「尺度 5:1」と書く（画層 `THIN`）。文字の高さはすべて JIS の系列（用紙上）にそろえ、警告が出ないようにする。
- 表題欄: 図名「{name}」、図番「{num}」、材質「SUS304」。
- コマンド名は `PIN5`。
"""
    checks = [
        check("outline", "面取り付きの外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(0, -2.5), (0.5, -3), (19.5, -3), (20, -2.5), (20, 2.5), (19.5, 3), (0.5, 3), (0, 2.5)]),
        check("hole", "⌀2 の穴", "CIRCLE", layer="OUTLINE", radius=1, centers=[(15, 0)]),
        check("axis", "軸線（用紙上 3 mm = 0.6 はみ出す）", "LINE", layer="CENTER",
              endpoints=[(-0.6, 0), (20.6, 0)]),
        check("dim-20", "全長 20", "DIMENSION", layer="THIN", measures=20),
        check("dim-15", "穴の位置 15", "DIMENSION", layer="THIN", measures=15),
        check("dim-h7", "⌀6h7", "DIMENSION", layer="THIN", measures=6, text_contains="h7"),
        check("dim-2", "穴 ⌀2", "DIMENSION", layer="THIN", measures=2),
        check("chamfer", "2×C0.5 の指示", "MTEXT", layer="THIN", text_contains="2×C0.5"),
        check("scale-note", "「尺度 5:1」", "TEXT", layer="THIN", text_contains="尺度 5:1"),
    ] + title_checks(name, num)
    return "23-pin-5to1", prompt, s, checks


@task
def t24():
    name, num = "機械ベース", "E-024"
    s = Spec("MBASE", "A2", scale="1:5", title={"name": name, "number": num, "material": "SS400",
                                               "drawnBy": "eval", "date": "2026-12-28"})
    s.poly([(-580, -350), (580, -350), (600, -330), (600, 330), (580, 350), (-580, 350),
            (-600, 330), (-600, -330)])
    s.line((-615, 0), (615, 0), "CENTER")
    s.line((0, -365), (0, 365), "CENTER")
    first = True
    for y in (300, -300):
        for x in (-550, 0, 550):
            kw = {"callout": {"count": 6, "angle": {"deg": 45}}} if (x, y) == (550, 300) else {}
            s.part(type="hole", center=(x, y), bolt="M20", **kw)
    for (x, y) in [(150, 100), (-150, 100), (-150, -100), (150, -100)]:
        kw = {"callout": {"count": 4, "angle": {"deg": 45}}} if (x, y) == (150, 100) else {}
        s.part(type="hole", center=(x, y), thread="M12", depth=20, **kw)
    s.dim((-600, -330), (600, -330), (0, -420), "horizontal")
    s.dim((-550, -300), (550, -300), (0, -385), "horizontal")
    s.dim((-580, -350), (-580, 350), (-680, 0), "vertical")
    s.dim((-550, -300), (-550, 300), (-645, 0), "vertical")
    s.dim((-150, -100), (150, -100), (0, -160), "horizontal")
    s.dim((150, -100), (150, 100), (210, 0), "vertical")
    s.part(type="leader", points=[P(590, -340), P(640, -400), P(700, -400)], text="4×C20")
    s.mtext("注記\\P1. 指示のない角は糸面取りとする。\\P2. アンカーボルトは M20 を使う。",
            (-600, 520), 5)
    prompt = f"""大きな機械ベース（板）の正面図を、JIS の A2 図面（横置き、尺度 1:5）に描いてください。

- 1200 × 700 の板で、4 隅に C20 の面取り。中心を原点に置き、外形は面取りを含めた閉じたポリライン 1 本で画層 `OUTLINE`。
- 板の縦横の中心線を、外形から用紙上 3 mm はみ出させて `CENTER` に描く。
- アンカーボルト M20 用のキリ穴（JIS B 1001 の 2 級）を、x = -550, 0, 550 と y = ±300 の 6 か所に置き、1 つ（右上）に 6 個分の穴の指示を記入する。
- 中央の (±150, ±100) の 4 か所に、M12 のめねじ（深さ 20）を JIS の略画法で置き、1 つ（右上）に 4 個分の指示を記入する。
- 寸法（画層 `THIN`）: 全幅 1200、全高 700、穴の間隔 1100 と 600、めねじの間隔 300 と 200。
- 面取りに引出線で `4×C20` を記入する。
- 図の左上に、用紙上 5 mm の文字の MTEXT で 2 行の注記を書く（画層 `THIN`、例:「指示のない角は糸面取りとする。」「アンカーボルトは M20 を使う。」）。文字の高さは尺度に合わせ、警告が出ないようにする。
- 表題欄: 図名「{name}」、図番「{num}」、材質「SS400」。
- コマンド名は `MBASE`。
"""
    holes = [(x, y) for y in (300, -300) for x in (-550, 0, 550)]
    taps = [(150, 100), (-150, 100), (-150, -100), (150, -100)]
    checks = [
        check("outline", "C20 面取り付きの外形", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-580, -350), (580, -350), (600, -330), (600, 330), (580, 350), (-580, 350),
                        (-600, 330), (-600, -330)]),
        check("anchor", "⌀22 のキリ穴 6 個", "CIRCLE", layer="OUTLINE", radius=11, count=6, centers=holes),
        check("tap-minor", "M12 の谷の径（太い円）4 個", "CIRCLE", layer="OUTLINE", radius=5.053, count=4,
              centers=taps),
        check("tap-major", "M12 の呼び径の 3/4 円（細線）4 個", "ARC", layer="THIN", radius=6, count=4),
        check("axis", "横の中心線（用紙上 3 mm = 15 はみ出す）", "LINE", layer="CENTER",
              endpoints=[(-615, 0), (615, 0)]),
        check("callout-anchor", "6 個分のキリの指示", "DIMENSION", layer="THIN", text_contains="6×", measures=22),
        check("callout-tap", "4×M12深さ20 の指示", "DIMENSION", layer="THIN", text_contains="4×M12深さ20"),
        check("dim-1200", "全幅 1200", "DIMENSION", layer="THIN", measures=1200),
        check("dim-700", "全高 700", "DIMENSION", layer="THIN", measures=700),
        check("dim-1100", "穴の間隔 1100", "DIMENSION", layer="THIN", measures=1100),
        check("dim-600", "穴の間隔 600", "DIMENSION", layer="THIN", measures=600),
        check("dim-300", "めねじの間隔 300", "DIMENSION", layer="THIN", measures=300),
        check("dim-200", "めねじの間隔 200", "DIMENSION", layer="THIN", measures=200),
        check("chamfer", "4×C20 の指示", "MTEXT", layer="THIN", text_contains="C20"),
        check("notes", "2 行の注記", "MTEXT", layer="THIN", text_contains="\\P"),
    ] + title_checks(name, num)
    return "24-machine-base-1to5", prompt, s, checks


@task
def t25():
    name, num = "L形ブラケット", "E-025"
    s = Spec("LBRKT", "A4", orientation="portrait",
             title={"name": name, "number": num, "material": "SPCC", "drawnBy": "eval",
                    "date": "2026-12-28"})
    # front view
    s.line((-40, -4), (-40, 40), "OUTLINE")
    s.line((-40, 40), (-32, 40), "OUTLINE")
    s.line((-32, 40), (-32, -4), "OUTLINE")
    s.arc((-24, -4), 8, 180, 270)
    s.line((-24, -12), (40, -12), "OUTLINE")
    s.line((40, -12), (40, -20), "OUTLINE")
    s.line((40, -20), (-24, -20), "OUTLINE")
    s.arc((-24, -4), 16, 180, 270)
    for x in (10.5, 19.5):
        s.line((x, -20), (x, -12), "HIDDEN")
    s.line((15, -23), (15, -9), "CENTER")
    # top view
    s.rect(-40, 60, 40, 110)
    s.line((-32, 60), (-32, 110), "OUTLINE")
    s.part(type="hole", center=(15, 72.5), dia=9, callout={"count": 2, "angle": {"deg": 45}})
    s.part(type="hole", center=(15, 97.5), dia=9)
    # dimensions
    s.dim((-40, 40), (40, -20), (0, -35), "horizontal")
    s.dim((-40, 40), (40, -20), (60, 10), "vertical")
    s.dim((40, -12), (40, -20), (50, -16), "vertical")
    s.dim((-40, 40), (-32, 40), (-36, 48), "horizontal")
    s.drad((-24, -4), 8, 45)
    s.drad((-24, -4), 16, 225)
    s.dim((40, 60), (40, 110), (60, 85), "vertical")
    s.dim((40, 60), (15, 72.5), (50, 66.25), "vertical")
    s.dim((15, 72.5), (15, 97.5), (50, 85), "vertical")
    s.dim((-40, 110), (15, 97.5), (-12.5, 120), "horizontal")
    prompt = f"""板金の L 形ブラケットを、JIS の A4 図面（縦置き、尺度 1:1）に、正面図と平面図（第三角法）で描いてください。

- 板厚 8。正面図で、水平の脚は x = -40〜40、y = -20〜-12、垂直の脚は x = -40〜-32、上端 y = 40。
- 曲げの内側は R8、外側は R16（どちらも中心 (-24, -4)）。正面図の外形は線と円弧（`line` と `arc`）で画層 `OUTLINE` に描く。
- 平面図は正面図の上に 20 mm 離して置く。奥行きは 50。外形は閉じたポリラインで `OUTLINE`、垂直の脚の内側の面の線（x = -32）も `OUTLINE` で描く。曲げの接線は描かない。
- 水平の脚に ⌀9 のキリ穴を 2 個。平面図で、左端から 55、手前の辺（平面図の下の辺）から 12.5 と 37.5。平面図には円と中心線、2 個分の穴の指示。
- 正面図では、穴をかくれ線（`HIDDEN`、`line`）で描き、穴の中心線を外形から 3 mm 出して `CENTER` に描く。
- 寸法（画層 `THIN`）: 全幅 80、全高 60、2 か所の板厚 8、R8 と R16（半径寸法）、奥行き 50、穴の位置 12.5・25・55。
- 表題欄: 図名「{name}」、図番「{num}」、材質「SPCC」。
- コマンド名は `LBRKT`。
"""
    checks = [
        check("inner-bend", "内側 R8", "ARC", layer="OUTLINE", radius=8, centers=[(-24, -4)]),
        check("outer-bend", "外側 R16", "ARC", layer="OUTLINE", radius=16, centers=[(-24, -4)]),
        check("leg-top", "水平の脚の上面", "LINE", layer="OUTLINE", endpoints=[(-24, -12), (40, -12)]),
        check("top", "平面図の外形（正面図の上 20）", "LWPOLYLINE", layer="OUTLINE", closed=True,
              vertices=[(-40, 60), (40, 60), (40, 110), (-40, 110)]),
        check("holes", "⌀9 の穴 2 個", "CIRCLE", layer="OUTLINE", radius=4.5, count=2,
              centers=[(15, 72.5), (15, 97.5)]),
        check("hidden", "正面図の穴のかくれ線", "LINE", layer="HIDDEN", endpoints=[(10.5, -20), (10.5, -12)]),
        check("dim-80", "全幅 80", "DIMENSION", layer="THIN", measures=80),
        check("dim-60", "全高 60", "DIMENSION", layer="THIN", measures=60),
        check("dim-8", "板厚 8 の 2 か所と R8", "DIMENSION", layer="THIN", measures=8, count=3),
        check("dim-r16", "R16", "DIMENSION", layer="THIN", measures=16),
        check("dim-50", "奥行き 50", "DIMENSION", layer="THIN", measures=50),
        check("dim-55", "穴の位置 55", "DIMENSION", layer="THIN", measures=55),
        check("dim-12.5", "穴の位置 12.5", "DIMENSION", layer="THIN", measures=12.5),
        check("callout", "2 個のキリの指示", "DIMENSION", layer="THIN", text_contains="キリ"),
    ] + title_checks(name, num)
    return "25-l-bracket-portrait", prompt, s, checks
