#!/usr/bin/env python3
"""Export the selected sandstone terrace, paving and stair materials. Use --sheet for a contact sheet."""
import argparse
from io import BytesIO
from PIL import Image
from terrain_picks import export, picked


SIZES = {
    "terrace_flag": (44, 44),
    "terrace_flag_2": (44, 44),
    "terrace_flag_3": (44, 44),
    "terrace_flag_4": (44, 44),
    "terrace_post": (10, 23),
    "terrace_rail_s": (31, 30),
    "terrace_rail_w": (31, 30),
    "terrace_wall_s": (31, 50),
    "terrace_wall_s_2": (31, 50),
    "terrace_wall_s_3": (31, 50),
    "terrace_wall_w": (31, 50),
    "terrace_wall_w_2": (31, 50),
    "terrace_wall_w_3": (31, 50),
    "terrace_cave_steps_s": (44, 44),
    "terrace_cave_steps_w": (44, 44),
    "terrace_edge_cap": (31, 1),
    "terrace_edge_foot": (31, 1),
    "terrace_step_riser_s": (31, 6),
    "terrace_step_riser_w": (31, 6),
    "terrace_step_top": (44, 6),
    "terrace_step_top_alt": (44, 6),
}


def pieces():
    return {name: Image.open(BytesIO(picked(name, size))).copy() for name, size in SIZES.items()}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sheet")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    if args.sheet:
        tiles = list(pieces().values())
        sheet = Image.new("RGBA", (sum(t.width + 6 for t in tiles) + 6, max(t.height for t in tiles) + 12), (60, 120, 60, 255))
        x = 6
        for tile in tiles:
            sheet.alpha_composite(tile, (x, 6))
            x += tile.width + 6
        sheet.resize((sheet.width * 4, sheet.height * 4), Image.Resampling.NEAREST).save(args.sheet)
    else:
        export(SIZES, SIZES, args.check)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
