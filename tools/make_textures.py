#!/usr/bin/env python3
"""Generates every texture of mcla_hidden_bosses.

Run from anywhere:  python3 tools/make_textures.py [--preview out.png]
Writes 16x16 item icons and 8x8 particles into textures/.
"""

import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "textures")
PREFIX = "mcla_hidden_bosses_"


def hexc(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def mix(c, d, t):
    return tuple(int(round(c[i] * (1 - t) + d[i] * t)) for i in range(3)) + (c[3],)


def shade(c, f):
    """f > 0 lightens toward white, f < 0 darkens toward black."""
    if f >= 0:
        return mix(c, (255, 255, 255, c[3]), min(f, 1))
    return mix(c, (0, 0, 0, c[3]), min(-f, 1))


class Canvas:
    def __init__(self, size=16):
        self.n = size
        self.px = [[None] * size for _ in range(size)]

    def set(self, x, y, c):
        if 0 <= x < self.n and 0 <= y < self.n and c is not None:
            self.px[y][x] = c

    def get(self, x, y):
        if 0 <= x < self.n and 0 <= y < self.n:
            return self.px[y][x]
        return None

    def ellipse(self, cx, cy, rx, ry, color, light=0.35, dark=0.35, mask=None):
        """Filled ellipse lit from the top left."""
        for y in range(self.n):
            for x in range(self.n):
                dx = (x + 0.5 - cx) / rx
                dy = (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1.0:
                    if mask and not mask(x, y):
                        continue
                    t = -0.6 * dx - 0.8 * dy
                    f = t * light if t > 0 else t * dark
                    self.set(x, y, shade(color, f))

    def disc(self, cx, cy, r, color, **kw):
        self.ellipse(cx, cy, r, r, color, **kw)

    def line(self, x0, y0, x1, y1, color, width=1.0):
        steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 3) + 1
        for i in range(steps + 1):
            t = i / steps
            x = x0 + (x1 - x0) * t
            y = y0 + (y1 - y0) * t
            r = width / 2
            for yy in range(int(math.floor(y - r)), int(math.ceil(y + r)) + 1):
                for xx in range(int(math.floor(x - r)), int(math.ceil(x + r)) + 1):
                    if (xx + 0.5 - x) ** 2 + (yy + 0.5 - y) ** 2 <= r * r + 0.15:
                        self.set(xx, yy, color)

    def rows(self, art, palette, ox=0, oy=0):
        for y, row in enumerate(art):
            for x, ch in enumerate(row):
                if ch in palette:
                    self.set(ox + x, oy + y, palette[ch])

    def outline(self, color=None, factor=-0.55):
        """Darken edge pixels (pixels touching transparency)."""
        edge = []
        for y in range(self.n):
            for x in range(self.n):
                c = self.px[y][x]
                if c is None:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    if self.get(x + dx, y + dy) is None:
                        edge.append((x, y, c))
                        break
        for x, y, c in edge:
            self.px[y][x] = color if color else shade(c, factor)

    def outline_outer(self, factor=-0.6, color=None):
        """Add a dark outline on transparent pixels around the shape."""
        add = []
        for y in range(self.n):
            for x in range(self.n):
                if self.px[y][x] is not None:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    c = self.get(x + dx, y + dy)
                    if c is not None:
                        add.append((x, y, color if color else shade(c, factor)))
                        break
        for x, y, c in add:
            self.px[y][x] = c

    def image(self):
        img = Image.new("RGBA", (self.n, self.n), (0, 0, 0, 0))
        for y in range(self.n):
            for x in range(self.n):
                c = self.px[y][x]
                if c:
                    img.putpixel((x, y), c)
        return img


def bezier(p0, p1, p2, t):
    a = (1 - t) ** 2
    b = 2 * (1 - t) * t
    c = t * t
    return (a * p0[0] + b * p1[0] + c * p2[0], a * p0[1] + b * p1[1] + c * p2[1])


SPRITES = {}


def sprite(name, size=16):
    def wrap(fn):
        SPRITES[name] = (fn, size)
        return fn
    return wrap


# ----------------------------------------------------------------------
# Cow
# ----------------------------------------------------------------------

@sprite("behemoth_horn")
def behemoth_horn(c):
    c.rows([
        "................",
        "............oo..",
        "...........oGgo.",
        "...........oGgo.",
        "...........oIDo.",
        "..........oWIDo.",
        "..........oWIDo.",
        ".........obbBBo.",
        ".........oWIIDo.",
        "........oWIIDSo.",
        "..oooo.oWIIIDSo.",
        ".omMMmoWbbIDSo..",
        "omMMMmWIbbDSo...",
        "omMMMmIIbbSo....",
        ".omMmmDDSSo.....",
        "..oooooooo......",
    ], {
        "o": hexc("3b2a16"), "W": hexc("fbf3dc"), "I": hexc("e9d9b0"), "D": hexc("c2a776"),
        "S": hexc("9a8152"), "B": hexc("6e4c2a"), "b": hexc("8d6a40"), "G": hexc("f6cc3c"),
        "g": hexc("c0901c"), "M": hexc("24160a"), "m": hexc("4a321c"),
    })


@sprite("sparkle")
def sparkle(c):
    w = hexc("ffffff")
    b = hexc("bfe8ff")
    for x, y, col in ((13, 1, w), (13, 2, w), (13, 3, w), (12, 2, w), (14, 2, w),
                      (13, 0, b), (13, 4, b), (11, 2, b), (15, 2, b),
                      (10, 6, w), (2, 12, b), (3, 3, w)):
        c.set(x, y, col)


# ----------------------------------------------------------------------
# Mooshroom
# ----------------------------------------------------------------------

@sprite("spore_bomb")
def spore_bomb(c):
    stem = hexc("e8dcc0")
    c.ellipse(8, 13.2, 2.4, 2.2, stem, light=0.2, dark=0.4)
    red = hexc("c4282a")
    c.ellipse(8, 8.2, 6.2, 5.6, red, light=0.45, dark=0.5)
    white = hexc("f4f0ea")
    for x, y in ((5, 5), (6, 5), (5, 6), (9, 4), (10, 4), (11, 7), (11, 8), (12, 7),
                 (7, 9), (8, 9), (4, 9), (9, 11)):
        c.set(x, y, white)
    c.outline(factor=-0.6)
    # Spore wisps.
    g = hexc("9ae85a", 220)
    for x, y in ((1, 2), (2, 1), (14, 1), (15, 3), (1, 14)):
        c.set(x, y, g)


@sprite("sporemother_stew")
def sporemother_stew(c):
    wood = hexc("8a5a30")
    c.ellipse(8, 9.5, 7, 5.5, wood, light=0.25, dark=0.55, mask=lambda x, y: y >= 8)
    rim = hexc("b07a44")
    c.ellipse(8, 8.5, 7, 2.6, rim, light=0.2, dark=0.2)
    stew = hexc("8a3fb8")
    c.ellipse(8, 8.4, 5.8, 1.9, stew, light=0.5, dark=0.2)
    for x, y, col in ((5, 8, hexc("d0402c")), (9, 8, hexc("d0402c")), (11, 9, hexc("e8dcc0")),
                      (7, 9, hexc("6dff8a")), (10, 7, hexc("c7ffd4")), (4, 9, hexc("6dff8a"))):
        c.set(x, y, col)
    c.outline(factor=-0.6)
    for x, y in ((6, 4), (8, 3), (10, 5), (7, 1)):
        c.set(x, y, hexc("b47cff", 200))


# ----------------------------------------------------------------------
# Sheep
# ----------------------------------------------------------------------

@sprite("golden_fleece")
def golden_fleece(c):
    gold = hexc("f4c430")
    for cx, cy, r in ((5, 9, 3.6), (10.5, 9.5, 3.8), (8, 6, 3.6), (4, 12, 2.6),
                      (12, 12.4, 2.6), (8, 12, 3.2), (11, 5.5, 2.4), (5, 5.4, 2.2)):
        c.disc(cx, cy, r, gold, light=0.55, dark=0.45)
    c.outline(factor=-0.55)
    for x, y in ((6, 4), (7, 3), (10, 7), (4, 8), (9, 10)):
        c.set(x, y, hexc("fff6c8"))


@sprite("ramhorn_maul")
def ramhorn_maul(c):
    wood = hexc("7b5433")
    c.line(1.2, 14.8, 7.8, 8.2, wood, width=1.6)
    horn = hexc("e2cc98")
    cx, cy = 10.3, 5.4
    n = 120
    for i in range(n):
        f = i / n
        a = 2.3 + f * math.pi * 2.0
        r = 4.2 - f * 3.0
        c.disc(cx + math.cos(a) * r, cy + math.sin(a) * r, 1.55 - f * 0.6, horn, light=0.45, dark=0.5)
    for i in range(0, 100, 9):
        f = i / n
        a = 2.3 + f * math.pi * 2.0
        r = 4.2 - f * 3.0
        c.set(int(cx + math.cos(a) * r), int(cy + math.sin(a) * r), hexc("9c7e4a"))
    c.disc(7.6, 8.4, 1.4, hexc("a0a6ac"), light=0.4, dark=0.4)
    c.outline_outer(factor=-0.65)


@sprite("wool_tuft", 8)
def wool_tuft(c):
    w = hexc("f4f4f4")
    for cx, cy, r in ((3, 4.5, 2.4), (5.2, 4, 2.3), (4, 2.6, 2)):
        c.disc(cx, cy, r, w, light=0.2, dark=0.25)
    c.outline(factor=-0.18)


# ----------------------------------------------------------------------
# Pig
# ----------------------------------------------------------------------

@sprite("golden_truffle")
def golden_truffle(c):
    g = hexc("e0a820")
    for cx, cy, r in ((8, 9, 5.2), (5, 7.5, 3.2), (11, 7, 3.0), (7, 12, 3.0), (11, 11.5, 2.8)):
        c.disc(cx, cy, r, g, light=0.55, dark=0.55)
    for x, y in ((7, 10), (10, 9), (5, 11), (9, 13), (12, 8)):
        c.set(x, y, hexc("8a5a10"))
    c.outline(factor=-0.6)
    for x, y in ((5, 5), (6, 5), (5, 6), (10, 5)):
        c.set(x, y, hexc("fff3b0"))
    c.set(13, 2, hexc("ffffff"))
    c.set(12, 2, hexc("fff3b0"))
    c.set(14, 2, hexc("fff3b0"))
    c.set(13, 1, hexc("fff3b0"))
    c.set(13, 3, hexc("fff3b0"))


@sprite("truffle_snout")
def truffle_snout(c):
    gold = hexc("e8b830")
    c.line(8, 1, 8, 4, gold, width=1.2)
    c.disc(8, 2.3, 1.6, gold, light=0.4, dark=0.4)
    c.set(8, 2, None)
    pink = hexc("f2a2aa")
    c.ellipse(8, 9.5, 6.5, 5.2, pink, light=0.45, dark=0.4)
    c.ellipse(8, 9.5, 4.6, 3.6, hexc("e48a94"), light=0.25, dark=0.25)
    nost = hexc("6a2a32")
    for x, y in ((5, 9), (6, 9), (5, 10), (6, 10), (10, 9), (11, 9), (10, 10), (11, 10)):
        c.set(x, y, nost)
    c.outline(factor=-0.55)


@sprite("mud", 8)
def mud(c):
    m = hexc("6b4a2c")
    c.disc(4, 4.2, 3.2, m, light=0.35, dark=0.45)
    c.set(1, 1, hexc("6b4a2c", 200))
    c.set(7, 6, hexc("6b4a2c", 200))
    c.outline(factor=-0.35)


# ----------------------------------------------------------------------
# Chicken
# ----------------------------------------------------------------------

@sprite("thunder_egg")
def thunder_egg(c):
    shell = hexc("d6e2f0")
    for y in range(16):
        for x in range(16):
            dx = (x + 0.5 - 8) / 5.0
            yy = (y + 0.5 - 9)
            ry = 6.4 if yy < 0 else 5.2
            dy = yy / ry
            if dx * dx + dy * dy <= 1:
                t = -0.6 * dx - 0.8 * dy
                c.set(x, y, shade(shell, t * 0.4 if t > 0 else t * 0.45))
    bolt = hexc("ffd83a")
    pts = [(9, 3), (7, 7), (10, 8), (7, 13)]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        c.line(x0, y0, x1, y1, bolt, width=1.3)
    c.outline(factor=-0.55)
    c.set(5, 5, hexc("ffffff"))


@sprite("cluckening_wing")
def cluckening_wing(c):
    white = hexc("f6f4ec")
    quill = hexc("c8c0b0")
    gold = hexc("efc040")
    base = (3.5, 12.5)
    n = 6
    for k in range(n):
        a = math.radians(-100 + k * 18)
        length = 10.5 - abs(k - 2) * 0.6
        tip = (base[0] + math.cos(a) * length, base[1] + math.sin(a) * length)
        for i in range(30):
            t = i / 29
            x = base[0] + (tip[0] - base[0]) * t
            y = base[1] + (tip[1] - base[1]) * t
            w = 1.25 * math.sin(math.pi * min(1, t * 1.15)) + 0.35
            col = gold if t > 0.86 else white
            c.disc(x, y, w, col, light=0.3, dark=0.25)
        c.line(base[0], base[1], base[0] + (tip[0] - base[0]) * 0.8,
               base[1] + (tip[1] - base[1]) * 0.8, quill, width=0.6)
    c.disc(3.6, 12.4, 2.2, hexc("e4dccb"), light=0.3, dark=0.3)
    c.outline_outer(factor=-0.55)


@sprite("feather", 8)
def feather(c):
    w = hexc("f4f4f0")
    c.line(1.5, 6.5, 6.5, 1.5, w, width=3.0)
    c.line(0.8, 7.2, 6.5, 1.5, hexc("bdb6a6"), width=0.8)
    c.outline(factor=-0.22)


# ----------------------------------------------------------------------
# Rabbit
# ----------------------------------------------------------------------

@sprite("burrow_claw")
def burrow_claw(c):
    wood = hexc("6b4a2c")
    c.line(1.2, 14.8, 7.0, 9.0, wood, width=1.6)
    bone = hexc("f0e6cc")
    base = (7.8, 8.2)
    for tip, ctrl in (((1.8, 2.6), (3.6, 7.8)), ((8.4, 1.0), (6.6, 3.6)), ((14.4, 4.4), (12.4, 6.2))):
        for i in range(30):
            t = i / 29
            x, y = bezier(base, ctrl, tip, t)
            c.disc(x, y, 1.15 - 0.6 * t, bone, light=0.35, dark=0.45)
    c.disc(7.6, 8.4, 1.7, hexc("80808c"), light=0.45, dark=0.45)
    c.outline_outer(factor=-0.7)


@sprite("lucky_charm")
def lucky_charm(c):
    """Overlay for Mineclonia's rabbit foot icon: gold cap, chain, clover."""
    gold = hexc("f2c230")
    dark = hexc("a87a10")
    for x in range(8, 11):
        c.set(x, 4, gold)
    c.set(7, 4, dark)
    c.set(11, 4, dark)
    for x, y in ((10, 3), (11, 2), (12, 2), (13, 1), (13, 0), (12, 0), (11, 1)):
        c.set(x, y, gold)
    for x, y in ((2, 11), (1, 12), (3, 12), (2, 13)):
        c.set(x, y, hexc("4fbf4f"))
    c.set(2, 12, hexc("2f8f2f"))
    c.set(3, 14, hexc("2f8f2f"))
    for x, y in ((3, 2), (3, 3), (3, 1), (2, 2), (4, 2)):
        c.set(x, y, hexc("fff6c0"))
    c.set(3, 2, hexc("ffffff"))


# ----------------------------------------------------------------------
# Horse
# ----------------------------------------------------------------------

@sprite("stormcaller_horseshoe")
def stormcaller_horseshoe(c):
    iron = hexc("aab2bc")
    for y in range(16):
        for x in range(16):
            px, py = x + 0.5, y + 0.5
            d = math.hypot(px - 8, py - 7.5)
            arc = py <= 7.5 and 3.4 <= d <= 6.6
            leg = 7.5 < py <= 14.8 and (1.4 <= px <= 4.6 or 11.4 <= px <= 14.6)
            if arc or leg:
                t = -0.6 * (px - 8) / 7 - 0.8 * (py - 8) / 7
                c.set(x, y, shade(iron, t * 0.5 if t > 0 else t * 0.5))
    for x, y in ((3, 6), (5, 3), (8, 2), (10, 3), (12, 6), (3, 10), (12, 10), (3, 13), (12, 13)):
        c.set(x, y, hexc("3e464e"))
    c.outline(factor=-0.6)
    spark = hexc("8fd8ff")
    for x, y in ((8, 8), (7, 9), (8, 10), (9, 11), (8, 12), (0, 1), (1, 0), (15, 2), (14, 0), (15, 0)):
        c.set(x, y, spark)
    c.set(8, 10, hexc("ffffff"))


@sprite("windswept_mane")
def windswept_mane(c):
    cols = (hexc("6e4426"), hexc("9a6438"), hexc("c48f58"))
    p0, p1, p2 = (4.0, 13.5), (1.0, 4.5), (13.8, 2.0)
    for k, off in enumerate((-1.1, 0.0, 1.1)):
        for i in range(70):
            t = i / 69
            x, y = bezier(p0, p1, p2, t)
            tx, ty = bezier(p0, p1, p2, min(1, t + 0.02))
            nx, ny = -(ty - y), (tx - x)
            ln = math.hypot(nx, ny) or 1
            wave = math.sin(t * 16 + k * 2.1) * 0.45
            o = (off + wave) * (1 - 0.55 * t)
            c.disc(x + nx / ln * o, y + ny / ln * o, 0.85 * (1 - 0.45 * t), cols[k], light=0.25, dark=0.25)
    rib = hexc("3a7ad8")
    c.ellipse(3.6, 12.2, 2.0, 1.2, rib, light=0.45, dark=0.4)
    c.line(4.6, 13.0, 6.8, 14.8, rib, width=1.1)
    c.line(2.8, 13.2, 1.6, 15.0, rib, width=1.1)
    c.outline_outer(factor=-0.6)


# ----------------------------------------------------------------------
# Llama
# ----------------------------------------------------------------------

@sprite("spitfire_gourd")
def spitfire_gourd(c):
    skin = hexc("d8b874")
    c.disc(8, 11, 4.6, skin, light=0.45, dark=0.5)
    c.disc(8, 5.8, 2.6, skin, light=0.45, dark=0.5)
    c.ellipse(8, 8, 1.6, 1.4, hexc("8a5a2c"), light=0.1, dark=0.1)
    cork = hexc("9a6a3a")
    c.ellipse(8, 2.4, 1.5, 1.4, cork, light=0.3, dark=0.3)
    c.outline(factor=-0.55)
    goo = hexc("cfe8a8")
    for x, y in ((10, 3), (11, 4), (11, 5), (12, 6), (5, 12), (6, 11)):
        c.set(x, y, goo)


@sprite("saddlebag")
def saddlebag(c):
    leather = hexc("8a5232")
    c.ellipse(8, 10, 6.6, 5.2, leather, light=0.3, dark=0.5)
    flap = hexc("a2643c")
    c.ellipse(8, 6.6, 6.2, 3.2, flap, light=0.3, dark=0.35, mask=lambda x, y: y <= 8)
    for x in range(3, 13):
        c.set(x, 12, hexc("d83030") if (x // 2) % 2 == 0 else hexc("f0c030"))
    c.set(8, 8, hexc("f2c230"))
    c.set(8, 9, hexc("b8901a"))
    c.line(4, 3, 4, 6, hexc("6a3a22"), width=1)
    c.line(12, 3, 12, 6, hexc("6a3a22"), width=1)
    c.line(4, 3, 12, 3, hexc("6a3a22"), width=1)
    c.outline(factor=-0.5)


@sprite("gob", 8)
def gob(c):
    g = hexc("e0eccc")
    c.disc(4, 4, 3.2, g, light=0.4, dark=0.35)
    c.set(2, 2, hexc("ffffff"))
    c.outline(factor=-0.25)


# ----------------------------------------------------------------------
# Wolf
# ----------------------------------------------------------------------

def taper(c, p0, p1, p2, w0, w1, color, light=0.4, dark=0.45, n=40):
    """A tapered stroke along a quadratic curve."""
    for i in range(n):
        t = i / (n - 1)
        x, y = bezier(p0, p1, p2, t)
        c.disc(x, y, w0 + (w1 - w0) * t, color, light=light, dark=dark)


@sprite("alpha_fang")
def alpha_fang(c):
    taper(c, (5.5, 10.5), (8.5, 4.0), (14.2, 1.6), 1.9, 0.35, hexc("f4efe2"), light=0.5, dark=0.5)
    c.line(2.2, 13.8, 5.2, 10.8, hexc("6a4a2e"), width=1.7)
    c.line(3.6, 9.8, 6.6, 12.6, hexc("9a9aa4"), width=1.3)
    c.disc(1.6, 14.4, 1.3, hexc("c02020"), light=0.6, dark=0.3)
    c.outline_outer(factor=-0.7)
    c.set(10, 4, hexc("ffffff"))


@sprite("pack_whistle")
def pack_whistle(c):
    bone = hexc("ece2c6")
    c.line(3, 12, 12.5, 3.5, bone, width=3.2)
    c.disc(12.6, 3.4, 1.9, bone, light=0.4, dark=0.4)
    c.disc(2.8, 12.2, 1.8, bone, light=0.4, dark=0.4)
    for x, y in ((6, 9), (8, 7), (10, 5)):
        c.set(x, y, hexc("5a4a32"))
    c.outline(factor=-0.55)
    cord = hexc("b03030")
    for i in range(12):
        a = math.pi * (0.2 + i / 11 * 1.2)
        c.set(int(2.8 + math.cos(a) * 2.6 - 1), int(12.2 + math.sin(a) * 2.6), cord)


# ----------------------------------------------------------------------
# Polar bear
# ----------------------------------------------------------------------

@sprite("frostwalker_pelt")
def frostwalker_pelt(c):
    fur = hexc("f2f6fa")
    for cx, cy, r in ((8, 8, 5.2), (4, 6, 2.6), (12, 6, 2.6), (4.5, 12, 2.4), (11.5, 12, 2.4),
                      (8, 3.4, 2.2), (8, 13.2, 2.0)):
        c.disc(cx, cy, r, fur, light=0.25, dark=0.45)
    c.outline(color=hexc("8fb4d4"))
    for x, y in ((6, 6), (10, 9), (7, 11), (9, 5), (5, 9)):
        c.set(x, y, hexc("bfe4ff"))
    for x, y in ((1, 1), (14, 2), (15, 14), (0, 13)):
        c.set(x, y, hexc("bfe8ff"))


@sprite("frostbite_cleaver")
def frostbite_cleaver(c):
    c.line(1.4, 14.6, 6.2, 9.8, hexc("5a3c24"), width=1.6)
    ice = hexc("9fd8f6")
    for y in range(16):
        for x in range(16):
            u = (x + 0.5 - 9.5) * 0.707 - (y + 0.5 - 6.5) * 0.707
            v = (x + 0.5 - 9.5) * 0.707 + (y + 0.5 - 6.5) * 0.707
            if -5.2 <= u <= 5.2 and -2.6 <= v <= 3.2:
                f = -0.4 * (v / 3.2) + 0.3 * (-u / 5.2)
                c.set(x, y, shade(ice, f))
    c.outline(factor=-0.55)
    c.line(9.0, 2.2, 13.8, 7.0, hexc("ffffff"), width=0.9)
    c.disc(6.4, 9.6, 1.2, hexc("c8d0d8"), light=0.4, dark=0.4)


# ----------------------------------------------------------------------
# Cat
# ----------------------------------------------------------------------

@sprite("nine_lives_collar")
def nine_lives_collar(c):
    red = hexc("c8283c")
    for y in range(16):
        for x in range(16):
            dx = (x + 0.5 - 8) / 6.2
            dy = (y + 0.5 - 7) / 5.0
            d = dx * dx + dy * dy
            if 0.55 <= d <= 1.0:
                c.set(x, y, shade(red, -0.5 * dy))
    for a in range(0, 360, 45):
        r = math.radians(a)
        c.set(int(8 + math.cos(r) * 5.4), int(7 + math.sin(r) * 4.3), hexc("ffd84a"))
    c.disc(8, 12.6, 2.4, hexc("f2c230"), light=0.6, dark=0.5)
    c.set(8, 13, hexc("5a3a08"))
    c.outline(factor=-0.6)


@sprite("shadowpaw_charm")
def shadowpaw_charm(c):
    dark = hexc("3a2450")
    c.ellipse(8, 10.5, 3.6, 3.0, dark, light=0.6, dark=0.3)
    for cx, cy in ((3.6, 6.4), (6.4, 3.8), (9.6, 3.8), (12.4, 6.4)):
        c.ellipse(cx, cy, 1.5, 1.8, dark, light=0.6, dark=0.3)
    c.outline_outer(color=hexc("b47cff", 200))
    for x, y in ((7, 9), (6, 10), (5, 6), (8, 3)):
        c.set(x, y, hexc("8a5ac0"))


# ----------------------------------------------------------------------
# Zombie
# ----------------------------------------------------------------------

@sprite("gravewalker_shroud")
def gravewalker_shroud(c):
    cloth = hexc("8a9a7a")
    for y in range(2, 15):
        half = 2.5 + (y - 2) * 0.42
        for x in range(16):
            px = x + 0.5
            if abs(px - 8) <= half:
                ragged = y >= 12 and (x * 7 + y * 3) % 5 < 2
                if not ragged:
                    t = -(px - 8) / 6 - (y - 8) / 12
                    c.set(x, y, shade(cloth, t * 0.35))
    c.disc(8, 3, 2.6, cloth, light=0.4, dark=0.3)
    for x, y in ((6, 6), (7, 9), (10, 8), (9, 12), (5, 11)):
        c.set(x, y, hexc("5a6a4a"))
    c.outline(factor=-0.55)
    c.set(7, 3, hexc("1a1a1a"))
    c.set(9, 3, hexc("1a1a1a"))


@sprite("iron_stomach")
def iron_stomach(c):
    iron = hexc("b8bec6")
    for i in range(50):
        t = i / 49
        x, y = bezier((5.0, 2.4), (2.0, 13.0), (12.4, 11.0), t)
        c.disc(x, y, 2.0 + 1.4 * math.sin(math.pi * t), iron, light=0.5, dark=0.5)
    c.disc(12.8, 10.4, 1.6, iron, light=0.5, dark=0.5)
    for x, y in ((4, 5), (4, 9), (7, 12), (10, 11), (6, 7)):
        c.set(x, y, hexc("5a626c"))
    c.outline(factor=-0.6)
    c.set(4, 3, hexc("ffffff"))


# ----------------------------------------------------------------------
# Skeleton
# ----------------------------------------------------------------------

@sprite("sovereign_quiver")
def sovereign_quiver(c):
    leather = hexc("7a4a2a")
    c.line(4.2, 13.6, 11.2, 4.4, leather, width=4.2)
    c.line(4.0, 12.0, 6.4, 13.8, hexc("ece2c6"), width=1.2)
    c.line(9.0, 4.6, 11.6, 6.6, hexc("ece2c6"), width=1.2)
    c.outline(factor=-0.6)
    for tip in ((12.6, 0.8), (14.6, 2.6), (14.8, 0.6)):
        c.line(11.0, 4.0, tip[0], tip[1], hexc("8a8a90"), width=0.7)
        c.disc(tip[0], tip[1], 0.9, hexc("f4f4f4"), light=0.2, dark=0.2)


@sprite("ossuary_staff")
def ossuary_staff(c):
    c.line(1.6, 14.4, 9.4, 6.6, hexc("e4d8b8"), width=1.5)
    for x, y in ((3, 12), (5, 10), (7, 8)):
        c.set(x, y, hexc("a89870"))
    c.disc(11.4, 4.6, 3.6, hexc("f2ecda"), light=0.45, dark=0.45)
    c.outline_outer(factor=-0.65)
    for x, y in ((10, 4), (13, 4), (10, 5), (13, 5)):
        c.set(x, y, hexc("1a1410"))
    c.set(11, 7, hexc("6a5a40"))
    c.set(12, 7, hexc("6a5a40"))


# ----------------------------------------------------------------------
# Creeper
# ----------------------------------------------------------------------

@sprite("blastproof_hide")
def blastproof_hide(c):
    g = hexc("5aa83c")
    for y in range(2, 15):
        for x in range(2, 15):
            n = (x * 13 + y * 7) % 5
            c.set(x, y, shade(g, (n - 2) * 0.12 - (y - 8) * 0.03))
    face = hexc("1a2a14")
    for x, y in ((5, 5), (6, 5), (5, 6), (6, 6), (10, 5), (11, 5), (10, 6), (11, 6),
                 (7, 8), (8, 8), (9, 8), (7, 9), (8, 9), (9, 9), (6, 10), (10, 10), (6, 11), (10, 11)):
        c.set(x, y, face)
    for i in range(2, 15, 2):
        for x, y in ((i, 1), (i, 15), (1, i), (15, i)):
            c.set(x, y, hexc("d8d0b0"))
    c.outline(factor=-0.45)


@sprite("mining_charge")
def mining_charge(c):
    body = hexc("4c8c34")
    c.ellipse(8, 9.5, 5.0, 5.4, body, light=0.45, dark=0.5)
    band = hexc("2a2a2a")
    for x in range(3, 14):
        for y in (8, 9):
            if c.get(x, y):
                c.set(x, y, band)
    c.outline(factor=-0.6)
    c.line(8, 4.4, 10.4, 1.8, hexc("8a6a4a"), width=0.9)
    for x, y, col in ((11, 1, hexc("ffe14a")), (12, 0, hexc("ff8a2a")), (11, 0, hexc("ffffff")), (12, 2, hexc("ff8a2a"))):
        c.set(x, y, col)
    for x, y in ((6, 6), (6, 11), (10, 12)):
        c.set(x, y, hexc("8ad86a"))


# ----------------------------------------------------------------------
# Spider
# ----------------------------------------------------------------------

@sprite("silkline")
def silkline(c):
    c.ellipse(6, 9, 4.0, 4.6, hexc("f4f2ea"), light=0.3, dark=0.4)
    for y in range(5, 14, 2):
        for x in range(2, 11):
            if c.get(x, y):
                c.set(x, y, hexc("d4d0c4"))
    c.outline(factor=-0.45)
    c.line(9.5, 6.5, 15.2, 0.8, hexc("ffffff"), width=0.7)
    c.disc(6, 9, 1.0, hexc("8a6a4a"), light=0.2, dark=0.2)


@sprite("wallcrawler_charm")
def wallcrawler_charm(c):
    leg = hexc("2a2220")
    for side in (-1, 1):
        for k, (ky, kx) in enumerate(((-2.4, 4.8), (-0.6, 5.6), (1.2, 5.4), (2.8, 4.4))):
            knee = (8 + side * kx * 0.7, 8 + ky - 2.2)
            foot = (8 + side * (kx + 1.6), 8 + ky * 1.6 + 2.6)
            c.line(8, 8 + ky * 0.4, knee[0], knee[1], leg, width=0.9)
            c.line(knee[0], knee[1], foot[0], foot[1], leg, width=0.8)
    c.ellipse(8, 9.6, 2.6, 3.2, hexc("3a2e2a"), light=0.4, dark=0.3)
    c.disc(8, 5.6, 1.9, hexc("3a2e2a"), light=0.4, dark=0.3)
    c.set(7, 5, hexc("e01818"))
    c.set(9, 5, hexc("e01818"))
    c.outline_outer(color=hexc("c8b8a8", 160))


# ----------------------------------------------------------------------
# Enderman
# ----------------------------------------------------------------------

@sprite("void_pearl")
def void_pearl(c):
    c.disc(8, 8, 6.0, hexc("1c1628"), light=0.5, dark=0.3)
    for i in range(40):
        t = i / 39
        a = t * math.pi * 3
        r = 1 + t * 4
        c.set(int(8 + math.cos(a) * r), int(8 + math.sin(a) * r), shade(hexc("2fb89a"), t * 0.3))
    c.outline(factor=-0.4)
    for x, y in ((5, 4), (5, 5), (6, 4)):
        c.set(x, y, hexc("cfffff"))
    for x, y in ((1, 2), (14, 12), (13, 1)):
        c.set(x, y, hexc("d040ff"))


@sprite("phase_shard")
def phase_shard(c):
    purple = hexc("b060f0", 230)
    for y in range(16):
        for x in range(16):
            u = (x + 0.5 - 8) * 0.85 + (y + 0.5 - 8) * 0.53
            v = -(x + 0.5 - 8) * 0.53 + (y + 0.5 - 8) * 0.85
            if abs(u) / 2.8 + abs(v) / 7.2 <= 1:
                c.set(x, y, shade(purple, 0.35 if u < 0 else -0.25))
    c.outline(factor=-0.55)
    c.line(6.4, 4.2, 9.6, 11.8, hexc("f4d8ff", 230), width=0.6)
    for x, y in ((2, 3), (13, 13), (12, 2)):
        c.set(x, y, hexc("e0b0ff"))


# ----------------------------------------------------------------------
# Witch
# ----------------------------------------------------------------------

@sprite("bottomless_brew")
def bottomless_brew(c):
    glass = hexc("cfe2ea", 200)
    c.disc(8, 10, 5.0, glass, light=0.4, dark=0.3)
    c.line(8, 2.4, 8, 6, glass, width=2.6)
    brew = hexc("8a3fd0")
    c.ellipse(8, 10.8, 4.2, 3.8, brew, light=0.55, dark=0.45, mask=lambda x, y: y >= 8)
    c.ellipse(8, 2.0, 1.6, 1.0, hexc("9a6a3a"), light=0.3, dark=0.3)
    c.outline(factor=-0.55)
    for x, y in ((6, 10), (7, 11), (9, 12), (10, 10)):
        c.set(x, y, hexc("d8a8ff"))
    c.set(5, 7, hexc("ffffff"))


@sprite("hexbane_talisman")
def hexbane_talisman(c):
    gold = hexc("e8b830")
    for i in range(30):
        a = math.pi * (1.05 + i / 29 * 0.9)
        c.set(int(8 + math.cos(a) * 6.2), int(7.2 + math.sin(a) * 6.0), gold)
    c.disc(8, 10.6, 3.8, gold, light=0.55, dark=0.5)
    c.ellipse(8, 10.6, 2.6, 1.6, hexc("f4f4ea"), light=0.1, dark=0.1)
    c.disc(8, 10.6, 1.1, hexc("2aa84a"), light=0.4, dark=0.4)
    c.set(8, 10, hexc("0a2a10"))
    c.outline(factor=-0.6)


# ----------------------------------------------------------------------
# Slime
# ----------------------------------------------------------------------

@sprite("royal_jelly")
def royal_jelly(c):
    jelly = hexc("8ad860", 220)
    c.ellipse(8, 11, 6.0, 4.4, jelly, light=0.55, dark=0.4)
    for x, y in ((5, 9), (6, 9), (10, 12)):
        c.set(x, y, hexc("e0ffd0", 230))
    c.outline(factor=-0.45)
    gold = hexc("f2c230")
    c.rows([
        "o.o.o",
        "ooooo",
        "ooooo",
    ], {"o": gold}, ox=6, oy=3)
    c.set(6, 2, hexc("ffe88a"))
    c.set(8, 2, hexc("e02040"))
    c.set(10, 2, hexc("ffe88a"))


@sprite("jellyhammer")
def jellyhammer(c):
    c.line(1.6, 14.4, 8.6, 7.4, hexc("6a4a2e"), width=1.6)
    jelly = hexc("6cc84a", 230)
    for y in range(16):
        for x in range(16):
            u = (x + 0.5 - 10.4) * 0.707 + (y + 0.5 - 5.0) * 0.707
            v = -(x + 0.5 - 10.4) * 0.707 + (y + 0.5 - 5.0) * 0.707
            if abs(u) <= 2.6 and abs(v) <= 4.4:
                c.set(x, y, shade(jelly, -0.2 * u / 2.6 - 0.25 * v / 4.4))
    c.outline(factor=-0.5)
    c.disc(10.4, 5.0, 1.2, hexc("3a8a2a", 230), light=0.3, dark=0.3)
    c.set(9, 3, hexc("e0ffd0"))


# ----------------------------------------------------------------------
# Particles
# ----------------------------------------------------------------------

@sprite("icicle")
def icicle(c):
    ice = hexc("bfe8ff", 230)
    for y in range(16):
        half = 3.0 * (1 - y / 15.5)
        for x in range(16):
            if abs(x + 0.5 - 8) <= half:
                c.set(x, y, shade(ice, 0.3 if x < 8 else -0.2))
    c.outline(factor=-0.35)
    c.line(7, 1, 7.6, 10, hexc("ffffff", 230), width=0.6)


@sprite("paw", 8)
def paw(c):
    d = hexc("2a2030", 200)
    c.ellipse(4, 5, 2.0, 1.6, d, light=0, dark=0)
    for x, y in ((1, 2), (3, 1), (5, 1), (7, 2)):
        c.set(x, y, d)


@sprite("egg_sac")
def egg_sac(c):
    sac = hexc("e8e2cc")
    for y in range(16):
        for x in range(16):
            n = ((x * 5 + y * 3) % 7) / 7.0
            c.set(x, y, shade(sac, (n - 0.5) * 0.25))
    for i in range(0, 16, 4):
        c.line(i, 0, 15 - i, 15, hexc("ffffff", 180), width=0.6)
    for x, y in ((4, 5), (10, 4), (7, 9), (12, 11), (3, 12)):
        c.disc(x, y, 1.2, hexc("6a5a40"), light=0.2, dark=0.2)


@sprite("great_arrow")
def great_arrow(c):
    c.line(2.0, 14.0, 12.0, 4.0, hexc("ece2c6"), width=1.6)
    head = hexc("f8f4e8")
    for y in range(16):
        for x in range(16):
            u = (x + 0.5 - 12.6) * 0.707 - (y + 0.5 - 3.4) * 0.707
            v = (x + 0.5 - 12.6) * 0.707 + (y + 0.5 - 3.4) * 0.707
            if -3.2 <= u <= 0.6 and abs(v) <= (u + 3.2) * 0.7:
                c.set(x, y, shade(head, 0.2 if v < 0 else -0.25))
    for fx, fy in ((1.0, 12.0), (4.0, 15.0)):
        c.line(3.0, 13.0, fx, fy, hexc("c02020"), width=1.2)
    c.outline_outer(factor=-0.6)


@sprite("silk", 8)
def silk(c):
    w = hexc("ffffff", 220)
    c.disc(4, 4, 1.6, w, light=0, dark=0)
    c.set(4, 4, hexc("ffffff"))


@sprite("star", 8)
def star(c):
    y = hexc("ffe14a")
    pts = [(3, 0), (4, 0), (3, 1), (4, 1), (0, 3), (1, 3), (2, 3), (5, 3), (6, 3), (7, 3),
           (2, 2), (3, 2), (4, 2), (5, 2), (2, 4), (3, 4), (4, 4), (5, 4), (1, 5), (2, 5),
           (5, 5), (6, 5), (1, 6), (6, 6), (3, 3), (4, 3)]
    for x, yy in pts:
        c.set(x, yy, y)
    c.set(3, 3, hexc("ffffff"))


@sprite("spore", 8)
def spore(c):
    c.disc(4, 4, 2.6, hexc("a0e060", 230), light=0.5, dark=0.2)
    c.set(4, 4, hexc("e6ffd0"))
    for x, y in ((1, 1), (6, 2), (2, 6)):
        c.set(x, y, hexc("b47cff", 180))


@sprite("sparkle_dot", 8)
def sparkle_dot(c):
    w = hexc("ffffff")
    for x, y in ((3, 1), (3, 2), (3, 4), (3, 5), (1, 3), (2, 3), (4, 3), (5, 3), (3, 3)):
        c.set(x, y, w)
    for x, y in ((3, 0), (3, 6), (0, 3), (6, 3)):
        c.set(x, y, hexc("ffffff", 120))


def main():
    os.makedirs(OUT, exist_ok=True)
    images = {}
    for name, (fn, size) in SPRITES.items():
        c = Canvas(size)
        fn(c)
        img = c.image()
        img.save(os.path.join(OUT, PREFIX + name + ".png"), optimize=True)
        images[name] = img
    if "--preview" in sys.argv:
        out = sys.argv[sys.argv.index("--preview") + 1]
        scale = 8
        cols = 6
        names = sorted(images)
        rows = (len(names) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * 17 * scale, rows * 17 * scale), (60, 60, 70, 255))
        for i, name in enumerate(names):
            w = images[name].width * scale
            img = images[name].resize((w, w), Image.NEAREST)
            sheet.alpha_composite(img, ((i % cols) * 17 * scale, (i // cols) * 17 * scale))
        sheet.save(out)
    print("wrote", len(images), "textures to", OUT)


if __name__ == "__main__":
    main()
