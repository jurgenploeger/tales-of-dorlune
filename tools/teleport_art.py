#!/usr/bin/env python3
"""Export the native travel effects and fit the item's feather trail mote."""
import argparse

from PIL import Image

from picked_effects import OUT, export


TRAVEL_EFFECTS = {
    "travel_waystone": (48, 96, 6),
    "travel_feather": (48, 96, 6),
    "travel_swirl": (86, 86, 1),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    export(TRAVEL_EFFECTS, args.check)
    # Keep the recognizable item silhouette on a small, fixed grid before sampling it in the trail.
    with Image.open(OUT / "item_homeward_feather.png") as icon:
        mote = icon.convert("RGBA").resize((18, 18), Image.Resampling.NEAREST)
        alpha = mote.getchannel("A").point([0]*128 + [255]*128)
        mote.putalpha(alpha)
    path = OUT / "travel_feather_mote.png"
    if args.check:
        with Image.open(path) as saved:
            assert saved.size == mote.size and saved.tobytes() == mote.tobytes(), path
    else:
        mote.save(path)
    print("Native travel effects verified." if args.check else "Native travel effects exported.")


if __name__ == "__main__":
    main()
