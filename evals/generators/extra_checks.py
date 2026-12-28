"""Checks added after the removal test (mutate.py), for lines a JIS drawing
must have that the first versions did not judge."""
import math
from lib import check

EXTRA = {
    "21-bearing-block-3view": [
        check("centre-top", "平面図の軸穴の中心線（外形から 3 mm）", "LINE", layer="CENTER",
              endpoints=[(-80, 57), (-80, 103)]),
        check("centre-side", "右側面図のキリ穴の中心線", "LINE", layer="CENTER", endpoints=[(0, -23), (0, 43)]),
        check("dim-12", "端からの距離 12", "DIMENSION", layer="THIN", measures=12),
    ],
    "22-shaft-keyseat-section": [
        check("chamfer-edge", "左端の面取りの稜線", "LINE", layer="OUTLINE", endpoints=[(-119, 10), (-119, -10)]),
        check("step", "⌀40 の段の線", "LINE", layer="OUTLINE", endpoints=[(-40, 15), (-40, -15)]),
        check("axis", "軸線（両端から 3 mm）", "LINE", layer="CENTER", endpoints=[(-123, 0), (33, 0)]),
        check("dim-50", "段の長さ 50 が 2 つ", "DIMENSION", layer="THIN", measures=50, count=2),
    ],
    "23-pin-5to1": [
        check("chamfer-edge", "面取りの稜線", "LINE", layer="OUTLINE", endpoints=[(0.5, 3), (0.5, -3)]),
        check("hole-centre", "穴の中心線（用紙上 3 mm = 0.6）", "LINE", layer="CENTER",
              endpoints=[(15, -1.6), (15, 1.6)]),
    ],
    "25-l-bracket-portrait": [
        check("leg-outer", "垂直の脚の外側の線", "LINE", layer="OUTLINE", endpoints=[(-40, -4), (-40, 40)]),
        check("leg-end", "水平の脚の端面", "LINE", layer="OUTLINE", endpoints=[(40, -12), (40, -20)]),
        check("top-face", "平面図の垂直の脚の線", "LINE", layer="OUTLINE", endpoints=[(-32, 60), (-32, 110)]),
        check("hidden-count", "かくれ線 2 本", "LINE", layer="HIDDEN", count=2),
        check("dim-25", "穴の間隔 25", "DIMENSION", layer="THIN", measures=25),
    ],
    "30-pocket-blind-hole-2view": [
        check("hidden-count", "かくれ線 7 本", "LINE", layer="HIDDEN", count=7),
        check("hole-centre", "右側面図の穴の中心線", "LINE", layer="CENTER",
              endpoints=[(7, 10), (30 + 5 * math.tan(math.radians(30)) + 3, 10)]),
    ],
    "31-link-tolerances": [
        check("side-lower", "下の直線", "LINE", layer="OUTLINE", endpoints=[(-60, -15), (20, -15)]),
        check("axis", "横の中心線（外形から 3 mm）", "LINE", layer="CENTER", endpoints=[(-78, 0), (38, 0)]),
    ],
    "32-hex-flange-aligned": [
        check("pcd", "ピッチ円 ⌀40", "CIRCLE", layer="CENTER", radius=20, centers=[(-40, 10)]),
    ],
    "33-clamp-phantom-lines": [
        check("post", "支柱", "LINE", layer="OUTLINE", endpoints=[(-60, 0), (-60, 22)]),
    ],
    "34-pulley-hub-section": [
        check("rim-inner", "リムの内径", "CIRCLE", layer="OUTLINE", radius=40, centers=[(-90, 0)]),
        check("axis", "断面図の軸線", "LINE", layer="CENTER", endpoints=[(-8, 0), (48, 0)]),
    ],
    "37-lever-tangent-arcs": [
        check("axis", "横の中心線（外形から 3 mm）", "LINE", layer="CENTER", endpoints=[(-83, 0), (55, 0)]),
    ],
    "39-groove-detail-view": [
        check("groove-wall", "溝の壁の線", "LINE", layer="OUTLINE", endpoints=[(-80, 7.6), (-80, -7.6)]),
        check("letters", "文字 B と B (5:1)", "TEXT", layer="THIN", text_contains="B", count=2),
        check("detail-wall", "拡大図の溝の壁", "LINE", layer="OUTLINE", endpoints=[(37.25, 38), (37.25, 25)]),
    ],
    "40-gear-case-cover": [
        check("cut-mark-low", "切断線の下端の太い線", "LINE", layer="OUTLINE", endpoints=[(-90, -43), (-90, -48)]),
        check("arrow-up", "見る向きの矢印（上）", "LWPOLYLINE", layer="THIN", closed=False,
              vertices=[(-98, 66), (-90, 66)]),
        check("arrow-low", "見る向きの矢印（下）", "LWPOLYLINE", layer="THIN", closed=False,
              vertices=[(-98, -46), (-90, -46)]),
        check("letters", "文字 A 2 つと A-A", "TEXT", layer="THIN", text_contains="A", count=3),
        check("datum", "データム文字 A", "MTEXT", layer="THIN", text_contains="A"),
        check("axis", "正面図の横の中心線", "LINE", layer="CENTER", endpoints=[(-173, 10), (-7, 10)]),
    ],
}
