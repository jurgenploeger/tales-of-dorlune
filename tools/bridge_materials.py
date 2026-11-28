#!/usr/bin/env python3
"""Paint the four native deck swatches used by BridgeArt and the map preview.

The 132 by 88 face repeats over a bridge. The two four-pixel strips on its
right are the near and far stringers, sampled separately at each outer edge.
"""
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw

FACE, HEIGHT, EDGE = 132, 88, 4
DEST = Path(__file__).resolve().parents[1] / "art/bridges"

# Pigments follow the fence, harbour timber and native bridge rails.
WOOD = {
    "wood": {
        "faces": ["#ac7952", "#b98153", "#ad784c", "#bc875a", "#a9754e"],
        "shade": "#976343", "grain": "#a3714b", "light": "#c89969",
        "lip": "#d1a477", "joint": "#65483a", "bevel": "#875b43",
        "depths": [13, 10, 12, 9, 10, 11, 12, 11], "seed": 17,
    },
    "rope": {
        "faces": ["#cbab73", "#c7a472", "#bc996c", "#d3b47d", "#c7a175"],
        "shade": "#a88760", "grain": "#b79365", "light": "#dbbf89",
        "lip": "#e3c998", "joint": "#745d47", "bevel": "#a28461",
        "depths": [9, 13, 11, 9, 12, 10, 13, 11], "seed": 43,
    },
    "lacquer": {
        "faces": ["#966044", "#9f694b", "#a16b4e", "#905c43", "#995f45"],
        "shade": "#804e3e", "grain": "#8d573e", "light": "#b78057",
        "lip": "#bb8b66", "joint": "#634238", "bevel": "#794f3e",
        "depths": [11] * 8, "seed": 69,
    },
}


def stroke_grain(draw, x, y, length, tint, bend):
    # Split on a one-pixel step; its long runs stay connected at map scale.
    first = length // 3
    draw.line([(x, y), (x + first, y), (x + first + 1, y + bend),
               (x + length, y + bend)], fill=tint)


def boards(material):
    ink = WOOD[material]
    rng = Random(ink["seed"])
    pic = Image.new("RGB", (FACE + EDGE * 2, HEIGHT))
    d = ImageDraw.Draw(pic)
    y = 0
    for index, h in enumerate(ink["depths"]):
        d.rectangle((0, y, FACE - 1, y+h-1), fill=ink["faces"][index % len(ink["faces"])])
        d.line((0,y,FACE-1,y), fill=ink["lip"])
        d.line((0,y+h-2,FACE-1,y+h-2), fill=ink["bevel"])
        d.line((0,y+h-1,FACE-1,y+h-1), fill=ink["joint"])
        # A few long fibres in each plank, with a split and knot on selected boards.
        x = rng.randint(3,10)
        while x < FACE-12:
            length = min(FACE-2-x, rng.randint(13,33))
            yy = y + rng.randint(2,h-4)
            stroke_grain(d,x,yy,length,rng.choice([ink["grain"],ink["light"]]),rng.choice([-1,1]))
            x += length+rng.randint(8,19)
        if material != "lacquer" and index in (1,4,7):
            kx = (33,81,104)[(1,4,7).index(index)]
            ky = y+h//2
            d.line([(kx-12,ky),(kx-6,ky),(kx-3,ky-2),(kx+3,ky-2),(kx+6,ky),(kx+12,ky)],fill=ink["grain"])
            d.line([(kx-5,ky+1),(kx-2,ky+2),(kx+3,ky+2),(kx+6,ky)],fill=ink["light"])
            d.line((kx-2,ky,kx+2,ky),fill=ink["shade"])
        # Little chipped ends and alternating long splits; the landing mask is applied in Swift.
        if material != "lacquer":
            sx = rng.randrange(12,FACE-16)
            d.line([(sx,y+h-2),(sx+3,y+h-3),(sx+8,y+h-3)], fill=ink["bevel"])
        y += h
    assert y == HEIGHT
    return pic


