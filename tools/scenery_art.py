#!/usr/bin/env python3
"""Scenery of its own kind, drawn in code with tools/pixel_kit.py, where the game had palette swaps of one
sprite: every tree a recolour of RD's round `tree`, every bush of its `berry_bush`. Each species here has a
shape of its own (a willow droops, a cherry spreads, a birch stands tall and pale, a dead tree twists),
so the lands look different by more than their colours.

Each drawing writes art/sprites/<id>.png, which wins over the asset's `derive` in the game
(ArtLibrary.sourceImage), and its big version (`big_<id>`, derived from it at a larger `scale`) follows.
Scored against RD's scenery: `python3 tools/pixel_style.py check --kind scenery art/sprites/<id>.png`.
`--sheet out.png` previews them beside RD's `tree` and `berry_bush`; `ids...` redraws only those.
Needs pillow + numpy. docs/pixel-style.md has the rules.
"""

import math
import pathlib
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from pixel_kit import SS, Material, Sprite  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPRITES = ROOT / "art" / "sprites"


def rng(seed):
    return np.random.default_rng(seed)


def shade_of(hexcode, k):
    """`hexcode` k times as light (k < 1 darker, a touch more saturated and cooler)."""
    import colorsys
    r, g, b = (int(hexcode.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4))
    h, sat, v = colorsys.rgb_to_hsv(r, g, b)
    if k < 1:
        sat, h = min(1, sat * (1 + (1 - k) * 0.5)), h + (1 - k) * 0.04 * (1 if (h * 360 - 50) % 360 < 180 else -1)
    else:
        sat = sat * (1 - (k - 1) * 0.6)
    r, g, b = colorsys.hsv_to_rgb(h % 1, sat, min(1, v * k))
    return "#%02x%02x%02x" % tuple(int(c * 255) for c in (r, g, b))


def foliage(hexcode, texture=0.03):
    """A leaf colour's three materials: in the light (top left of a canopy), middle, and in its shadow."""
    return [Material(shade_of(hexcode, k), texture=texture, shades=6, variety=1.5) for k in (1.2, 1.0, 0.78, 1.42)]


# How much rounder a cluster's dome of light is with no sheen patch on it (puffs).
ROUNDER = 1.45


def puffs(s, cx, cy, rx, ry, mats, count, size, seed, flat=1.0, skip=None, bulge=3.0, sheen=0.0, lean=(1.0, 1.0)):
    """A canopy as RD paints one: clusters of leaves, each a small dome lit on its own, scattered over an
    ellipse from the back (top) to the front (bottom), so each lower cluster overlaps the one behind it
    and casts its shadow on it. Clusters toward the canopy's lower right take its shadow material
    (`mats`: light, middle, shadow, sheen; foliage()); a cluster in the light gets a paler patch toward
    its top left (`sheen`, its size against the cluster's; none by default: on every tree and bush it
    read as a dot in the middle of each ball, the user, 2026-11-14), so with none each cluster's own
    dome of light is made rounder (`bulge`, half again) to light it from its top left instead. `flat` squashes the clusters;
    `skip(x, y)` leaves a gap. `lean` weighs across and down in which clusters fall in shade: (1, 1) the
    lower right, more across than down to keep a crown's front clumps lit as RD's tree does."""
    # On a jittered grid a cluster apart, so the crown is full and even, never lopsided; at most `count`,
    # the nearest the middle.
    r = rng(seed)
    if sheen <= 0:
        bulge *= ROUNDER
    step = size * 1.1
    spots = []
    for j, gy in enumerate(np.arange(cy - ry, cy + ry + 0.01, step * 0.8 * flat)):
        for gx in np.arange(cx - rx + (j % 2) * step / 2, cx + rx + 0.01, step):
            if ((gx - cx) / max(1, rx)) ** 2 + ((gy - cy) / max(1, ry)) ** 2 > 1.05:
                continue
            x, y = gx + r.uniform(-0.25, 0.25) * size, gy + r.uniform(-0.2, 0.2) * size
            if not (skip and skip(x, y)):
                spots.append((x, y))
    if not spots:
        spots = [(cx, cy)]
    spots = sorted(spots, key=lambda p: ((p[0] - cx) / max(1, rx)) ** 2 + ((p[1] - cy) / max(1, ry)) ** 2)[:count]
    for x, y in sorted(spots, key=lambda p: p[1]):
        k = r.uniform(0.8, 1.15)
        side = (lean[0] * (x - cx) / max(1, rx) + lean[1] * (y - cy) / max(1, ry)) / 2
        mat = mats[0] if side < -0.2 else mats[2] if side > 0.3 else mats[1]
        s.ellipse(x, y, size * k, size * k * 0.82 * flat, mat, bulge=bulge)
        if sheen > 0 and side < 0.3 and len(mats) > 3:
            rr = size * k * sheen
            s.ellipse(x - rr * 0.7, y - rr * 0.7 * flat, rr, rr * 0.8 * flat, mats[3], profile="flat")
    return s


