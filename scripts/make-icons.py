# Regenerate all pixel-art icons: uv run --with pillow python scripts/make-icons.py
import json, math, os, sys
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
XC = os.path.join(ROOT, "Itsycal", "Images.xcassets")
APPICON = os.path.join(ROOT, "Itsycal", "AppIcon.icon")
PREVIEW = sys.argv[1] if len(sys.argv) > 1 else None

def hx(s): return tuple(int(s[i:i+2], 16) for i in (1, 3, 5)) + (255,)
T = (0, 0, 0, 0)
# Emacs icon palette
K, P, PD = hx("#0A0B1B"), hx("#7E55B3"), hx("#5B2A85")
IND, LAV, LAV2 = hx("#222989"), hx("#D3D2E8"), hx("#B6B3D8")
MAG, BG = hx("#A52ECB"), hx("#E9E6F5")
B = (0, 0, 0, 255)


class G:
    def __init__(s, w, h=None):
        s.im = Image.new("RGBA", (w, h or w), T)
        s.d = ImageDraw.Draw(s.im)
    def p(s, x, y, c): s.im.putpixel((x, y), c)
    def r(s, x0, y0, x1, y1, c): s.d.rectangle([x0, y0, x1, y1], fill=c)
    def box(s, x0, y0, x1, y1, fill, shade=None, hi=None, bg=T, rad=1):
        s.r(x0, y0, x1, y1, K); s.r(x0+1, y0+1, x1-1, y1-1, fill)
        if hi: s.r(x0+1, y0+1, x1-1, y0+1, hi); s.r(x0+1, y0+1, x0+1, y1-1, hi)
        if shade: s.r(x1-1, y0+1, x1-1, y1-1, shade); s.r(x0+1, y1-1, x1-1, y1-1, shade)
        if rad:
            for x, y in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)]: s.p(x, y, bg)
    def rows(s, art, ox=0, oy=0, c=B):
        for y, line in enumerate(art):
            for x, ch in enumerate(line):
                if ch == "#": s.p(ox+x, oy+y, c)


# ---- full-colour 32x32 art ----

def monitor():
    g = G(32)
    g.box(3, 4, 28, 27, P, PD)
    g.box(6, 7, 25, 21, IND, bg=P)
    g.r(11, 11, 12, 16, LAV); g.r(19, 11, 20, 16, LAV)
    return g.im

# ---- template glyphs (black on clear, 1 art px = 1 pt) ----

def plus():
    g = G(22); g.r(10, 5, 11, 16, B); g.r(5, 10, 16, 11, B); return g.im

def todo_list():
    g = G(22)
    for y in (5, 10, 15):
        g.r(4, y, 5, y+1, B); g.r(8, y, 17, y+1, B)
    return g.im

def go_today():
    g = G(22)
    g.r(4, 4, 17, 4, B); g.r(4, 18, 17, 18, B); g.r(3, 5, 3, 17, B); g.r(18, 5, 18, 17, B)
    g.r(4, 5, 17, 7, B)
    g.r(6, 2, 7, 5, B); g.r(14, 2, 15, 5, B)
    g.r(9, 10, 12, 14, B)
    return g.im

def gear():
    g = G(22); c = 11.0
    for y in range(22):
        for x in range(22):
            dx, dy = x + .5 - c, y + .5 - c; d = math.hypot(dx, dy)
            body = d <= 5.6
            ortho = d <= 8.1 and (abs(dx) <= 1.5 or abs(dy) <= 1.5)
            diag = d <= 7.9 and abs(abs(dx) - abs(dy)) <= 1.5
            if (body or ortho or diag) and d > 2.3: g.p(x, y, B)
    return g.im

def arrow(right=True):
    g = G(18)
    for i in range(5):
        x = 6 + i if right else 11 - i
        g.r(x, 4 + i, x, 13 - i, B)
    return g.im

def dot(small=False):
    g = G(18)
    art = ["..##..", ".####.", "######", "######", ".####.", "..##.."] if not small else \
          [".##.", "####", "####", ".##."]
    o = 6 if not small else 7
    g.rows(art, o, o); return g.im

