#!/usr/bin/env python3
"""Fit the retained ChatGPT HUD drawings to the clock and location sockets.

The originals stay under art-variants, outside the app bundle. A native drawing
can be reproduced from its alpha bounds, the display grid and its family palette.
Use --sheet FILE for the optional exact 8x review.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageColor, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-variants" / "hud" / "pill-symbols"
SPRITES = ROOT / "art" / "sprites"

# Native canvas, visible fitting box and the established palette of each socket icon.
FIT = {
    "pill_sun": (18, (18, 18), ("3e220d", "b96c1c", "d78411", "eda730", "f5ab14", "fbb424", "fdbd28", "ffce45", "ffe789", "fff5c7")),
    "pill_moon": (18, (16, 17), ("341f40", "7c849c", "a4aec2", "d4d7d9", "ebe9e0", "fdfaeb")),
    "pill_pin": (17, (14, 17), ("3d0b19", "a22938", "cd3841", "e74e4c", "ea5c4f", "f76154", "f88e78", "ffceac")),
}


def fit_image(name, canvas_size, visible_size, colors):
    with Image.open(SOURCE / f"{name}.png") as source:
        source = source.convert("RGBA")
    mask = source.getchannel("A").point(lambda alpha: 255 if alpha >= 128 else 0)
    bounds = mask.getbbox()
    if bounds is None:
        raise ValueError(f"{name}: the source has no opaque pixels")
    crop = source.crop(bounds)
    nearest = crop.resize(visible_size, Image.Resampling.NEAREST)
    alpha = np.array(nearest.getchannel("A")) >= 128
    # A cell may straddle an ink line and a bright facet. Keep that source ink
    # on the silhouette, and area-sample the enamel inside to retain the bevel.
    if name == "pill_moon":
        sample = nearest
    else:
        sample = crop.resize(visible_size, Image.Resampling.BOX)
    rgb = np.array(sample.convert("RGB"), dtype=np.int32)
    swatches = np.array([ImageColor.getrgb("#" + color) for color in colors])
    distances = ((rgb[:, :, None, :] - swatches) ** 2).sum(axis=3)
    fitted = swatches[distances.argmin(axis=2)]
    mask = nearest.getchannel("A").point(lambda a: 255 if a >= 128 else 0)
    core = ImageOps.expand(mask, border=1).filter(ImageFilter.MinFilter(3)).crop(
        (1, 1, mask.width + 1, mask.height + 1))
    edge = alpha & (np.array(core) == 0)
    original = np.array(crop)
    ink = (original[:, :, :3].max(axis=2) < 105) & (original[:, :, 3] >= 128)
    ink_share = Image.fromarray(ink.astype(np.uint8) * 255).resize(visible_size, Image.Resampling.BOX)
    center_ink = np.array(nearest.convert("RGB")).max(axis=2) < 105
    fitted[center_ink | (edge & (np.array(ink_share) > 0))] = swatches[0]
    native = Image.fromarray(np.dstack((fitted * alpha[:, :, None], 255 * alpha)).astype(np.uint8))
    canvas = Image.new("RGBA", (canvas_size, canvas_size))
    canvas.paste(native, ((canvas_size - native.width) // 2, (canvas_size - native.height) // 2))
    return canvas


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sheet", type=Path)
    args = parser.parse_args()
    sheet = Image.new("RGBA", (66, 22), "#17243a")
    for index, (name, geometry) in enumerate(FIT.items()):
        native = fit_image(name, *geometry)
        native.save(SPRITES / f"{name}.png")
        sheet.alpha_composite(native, (22 * index + 2, 2))
    if args.sheet:
        sheet.resize((sheet.width * 8, sheet.height * 8), Image.Resampling.NEAREST).save(args.sheet)


if __name__ == "__main__":
    main()