def trunk(s, base_x, base_y, top_y, width, mat, lean=0.0, roots=2):
    """A trunk as RD draws one: wider at its foot, flaring into roots splayed long along the ground, and
    shaded in a few browns as bark: lit streaks down its left and middle, a dark groove or two, its right
    side in shadow (the crown above casts its own). Drawn as a stroke of one brown it was a flat pole
    that stood out from the land (playtesting 2026-10-23)."""
    w = width
    tx = base_x + lean
    # Smooth bark, as RD's: its light and shade in broad bands, a little grain, not a speckle.
    mat = Material(mat.base, shades=mat.shades, texture=min(mat.texture, 0.025), grain=mat.grain, variety=1.5)

    def at(t):
        """The trunk's middle and half-width at t (0 at its foot, 1 at its top)."""
        return base_x + lean * t, base_y - (base_y - top_y) * t, w * (0.5 + 0.12 * (1 - t) ** 2)
    ts = np.linspace(0, 1, 8)
    left = [(x - h, y) for x, y, h in (at(t) for t in ts)]
    right = [(x + h, y) for x, y, h in (at(t) for t in ts)]
    s.poly(left + right[::-1], mat, profile="flat", tone=0.5)
    # Roots as RD draws them: separate fingers of different lengths, out and down from the foot, the
    # nearer ones shorter and steeper; each lit along its top. (Two long flat feet, one either side,
    # read as a stand: playtesting 2026-10-23.)
    # (side, how far out in trunk widths, how far below the foot it ends, how high up the trunk it leaves)
    fingers = [(-1, 1.55, 1.5, 7.5), (1, 1.4, 1.2, 7.0), (-1, 0.55, 2.8, 5.0), (1, 0.75, 2.6, 5.5),
               (-1, 1.0, 0.4, 9.0), (1, 0.3, 3.0, 4.5)][:max(2, roots + 1)]
    for side, reach, drop, up in fingers:
        root_x = base_x + side * w * 0.15
        start_y = base_y - up
        tip = (base_x + side * (w * 0.45 + reach * w), base_y + drop)
        dx, dy = tip[0] - root_x, tip[1] - start_y
        n = math.hypot(dx, dy)
        px, py = -dy / n, dx / n
        half = w * 0.4
        mid = (root_x + dx * 0.55 + px * side * 0.6, start_y + dy * 0.55 + py * side * 0.6)    # a slight arch
        s.poly([(root_x + px * half, start_y + py * half), (mid[0] + px * half * 0.55, mid[1] + py * half * 0.55),
                (tip[0] + px * 0.7, tip[1] + py * 0.7), (tip[0] - px * 0.7, tip[1] - py * 0.7),
                (mid[0] - px * half * 0.55, mid[1] - py * half * 0.55), (root_x - px * half, start_y - py * half)], mat,
               profile="flat", tone=0.58 if side < 0 else 0.4)
        s.stroke([(root_x - side * 0.4, start_y), (mid[0] - side * 0.3, mid[1] - 0.5), (tip[0] - side * 0.5, tip[1] - 0.6)],
                 0.8, mat, profile="flat")
        s.shapes[-1][3]["tone"] = 0.64 if side < 0 else 0.54
    # Bark as RD's: the lit left a broad soft band a step lighter, the side away from the light a step
    # darker, a groove or two short and soft. Full-length streaks a near-white and a near-black pixel
    # wide read as stark vertical lines (the user, 2026-11-14).
    shade = [(x + h * 0.35, y) for x, y, h in (at(t) for t in ts)]
    s.poly(shade + right[::-1], mat, profile="flat", tone=0.3)
    lit = [(x - h * 0.75, y) for x, y, h in (at(t) for t in ts)]
    mid = [(x - h * 0.15, y) for x, y, h in (at(t) for t in ts)]
    s.poly(lit + mid[::-1], mat, profile="flat", tone=0.68)
    for off, tone, width_, span in ((0.12, 0.42, 0.8, (0.15, 0.55)), (-0.35, 0.44, 0.7, (0.5, 0.85))):
        line = [(x + h * off, y) for x, y, h in (at(t) for t in np.linspace(*span, 4))]
        s.stroke(line, width_, mat, profile="flat")
        s.shapes[-1][3]["tone"] = tone
    return s


def lower(s, start, dy):
    """The shapes from `start` on (a crown) moved `dy` pixels down, over more of the trunk: RD's trees
    show a short trunk under a low crown, ours stood on long bare poles (playtesting 2026-10-23)."""
    shift(s, start, 0, dy)


def centred(s, start, x):
    """The shapes from `start` on (a crown) moved sideways so their middle is over `x` (the trunk's): a
    crown of clusters on a jittered grid can come out a few pixels to one side (playtesting 2026-10-23:
    the candy trees hung left of their sticks). Returns how far they moved."""
    union = np.zeros_like(s.shapes[start][0])
    for mask, *_ in s.shapes[start:]:
        union |= mask
    cols = np.nonzero(union.any(axis=0))[0]
    dx = round(x - ((cols.min() + cols.max() + 1) / 2 / SS - s.pad))
    shift(s, start, dx, 0)
    return dx


def framed(s, margin=2):
    """`s` (drawn with room round its frame, `PAD`) fitted into its frame: if it overflows a side or the
    top, scaled down about its foot, and moved sideways back in if it only leans out, so it keeps a pixel
    clear all round past its outline (which adds a pixel round each shape), and short enough to stand
    on the row `grounded` puts its foot on; then the room cut away. Its shapes are scaled before they're lit and drawn, so the
    pixels stay crisp. Eight trees and bushes ran off their frames and were cut off in the game (the
    sapling's top by 16 pixels: the user, 2026-11-14)."""
    p, n = s.pad, s.frame
    if not p or not s.shapes:
        return s
    union = np.zeros_like(s.shapes[0][0])
    for mask, *_ in s.shapes:
        union |= mask
    rows, cols = np.nonzero(union.any(axis=1))[0], np.nonzero(union.any(axis=0))[0]
    top, bottom = rows.min() / SS - p, (rows.max() + 1) / SS - p
    left, right = cols.min() / SS - p, (cols.max() + 1) / SS - p
    ax, ay = (left + right) / 2, bottom
    ground = 59 if n == 64 else 28
    k = min(1.0, (n - 2 * margin) / (right - left), (ground - 1 - margin) / max(1e-6, ay - top))   # the outline and rounding take a pixel or two more
    half = (right - left) * k / 2
    tx = min(max(ax, margin + half), n - margin - half)
    if k < 1 or abs(tx - ax) > 1e-6:
        H, W = s.shapes[0][0].shape
        ys, xs = np.mgrid[0:H, 0:W]
        sx = np.floor((ax + ((xs + 0.5) / SS - p - tx) / k + p) * SS).astype(int)
        sy = np.floor((ay + ((ys + 0.5) / SS - p - ay) / k + p) * SS).astype(int)
        ok = (sx >= 0) & (sx < W) & (sy >= 0) & (sy < H)
        sxc, syc = np.clip(sx, 0, W - 1), np.clip(sy, 0, H - 1)

        def moved(a, fill):
            return np.where(ok, a[syc, sxc], fill)
        for i, (mask, mat, profile, extra) in enumerate(s.shapes):
            extra = dict(extra)
            if "centre" in extra:
                cx, cy = extra["centre"]
                extra["centre"] = (tx + (cx - ax) * k, ay + (cy - ay) * k)
            if extra.get("bulge") is not None:
                extra["bulge"] = extra["bulge"] * k
            if extra.get("axis_dist") is not None:
                extra["axis_dist"] = moved(extra["axis_dist"], np.inf)
            if extra.get("height") is not None:
                extra["height"] = moved(extra["height"], 0.0) * k
            if extra.get("detail") is not None and np.ndim(extra["detail"]) == 2:
                extra["detail"] = moved(extra["detail"], 0.0)
            s.shapes[i] = (moved(mask, False), mat, profile, extra)
    cut = slice(p * SS, (p + n) * SS)
    for i, (mask, mat, profile, extra) in enumerate(s.shapes):
        extra = dict(extra)
        for key in ("axis_dist", "height", "detail"):
            if extra.get(key) is not None and np.ndim(extra[key]) == 2:
                extra[key] = extra[key][cut, cut]
        s.shapes[i] = (mask[cut, cut], mat, profile, extra)
    s.w = s.h = n
    s.pad = 0
    return s


