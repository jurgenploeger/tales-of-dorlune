#!/usr/bin/env python3
"""Export the native bow motion, eight flight headings, open hat pieces and 64px item icons."""
import argparse
from hashlib import sha256
import json
from math import atan, cos, pi, sin
from pathlib import Path
from PIL import Image, ImageDraw
from helmet_art import REFERENCE, piece as helmet_piece
from pixel_kit import limit_palette, restyle
from verified_item_icons import VERIFIED_ICONS

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art/sprites"
BOWS = {
    "short_bow": ("#382532", "#664938", "#c89d62", "#e8bc82", "#946e49", 11),
    "long_bow": ("#372331", "#593940", "#ac6b47", "#d89161", "#78805b", 14),
}
HATS = {
    "waywatch_sallet": ("#283743", "#536f86", "#7c98b1", "#c6d7df", "#a0b4c5"),
    "reedguard_helm": ("#453035", "#794d42", "#ac744a", "#e2b17a", "#e2b17a"),
    "wayfarer_beret": ("#382634", "#55364f", "#73496b", "#ac7091", "#d9a34b"),
}
LINEN = "#eee2be"
BOW_AIM = atan(1 / 3)


def canvas(w, h):
    return Image.new("RGBA", (w, h))


def bow(name, pose, front=False, icon=False):
    edge, shade, main, light, binding, length = BOWS[name]
    w = 64 if icon else 32
    im = canvas(w, w)
    d = ImageDraw.Draw(im)
    cx = w // 2
    scaling = 1.8 if icon else 1
    cy = cx
    reach = 2 if front else 6
    curve = [(-reach + 1, -length), (-reach, -length + 3), (-2, -length + 6),
             (0, -4), (0, 4), (-2, length - 6), (-reach, length - 3), (-reach + 1, length)]
    # In an attack, each deeper draw pulls the tips back and closer together.
    # The release briefly overtravels as the string snaps back between the tips.
    pull = {"half": 2, "full": 4, "release": -1}.get(pose, 0)
    if pull:
        curve = [(x - round(pull * abs(y) / length), y - round(pull * y / (2 * length)))
                 for x, y in curve]

    def points(coords):
        if pull:
            return [aimed(x, y, cx, cy) for x, y in coords]
        return [(round(cx + (x + y * (0.45 if icon else 0)) * scaling), round(cy + y * scaling)) for x, y in coords]

    top, bottom = curve[0], curve[-1]
    nock = (top[0] if pull else -reach, 0)
    nocked = pose in {"half", "full"}
    if nocked:
        # Use the very same raster as the launched arrow, at a whole-pixel offset.
        # On full draw its head lands at (21,14) in the 32 px held texture.
        offset = (-4, 1) if pose == "full" else (-1, 0)
        tail = aimed(-9, 0, cx + offset[0], cy + offset[1])
    else:
        tail = points([nock])[0]
    d.line([points([top])[0], tail, points([bottom])[0]], edge, width=3 if icon else 1)
    d.line([points([(top[0], top[1] + 1)])[0], tail, points([(bottom[0], bottom[1] - 1)])[0]],
           LINEN, width=2 if icon else 1)
    d.line(points(curve), edge, width=7 if icon else 3)
    d.line(points(curve), main, width=4 if icon else 1)
    for (x, y), (nx, ny) in zip(curve, curve[1:]):
        color = light if y < 0 else shade
        d.line(points([(x + 1, y), (nx + 1, ny)]), color, width=2 if icon else 1)
    for y in range(-3, 4):
        d.line(points([(-1, y), (1, y)]), binding if y % 2 else shade, width=2 if icon else 1)
    if nocked:
        im.alpha_composite(launched_arrow(), (cx + offset[0] - 12, cy + offset[1] - 12))
    return im


