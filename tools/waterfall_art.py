#!/usr/bin/env python3
"""Export the four native poses of the river-head waterfall and its four modular cliff components."""
import argparse
from io import BytesIO
from PIL import Image
from terrain_picks import export, picked


SIZES = {
    "cliff_fall_pool": (52, 20),
    "cliff_fall_pool_2": (52, 20),
    "cliff_fall_pool_3": (52, 20),
    "cliff_fall_pool_4": (52, 20),
    "cliff_fall_sheet": (14, 24),
    "cliff_fall_sheet_2": (14, 24),
    "cliff_fall_sheet_3": (14, 24),
    "cliff_fall_sheet_4": (14, 24),
    "cliff_fall_spring": (40, 17),
    "cliff_fall_spring_2": (40, 17),
    "cliff_fall_spring_3": (40, 17),
    "cliff_fall_spring_4": (40, 17),
    "cliff_fall_top": (20, 12),
    "cliff_fall_top_2": (20, 12),
    "cliff_fall_top_3": (20, 12),
    "cliff_fall_top_4": (20, 12),
    "waterfall": (64, 64),
    "waterfall_2": (64, 64),
    "waterfall_3": (64, 64),
    "waterfall_4": (64, 64),
}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", nargs="*")
    parser.add_argument("--sheet")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    export(args.names or SIZES, SIZES, args.check)
    if args.sheet:
        sheet = Image.new("RGBA", (286, 64), (88, 150, 64, 255))
        for index, suffix in enumerate(["", "_2", "_3", "_4"]):
            name = "waterfall" + suffix
            with Image.open(BytesIO(picked(name, SIZES[name]))) as frame:
                sheet.alpha_composite(frame, (index * 74, 0))
        sheet.resize((sheet.width * 4, sheet.height * 4), Image.Resampling.NEAREST).save(args.sheet)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