def stone():
    pic = Image.new("RGB",(FACE+EDGE*2,HEIGHT),"#768184")
    d = ImageDraw.Draw(pic)
    faces = ("#afada0","#b7b4a5","#a7aba3","#b4b5aa","#aaa99e","#bcb9ab")
    rng = Random(108)
    # Bonded ashlar; a few angled chips and hairline fissures, with single-pixel mortar.
    y = 0
    for row,(h,widths,offset) in enumerate([
        (20,(33,27,39,33),0), (23,(33,35,32,32),17),
        (19,(41,29,26,36),2), (26,(28,32,40,32),19),
    ]):
        assert sum(widths) == FACE
        x = -offset
        for j in range(len(widths)):
            w = widths[j]
            cut = [2,1,3,1][(row+j)%4]
            tint = faces[(row*3+j*5)%len(faces)]
            flecks=[(rng.randrange(4,w-5),rng.randrange(4,h-6)) for _ in range(2)]
            for shift in (0, FACE):
                l,r=x+shift,x+shift+w-1
                d.polygon([(l+cut,y),(r-2,y),(r,y+2),(r,y+h-4),(r-2,y+h-2),
                           (l+2,y+h-2),(l,y+h-4),(l,y+cut)],fill=tint)
                d.line([(l+1,y+cut),(l+cut+1,y+1),(r-3,y+1)],fill="#ceccba")
                d.line([(r,y+4),(r,y+h-4),(r-2,y+h-2),(l+3,y+h-2)],fill="#929a92")
                if (j+row)%4 == 2:
                    d.line([(l+7,y+1),(l+7,y+3),(l+10,y+5),(l+13,y+5)],fill="#92978f")
                    d.line((l+9,y+3,l+12,y+3),fill="#c2c2b2")
                for fx,fy in flecks:
                    d.line((l+fx,y+fy,l+fx+3,y+fy),fill="#bfc1b2" if j%2 else "#a1a69e")
            x += w
        y += h
    assert y == HEIGHT
    return pic


def stringers(pic, material):
    # Paired timber edges or dressed kerbstones, with fasteners viewed from above.
    colors = {
        "wood": ("#584535","#c69968","#966542","#785239"),
        "stone": ("#657378","#c4ccbd","#a3aba0","#87948e"),
        "rope": ("#796345","#e6c98d","#c7a771","#9b805b"),
        "lacquer": ("#663c36","#d27653","#ab4b3c","#8b3d36"),
    }[material]
    d = ImageDraw.Draw(pic)
    for side in range(2):
        start = FACE+side*EDGE
        for x in range(EDGE):
            d.line((start+x,0,start+x,HEIGHT-1),fill=colors[x if side==0 else 3-x])
        if material == "rope":
            for y in range(-4,HEIGHT,4):
                d.line((start+1,y+1,start+3,y-1),fill="#aa885d")
                d.line((start+1,y+2,start+3,y),fill="#e2ca96")
        for y in range(6, HEIGHT, 22):
            if material == "stone":
                d.line((start,y,start+3,y+1),fill="#7a8685")
                d.line((start+1,y+2,start+3,y+2),fill="#c3c7b7")
            elif material == "rope":
                for dy in (0,2):
                    d.line((start,y+dy,start+3,y+dy+1),fill="#7e6049")
                    d.line((start,y+dy-1,start+2,y+dy),fill="#ead2a0")
            else:
                brass = material == "lacquer"
                d.rectangle((start,y,start+3,y+3),fill="#9c754b" if brass else "#665949")
                d.line((start,y,start+3,y),fill="#d4ab6a" if brass else "#918879")
                d.point((start+1,y+1),fill="#ead396" if brass else "#c1af96")
    return pic


def main():
    DEST.mkdir(exist_ok=True)
    for material in ("wood","stone","lacquer","rope"):
        pic = stone() if material == "stone" else boards(material)
        stringers(pic,material).save(DEST/(material+".png"), optimize=True)


if __name__ == "__main__":
    main()