def hat(name, row, icon=False):
    edge, shade, main, light, trim = HATS[name]
    w = 64 if icon else 48
    im = canvas(w, w)
    d = ImageDraw.Draw(im)
    # Up, right, down, left, matching the native walk sheets. The brim sits on row 40.
    side = row in (1, 3)
    back = row == 0
    if icon:
        side, back = True, False
    shift = -1 if side else 0
    scale = 2.3 if icon else 1
    base_x = w // 2
    base_y = 37 if icon else 40

    def coords(poly):
        flip = -1 if row == 3 else 1
        return [(round(base_x + flip*(x+shift)*scale), round(base_y + y*scale)) for x,y in poly]

    def poly(points, color):
        d.polygon(coords(points), fill=color)

    def line(points, color, width=1):
        d.line(coords(points), fill=color, width=width * (2 if icon else 1))

    if name == "waywatch_sallet":
        rear = -10 if side else -8
        pl = [(rear, 3 if side or back else 0), (rear+2,-4), (-5,-9), (-1,-11), (4,-10), (7,-7),
              (9 if side else 8,-2), (8,0),(1,-1),(-3,0)]
        poly(pl, edge)
        poly([(rear+2,0),(rear+3,-4),(-4,-8),(0,-10),(5,-8),(7,-4),(7,-2),(1,-2),(-3,-1)], shade)
        poly([(-5,-6),(-1,-9),(4,-8),(6,-5),(2,-4),(-4,-4)], main)
        line([(-5,-6),(-3,-8),(1,-9),(4,-8)], light)
        line([(-5,-2),(3,-2),(7,-1)], trim)
        if back:
            line([(0,-8),(0,-5),(0,-2)], shade)
    elif name == "reedguard_helm":
        poly([(-8,0),(-7,-5),(-4,-8),(0,-13),(4,-9),(7,-6),(9,-1),(8,0),(1,-1),(-3,-1)], edge)
        poly([(-6,-2),(-5,-5),(-3,-8),(0,-11),(3,-8),(6,-5),(7,-2),(0,-2)], shade)
        poly([(-4,-4),(-2,-8),(0,-10),(3,-7),(5,-4),(1,-4)], main)
        line([(0,-11),(-1,-8),(0,-4)], light)
        line([(-6,-1),(0,-2),(7,-1)], trim)
        if not back:
            line([(3,-6),(4,-5)], light)
    else:
        poly([(-9,-4),(-7,-7),(-3,-9),(4,-10),(8,-9),(10,-7),(9,-4),(6,-2),(4,0),(-6,0),(-8,-2)], edge)
        poly([(-7,-4),(-5,-7),(-2,-8),(4,-9),(8,-8),(9,-6),(6,-3),(2,-2),(-5,-2)], shade)
        poly([(-7,-4),(-5,-7),(0,-8),(5,-8),(8,-7),(7,-5),(2,-4),(-4,-3)], main)
        line([(-5,-6),(-2,-7),(3,-8),(6,-7)], light)
        line([(-6,-1),(4,-1)], light)
        # The feather follows its clip to the other side of the cap when turned away.
        mount = -5 if back else 5
        line([(mount,-3),(mount+1,-7),(mount+3,-11),(mount+5,-13)], edge, 3)
        line([(mount,-3),(mount+1,-7),(mount+3,-11),(mount+5,-13)], trim)
        line([(mount+3,-9),(mount+5,-12)], "#f1cf78")
        line([(mount,-3),(mount+1,-4)], light)
    return im


def aimed(x, y, cx, cy, theta=BOW_AIM):
    return (round(cx + x * cos(theta) + y * sin(theta)),
            round(cy - x * sin(theta) + y * cos(theta)))


def arrow(heading):
    return draw_arrow(11.5, heading * pi / 4)


def launched_arrow():
    return draw_arrow(12, BOW_AIM)


