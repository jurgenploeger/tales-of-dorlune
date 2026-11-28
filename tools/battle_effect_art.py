#!/usr/bin/env python3
"""Draw the native battle-only effect strips in art/sprites. Use --check to verify the bundle."""
import argparse
from pathlib import Path
import json

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art/sprites"
DARK, TEAL, LIGHT = "#204e60", "#52cab8", "#e2fff1"
ICE = ("#315a86", "#64b4dd", "#d8f7ff")


def spell_checks():
    skills = json.loads((ROOT / "content/skills.json").read_text())
    for skill in skills["skills"] if isinstance(skills, dict) else skills:
        stem = f"spell_{skill['id']}"
        for part, cells, required in [("cast", 6, True), ("impact", 8, True), ("fly", 4, False), ("flyup", 4, False)]:
            path = OUT / f"{stem}_{part}.png"
            if not required and not path.exists():
                assert not (OUT / f"{stem}_{'flyup' if part == 'fly' else 'fly'}.png").exists(), stem
                continue
            with Image.open(path) as image:
                assert image.size == (64 * cells, 64), path
                for x in range(cells):
                    alpha = image.crop((x * 64, 0, (x + 1) * 64, 64)).convert("RGBA").getchannel("A")
                    assert alpha.getbbox() and set(alpha.tobytes()) <= {0, 255}, (path, x)


def diamond(draw, x, y, radius, color):
    draw.polygon([(x, y-radius), (x+radius, y), (x, y+radius), (x-radius, y)], fill=color)


def spark(draw, x, y, size, tint, core):
    draw.line((x-size, y, x+size, y), fill=tint)
    draw.line((x, y-size, x, y+size), fill=tint)
    draw.point((x, y), fill=core)


def draw_claws(draw, f):
    for lane in range(3):
        x = 3 + lane * 7
        if f < 3:
            end = 9 + f * 4
            draw.line((x, end, x+7, max(2, end-10), x+11, max(1, end-14)), "#9d474c", width=3)
            draw.line((x+1, end-1, x+8, max(2, end-11)), "#ffbd87", width=2)
            draw.point((x+5, end-6), "#fff5cb")
        if f >= 2:
            spark(draw, x+3, 20+lane*2, 3-f, "#f19968", "#fff1ba")


def draw_bolt(draw, f):
    draw.polygon([(1, 8), (5, 6), (9, 4), (13, 5), (15, 8), (12, 11), (8, 11), (5, 9)], "#502c78")
    draw.polygon([(3, 8), (8, 6), (12, 6), (14, 8), (11, 10), (8, 9)], "#b983ee")
    draw.line((8, 8, 12, 8), "#f4ddff", width=1)
    draw.point((f % 2, 5 + f * 2), "#b983ee")


def draw_puff(draw, f):
    for i, (x, y) in enumerate([(10, 14), (13, 10), (14, 14), (9, 10), (12, 17)]):
        x += (-1 if i % 2 else 1) * f
        y -= f * 2
        radius = (2, 4, 3, 1)[f]
        diamond(draw, x, y, radius, "#4d4c5a")
        diamond(draw, x, y-1, max(0, radius-1), "#aaa2a0")


def draw_sparks(draw, f):
    for i, (x, y) in enumerate([(16, 16), (10, 8), (22, 21), (9, 23), (23, 9), (16, 4)]):
        x += (1 if x > 16 else -1) * f
        y += (1 if y > 16 else -1) * f
        radius = (2, 3, 2, 1)[f]
        if i or f < 2:
            spark(draw, x, y, radius, "#ffc067", "#fff1bd")