def shift(s, start, dx, dy):
    """The shapes from `start` on moved `dx` right and `dy` down, in whole pixels."""
    ox, oy = int(round(dx * SS)), int(round(dy * SS))

    def moved(a, fill):
        out = np.full_like(a, fill)
        h, w = a.shape
        out[max(0, oy):h + min(0, oy), max(0, ox):w + min(0, ox)] = a[max(0, -oy):h - max(0, oy), max(0, -ox):w - max(0, ox)]
        return out
    for k in range(start, len(s.shapes)):
        mask, mat, profile, extra = s.shapes[k]
        extra = dict(extra)
        if "centre" in extra:
            extra["centre"] = (extra["centre"][0] + dx, extra["centre"][1] + dy)
        if extra.get("axis_dist") is not None:
            extra["axis_dist"] = moved(extra["axis_dist"], np.inf)
        if extra.get("height") is not None:
            extra["height"] = moved(extra["height"], 0.0)
        if extra.get("detail") is not None and np.ndim(extra["detail"]) == 2:
            extra["detail"] = moved(extra["detail"], 0.0)
        s.shapes[k] = (moved(mask, False), mat, profile, extra)


def branch(s, points, width, mat):
    s.stroke(points, width, mat)
    return s


# ------------------------------------------------------------------------------------------- trees

BARK = "#7a5232"                 # RD's own tree trunk, warmer and lighter than a dark pole
SIDE_LIGHT = np.array([-0.45, -0.55, 0.7]) / np.linalg.norm([-0.45, -0.55, 0.7])


# Room drawn past each scenery sprite's frame (main sets it), so nothing that overflows is cut off before
# `framed` fits it in.
PAD = 0


def scene(size=64):
    """A sprite lit as scenery is: from the top left, lower than the icons' light, so each cluster of
    leaves is a ball lit on one side; edges darken only where they turn from it."""
    s = Sprite(size + 2 * PAD)
    s.pad, s.frame = PAD, size
    s.light, s.rim = SIDE_LIGHT, "lower"
    s.seams = False         # clusters part by their shadows, not by drawn lines (RD's have none)
    return s


def cherry():
    """blossom_tree: a cherry, wider than tall, its blossom in layered drifts on dark, forking limbs."""
    s = scene()
    bark, pink = Material("#6a4640", texture=0.07), foliage("#ec74ae")
    trunk(s, 32, 60, 40, 6, bark, lean=-1, roots=3)
    branch(s, [(31, 44), (23, 36), (12, 32)], 3.4, bark)
    branch(s, [(31, 44), (41, 35), (52, 31)], 3.4, bark)
    branch(s, [(31, 42), (33, 30)], 3, bark)
    crown = len(s.shapes)
    # Drifts of blossom in tiers, the widest at the bottom, gaps between them showing the limbs.
    for (cx, cy, rx, ry, n, seed) in ((32, 15, 13, 4, 5, 1), (15, 29, 8, 3, 4, 2), (49, 28, 8, 3, 4, 3),
                                      (32, 26, 12, 3, 5, 4)):
        puffs(s, cx, cy, rx, ry, pink, n, 6.5, seed, flat=0.8)
    lower(s, crown, 5)
    return s


def gnarled():
    """dark_tree: a crooked tree, its trunk twisting and leaning, under one ragged crown of dusky purple
    leaves that droops at its ends, a bare twig or two clawing out of it. (Three separate clumps on bare
    branches read, in a forest of them, as crowns with a hole in the middle: playtesting 2026-10-23.)"""
    s = scene()
    bark, leaves = Material("#4a3c4e", texture=0.08), foliage("#7a52b0")
    trunk(s, 30, 60, 40, 7, bark, lean=4, roots=4)
    branch(s, [(33, 44), (28, 34), (33, 24)], 5, bark)
    branch(s, [(32, 40), (20, 33), (12, 27)], 3, bark)
    branch(s, [(33, 36), (44, 30), (53, 25)], 3, bark)
    branch(s, [(5, 28), (1, 31)], 1.6, bark)                        # bare twigs past the leaves
    branch(s, [(58, 27), (62, 30)], 1.6, bark)
    branch(s, [(36, 9), (39, 2)], 1.6, bark)
    # One crown, wider than tall, drooping lower at its ends, its edge notched but never split.
    puffs(s, 33, 17, 25, 9, leaves, 40, 4.4, 11, flat=0.75, skip=lambda x, y: (x - 22) ** 2 + (y - 9) ** 2 < 8)
    for (x, y) in ((9, 27), (57, 26)):
        puffs(s, x, y, 4, 3, leaves, 3, 3.8, 12 + x, flat=0.75)
    return s


