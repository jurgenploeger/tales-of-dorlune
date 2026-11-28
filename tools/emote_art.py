#!/usr/bin/env python3
"""Export picked Dorlune emotes from their native ChatGPT master sheet."""
import argparse
from functools import lru_cache
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / "art/sprites"
MASTER = ROOT / "art-variants/emotes/picked-sheet.png"
# One unscaled drawing at the top-left of each 32-pixel cell, in reading order.
ICONS = {
    "heart": (9, 8), "wave": (9, 8), "happy": (9, 6), "laugh": (9, 6),
    "exclaim": (5, 10), "question": (7, 10), "dots": (8, 2), "idea": (9, 10),
    "music": (8, 9), "check": (10, 8), "sweat": (7, 9), "sleep": (9, 8),
    "gloom": (11, 8), "sun": (9, 9), "anger": (9, 9),
}
SKIN_SIZE = (28, 22)


@lru_cache(maxsize=1)
def master():
    with Image.open(MASTER) as source:
        return source.convert("RGBA")


def cell(index, size):
    x, y = index % 4 * 32, index // 4 * 32
    return master().crop((x, y, x + size[0], y + size[1]))


def icon(name):
    return cell(tuple(ICONS).index(name), ICONS[name])


def skin():
    return cell(15, SKIN_SIZE)


def emote(name):
    """24-pixel recovery picture. Its symbol and plain shell are both picked art."""
    symbol = icon(name)
    bubble = skin().resize((24, 22), Image.Resampling.NEAREST)
    canvas = Image.new("RGBA", (24, 24))
    canvas.alpha_composite(bubble, (0, 1))
    canvas.alpha_composite(symbol, (12 - symbol.width // 2, 9 - symbol.height // 2))
    return canvas


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", nargs="*")
    parser.add_argument("--sheet", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    names = args.names or list(ICONS)
    for name in names:
        if name not in ICONS:
            parser.error(f"unknown emote: {name}")
    output = {"emote_balloon_skin": skin()}
    board = Image.new("RGBA", (150, ((len(names)+4)//5)*30), (88, 150, 64, 255))
    for index, name in enumerate(names):
        picture = emote(name)
        output[f"emote_{name}"] = picture
        output[f"emote_{name}_icon"] = icon(name)
        board.alpha_composite(picture, (index%5*30+3, index//5*30+3))
    for key, picture in output.items():
        path = SPRITES / (key + ".png")
        if args.check:
            with Image.open(path) as stored:
                if stored.size != picture.size or stored.convert("RGBA").tobytes() != picture.tobytes():
                    parser.exit(1, f"{path.name} differs from the picked sheet\n")
        else:
            picture.save(path)
    if args.sheet:
        board.resize((board.width*4, board.height*4), Image.Resampling.NEAREST).save(args.sheet)
    print(f"{'checked' if args.check else 'wrote'} {len(output)} emote PNGs")


if __name__ == "__main__":
    main()
