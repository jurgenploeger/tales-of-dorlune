#!/usr/bin/env python3
"""Draw two open-centred 48×96 hard-pixel travel effects for both map renderers."""
import argparse
from pathlib import Path
from math import cos, pi, sin
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "art/sprites"
WIDTH, HEIGHT, COUNT = 48, 96, 6


def waystone(draw, frame):
    ink, tint, light = "#253455", "#649bba", "#e1f5ef"
    half = (7, 12, 15, 16, 14, 10)[frame]
    base = 91
    for side in [-1, 1]:
        x = 24 + half * side
        y = base - (21, 45, 64, 82, 64, 44)[frame]
        path = [(x-side*3, base), (x, base-11), (x, y+12), (x-side*2,y+5), (x-side*6,y)]
        draw.line(path, fill=ink, width=4)
        draw.line([(a-side,b) for a,b in path], fill=tint, width=2)
        draw.line([(x-side,base-14),(x-side,y+12),(x-side*4,y+2)], fill=light)
        # Hard diamonds move between the edges as the aperture opens.
        if frame in [2,3,4]:
            for i in range(3):
                py = 74-i*17+((frame+i)%3)*2
                px = x+side*(2+i%2)
                draw.polygon([(px,py-2),(px+2,py),(px,py+2),(px-2,py)], fill=tint)
                draw.point((px,py), fill=light)
    if frame in [2,3,4]:
        draw.line((24-half, 13+(3-frame)*4, 23, 7+(3-frame)*4, 23+half, 13+(3-frame)*4), fill=tint, width=2)


def feather(draw, frame):
    dark, gold, core = "#795257", "#eeb96c", "#fff5c9"
    reach = (7, 13, 17, 19, 16, 10)[frame]
    for side in [-1,1]:
        for i in range(3):
            base = 90-i*22 - (frame%2)*3
            x = 24+side*(reach-i*2)
            points = [(x-4*side,base), (x,base-6), (x+2*side,base-14),
                      (x-side,base-18), (x-side*6,base-14), (x-side*6,base-9)]
            draw.polygon(points, fill=dark)
            draw.line([(x-4*side,base-2),(x-side,base-11),(x-side,base-15)], fill=gold, width=3)
            draw.point((x-side,base-15), fill=core)
    for j in range(6):
        th = (j/6 + frame/24) * 2*pi
        x,y = round(24+cos(th)*reach), round(51+j*6+sin(th)*6)
        draw.line((x-1,y,x+1,y), fill=gold)
        draw.line((x,y-1,x,y+1), fill=core)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, render in [("waystone",waystone),("feather",feather)]:
        sheet = Image.new("RGBA",(WIDTH*COUNT,HEIGHT))
        for i in range(COUNT):
            frame = Image.new("RGBA",(WIDTH,HEIGHT))
            render(ImageDraw.Draw(frame), i)
            assert frame.getbbox() and set(frame.getchannel("A").tobytes()) <= {0,255}
            sheet.paste(frame,(i*WIDTH,0))
        path = OUT / f"travel_{name}.png"
        if args.check:
            with Image.open(path) as saved:
                assert saved.size == sheet.size and saved.tobytes() == sheet.tobytes(), path
        else:
            sheet.save(path)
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
    print("Two native teleport strips verified." if args.check else "Two native teleport strips generated.")


if __name__ == "__main__":
    main()
