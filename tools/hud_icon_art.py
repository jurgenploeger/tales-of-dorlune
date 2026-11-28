#!/usr/bin/env python3
"""Draw the static day, night and coordinate pictures for ArtPill at their HUD sizes.

Each character is one art pixel. The day palette borrows from the gold coin,
the night palette from silver and moonlight, and the pin from the red item ramp.
Run from any directory, optionally with --sheet FILE for an enlarged preview.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageColor

from pixel_kit import outline_deep

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "art" / "sprites"


def stamp(image, rows, palette, x, y):
    for row_index, row in enumerate(rows):
        for column, swatch in enumerate(row):
            if swatch != ".":
                image.putpixel((x + column, y + row_index), ImageColor.getcolor(palette[swatch], "RGBA"))


def draw_sun():
    palette = {"k": "#3e220d", "s": "#b96c1c", "a": "#eda730", "g": "#ffce45",
               "h": "#ffe789", "w": "#fff5c7"}
    # Temper the amber rays with the same one-pixel outline used on the coin.
    # Treat the ray tips as separate stamps so the small diagonal notches stay open.
    rays = Image.new("RGBA", (18, 18))
    for rows, x, y in [
        (["hg", "ga", "as"], 8, 1), (["as", "ga", "gs"], 8, 14),
        (["hga", "gas"], 1, 8), (["ags", "gas"], 14, 8),
        (["h.", ".g"], 3, 3), ([".h", "g."], 13, 3),
        ([".g", "a."], 3, 13), (["g.", ".a"], 13, 13),
    ]:
        stamp(rays, rows, palette, x, y)
    image = Image.fromarray(outline_deep(np.asarray(rays)))
    stamp(image, [
        "...kkkk...", "..khhggk..", ".khwwhggk.", "khwwhgggak", "khwhggggak",
        "khgggggaak", "kgggggaaak", ".kgaaaask.", "..kasssk..", "...kkkk...",
    ], palette, 4, 4)
    return image


def draw_moon():
    image = Image.new("RGBA", (18, 18))
    palette = {"k": "#341f40", "s": "#7c849c", "a": "#a4aec2", "g": "#d4d7d9",
               "h": "#ebe9e0", "w": "#fdfaeb"}
    stamp(image, [
        "......kkk", "....kkhwk", "...khwwk", "..khwwhk", ".khwwhgk",
        ".khwhgak", "khwhggak", "khhhggask", "khhaagaask", "khhgagggask.....k",
        "khhhggggaaskk..kk", ".khhhggggaaaakkhk", ".khghhhhggggghgk",
        "..khgggggghhggak", "...kaggghhhgaak", "....kkaaaaaskk", "......kkkkkk",
    ], palette, 0, 0)
    return image


def draw_pin():
    image = Image.new("RGBA", (17, 17))
    palette = {"k": "#3d0b19", "s": "#a22938", "a": "#cd3841", "g": "#ea5c4f",
               "h": "#f88e78", "w": "#ffceac"}
    stamp(image, [
        "....kkkkk", "..kkhhhhhkk", ".khwwhggggsk.", ".khwhgggggask.", "khwhgkkksgaak",
        "khhgk...ksgak", "khhgk...ksgak", "khggk...ksgak", "kgggakkkgassk",
        ".kggggaaassk.", "..kgggaaask..", "..kgggaassk..", "...kggaask...", "....kgask....",
        "....kgask....", ".....ksk.....", "......k......",
    ], palette, 2, 0)
    return image


DRAWINGS = {"pill_sun": draw_sun, "pill_moon": draw_moon, "pill_pin": draw_pin}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sheet", type=Path)
    args = parser.parse_args()
    sheet = Image.new("RGBA", (3 * 22, 22), "#17243a")
    for index, (name, draw) in enumerate(DRAWINGS.items()):
        image = draw()
        image.save(SPRITES / f"{name}.png")
        sheet.alpha_composite(image, (22 * index + 2, 2))
    if args.sheet:
        sheet.resize((sheet.width * 8, sheet.height * 8), Image.Resampling.NEAREST).save(args.sheet)


if __name__ == "__main__":
    main()
