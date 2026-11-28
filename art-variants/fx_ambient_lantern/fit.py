"""Fit the retained ChatGPT original to the existing 5 × 7 ambient paper lantern."""
from pathlib import Path

from PIL import Image


def fit(source: Path, destination: Path) -> None:
    image = Image.open(source).convert("RGBA")
    mask = image.getchannel("A").point(lambda a: 255 if a >= 128 else 0)
    native = image.crop(mask.getbbox()).resize((5, 7), Image.Resampling.NEAREST)
    occupied = [native.getpixel((x, y))[:3] for y in range(native.height) for x in range(native.width)
                if native.getpixel((x, y))[3] >= 128]
    samples = Image.new("RGB", (len(occupied), 1))
    samples.putdata(occupied)
    palette = samples.quantize(colors=8, method=Image.Quantize.MAXCOVERAGE)
    pixels = native.convert("RGB").quantize(palette=palette, dither=Image.Dither.NONE).convert("RGBA")
    pixels.putalpha(native.getchannel("A").point(lambda a: 255 if a >= 128 else 0))
    output = Image.new("RGBA", native.size)
    output.alpha_composite(pixels)
    output.save(destination)


if __name__ == "__main__":
    family = Path(__file__).resolve().parent
    fit(family / "chatgpt_1.png", family.parents[1] / "art/sprites/fx_ambient_lantern.png")