def camera(outline=False):
    g = G(16)
    if outline:
        g.r(2, 4, 9, 4, B); g.r(2, 11, 9, 11, B); g.r(1, 5, 1, 10, B); g.r(10, 5, 10, 10, B)
    else:
        g.r(2, 4, 9, 11, B); g.r(1, 5, 10, 10, B)
    for i, (y0, y1) in enumerate(((6, 9), (5, 10), (4, 11))):
        g.r(12 + i, y0, 12 + i, y1, B)
    if outline: g.r(12, 7, 13, 8, T); g.r(12, 6, 12, 9, B)
    return g.im

DIGITS = {
 "0": [".###.", "##.##", "##.##", "##.##", "##.##", "##.##", "##.##", "##.##", ".###."],
 "1": ["..##.", ".###.", "..##.", "..##.", "..##.", "..##.", "..##.", "..##.", ".####"],
 "2": [".###.", "##.##", "...##", "...##", "..##.", ".##..", "##...", "##...", "#####"],
}

def menubar_date(outline):
    g = G(21, 16)
    x0, x1 = 2, 18
    if outline:
        g.r(x0+1, 0, x1-1, 0, B); g.r(x0+1, 15, x1-1, 15, B); g.r(x0, 1, x0, 14, B); g.r(x1, 1, x1, 14, B)
        c = B
    else:
        g.r(x0+1, 0, x1-1, 15, B); g.r(x0, 1, x1, 14, B); c = T
    g.rows(DIGITS["2"], 5, 3, c); g.rows(DIGITS["1"], 11, 3, c)
    return g.im

def menubar_grid():
    g = G(21, 16)
    g.r(3, 1, 17, 1, B); g.r(3, 14, 17, 14, B); g.r(2, 2, 2, 13, B); g.r(18, 2, 18, 13, B)
    g.r(3, 2, 17, 4, B)
    for y in (6, 8, 10, 12):
        for x in range(4, 17, 2): g.p(x, y, B)
    return g.im

def menubar_face():
    g = G(21, 16)
    g.r(3, 0, 17, 0, B); g.r(3, 15, 17, 15, B); g.r(2, 1, 2, 14, B); g.r(18, 1, 18, 14, B)
    g.r(4, 2, 16, 10, B); g.r(7, 4, 8, 8, T); g.r(12, 4, 13, 8, T)
    return g.im


# ---- writers ----

def up(im, n): return im.resize((im.width * n, im.height * n), Image.NEAREST)

def save_set(name, im1x):
    d = os.path.join(XC, f"{name}.imageset")
    im1x.save(os.path.join(d, f"{name}.png"))
    up(im1x, 2).save(os.path.join(d, f"{name}@2x.png"))

def app_icon():
    art = monitor(); n = 24
    canvas = Image.new("RGBA", (1024, 1024), BG)
    off = (1024 - 32 * n) // 2
    canvas.alpha_composite(up(art, n), (off, off))
    canvas.save(os.path.join(APPICON, "Assets", "AppIcon512@2x.png"))
    path = os.path.join(APPICON, "icon.json")
    j = json.load(open(path))
    for grp in j["groups"]:
        grp["shadow"] = {"kind": "none", "opacity": 0}
        grp["translucency"] = {"enabled": False, "value": 0}
    json.dump(j, open(path, "w"), indent=2)
    return canvas

sets = {
    "btnAdd": plus(), "btnTodo": todo_list(), "btnGoToday": go_today(), "btnOpt": gear(),
    "btnPrev": arrow(False), "btnPrevAlt": arrow(False),
    "btnNext": arrow(True), "btnNextAlt": arrow(True),
    "btnToday": dot(), "btnTodayAlt": dot(True),
    "meetSolid": camera(), "meetOutline": camera(True),
    "menubaricon0": menubar_date(False), "menubaricon1": menubar_date(True),
    "menubaricon2": menubar_grid(), "menubaricon3": menubar_face(),
}

if __name__ == "__main__":
    for name, im in sets.items(): save_set(name, im)
    up(monitor(), 4).save(os.path.join(XC, "move.imageset", "move.png"))
    icon = app_icon()
    if PREVIEW:
        S = 6; cell = 32 * S + 24
        names = list(sets)
        sheet = Image.new("RGBA", (cell * 6 + 24, cell * 4 + 24 + 280), (246, 244, 250, 255))
        for i, nm in enumerate(names):
            im = sets[nm]; x = 24 + (i % 6) * cell; y = 24 + (i // 6) * cell
            sheet.alpha_composite(up(im, S), (x, y))
        sheet.alpha_composite(icon.resize((256, 256), Image.NEAREST), (24, cell * 4 + 24))
        sheet.save(PREVIEW)