def draw_arrow(center, theta):
    im = canvas(24, 24)
    d = ImageDraw.Draw(im)

    def at(axial, across=0):
        return aimed(axial, across, center, center, theta)

    d.line((at(-9), at(8)), "#3e2b36", width=3)
    d.line((at(-8), at(7)), "#caa870")
    d.polygon([at(5,-2), at(10), at(5,2)], "#4d5362")
    d.line((at(6), at(9)), "#d3d8cd")
    d.line((at(-8,-1), at(-5,-2)), "#e2dabb")
    d.line((at(-8,1), at(-5,2)), "#e2dabb")
    return im


def arrow_impact(frame):
    im = canvas(12, 12)
    d = ImageDraw.Draw(im)
    for sx, sy in [(-1,-1),(1,-1),(-1,1),(1,1)]:
        x, y = 5 + sx*(1+frame), 5 + sy*(1+frame)
        d.point((x,y), fill="#fff2bf")
        if frame < 2:
            d.point((x+sx,y), fill="#dca468")
    if frame == 0:
        d.point((5,5), fill="#fff2bf")
    return im


def inventory_icon(name, image):
    source = image.resize((32, 32), Image.Resampling.NEAREST)
    if name == "long_bow":
        styled = restyle(source, clean=True, fill=.94, round_corners=.4, texture=.015).render(outline="deep")
        return limit_palette(styled, 32)
    material = "wood" if name in BOWS else "cloth" if name == "wayfarer_beret" else "plate"
    result = restyle(source, clean=True, fill=.9, preset=material).render(outline="deep")
    if name == "waywatch_sallet":
        from helmet_icon_art import fit_crown, ink_edge
        return ink_edge(fit_crown(result, "sallet"))
    return result


def exports():
    for name in BOWS:
        yield f"item_{name}", inventory_icon(name, bow(name, "ready", icon=True))
        yield f"held_{name}_front", bow(name, "ready", front=True)
        yield f"held_{name}_side", bow(name, "ready")
        for pose in ("half", "full", "release"):
            yield f"held_{name}_{pose}_side", bow(name, pose)
    for name in HATS:
        yield f"item_{name}", inventory_icon(name, hat(name, 1, icon=True))
    drawings = [(name, name, False) for name in HATS]
    # A full-colour strip per inventory item, plus one material mask per dyed family.
    items = json.loads((ROOT / "content/items.json").read_text())["items"]
    for item in items:
        form = {"iron_plate": "bevel_plate", "dragon_mail": "dragon_keel"}.get(item.get("headgear"))
        if item["id"] in ("chain_coif", "gilded_chain_coif"):
            form = "mail_coif"
        if form:
            drawings.append((form, item["id"], False))
    drawings.extend((form, base, True) for form, base in REFERENCE.items())
    for form, item, mask in drawings:
        sheet = canvas(48, 192)
        for row in range(4):
            frame = hat(item, row) if item == "wayfarer_beret" else helmet_piece(form, item, row, mask)
            sheet.paste(frame, (0, row * 48))
        yield f"wear_{form if mask else item}", sheet
    sheet = canvas(24*10, 24)
    for heading in range(8):
        sheet.paste(arrow(heading), (heading*24, 0))
    launch = launched_arrow()
    sheet.paste(launch, (8*24, 0))
    sheet.paste(launch.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (9*24, 0))
    yield "flight_bow_arrow", sheet
    contact = canvas(48, 12)
    for frame in range(4):
        contact.paste(arrow_impact(frame), (frame*12, 0))
    yield "flight_bow_hit", contact



def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, image in exports():
        path = OUT / (name+".png")
        if name in VERIFIED_ICONS:
            if args.check:
                assert sha256(path.read_bytes()).hexdigest() == VERIFIED_ICONS[name], name
            continue
        assert image.getbbox() and set(image.getchannel("A").tobytes()) <= {0, 255}, name
        if args.check:
            with Image.open(path) as saved:
                assert saved.size == image.size and saved.convert("RGBA").tobytes() == image.tobytes(), name
        else:
            image.save(path)
    print("Native bows and open hats checked. Verified inventory PNGs kept.")


if __name__ == "__main__":
    main()
