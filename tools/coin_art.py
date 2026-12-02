#!/usr/bin/env python3
"""Export the four reviewed ChatGPT coin piles used by amount-based reward tiles."""

import argparse
from pathlib import Path
import shutil

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
PICKS = ROOT / "art-variants" / "coin_chatgpt"
SPRITES = ROOT / "art" / "sprites"


def drawings():
    """The item style audit reads the coin IDs from this mapping."""
    return {f"item_coins_{tier}": PICKS / f"item_coins_{tier}.png" for tier in range(1, 5)}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sheet", type=Path)
    args = parser.parse_args(argv)
    coins = drawings()
    for source in coins.values():
        if not source.is_file():
            parser.error(f"Missing reviewed coin artwork: {source}")

    sheet = Image.new("RGBA", (len(coins) * 264, 264), (74, 60, 46, 255)) if args.sheet else None
    for index, (name, source) in enumerate(coins.items()):
        shutil.copyfile(source, SPRITES / f"{name}.png")
        if sheet is not None:
            with Image.open(source) as sprite:
                preview = sprite.convert("RGBA").resize((256, 256), Image.Resampling.NEAREST)
                sheet.alpha_composite(preview, (264 * index + 4, 4))
    if sheet is not None:
        sheet.save(args.sheet)
    print("Exported four reviewed coin piles.")


if __name__ == "__main__":
    main()
