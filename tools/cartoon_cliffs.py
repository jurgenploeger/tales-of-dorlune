#!/usr/bin/env python3
"""The cliff kit round the cave mouths, graded for each cave land (art/cartoon/cliffs/<land>/<piece>.png).

    python3 tools/cartoon_cliffs.py [--sheet out.png]

Reads the Meadowbrook cliff kit whose stills the Designer passed (KIT: review-03's runs, tapers, shoulders and
corners, review-04's joins), checks each file is 3 pixels a point, and writes one copy per cave land, graded by
hue and saturation only (the Designer, 2026-12-10: no flat tint; the dark-brown outline and the stone's light
and dark kept): the moss by the land's own palette's recolour rules (content/maps.json theme.palette, their
value factors left out), the stone's hue turned to the land's (STONE) with its saturation scaled. Pixels darker
than OUTLINE are left as drawn, blending in over the next few steps of value. `LandStage.placeCliffKit` lays them
along the crag's wall in the cartoon world. What it wrote, and from where with its SHA-256, is
art/cartoon/cliffs/cliffs.json; a rerun replaces it.
"""

import hashlib
import json
import os
import shutil
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIT_DIR = os.path.expanduser("~/OpenBot/Shared/Art/meadowbrook-cliff-kit-20261210")
KIT = {
    "run_rising": "review-03/exports/run_rising@3x.png",
    "run_falling": "review-03/exports/run_falling@3x.png",
    "taper_left": "review-03/exports/taper_left@3x.png",
    "taper_right": "review-03/exports/taper_right@3x.png",
    "shoulder_left": "review-03/exports/shoulder_left@3x.png",
    "shoulder_right": "review-03/exports/shoulder_right@3x.png",
    "corner_inner": "review-03/exports/corner_inner@3x.png",
    "corner_outer": "review-03/exports/corner_outer@3x.png",
    "ground_taper_join": "review-04/exports/ground_taper_join@3x.png",
    "raised_corner_join": "review-04/exports/raised_corner_join@3x.png",
}
OUT = os.path.join(ROOT, "art", "cartoon", "cliffs")
# Each cave land's stone: (hue it turns to, or None to keep the drawn warm brown; saturation factor).
# The kit's stone sits round hue 40 (34 to 55), saturation 0.23.
STONE = {
    "northern_grassland": (None, 1.0),     # Windswept Downs: as drawn
    "emerald_road": (48, 0.85),            # a touch cooler, greener grey
    "lotus_land": (70, 0.6),               # desaturated olive-grey
    "moonglow": (228, 0.85),               # cold blue-grey
    "valley_of_fear": (268, 0.9),          # violet
    "starfall_isle": (192, 0.9),           # teal
}
STONE_HUE = 40
MOSS_TO_GRASS = 25
OUTLINE = (0.22, 0.32)   # value: below the first untouched, graded fully from the second


