#!/usr/bin/env python3
"""Export the four reviewed, image-generated deck swatches used by BridgeArt."""
from pathlib import Path
from shutil import copyfile

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "art-variants/bridge_chatgpt"
DEST = ROOT / "art/bridges"
MATERIALS = ("wood", "stone", "lacquer", "rope")


def main():
    sources = [SOURCE / f"{material}.png" for material in MATERIALS]
    for path in sources:
        with Image.open(path) as image:
            if image.format != "PNG" or image.size != (140, 88) or image.mode != "RGB":
                raise ValueError(f"Invalid bridge material: {path}")
            image.load()
    DEST.mkdir(parents=True, exist_ok=True)
    for path in sources:
        copyfile(path, DEST / path.name)


if __name__ == "__main__":
    main()
