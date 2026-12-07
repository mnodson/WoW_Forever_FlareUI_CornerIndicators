#!/usr/bin/env python3
"""Render the addon icon. No dependencies beyond the standard library.

Writes:
  Media/Icon.tga        64x64 32-bit, used in-game (TOC IconTexture)
  art/icon.svg          vector master (close match; grain via feTurbulence)
  art/icon-<N>.png      512, 400 (CurseForge), 256, 128, 64, 32, 16

Design: a classic-era spell icon. Full-bleed square, worn bevelled gold frame,
dark stone face, and four square indicators in the corners in the old debuff
colours (Magic, Curse, Poison, Disease). The bottom-left one shows a cooldown
swipe with a bright edge. Shapes are kept large and few so the corners still
read at 16-32 px. Each size is rendered natively with distance-based
anti-aliasing.
Usage: python3 scripts/make_icon.py
"""
import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def clamp(v, lo=0.0, hi=1.0):
    return lo if v < lo else hi if v > hi else v


# ---- design (unit coordinates, y down) --------------------------------------

STONE_HI, STONE_LO = hexrgb("#2B3A4A"), hexrgb("#0A0E14")
GLOW = hexrgb("#E8C77A")
# gold ramp: shadow -> mid -> highlight
GOLD = [hexrgb("#24160A"), hexrgb("#6E4A17"), hexrgb("#B0802F"), hexrgb("#E9C877")]
EDGE = hexrgb("#050403")
SWIPE_EDGE = hexrgb("#FFF4C8")

# classic debuff colours, by corner: Magic, Curse, Poison, Disease
TILES = [
    ("tl", hexrgb("#3A8AE8")),
    ("tr", hexrgb("#9A48E0")),
    ("bl", hexrgb("#33A845")),
    ("br", hexrgb("#C06A2A")),
]
SWIPE_TILE = "bl"
SWIPE_DONE = 0.60    # fraction of the cooldown elapsed (lit, clockwise from 12)
SWIPE_DARK = 0.68    # opacity of the swipe shade

BORDER = 0.072   # gold frame width
TILE_GAP = 0.035  # gap between the frame and a tile
TILE_H = 0.122   # tile half-size
TILE_R = 0.006   # tile corner radius
SET_W = 0.032    # gold setting around each tile
CORE_R = 0.05    # soft glow in the middle

# side shading for bevels (light from top-left)
SHADE = {"top": 0.88, "left": 0.70, "right": 0.36, "bottom": 0.22}


def gold(t):
    t = clamp(t) * (len(GOLD) - 1)
    k = min(int(t), len(GOLD) - 2)
    return lerp(GOLD[k], GOLD[k + 1], t - k)


def tile_centre(pos):
    off = BORDER + TILE_GAP + SET_W + TILE_H
    return (off if pos[1] == "l" else 1 - off, off if pos[0] == "t" else 1 - off)


def tile_colours(col):
    """Top and bottom of the fill gradient."""
    return lerp(col, (1, 1, 1), 0.18), lerp(col, (0, 0, 0), 0.35)


SWIPE_ANGLE = SWIPE_DONE * 2 * math.pi


# ---- noise ------------------------------------------------------------------


def _hash(ix, iy):
    h = (ix * 374761393 + iy * 668265263) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def vnoise(x, y):
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = _hash(ix, iy), _hash(ix + 1, iy)
    c, d = _hash(ix, iy + 1), _hash(ix + 1, iy + 1)
    return a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy


def fbm(x, y):
    return vnoise(x * 6, y * 6) * 0.5 + vnoise(x * 13, y * 13) * 0.3 + vnoise(x * 29, y * 29) * 0.2


# ---- raster -----------------------------------------------------------------


def sd_box(u, v, h, r):
    qx, qy = abs(u) - (h - r), abs(v) - (h - r)
    return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r