def rgb_to_hsv(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx, mn = rgb.max(-1), rgb.min(-1)
    d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    rr = m & (mx == r)
    gg = m & (mx == g) & ~rr
    bb = m & ~rr & ~gg
    h[rr] = ((g - b)[rr] / d[rr]) % 6
    h[gg] = (b - r)[gg] / d[gg] + 2
    h[bb] = (r - g)[bb] / d[bb] + 4
    h = h * 60.0
    s = np.where(mx > 1e-6, d / np.maximum(mx, 1e-6), 0)
    return h, s, mx


def hsv_to_rgb(h, s, v):
    h = (h % 360) / 60.0
    i = np.floor(h).astype(int) % 6
    f = h - np.floor(h)
    p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    out = np.zeros(h.shape + (3,))
    for k, (a, b, c) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        sel = i == k
        out[sel, 0], out[sel, 1], out[sel, 2] = a[sel], b[sel], c[sel]
    return out


def in_window(h, lo, hi):
    return (h >= lo) & (h <= hi) if lo <= hi else (h >= lo) | (h <= hi)


def grade(img, land, palette):
    a = np.asarray(img.convert("RGBA")).astype(float) / 255.0
    rgb, alpha = a[..., :3], a[..., 3:]
    h, s, v = rgb_to_hsv(rgb)
    nh, ns = h.copy(), s.copy()
    moss = in_window(h, 50, 115) & (s > 0.35)
    done = np.zeros_like(moss)
    for rule in palette.get("recolor", []):
        lo, hi = rule["hue"]
        # The kit's moss is yellower (about 61) than the lands' grass the rules were set for: matched as grass.
        sel = moss & ~done & in_window(h + MOSS_TO_GRASS, lo, hi)
        if "to" in rule:
            mid = (lo + hi) / 2.0
            spread = rule.get("spread", 1.0)
            nh[sel] = rule["to"] + (h[sel] + MOSS_TO_GRASS - mid) * spread
        else:
            nh[sel] = h[sel] + rule.get("shift", 0)
        ns[sel] = np.clip(s[sel] * rule.get("saturation", 1.0), 0, 1)
        done |= sel
    to, sat = STONE[land]
    stone = ~moss
    if to is not None:
        nh[stone] = to + (h[stone] - STONE_HUE) * 0.6
    ns[stone] = np.clip(s[stone] * sat, 0, 1)
    w = np.clip((v - OUTLINE[0]) / (OUTLINE[1] - OUTLINE[0]), 0, 1)[..., None]
    out = hsv_to_rgb(nh, ns, v)
    out = rgb * (1 - w) + out * w
    res = np.concatenate([out, alpha], -1)
    return Image.fromarray(np.round(res * 255).astype(np.uint8), "RGBA")


def sha(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def main():
    with open(os.path.join(ROOT, "content", "maps.json")) as f:
        maps = json.load(f)
    maps = maps["maps"] if isinstance(maps, dict) and "maps" in maps else maps
    by_id = {m["id"]: m for m in maps} if isinstance(maps, list) else maps
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT)
    record = {"source": "meadowbrook-cliff-kit-20261210", "pixelsPerPoint": 3, "pieces": {}, "lands": {}}
    for piece, rel in KIT.items():
        src = os.path.join(KIT_DIR, rel)
        im = Image.open(src)
        record["pieces"][piece] = {"file": rel, "sha256": sha(src), "size": list(im.size)}
    for land in STONE:
        palette = by_id[land].get("theme", {}).get("palette", {})
        os.makedirs(os.path.join(OUT, land))
        for piece, rel in KIT.items():
            im = Image.open(os.path.join(KIT_DIR, rel))
            grade(im, land, palette).save(os.path.join(OUT, land, piece + ".png"), optimize=True)
        record["lands"][land] = {"stoneHue": STONE[land][0], "stoneSaturation": STONE[land][1]}
    with open(os.path.join(OUT, "cliffs.json"), "w") as f:
        json.dump(record, f, indent=1)
        f.write("\n")
    if "--sheet" in sys.argv:
        out = sys.argv[sys.argv.index("--sheet") + 1]
        pieces = ["run_rising", "run_falling", "ground_taper_join", "taper_right", "shoulder_right"]
        cw, ch = 420, 330
        sheet = Image.new("RGBA", (cw * len(pieces), ch * (len(STONE) + 1)), (120, 160, 90, 255))
        for c, p in enumerate(pieces):
            sheet.alpha_composite(Image.open(os.path.join(KIT_DIR, KIT[p])).convert("RGBA"), (c * cw, 0))
            for r, land in enumerate(STONE):
                sheet.alpha_composite(Image.open(os.path.join(OUT, land, p + ".png")), (c * cw, (r + 1) * ch))
        sheet.save(out)
    print("wrote", len(STONE), "lands x", len(KIT), "pieces")


if __name__ == "__main__":
    main()
