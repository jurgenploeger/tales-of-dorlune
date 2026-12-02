"""Fit the approved ChatGPT button inlays to the native freestanding control canvas."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import binary_erosion

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-variants/hud"
SIZES = {"chat": 45, "inventory": 46, "attack": 48, "items": 45, "run_away": 46}


def rgba(path):
    with Image.open(path) as image:
        return np.asarray(image.convert("RGBA"))


def extract(name, size, base):
    picture = rgba(SOURCE / f"buttons/button_{name}.png")
    assert np.array_equal(picture[:, :, 3], base[:, :, 3])
    changed = np.any(picture != base, axis=2)
    ys, xs = np.nonzero(changed)
    art = picture[ys.min():ys.max() + 1, xs.min():xs.max() + 1, :3]
    mask = changed[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    palette = np.unique(art[mask], axis=0)
    scale = size / max(mask.shape)
    fitted = tuple(round(length * scale) for length in mask.shape[::-1])
    coverage = np.stack([
        np.asarray(Image.fromarray((mask & np.all(art == color, axis=2)).astype("float32"))
                   .resize(fitted, Image.Resampling.BOX))
        for color in palette
    ], axis=2)
    opaque = coverage.sum(axis=2) > 0.5
    edge = opaque & ~binary_erosion(opaque)
    indices = coverage.argmax(axis=2)
    ink = np.argmin(palette.astype(float) @ [0.21, 0.72, 0.07])
    indices[edge & (coverage[:, :, ink] > 0.11)] = ink
    pixels = np.dstack((palette[indices], opaque.astype("uint8") * 255))
    pixels[~opaque] = 0
    cut = Image.fromarray(pixels)
    canvas = Image.new("RGBA", (48, 48))
    canvas.alpha_composite(cut, ((48 - cut.width) // 2, (48 - cut.height) // 2))
    return canvas


if __name__ == "__main__":
    base = rgba(SOURCE / "kit/button_round.png")
    for name, size in SIZES.items():
        extract(name, size, base).save(ROOT / f"art/sprites/control_{name}.png")