def oak(colour, seed=21, ragged=False):
    """A broad oak: a short thick trunk and a wide crown in two rows of clusters; `ragged` leaves gaps
    in it, as an autumn tree has lost some of its leaves."""
    s = scene()
    bark, leaves = Material(BARK, texture=0.07), foliage(colour)
    trunk(s, 32, 60, 36, 8, bark, roots=4)
    branch(s, [(32, 42), (22, 32)], 3.5, bark)
    branch(s, [(32, 40), (43, 31)], 3.5, bark)
    gap = (lambda x, y: (x - 22) ** 2 + (y - 30) ** 2 < 20 or (x - 44) ** 2 + (y - 22) ** 2 < 16) if ragged else None
    crown = len(s.shapes)
    puffs(s, 32, 16, 18, 7, leaves, 7, 7.0, seed, skip=gap)
    puffs(s, 32, 28, 20, 4, leaves, 6, 6.5, seed + 1, flat=0.85, skip=gap)
    lower(s, crown, 5)
    return s


def maple():
    """red_maple: a broad crown, wider than tall, of big round clumps of red leaves, as RD's own tree is
    (about ten clumps, each lit on its top left with a dark crevice under it), on a short dark trunk.
    It was three flat tiers of small puffs, and lost blind to RD's tree: it read as a bonsai or a pagoda
    (2026-11-14, docs/pixel-style.md Learned). Fewer, bigger clumps make the form; the light makes them
    round."""
    s = scene()
    bark = Material("#5e3e30", texture=0.07)
    # Its own warm ramp, as RD's lights lean to yellow (rule 3): an orange-red lit side, crimson in the
    # middle, a deep wine shade; through shade_of the light went pale pink. No sheen patch: on each
    # clump it read as a dot in the middle of a ball (the user, 2026-11-14); a rounder dome of light
    # (`bulge`) lights each one from its top left instead.
    leaves = [Material(c, texture=0.03, shades=6, variety=1.5) for c in ("#f26a34", "#cc3428", "#93202c")]
    trunk(s, 32, 60, 40, 7, bark, roots=3)
    branch(s, [(32, 44), (20, 34)], 3.2, bark)
    branch(s, [(32, 44), (45, 34)], 3.2, bark)
    crown = len(s.shapes)
    puffs(s, 32, 23, 16, 13, leaves, 11, 9.5, 36, flat=0.95, bulge=3.1, lean=(1.5, 0.35))
    centred(s, crown, 32)
    lower(s, crown, 4)
    return s


def birch():
    """golden_tree: a tall, narrow aspen: a pale trunk marked with dark bands, golden leaves in a high
    oval crown."""
    s = scene()
    bark, marks, leaves = Material("#e6e0d0", texture=0.04), Material("#3a3436", texture=0.0), foliage("#f2b822")
    trunk(s, 32, 60, 30, 5, bark, roots=2)
    for y in (54, 47, 41, 36):
        s.stroke([(30.2, y), (32.2, y + 0.6)], 1.2, marks, profile="flat")
    puffs(s, 32, 20, 9, 15, leaves, 9, 5.5, 41, flat=1.1)
    return s


# RD's snow, from its `snow_tree`: shadow to light, and the deep blue-grey it's outlined in. A pale base on
# a ramp turns grey (pixel-style.md, Learned), so snow is drawn in a key blue and laid on these after.
SNOW = ["#4b677f", "#6a8fa1", "#a4c0c4", "#d5e6df", "#f7f8ed"]
SNOW_KEY = "#5a8cff"


def snow_palette(img):
    """Every pixel of the key blue's family (snow, and the outline drawn round it) laid on RD's snow by
    its brightness among them."""
    import colorsys
    a = np.array(img)
    on = a[..., 3] > 0
    hsv = np.array([colorsys.rgb_to_hsv(*(px / 255)) for px in a[..., :3].reshape(-1, 3)]).reshape(a.shape[:2] + (3,))
    key = colorsys.rgb_to_hsv(*(int(SNOW_KEY[k:k + 2], 16) / 255 for k in (1, 3, 5)))[0]
    snowy = on & (np.abs((hsv[..., 0] - key + 0.5) % 1 - 0.5) < 0.06) & (hsv[..., 1] > 0.25)
    if not snowy.any():
        return img
    v = hsv[..., 2][snowy]
    t = (v - v.min()) / max(1e-6, v.max() - v.min())
    ramp = np.array([[int(c[k:k + 2], 16) for k in (1, 3, 5)] for c in SNOW])
    a[..., :3][snowy] = ramp[np.clip(np.round(t * 4.0 + 0.2).astype(int), 0, 4)]
    return Image.fromarray(a, "RGBA")


def pixel_lines(img, lines, colour, lit):
    """Twigs as RD draws them on a bare tree: a line one pixel wide in a dark bark colour, its upper
    left pixel by each step a shade lighter, laid only where nothing's drawn yet (behind the snow). Drawn
    by the kit they'd each get an outline and run together into a dark mass."""
    a = np.array(img)
    h, w = a.shape[:2]
    dark = [int(colour[k:k + 2], 16) for k in (1, 3, 5)]
    light = [int(lit[k:k + 2], 16) for k in (1, 3, 5)]
    for points in lines:
        for (x0, y0), (x1, y1) in zip(points, points[1:]):
            n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
            for t in np.linspace(0, 1, n):
                x, y = int(round(x0 + (x1 - x0) * t)), int(round(y0 + (y1 - y0) * t))
                if 0 <= x < w and 0 <= y < h and a[y, x, 3] == 0:
                    a[y, x] = dark + [255]
                    if y > 0 and a[y - 1, x, 3] == 0 and t < 0.6:
                        a[y - 1, x] = light + [255]
    return Image.fromarray(a, "RGBA")


