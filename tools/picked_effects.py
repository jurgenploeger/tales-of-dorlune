"""Export the reviewed ChatGPT effect PNGs without changing their pixels or encoding."""
from io import BytesIO
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art/sprites"
PICKS = ROOT / "art-variants/effects_chatgpt"


def picked_bytes(name, width, height, count):
    path = PICKS / f"{name}.png"
    data = path.read_bytes()
    with Image.open(BytesIO(data)) as image:
        if image.format != "PNG" or image.mode != "RGBA" or image.size != (width * count, height):
            raise ValueError(f"Wrong native strip format or dimensions: {path}")
        alpha = image.getchannel("A")
        if not set(alpha.tobytes()) <= {0, 255}:
            raise ValueError(f"Partial alpha in {path}")
        for frame in range(count):
            if not alpha.crop((frame * width, 0, (frame + 1) * width, height)).getbbox():
                raise ValueError(f"Empty frame {frame} in {path}")
    return data


def export(picks, check=False):
    # Preflight the whole family before writing a file.
    outputs = {OUT / f"{name}.png": picked_bytes(name, *size) for name, size in picks.items()}
    for path, data in outputs.items():
        if check:
            if path.read_bytes() != data:
                raise ValueError(f"Export differs from the reviewed pick: {path}")
        else:
            path.write_bytes(data)