def render(n):
    px = 1 / n
    # thin details are kept at least about a pixel wide at small sizes
    border = max(BORDER, 1.6 * px)
    set_w = max(SET_W, 1.0 * px)
    edge_w = max(0.014, 0.9 * px)
    grain = n >= 48
    tiles = [(tile_centre(p), tile_colours(col), p == SWIPE_TILE) for p, col in TILES]
    sa, ca = math.sin(SWIPE_ANGLE), math.cos(SWIPE_ANGLE)

    def cov(d):  # d < 0 inside; one-pixel ramp
        return clamp(0.5 - d / px)

    def over(c, rgb, a):
        return lerp(c, rgb, clamp(a))

    def bevel(dists, t, wear, soft):
        # soft-min blend of the side shades so the mitres stay anti-aliased
        dmin = min(dists.values())
        ws = {k: math.exp(-(v - dmin) / soft) for k, v in dists.items()}
        shade = sum(SHADE[k] * w for k, w in ws.items()) / sum(ws.values())
        return gold(shade * (0.72 + 0.28 * math.sin(math.pi * clamp(t))) * wear)

    def tile(c, u, v, cols, swipe, wear):
        d = sd_box(u, v, TILE_H, TILE_R)
        h = TILE_H + set_w
        ds = sd_box(u, v, h, TILE_R)
        if ds > 0.04:
            return c
        # drop shadow, square gold setting, dark rim
        c = over(c, (0, 0, 0), 0.6 * clamp(1 - ds / 0.035))
        dists = {"left": u + h, "right": h - u, "top": v + h, "bottom": h - v}
        c = over(c, bevel(dists, min(dists.values()) / set_w, wear, 0.6 * px), cov(ds))
        c = over(c, EDGE, 0.9 * cov(abs(d) - 0.5 * px - 0.004))
        # fill: vertical gradient plus a gloss band on the upper part
        top, bot = cols
        fill = lerp(top, bot, clamp((v + TILE_H) / (2 * TILE_H)))
        a = cov(d + 0.5 * px + 0.004)
        if grain:
            fill = lerp(fill, (0, 0, 0), 0.22 * (1 - fbm(u * 3 + 0.3, v * 3 + 0.7)))
        c = over(c, fill, a)
        # inner shadow toward the edges, soft light from the top-left
        c = over(c, (0, 0, 0), 0.45 * a * clamp(1 + d / (0.32 * TILE_H)) ** 2)
        c = over(c, (1, 1, 1), 0.14 * a * math.exp(-(math.hypot(u + 0.4 * TILE_H, v + 0.4 * TILE_H)
                                                      / (0.7 * TILE_H)) ** 2))
        if swipe:
            # lit wedge runs clockwise from 12 o'clock to SWIPE_ANGLE
            z = sa * v + ca * u
            lit = max(-u, z) if SWIPE_ANGLE <= math.pi else min(-u, z)
            c = over(c, (0, 0, 0), SWIPE_DARK * a * (1 - cov(lit)))
            # bright edge along the leading ray
            along = sa * u - ca * v
            perp = abs(ca * u + sa * v)
            ed = perp if along > 0 else math.hypot(u, v)
            c = over(c, SWIPE_EDGE, 0.95 * a * cov(ed - edge_w / 2))
        return c

    rows = []
    for j in range(n):
        y = (j + 0.5) * px
        row = bytearray()
        for i in range(n):
            x = (i + 0.5) * px
            wear = 0.82 + 0.3 * vnoise(x * 70, y * 9) * vnoise(x * 9, y * 70) if grain else 1.0
            # stone face: vignette, grain, warm glow in the middle
            rd = math.hypot(x - 0.5, y - 0.45)
            c = lerp(STONE_HI, STONE_LO, clamp(rd / 0.62))
            if grain:
                g = fbm(x, y)
                c = lerp(c, (0, 0, 0), 0.35 * (1 - g))
                c = lerp(c, (1, 1, 1), 0.03 * g)
            c = over(c, GLOW, 0.22 * math.exp(-(rd / 0.2) ** 2))
            c = over(c, lerp(GLOW, (1, 1, 1), 0.5),
                     0.9 * math.exp(-(math.hypot(x - 0.5, y - 0.5) / CORE_R) ** 2))

            # bevelled gold frame with an inner shadow and a dark outer edge
            dists = {"left": x, "right": 1 - x, "top": y, "bottom": 1 - y}
            dmin = min(dists.values())
            c = over(c, (0, 0, 0), 0.55 * clamp(1 - (dmin - border) / (3 * px + 0.02)))
            c = over(c, bevel(dists, dmin / border, wear, 0.6 * px), cov(dmin - border))
            c = over(c, EDGE, 0.8 * cov(abs(dmin - border) - 0.4 * px))
            c = over(c, EDGE, cov(dmin - max(0.012, 0.6 * px)))

            for (tx, ty), cols, swipe in tiles:
                c = tile(c, x - tx, y - ty, cols, swipe, wear)

            row += bytes(round(clamp(v) * 255) for v in c) + b"\xff"
        rows.append(bytes(row))
    return rows