def frosted():
    """frost_tree: a bare winter tree as RD's snow scenery is drawn: a dark trunk forking into limbs that
    taper to twigs, snow lying on the limbs in soft clumps (RD's own snow colours, `SNOW`), the forks
    holding the most, the twigs bare, and a drift round its foot. Its first drawing, even limbs like
    pipes with a strip of white along each and icicles, looked out of place among RD's snowy trees
    (playtesting 2026-10-23)."""
    s = scene()
    bark = Material("#5d5462", texture=0.06)
    snow = Material(SNOW_KEY, texture=0.02, shades=6, variety=0)
    r = rng(71)
    forks, twigs = [], []

    def grow(x, y, angle, length, width, depth):
        """A limb from (x, y) at `angle` (0 up, negative left), bending a little, forking twice."""
        bend = r.uniform(-0.25, 0.25)
        mx, my = x + math.sin(angle) * length * 0.5, y - math.cos(angle) * length * 0.5
        ex, ey = x + math.sin(angle + bend) * length, y - math.cos(angle + bend) * length
        if width >= 2.0:
            s.stroke([(x, y), (mx, my)], width, bark)
            s.stroke([(mx, my), (ex, ey)], max(1.0, width * 0.72), bark)
        else:                               # a twig: one pixel wide, drawn after (`twigs`)
            twigs.append([(x, y), (mx, my), (ex, ey)])
        if depth:
            forks.append((ex, ey, width, depth))
            for side in (-1, 1):
                grow(ex, ey, angle + bend + side * r.uniform(0.3, 0.55), length * r.uniform(0.7, 0.82),
                     max(1.0, width * 0.62), depth - 1)

    trunk(s, 32, 58, 40, 4.2, bark, lean=-0.6, roots=3)
    crown = len(s.shapes)
    for angle, length in ((-0.85, 11), (-0.25, 12), (0.3, 11.5), (0.9, 10)):
        grow(32 + angle * 2, 42, angle, length, 3.4, 3)
    # Snow lies in the forks of the limbs and the first branches; the twigs past them stay bare.
    for x, y, width, depth in sorted(forks, key=lambda f: f[1]):
        if depth < 2 or (depth == 2 and r.random() < 0.35):
            continue
        size = 1.0 + width * 0.7
        s.ellipse(x, y - size * 0.4, size * 1.25, size * 0.65, snow)
    dx = centred(s, crown, 31.4)                              # its limbs grow at random; centred on the trunk
    twigs[:] = [[(x + dx, y) for x, y in line] for line in twigs]
    s.ellipse(32, 41.5, 4.5, 2.2, snow)                       # in the crotch of the trunk
    s.ellipse(32, 58.5, 13, 3.2, snow)                        # the drift round its foot
    s.finish = lambda img: snow_palette(pixel_lines(img, twigs, "#3a3442", "#6a6070"))
    return s


def willow():
    """swamp_tree: a weeping willow: a dome of leaves with long strands hanging from it nearly to the
    ground, the trunk showing between them."""
    s = scene()
    bark, leaves = Material("#5a4a36", texture=0.07), foliage("#3e9a6a")
    trunk(s, 32, 60, 17, 6, bark, roots=4)              # up into the crown, no gap under it
    puffs(s, 32, 18, 16, 6, leaves, 7, 6.5, 51, flat=0.8)
    r = rng(52)
    for x in np.linspace(12, 52, 11):
        if 27 < x < 37:
            continue
        top = 20 + abs(x - 32) * 0.15
        length = 26 + r.uniform(-4, 6) - abs(x - 32) * 0.3
        s.stroke([(x, top), (x + r.uniform(-1, 1), top + length / 2), (x + r.uniform(-1.5, 1.5), top + length)], 3.0,
                 leaves[1 if x < 32 else 2])
    return s


def jacaranda():
    """lilac_tree: a round lilac crown, panicles of blossom hanging from its rim like cones."""
    s = scene()
    bark, bloom = Material(BARK, texture=0.07), foliage("#a678e0")
    trunk(s, 32, 60, 26, 6, bark, roots=3)
    branch(s, [(32, 40), (23, 29)], 3, bark)
    branch(s, [(32, 38), (41, 28)], 3, bark)
    crown = len(s.shapes)
    for x in (14, 21, 28, 36, 43, 50):
        y = 30 - abs(x - 32) * 0.25
        s.poly([(x - 2.6, y - 3), (x + 2.6, y - 3), (x + 0.4, y + 6)], bloom[1 if x < 40 else 2])
    puffs(s, 32, 19, 17, 10, bloom, 12, 6.0, 61)
    lower(s, crown, 5)
    return s


def candy(colour, stripe):
    """A candy tree: a cotton-candy crown of round puffs on a striped candy stick."""
    s = scene()
    stick, band, fluff = Material("#fff4ec", texture=0.02), Material(stripe, texture=0.02), foliage(colour, 0.02)
    s.stroke([(32, 60), (32, 38)], 5, stick)
    for y in np.arange(58, 38, -4.5):
        s.stroke([(29.6, y), (34.4, y - 2.2)], 1.8, band)
    crown = len(s.shapes)
    puffs(s, 32, 24, 14, 11, fluff, 10, 7.0, 71, bulge=4.0)
    centred(s, crown, 32)
    return s


# ------------------------------------------------------------------------------------------- bushes
# 32 pixels, like RD's `berry_bush`, standing on the bottom row.

def mound(colour, seed, flowers=None, bloom_count=6):
    """A low leafy bush, wider than tall; `flowers` (a colour) dots blossoms over its lit side."""
    s = scene(32)
    leaves = foliage(colour)
    puffs(s, 16, 17, 11, 8, leaves, 40, 3.4, seed, flat=0.9, bulge=2.0)
    if flowers:
        petal, eye = Material(flowers, texture=0.0), Material("#f8d84a", texture=0.0)
        r = rng(seed + 1)
        for _ in range(bloom_count):
            x, y = 16 + r.uniform(-10, 9), 17 + r.uniform(-8, 6)
            s.ellipse(x, y, 1.6, 1.4, petal, profile="flat")
            s.ellipse(x, y, 0.6, 0.6, eye, profile="flat")
    return s


def tumbleweed():
    """dry_bush: a dry tangle of twigs, a ball of them, bleached tan."""
    s = scene(32)
    twig = Material("#b89a62", texture=0.05)
    r = rng(81)
    for _ in range(16):
        a = r.uniform(0, 2 * math.pi)
        x0, y0 = 16 + math.cos(a) * 12, 16 + math.sin(a) * 10
        b = a + math.pi + r.uniform(-0.9, 0.9)
        x1, y1 = 16 + math.cos(b) * 12, 16 + math.sin(b) * 10
        s.stroke([(x0, y0), ((x0 + x1) / 2 + r.uniform(-2, 2), (y0 + y1) / 2 + r.uniform(-2, 2)), (x1, y1)], 1.3, twig)
    return s


