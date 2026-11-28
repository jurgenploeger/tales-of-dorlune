"""Read the reviewed native terrace and waterfall PNGs without re-encoding them."""
from io import BytesIO
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PICKS = ROOT / "art-variants/terrace_waterfall_chatgpt"
OUT = ROOT / "art/sprites"


def picked(name, size):
    data = (PICKS / f"{name}.png").read_bytes()
    with Image.open(BytesIO(data)) as image:
        if image.format != "PNG" or image.mode != "RGBA" or image.size != size:
            raise ValueError(f"Invalid native terrain pick {name}, expected RGBA at {size}")
        alpha = image.getchannel("A")
        if not alpha.getbbox() or not set(alpha.tobytes()) <= {0, 255}:
            raise ValueError(f"Unexpected terrain mask in {name}")
    return data


def export(names, sizes, check=False):
    files = {name: picked(name, sizes[name]) for name in names}
    for name, data in files.items():
        path = OUT / f"{name}.png"
        if check:
            if path.read_bytes() != data:
                raise ValueError(f"Export differs from the reviewed PNG: {name}")
        else:
            path.write_bytes(data)