def write_png(path, rows):
    n = len(rows)
    data = b"".join(b"\x00" + r for r in rows)

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

    out = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", n, n, 8, 6, 0, 0, 0))
    out += chunk(b"IDAT", zlib.compress(data, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(out)


def write_tga(path, rows):
    n = len(rows)
    # uncompressed true-colour, 32 bpp, 8 alpha bits, top-left origin
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, n, n, 32, 0x28)
    body = bytearray()
    for r in rows:
        for k in range(0, len(r), 4):
            body += bytes((r[k + 2], r[k + 1], r[k], r[k + 3]))
    with open(path, "wb") as f:
        f.write(header + body)


# ---- svg --------------------------------------------------------------------


def svg():
    S = 512

    def hx(c):
        return "#" + "".join(f"{round(clamp(v) * 255):02X}" for v in c)

    def poly(ps, fill, extra=""):
        return f'<polygon points="{" ".join(f"{a:.2f},{b:.2f}" for a, b in ps)}" fill="{fill}"{extra}/>'

    def grad(gid, top, bot, vert=True, mid=None):
        stops = f'<stop offset="0" stop-color="{hx(top)}"/>'
        if mid:
            stops += f'<stop offset="0.5" stop-color="{hx(mid)}"/>'
        stops += f'<stop offset="1" stop-color="{hx(bot)}"/>'
        return (f'<linearGradient id="{gid}" x1="0" y1="0" x2="{0 if vert else 1}" y2="{1 if vert else 0}">'
                f'{stops}</linearGradient>')

    def bevel_square(x0, y0, x1, y1, w, prefix):
        sides = {
            "top": [(x0, y0), (x1, y0), (x1 - w, y0 + w), (x0 + w, y0 + w)],
            "bottom": [(x0 + w, y1 - w), (x1 - w, y1 - w), (x1, y1), (x0, y1)],
            "left": [(x0, y0), (x0 + w, y0 + w), (x0 + w, y1 - w), (x0, y1)],
            "right": [(x1 - w, y0 + w), (x1, y0), (x1, y1), (x1 - w, y1 - w)],
        }
        return [poly(ps, f"url(#{prefix}_{name})") for name, ps in sides.items()]

    B = BORDER * S
    core = hx(lerp(GLOW, (1, 1, 1), 0.5))
    defs = [
        f'<radialGradient id="stone" cx="0.5" cy="0.45" r="0.62"><stop offset="0" stop-color="{hx(STONE_HI)}"/>'
        f'<stop offset="1" stop-color="{hx(STONE_LO)}"/></radialGradient>',
        f'<radialGradient id="glow" cx="0.5" cy="0.45" r="0.35"><stop offset="0" stop-color="{hx(GLOW)}" '
        f'stop-opacity="0.22"/><stop offset="1" stop-color="{hx(GLOW)}" stop-opacity="0"/></radialGradient>',
        f'<radialGradient id="core"><stop offset="0" stop-color="{core}" stop-opacity="0.9"/>'
        f'<stop offset="1" stop-color="{core}" stop-opacity="0"/></radialGradient>',
        '<filter id="grain" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" '
        'baseFrequency="0.03" numOctaves="3" seed="7"/>'
        '<feColorMatrix values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 -0.9 0.55"/></filter>',
        '<radialGradient id="inshade" cx="0.4" cy="0.4" r="0.75"><stop offset="0.55" stop-color="#000" '
        'stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.45"/></radialGradient>',
        '<filter id="shadow" x="-0.2" y="-0.2" width="1.4" height="1.4">'
        '<feGaussianBlur stdDeviation="6"/></filter>',
    ]
    for name, sh in SHADE.items():
        vert = name in ("top", "bottom")
        defs.append(grad(f"g_{name}", gold(sh * 0.72), gold(sh * 0.72), vert, gold(sh)))
    body = [
        f'<rect width="{S}" height="{S}" fill="url(#stone)"/>',
        f'<rect width="{S}" height="{S}" filter="url(#grain)"/>',
        f'<rect width="{S}" height="{S}" fill="url(#glow)"/>',
        f'<circle cx="{S / 2}" cy="{S / 2}" r="{CORE_R * 2 * S:.2f}" fill="url(#core)"/>',
    ]
    body += bevel_square(0, 0, S, S, B, "g")
    body.append(f'<rect x="{B:.2f}" y="{B:.2f}" width="{S - 2 * B:.2f}" height="{S - 2 * B:.2f}" '
                f'fill="none" stroke="{hx(EDGE)}" stroke-width="2"/>')
    body.append(f'<rect x="3" y="3" width="{S - 6}" height="{S - 6}" fill="none" stroke="{hx(EDGE)}" stroke-width="6"/>')
    h, sw = TILE_H * S, SET_W * S
    for k, (p, col) in enumerate(TILES):
        cx, cy = (v * S for v in tile_centre(p))
        top, bot = tile_colours(col)
        defs.append(grad(f"t{k}", top, bot))
        x0, y0, x1, y1 = cx - h - sw, cy - h - sw, cx + h + sw, cy + h + sw
        body.append(f'<rect x="{x0:.2f}" y="{y0 + 4:.2f}" width="{x1 - x0:.2f}" height="{y1 - y0:.2f}" '
                    'fill="#000" fill-opacity="0.6" filter="url(#shadow)"/>')
        body += bevel_square(x0, y0, x1, y1, sw, "g")
        body.append(f'<rect x="{cx - h:.2f}" y="{cy - h:.2f}" width="{2 * h:.2f}" height="{2 * h:.2f}" '
                    f'rx="{TILE_R * S:.2f}" fill="url(#t{k})" stroke="{hx(EDGE)}" stroke-width="3"/>')
        body.append(f'<rect x="{cx - h:.2f}" y="{cy - h:.2f}" width="{2 * h:.2f}" height="{2 * h:.2f}" '
                    f'rx="{TILE_R * S:.2f}" fill="url(#inshade)"/>')
        if p == SWIPE_TILE:
            # dark wedge from SWIPE_ANGLE clockwise back to 12 o'clock, clipped to the tile
            R = h * 1.5
            ex, ey = cx + R * math.sin(SWIPE_ANGLE), cy - R * math.cos(SWIPE_ANGLE)
            defs.append(f'<clipPath id="tile_clip"><rect x="{cx - h:.2f}" y="{cy - h:.2f}" width="{2 * h:.2f}" '
                        f'height="{2 * h:.2f}" rx="{TILE_R * S:.2f}"/></clipPath>')
            body.append(f'<g clip-path="url(#tile_clip)"><path d="M{cx:.2f},{cy:.2f} L{ex:.2f},{ey:.2f} '
                        f'A{R:.2f},{R:.2f} 0 {int(SWIPE_DONE < 0.5)} 1 {cx:.2f},{cy - R:.2f} Z" fill="#000" fill-opacity="{SWIPE_DARK}"/>'
                        f'<line x1="{cx:.2f}" y1="{cy:.2f}" x2="{ex:.2f}" y2="{ey:.2f}" '
                        f'stroke="{hx(SWIPE_EDGE)}" stroke-width="{0.014 * S:.2f}"/></g>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {S} {S}" width="{S}" height="{S}">\n'
            "<defs>\n" + "\n".join(defs) + "\n</defs>\n" + "\n".join(body) + "\n</svg>\n")


def main():
    os.makedirs(os.path.join(ROOT, "Media"), exist_ok=True)
    os.makedirs(os.path.join(ROOT, "art"), exist_ok=True)
    write_tga(os.path.join(ROOT, "Media", "Icon.tga"), render(64))
    for n in (512, 400, 256, 128, 64, 32, 16):
        write_png(os.path.join(ROOT, "art", f"icon-{n}.png"), render(n))
    with open(os.path.join(ROOT, "art", "icon.svg"), "w") as f:
        f.write(svg())
    print("wrote Media/Icon.tga and art/icon*.{svg,png}")


if __name__ == "__main__":
    main()