def hummock():
    """moss_bush: a mossy hummock over a grey stone, the stone's face showing in front."""
    s = scene(32)
    stone, moss = Material("#8a8a86", texture=0.08), foliage("#6a8a2e")
    s.ellipse(17, 21, 13, 8, stone)
    puffs(s, 15, 14, 11, 5, moss, 30, 3.2, 91, flat=0.8, bulge=2.0)
    return s


def bramble():
    """dark_bush: a thorny bramble: a dusky violet clump with thorned canes arching out over it."""
    s = scene(32)
    stem, leaves, thorn = Material("#4a3058", texture=0.04), foliage("#5e3e80"), Material("#a88cc0", texture=0.0)
    puffs(s, 16, 19, 12, 7, leaves, 40, 3.2, 101, flat=0.9, bulge=2.0)
    for pts in ([(11, 17), (6, 9), (2, 13)], [(18, 15), (23, 6), (30, 10)]):
        s.stroke(pts, 1.6, stem)
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            t = 0.55
            s.ellipse(x0 + (x1 - x0) * t + 1.0, y0 + (y1 - y0) * t - 0.5, 0.6, 0.6, thorn, profile="flat")
    return s


def conifer():
    """pine_sapling: a young fir, three tiers of needles stacked on a short stem."""
    s = scene(32)
    stem, needles = Material(BARK, texture=0.05), foliage("#2e7a4e")
    s.stroke([(16, 31), (16, 25)], 2.6, stem)
    for (top, bottom, half, mat) in ((1, 12, 6, needles[0]), (6, 20, 9, needles[1]), (12, 28, 12.5, needles[2])):
        s.poly([(16, top), (16 + half, bottom), (16 + half * 0.4, bottom - 1.2), (16, bottom + 0.6),
                (16 - half * 0.4, bottom - 1.2), (16 - half, bottom)], mat)
    return s


def snow_conifer():
    """snow_sapling: the young fir under snow, for the cold lands, drawn as RD's snow pine is: tiers of
    bright needles (its greens, which a snow land's palette turns blue with it), snow lying in flat white
    clumps on each tier's top, its shoulders and its branch tips (its own white, `#fafbe9`), and a drift
    round its foot. Bare, the fir came out a dark blue cone among RD's snowy pines (playtesting
    2026-10-24: "these small dark trees don't look so nice")."""
    s = scene(32)
    stem, needles = Material(BARK, texture=0.05), foliage("#41ad55")
    snow = Material("#fafbe9", texture=0.0, shades=4, variety=0)
    s.stroke([(16, 31), (16, 25)], 2.6, stem)
    tiers = ((1, 12, 6, needles[0]), (6, 20, 9, needles[1]), (12, 28, 12.5, needles[2]))
    for top, bottom, half, mat in tiers:
        s.poly([(16, top), (16 + half, bottom), (16 + half * 0.4, bottom - 1.2), (16, bottom + 0.6),
                (16 - half * 0.4, bottom - 1.2), (16 - half, bottom)], mat)
    for top, bottom, half, _ in tiers:
        tall = bottom - top
        s.ellipse(16, top + tall * 0.18, max(1.6, half * 0.28), 1.5, snow, profile="flat")          # on its top
        for side in (-1, 1):                                                                         # shoulders, tips
            s.ellipse(16 + side * half * 0.45, top + tall * 0.52, half * 0.22, 1.2, snow, profile="flat")
            s.ellipse(16 + side * half * 0.86, bottom - 0.8, half * 0.16, 1.0, snow, profile="flat")
    s.ellipse(16, 30.5, 8.5, 1.8, snow, profile="flat")
    return s


def shrub(colour, seed):
    """golden_bush: a rounded shrub, a little taller than wide, in a few big clumps, each lit on its top
    left over the shadow of the one behind. It was forty small tufts, an even noise, and lost blind to
    RD's bushes (2026-11-14): form first, then a little texture."""
    s = scene(32)
    leaves = [Material(c, texture=0.03, shades=6, variety=1.5) for c in ("#f4c236", "#d89020", "#8c4e16", "#fcd862")]
    puffs(s, 16, 16, 10.5, 10.5, leaves, 13, 5.0, seed, bulge=2.6)
    return s


def lilac():
    """lilac_bush: green leaves with lilac flower spikes standing up out of them."""
    s = scene(32)
    leaves, bloom = foliage("#4e8a3a"), foliage("#b08ae6")
    for (x, h) in ((7, 13), (13, 19), (19, 21), (25, 15)):
        s.poly([(x - 3, 20), (x + 3, 20), (x + 0.3, 20 - h)], bloom[0 if x < 16 else 1])
    puffs(s, 16, 22, 12, 5, leaves, 30, 3.2, 111, flat=0.85, bulge=2.0)
    return s


def sapling():
    """sapling: a young tree, a thin stem and a small round crown."""
    s = scene(32)
    stem, leaves = Material(BARK, texture=0.05), foliage("#58b03e")
    s.stroke([(16, 31), (16.5, 16)], 2.6, stem)
    s.stroke([(16.3, 21), (21, 16)], 1.4, stem)
    puffs(s, 16, 10, 9, 7, leaves, 30, 3.4, 121, bulge=2.0)
    return s


def grass_tuft(colour, seed, blades=10, height=(16, 26)):
    """shore_grass: a tuft of long grass by the water (the user, 2026-11-16: "grass sprites on the sides,
    to make it look more natural"), blades fanning up and out from one root, each a tapering leaf that
    bends over at its tip; the ones behind in the shadow colour, the front ones lit."""
    s = scene(32)
    r = rng(seed)
    back, mid, lit = (Material(shade_of(colour, k), texture=0.0, shades=4) for k in (0.72, 0.95, 1.22))
    for i in range(blades):
        t = i / (blades - 1) - 0.5                       # -0.5 left to 0.5 right
        root = 16 + t * 10 + r.uniform(-1, 1)
        h = r.uniform(*height) * (1 - abs(t) * 0.45)
        lean = t * 18 + r.uniform(-2.5, 2.5)
        tip = (root + lean, 28 - h)
        bend = (root + lean * 0.45, 28 - h * 0.6)
        mat = back if i % 3 == 0 else (lit if i % 3 == 1 else mid)
        w = r.uniform(1.1, 1.5)
        s.poly([(root - w / 2, 28.5), (root + w / 2, 28.5), (bend[0] + w * 0.3, bend[1]), tip, (bend[0] - w * 0.3, bend[1])],
               mat, profile="flat")
    return s


