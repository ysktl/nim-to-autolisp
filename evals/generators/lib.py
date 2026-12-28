"""Helpers for writing eval tasks in the nim-to-autolisp format.

Each task is prompt.md (the request), checks.json (what the grader reads back
from the built .lsp) and reference.json (a spec that passes every check).
Coordinates are model millimetres, full size; the sheet scales around them.
"""
import json
import math

SHEETS = {"A0": (841, 1189), "A1": (594, 841), "A2": (420, 594), "A3": (297, 420), "A4": (210, 297)}
MARGIN = {"A0": 20, "A1": 20, "A2": 10, "A3": 10, "A4": 10}
TITLE_W, TITLE_H = 140.0, 34.0


def r6(x):
    v = round(x * 1e6) / 1e6
    if v == int(v):
        return int(v)
    return v


def P(x, y):
    return [r6(x), r6(y)]


def factor(scale):
    a, b = (int(s) for s in scale.split(":"))
    return b / a


class Spec:
    def __init__(self, command, size, scale="1:1", title=None, orientation="landscape",
                 center=None, comment=None):
        self.sheet = {"size": size, "scale": scale}
        if orientation != "landscape":
            self.sheet["orientation"] = orientation
        if center is not None:
            self.sheet["center"] = P(*center)
        if title:
            self.sheet["title"] = title
        self.command = command
        self.comment = comment
        self.k = factor(scale)
        self.entities = []
        self.blocks = []
        self.layers = []

    # paper helpers -----------------------------------------------------
    def paper(self):
        s, l = SHEETS[self.sheet["size"]]
        return (l, s) if self.sheet.get("orientation", "landscape") == "landscape" else (s, l)

    def to_model(self, x, y):
        w, h = self.paper()
        cx, cy = self.sheet.get("center", [0, 0])
        return (cx + (x - w / 2) * self.k, cy + (y - h / 2) * self.k)

    def interior(self):
        w, h = self.paper()
        m = MARGIN[self.sheet["size"]]
        return self.to_model(m, m), self.to_model(w - m, h - m)

    def title_block(self):
        w, h = self.paper()
        m = MARGIN[self.sheet["size"]]
        return self.to_model(w - m - TITLE_W, m), self.to_model(w - m, m + TITLE_H)

    def th(self, paper_mm):
        """A text height: paper millimetres times the scale factor."""
        return r6(paper_mm * self.k)

    # entities ----------------------------------------------------------
    def add(self, e):
        self.entities.append(e)
        return e

    def line(self, a, b, layer):
        return self.add({"type": "line", "layer": layer, "from": P(*a), "to": P(*b)})

    def circle(self, c, r, layer="OUTLINE"):
        return self.add({"type": "circle", "layer": layer, "center": P(*c), "radius": r6(r)})

    def arc(self, c, r, start, end, layer="OUTLINE"):
        return self.add({"type": "arc", "layer": layer, "center": P(*c), "radius": r6(r),
                         "start": {"deg": r6(start)}, "end": {"deg": r6(end)}})

    def poly(self, vs, closed=True, layer="OUTLINE"):
        e = {"type": "polyline", "layer": layer, "vertices": [P(*v) for v in vs]}
        if closed:
            e["closed"] = True
        return self.add(e)

    def rect(self, x0, y0, x1, y1, layer="OUTLINE"):
        return self.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], True, layer)

    def text(self, s, at, paper_h=3.5, layer="THIN", rotation=None):
        e = {"type": "text", "layer": layer, "text": s, "at": P(*at), "height": self.th(paper_h)}
        if rotation is not None:
            e["rotation"] = {"deg": rotation}
        return self.add(e)

    def mtext(self, s, at, paper_h=3.5, layer="THIN", attachment=None, width=None):
        e = {"type": "mtext", "layer": layer, "text": s, "at": P(*at), "height": self.th(paper_h)}
        if attachment:
            e["attachment"] = attachment
        if width is not None:
            e["width"] = r6(width)
        return self.add(e)

    def dim(self, a, b, at, direction, text=None, tol=None):
        e = {"type": "dim-linear", "layer": "THIN", "from": P(*a), "to": P(*b), "at": P(*at),
             "direction": direction}
        if text is not None:
            e["text"] = text
        if tol is not None:
            e["tolerance"] = tol
        return self.add(e)

    def ddia(self, c, r, angle=45, text=None, tol=None):
        e = {"type": "dim-diameter", "layer": "THIN", "center": P(*c), "radius": r6(r),
             "angle": {"deg": angle}}
        if text is not None:
            e["text"] = text
        if tol is not None:
            e["tolerance"] = tol
        return self.add(e)

    def drad(self, c, r, angle=45, text=None, tol=None):
        e = {"type": "dim-radius", "layer": "THIN", "center": P(*c), "radius": r6(r),
             "angle": {"deg": angle}}
        if text is not None:
            e["text"] = text
        if tol is not None:
            e["tolerance"] = tol
        return self.add(e)

    def hatch(self, loops, angle=None, pattern=None):
        e = {"type": "hatch", "layer": "THIN", "boundaries": [[P(*v) for v in l] for l in loops]}
        if angle is not None:
            e["angle"] = {"deg": angle}
        if pattern:
            e["pattern"] = pattern
        return self.add(e)

    def centre_cross(self, c, r, over=3):
        """The two centre lines of a round feature, `over` mm on paper past it."""
        reach = r + over * self.k
        x, y = c
        self.line((x - reach, y), (x + reach, y), "CENTER")
        self.line((x, y - reach), (x, y + reach), "CENTER")

    def part(self, **kw):
        e = {"type": kw.pop("type")}
        for k, v in kw.items():
            if k in ("center", "at", "from", "to"):
                v = P(*v)
            e[k] = v
        return self.add(e)

    def spec(self):
        s = {"specVersion": 1, "command": self.command}
        if self.comment:
            s["comment"] = self.comment
        s["sheet"] = self.sheet
        if self.layers:
            s["layers"] = self.layers
        if self.blocks:
            s["blocks"] = self.blocks
        s["entities"] = self.entities
        return s


def check(id, what, type, **kw):
    c = {"id": id, "what": what, "type": type}
    for k, v in kw.items():
        if k in ("vertices", "centers", "endpoints"):
            v = [P(*p) for p in v]
        c[k] = v
    return c


def title_checks(name, number):
    return [check("sheet-title", f"表題欄の図名「{name}」", "TEXT", layer="TITLE", text_contains=name),
            check("sheet-number", f"表題欄の図番 {number}", "TEXT", layer="TITLE", text_contains=number)]


def polar(c, r, deg):
    t = math.radians(deg)
    return (c[0] + r * math.cos(t), c[1] + r * math.sin(t))


def dumps_checks(checks, tolerance=0.01):
    body = ",\n".join("  " + json.dumps(c, ensure_ascii=False) for c in checks)
    return '{"tolerance": %s, "checks": [\n%s]}\n' % (json.dumps(tolerance), body)