def draw_ice(draw, f, w, h):
    # Transparent through the face and body. The lowest crystals touch the actor's feet.
    inset = (8, 5, 2, 2)[f]
    for side in [-1, 1]:
        x = inset if side == 1 else w-1-inset
        for y, reach, high in [(h-2, 11, 18), (h-4, 6, 27), (h-11, 5, 15)]:
            top = max(2, y - high * (f+2) // 5)
            draw.polygon([(x, y), (x, top+5), (x+2*side, top), (x+reach*side, y-2), (x+reach*side, y)], ICE[0])
            draw.polygon([(x+side, y-2), (x+2*side, top+2), (x+(reach-2)*side, y-2)], ICE[1])
            draw.line((x+2*side, top+2, x+side, y-3), ICE[2], width=1)
    if f >= 2:
        draw.line((inset+8, h-2, w-1-inset-8, h-2), ICE[1])
        for x, y in [(inset+4, h//4), (w-inset-8, h//4+3), (w-inset-5, h//2)]:
            spark(draw, x, y, 2 if f == 2 else 1, ICE[1], ICE[2])


def draw_status(draw, kind):
    if kind == "poison":
        draw.polygon([(5, 0), (9, 7), (9, 10), (7, 12), (3, 12), (1, 10), (1, 7)], "#39264f")
        draw.polygon([(5, 2), (8, 8), (8, 10), (2, 10), (2, 8)], "#ae71e3")
        draw.line((4, 6, 3, 8), "#f8dbff", width=1)
        return
    down = kind == "lowered"
    outline, fill, core = ("#66263c", "#f27888", "#ffe0d8") if down else ("#234768", "#65b8ef", "#e0faff")
    def points(coords):
        return [(x, 12-y if down else y) for x, y in coords]
    draw.polygon(points([(5,0),(10,6),(10,8),(8,8),(8,12),(2,12),(2,8),(0,8),(0,6)]), outline)
    draw.polygon(points([(5,2),(9,7),(7,7),(7,11),(3,11),(3,7),(1,7)]), fill)
    draw.line(points([(2,6),(5,3),(7,5)]), core, width=1)


def draw_rune(draw, f):
    widths = (24, 42, 60, 60)
    w = widths[f]
    draw.ellipse((32-w//2, 16-w//5, 31+w//2, 15+w//5), outline=DARK, width=3)
    draw.ellipse((33-w//2, 17-w//5, 30+w//2, 14+w//5), outline=TEAL)
    draw.ellipse((36-w//2, 19-w//5, 27+w//2, 12+w//5), outline=DARK)
    diamond(draw, 32, 16, 2, LIGHT)
    if f >= 2:
        for x in [17, 47]:
            draw.line((x-2, 16, x, 14, x+2, 16, x, 18, x-2, 16), LIGHT)


def draw_beam(draw, f):
    for y in range(16):
        draw.point((2, y), DARK)
        draw.point((5, y), TEAL)
        if (y+f*4) % 8 < 3:
            draw.point((3 + (y % 2), y), LIGHT)


def draw_spiral(draw, f):
    from math import cos, sin, tau
    for n in range(16):
        phase = (n+f/4) / 16
        angle = phase * tau * 2
        x = round(15.5 + cos(angle)*(10-6*phase))
        y = round(28 - 25*phase + sin(angle)*2)
        diamond(draw, x, y, 1 if n % 3 == 0 else 0, LIGHT if n % 2 else TEAL)


def draw_outcome(draw, f, success):
    for i, (dx, dy) in enumerate([(0,-1),(1,-1),(1,0),(1,1),(0,1),(-1,1),(-1,0),(-1,-1)]):
        reach = (13 - 2*f) if success else (3 + 2*f)
        x, y = 15 + dx*reach, 15 + dy*reach
        spark(draw, x, y, 2 if f < 3 else 1, "#ffb15d" if success else TEAL, "#fff2a8" if success else LIGHT)
        if i % 2 == 0 and f < 3:
            diamond(draw, x, y, 1, "#fff2a8" if success else LIGHT)
    if success and 1 <= f <= 3:
        spark(draw, 15, 15, f+1, "#ffb15d", "#fff2a8")


def draw_wave(draw, f):
    wave = [(0, 19), (10, 23), (17, 18), (24, 15), (31, 16), (39, 21), (47, 22), (56, 19), (63, 19)]
    shift = (0, -2, -1, 1)[f]
    line = [(x, y+shift) for x,y in wave]
    draw.line(line, "#205971", width=5)
    draw.line([(x, y-1) for x,y in line], "#52b6de", width=3)
    draw.line([(x, y-2) for x,y in line], "#dcfaff")
    for x, y in [(12,23),(31,13),(37,17),(50,23),(59,16)]:
        draw.point((x, y+shift-2), "#dcfaff")


def make(check):
    def strip(name, width, height, count, render):
        image = Image.new("RGBA", (width*count, height))
        for f in range(count):
            frame = Image.new("RGBA", (width, height))
            render(ImageDraw.Draw(frame), f)
            assert frame.getbbox() and set(frame.getchannel("A").tobytes()) <= {0, 255}, (name, f)
            image.paste(frame, (f*width, 0))
        path = OUT / f"battle_fx_{name}.png"
        if check:
            with Image.open(path) as saved:
                assert saved.size == image.size and saved.convert("RGBA").tobytes() == image.tobytes(), path
        else:
            image.save(path)

    strip("claws", 32, 32, 4, draw_claws)
    strip("bolt", 16, 16, 4, draw_bolt)
    path = OUT / "battle_fx_bolt_up.png"
    # A quarter turn keeps native pixels and points the drawn bolt up.
    with Image.open(OUT / "battle_fx_bolt.png") as horizontal:
        vertical = Image.new("RGBA", horizontal.size)
        for f in range(4):
            cell = horizontal.crop((f*16, 0, f*16+16, 16)).transpose(Image.Transpose.ROTATE_90)
            vertical.paste(cell, (f*16, 0))
        if check:
            with Image.open(path) as saved:
                assert saved.tobytes() == vertical.tobytes(), path
        else:
            vertical.save(path)
    strip("puff", 24, 24, 4, draw_puff)
    strip("spark", 32, 32, 4, draw_sparks)
    for size in [40, 48, 64]:
        strip(f"ice_{size}", size, size, 4, lambda d, f: draw_ice(d, f, size, size))
    for mark in ["poison", "lowered", "raised"]:
        strip(mark, 11, 13, 1, lambda d, f: draw_status(d, mark))
    strip("rune", 64, 32, 4, draw_rune)
    strip("beam", 8, 16, 4, draw_beam)
    strip("spiral", 32, 32, 4, draw_spiral)
    strip("seal_close", 32, 32, 5, lambda d, f: draw_outcome(d, f, True))
    strip("seal_break", 32, 32, 5, lambda d, f: draw_outcome(d, f, False))
    strip("wave", 64, 32, 4, draw_wave)
    strip("seal_mark", 7, 7, 2, lambda d, f: (diamond(d, 3, 3, 3, DARK), diamond(d, 3, 3, 2, LIGHT if f else TEAL)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    make(args.check)
    if args.check:
        spell_checks()
        print("Battle auxiliary and skill strips match native dimensions and hard alpha.")