def shore_stones(seed=141):
    """shore_stones: two or three smooth stones half in the shallows, the biggest with moss on its top."""
    s = scene(32)
    grey, dark, moss = Material("#a8a69a", texture=0.06), Material("#8c8a80", texture=0.06), foliage("#6e9a3a")
    s.ellipse(11, 23, 7, 4.5, dark)
    s.ellipse(19, 21, 9, 6, grey)
    s.ellipse(25.5, 25, 4, 2.8, grey)
    puffs(s, 17.5, 16.8, 5.5, 2.2, moss, 10, 2.2, seed, flat=0.7, bulge=1.6)
    return s


def water_rock(seed=161):
    """water_rock: a mossy boulder standing in the shallows (the user, 2026-11-16: "We should also have some
    rocks"), its foot under the water: cut off level where the water meets it, taller than the bank's
    stones. No water of its own drawn in: the lake's shows round it in the land's own colour."""
    s = scene(32)
    grey, dark, moss = Material("#a2a096", texture=0.06), Material("#86847a", texture=0.06), foliage("#6e9a3a")
    line = 23.0
    x, y = s._grid()
    for cx, cy, rx, ry, mat in ((11.5, 18, 7.5, 9, dark), (17.5, 16.5, 9, 10.5, grey)):
        s.mask((((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1) & (y < line), mat)
    puffs(s, 16.5, 9, 6.5, 2.6, moss, 12, 2.4, seed, flat=0.7, bulge=1.6)
    return s


def water_slab(seed=162):
    """water_rock_2: a flat slab of rock lying low in the water, wider than it's tall, a crack across it
    and a little moss on its back edge (the user, 2026-11-25: "I also like the rocks in different shapes")."""
    s = scene(32)
    grey, dark, moss = Material("#a6a49a", texture=0.06), Material("#86847a", texture=0.06), foliage("#6e9a3a")
    line = 24.0
    x, y = s._grid()
    s.mask((((x - 16) / 12.5) ** 2 + ((y - 21) / 5.5) ** 2 <= 1) & (y < line), grey)
    s.mask((((x - 22) / 5) ** 2 + ((y - 20.5) / 3.2) ** 2 <= 1) & (y < line), dark)
    s.stroke([(10, 20), (14, 21.5), (17, 20.5)], 0.9, dark)
    puffs(s, 13, 17.2, 4.5, 1.4, moss, 7, 1.8, seed, flat=0.6, bulge=1.4)
    return s


def water_pair(seed=163):
    """water_rock_3: two bare stones side by side, a big round one and a small one leaning on it."""
    s = scene(32)
    grey, light, dark = Material("#a8a69c", texture=0.06), Material("#b6b4aa", texture=0.06), Material("#8a887e", texture=0.06)
    line = 23.5
    x, y = s._grid()
    s.mask((((x - 13) / 7.5) ** 2 + ((y - 18) / 7) ** 2 <= 1) & (y < line), grey)
    s.mask((((x - 22) / 4.5) ** 2 + ((y - 20.5) / 4) ** 2 <= 1) & (y < line), light)
    s.mask((((x - 22) / 4.5) ** 2 + ((y - 20.5) / 4) ** 2 <= 1) & (y < line) & (x > 23.5), dark)
    return s


def water_spire(seed=164):
    """water_rock_4: a tall, narrow stone leaning a little, moss down its shaded side."""
    s = scene(32)
    grey, dark, moss = Material("#a2a096", texture=0.06), Material("#86847a", texture=0.06), foliage("#6e9a3a")
    s.poly([(10.5, 23), (21.5, 23), (19.5, 12), (17, 5.5), (13.5, 9), (11.5, 15)], grey)
    s.poly([(17, 23), (21.5, 23), (19.5, 12), (17.5, 8)], dark)
    puffs(s, 19.5, 18, 2.2, 3.5, moss, 6, 1.7, seed, flat=0.8, bulge=1.4)
    return s


BUSHES = {
    "water_rock": water_rock,
    "water_rock_2": water_slab,
    "water_rock_3": water_pair,
    "water_rock_4": water_spire,
    "shore_grass": lambda: grass_tuft("#4c9636", 151),
    "shore_stones": shore_stones,
    "bush": lambda: mound("#4aa63a", 131),
    "flowering_bush": lambda: mound("#4e9e3e", 132, flowers="#fff4f8", bloom_count=7),
    "autumn_bush": lambda: mound("#d8641e", 133),
    "dry_bush": tumbleweed,
    "moss_bush": hummock,
    "dark_bush": bramble,
    "pine_sapling": conifer,
    "snow_sapling": snow_conifer,
    "golden_bush": lambda: shrub("#eab42a", 134),
    "lilac_bush": lilac,
    "sapling": sapling,
}


TREES = {
    "blossom_tree": cherry,
    "dark_tree": gnarled,
    "autumn_tree": lambda: oak("#e4822a", 22, ragged=True),
    "red_maple": maple,
    "golden_tree": birch,
    "frost_tree": frosted,
    "swamp_tree": willow,
    "lilac_tree": jacaranda,
    "candy_tree_lemon": lambda: candy("#f6e070", "#e8b020"),
    "candy_tree_peach": lambda: candy("#f8b49a", "#e86a5a"),
    "candy_tree_sky": lambda: candy("#a6dcf6", "#5a9ae6"),
}



def grounded(img):
    """Moved up or down so its lowest pixel sits where RD's own tree and bush stand (rows 59 of 64 and
    28 of 32), so it sits on the map as they do."""
    a = np.asarray(img)[..., 3] > 0
    rows = np.nonzero(a.any(axis=1))[0]
    ground = 59 if img.height == 64 else 28
    shift = ground - rows.max()
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (0, int(shift)))
    return out


# A tree's shape, checked as it's drawn (docs/pixel-style.md, Trees): its trunk runs up into its crown
# with no sky between (the willow's and the lilac's didn't: playtesting 2026-10-23), and its crown's
# middle is over its trunk's (the candy trees' hung 3 pixels left), as close as RD's own tree's (1.5).
CROWN_OFF_MAX = 1.5
# Exceptions, each for a reason: the dark tree leans on purpose; the frost tree is bare, its trunk
# running up into twigs with sky between them.
LEANS, BARE = {"dark_tree"}, {"frost_tree"}


def tree_shape(img):
    """(pixels of sky in the trunk's middle column between the ground and the top of the tree, how
    far the crown's middle is from the trunk's, in pixels)."""
    a = np.asarray(img)[..., 3] > 0
    rows = np.nonzero(a.any(axis=1))[0]
    top, bottom = rows.min(), rows.max()
    foot = np.nonzero(a[bottom - 4])[0]
    middle = int(round((foot.min() + foot.max()) / 2))
    column = a[:, middle]
    filled = np.nonzero(column)[0]
    gap = int((~column[filled.min():filled.max() + 1]).sum())
    crown = np.nonzero(a[:top + (bottom - top) // 2].any(axis=0))[0]
    off = (crown.min() + crown.max() + 1) / 2 - (foot.min() + foot.max() + 1) / 2
    return gap, off


# ChatGPT's redraws (docs/ai-sprite-test/trees-bushes, the user, 2026-11-26: "Oke lets do trees and bushes now"),
# copied as drawn over the drawings above wherever one is in art-variants/trees/: same canvas, its foot on the
# same row (59 a tree's, 28 a bush's), hard alpha.
PICKED_DIR = ROOT / "art-variants" / "trees"
FOOT_ROW = {64: 59, 32: 28}
# These approved sources can be omitted in a sparse checkout. The bundled PNG is
# still the picked drawing when its editable source is unavailable.
HISTORICAL_PICKS = {
    "autumn_tree", "blossom_tree", "bush", "candy_tree_lemon", "candy_tree_peach",
    "candy_tree_sky", "dark_bush", "dark_tree", "dry_bush", "flowering_bush",
    "frost_tree", "golden_bush", "golden_tree", "lilac_bush", "lilac_tree",
    "moss_bush", "pine_sapling", "red_maple", "sapling", "snow_sapling", "swamp_tree",
}


def picked(item):
    """ChatGPT's drawing of `item`, if it's there, checked for its canvas, foot row and hard alpha."""
    path = PICKED_DIR / f"{item}.png"
    if not path.exists():
        if item not in HISTORICAL_PICKS:
            return None
        native = SPRITES / path.name
        if not native.is_file():
            raise FileNotFoundError(f"Approved scenery {item} requires {path} or {native}")
        path = native
    img = Image.open(path).convert("RGBA")
    size = 64 if item in TREES else 32
    assert img.size == (size, size), f"{item}: {img.size}, wants {size} × {size}"
    a = np.asarray(img)[..., 3]
    assert set(np.unique(a)) <= {0, 255}, f"{item}: soft alpha"
    foot = np.nonzero(a.any(axis=1))[0].max()
    assert foot == FOOT_ROW[size], f"{item}: its foot on row {foot}, wants {FOOT_ROW[size]}"
    return img


def main(argv):
    sheet = None
    if "--sheet" in argv:
        i = argv.index("--sheet")
        sheet = pathlib.Path(argv[i + 1])
        argv = argv[:i] + argv[i + 2:]
    drawings = {**TREES, **BUSHES}
    ids = argv or sorted(drawings)
    out = {}
    drawn_ids = set()
    global PAD
    for item in ids:
        chosen = picked(item)
        if chosen is not None:
            source = PICKED_DIR / f"{item}.png"
            if source.is_file():
                native = SPRITES / source.name
                data = source.read_bytes()
                if not native.is_file() or native.read_bytes() != data:
                    native.write_bytes(data)
            out[item] = chosen
            continue
        drawn_ids.add(item)
        PAD = 16
        drawn = framed(drawings[item]())
        PAD = 0
        img = grounded(getattr(drawn, "finish", lambda i: i)(drawn.render(outline="tinted")))
        img.save(SPRITES / f"{item}.png")
        out[item] = img
    print(f"checked {len(out)} scenery sprites in art/sprites/")
    bad = []
    for item, img in out.items():
        # ChatGPT's own shapes stand as drawn (the jacaranda's tassels leave a pixel of sky under its crown).
        if item not in TREES or item not in drawn_ids:
            continue
        gap, off = tree_shape(img)
        if gap and item not in BARE:
            bad.append(f"{item}: {gap} pixels of sky between its trunk and its crown")
        if abs(off) > CROWN_OFF_MAX and item not in LEANS:
            bad.append(f"{item}: its crown's middle is {off:+.1f} pixels off its trunk's (at most {CROWN_OFF_MAX})")
    for item, img in out.items():
        # Nothing may touch the frame's edge: a crown that does is cut off in the game (the red maple's
        # was, by its top row: the user, 2026-11-14).
        a = np.asarray(img)[..., 3] > 0
        edges = {"top": a[0].sum(), "left": a[:, 0].sum(), "right": a[:, -1].sum()}
        for side, n in edges.items():
            if n:
                bad.append(f"{item}: {n} pixels on the frame's {side} edge, so it's cut off there (framed should have fitted it)")
    for line in bad:
        print("FAIL " + line)
    if sheet:
        refs = [Image.open(SPRITES / "tree.png").convert("RGBA"), Image.open(SPRITES / "berry_bush.png").convert("RGBA")]
        tiles = refs + list(out.values())
        c = 64 * 3
        board = Image.new("RGBA", (c * min(6, len(tiles)), c * math.ceil(len(tiles) / 6)), (106, 150, 86, 255))
        for n, img in enumerate(tiles):
            k = c // 64
            board.alpha_composite(img.resize((img.width * k, img.height * k), Image.NEAREST), ((n % 6) * c, (n // 6) * c))
        board.save(sheet)
        print(f"sheet in {sheet}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
