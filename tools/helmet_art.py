"""Fit the shipped inventory paintings onto open, four-direction 48 px headpieces.

Front views retain the painted crowns and fasteners at native scale. Side and back
panels are drawn in their own projections, using sample positions in the same icon.
The brow anchor is (24, 32). Dye maps encode metal value in grey, trim in red, and
permanent horn material in blue, separately from the actual full-colour painting.
"""
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw

TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parent / "art/sprites"
WORN_SOURCES = TOOLS / "worn-helmet-sources"
REFERENCE = {"bevel_plate": "copper_helm", "dragon_keel": "dragon_helm", "mail_coif": "chain_coif"}
FORMS = tuple(REFERENCE)
SAMPLES = {
    "bevel_plate": [(30, 5), (35, 24), (33, 20), (29, 20), (28, 15), (30, 10), (35, 24), (27, 25), (32, 30), (30, 29), (31, 28)],
    "dragon_keel": [(23, 10), (12, 18), (29, 19), (29, 17), (30, 22), (30, 12), (37, 24), (30, 29), (30, 30), (29, 26), (31, 28)],
    "mail_coif": [(41, 53), (41, 53), (25, 54), (25, 52), (24, 52), (26, 49), (25, 51), (24, 51), (41, 53), (24, 51), (21, 52)],
    "waywatch_sallet": [(28, 12), (33, 24), (32, 20), (30, 17), (30, 13), (30, 18), (33, 24), (30, 13), (33, 24), (30, 17), (30, 18)],
    "reedguard_helm": [(25, 15), (35, 18), (30, 15), (35, 20), (30, 17), (29, 17), (41, 26), (30, 17), (35, 18), (35, 20), (29, 17)],
}
HORN = [(5,5),(9,14),(8,10),(7,8)]


@lru_cache(maxsize=None)
def icon(name):
    filename = f"item_{name}.png"
    fitting = WORN_SOURCES / filename
    # Coordinates in SAMPLES refer to the paintings the worn pieces were fitted against.
    return Image.open(fitting if fitting.is_file() else ROOT / filename).convert("RGBA")


class Painting:
    def __init__(self, form, item, row, mask):
        self.form = form
        self.source = icon(item)
        self.base = icon(REFERENCE.get(form, item))
        self.image = Image.new("RGBA", (48,48))
        self.pen = ImageDraw.Draw(self.image)
        self.sign = -1 if row == 3 else 1
        self.mask = mask

    def color(self, sample, material="metal"):
        rgba = self.source.getpixel(sample)
        if not rgba[3] or not self.mask:
            return rgba
        if material == "horn":
            return (0,128,255,255)
        r,g,b,_ = self.base.getpixel(sample)
        value = min(245, max(24, round(0.50*r + 0.36*g + 0.14*b)))
        if material == "trim":
            return (value,0,0,255)
        return (value,value,value,255)

    def shape(self, pts, swatch, material="metal", line=False):
        uv=SAMPLES[self.form][swatch] if isinstance(swatch,int) else swatch
        xy=[(24+self.sign*x,32+y) for x,y in pts]
        if line:
            self.pen.line(xy,fill=self.color(uv,material))
        else:
            self.pen.polygon(xy,fill=self.color(uv,material))

    def line(self, pts, swatch, material="metal"):
        self.shape(pts,swatch,material,True)

    def dot(self, x,y,swatch,material="metal"):
        self.line([(x,y),(x,y)],swatch,material)

    def rivet(self,x,y):
        self.line([(x-1,y),(x,y+1),(x+1,y)],8,"trim")
        self.dot(x,y,9,"trim")
        self.dot(x-1,y-1,10,"trim")

    def direct(self, u_range, x_range, spans, hole=None):
        # Scale the crown, brow and cheeks separately. A four-pixel painted brow
        # still has room for a top edge, its rivets and the shadow beneath them.
        if hole:
            cut=Image.new("1",(64,64))
            ImageDraw.Draw(cut).polygon(hole, fill=1)
        for v0,v1,y0,y1 in spans:
            for y in range(y0,y1+1):
                v=round(v0+(v1-v0)*(y-y0)/max(1,y1-y0))
                for x in range(x_range[0],x_range[1]+1):
                    u=round(u_range[0]+(u_range[1]-u_range[0])*(x-x_range[0])/(x_range[1]-x_range[0]))
                    if hole and cut.getpixel((u,v)):
                        continue
                    sample=(u,v)
                    if not self.source.getpixel(sample)[3]:
                        continue
                    material="metal"
                    if self.form=="dragon_keel":
                        r,g,b,_=self.base.getpixel(sample)
                        if g > r*.32 and b*2.8 < g:
                            material="horn" if v < 20 and (u<18 or u>45) else "trim"
                    elif self.form=="bevel_plate" and (26<=v<=31 and min(abs(u-n) for n in (12,31,50))<=2):
                        material="trim"
                    self.dot(x,y,sample,material)


def plate(p, side, back):
    dragon=p.form=="dragon_keel"
    if not side and not back:
        if dragon:
            p.direct((5,57),(-12,12),[(2,24,-14,-5),(25,34,-4,0),(35,57,1,9)])
        else:
            p.direct((6,56),(-10,10),[(5,23,-11,-5),(24,34,-4,0),(35,57,1,9)])
        # Preserve the two-pixel presence of a fastener that can fall between samples.
        for x in (-8,0,8):
            p.rivet(x,-2)
        for x in (-8,8):
            p.dot(x,5,9,"trim")
        return

    if side:
        if dragon:
            # Angular side panel and forward keel; far horn behind the metal.
            p.shape([(2,-7),(4,-10),(5,-13),(6,-13),(6,-9),(4,-6)],HORN[0],"horn")
            p.line([(3,-7),(5,-10),(5,-12)],HORN[2],"horn")
            top=[(-10,2),(-10,-6),(-7,-8),(-1,-10),(3,-14),(4,-14),(5,-8),(8,-5),(10,-3),(10,0),(4,0),(-7,3)]
        else:
            top=[(-10,2),(-10,-6),(-6,-10),(-3,-11),(3,-11),(7,-7),(8,-4),(10,-3),(10,0),(5,0),(-6,3)]
        p.shape(top,0)
        p.shape([(-9,0),(-8,-6),(-5,-8),(2,-10),(5,-7),(7,-4),(8,-2),(1,-2)],3)
        p.shape([(3,-9),(5,-7),(7,-4),(5,-3),(2,-4)],2)
        p.shape([(-8,-5),(-5,-8),(1,-9),(1,-8),(-2,-6),(-6,-4)],4)
        p.line([(-5,-7),(-3,-8),(0,-8)],5)
        p.line([(-7,-4),(-4,-5),(-2,-6)],2)
        if dragon:
            p.line([(1,-5),(2,-8),(3,-12)],6)
            p.line([(0,-6),(1,-8),(3,-12)],5)
            for x in (-6,-2,3):
                p.line([(x-1,-5),(x,-4),(x+1,-5)],2)
        else:
            p.line([(2,-9),(3,-7),(4,-4)],6)
            p.line([(1,-9),(2,-7),(3,-4)],4)
        # Brow ribbon turns around the skull. The near cheek plate hinges below it.
        p.shape([(-9,-3),(-2,-4),(7,-4),(9,-3),(9,0),(1,-1),(-9,1)],2)
        p.line([(-8,-3),(0,-4),(7,-4)],7,"trim" if dragon else "metal")
        p.line([(-8,0),(1,-2),(8,-1)],6)
        p.rivet(-6,-2); p.rivet(5,-3)
        p.shape([(-10,0),(-7,-1),(-7,2),(-8,4),(-7,6),(-6,8),(-7,9),(-10,6),(-11,3)],0)
        p.shape([(-9,0),(-8,0),(-9,3),(-9,5),(-7,7),(-9,6),(-10,3)],3)
        p.dot(-10,3,9,"trim")
        if dragon:
            p.shape([(-5,-4),(-9,-5),(-12,-8),(-13,-12),(-12,-13),(-10,-9),(-6,-7),(-4,-7)],HORN[0],"horn")
            p.shape([(-6,-5),(-9,-6),(-11,-9),(-12,-11),(-10,-8),(-6,-7)],HORN[2],"horn")
            p.line([(-11,-10),(-10,-8),(-7,-6)],HORN[3],"horn")
    else:
        p.shape([(-10,1),(-10,-5),(-6,-9),(-2,-11),(0,-14 if dragon else -11),(2,-12 if dragon else -11),(6,-9),(9,-6),(9,1)],0)
        p.shape([(-9,-2),(-8,-6),(-4,-9),(0,-11 if dragon else -10),(4,-9),(8,-6),(8,-2)],3)
        p.shape([(1,-10),(5,-8),(8,-6),(8,-2),(2,-3)],2)
        p.shape([(-8,-5),(-6,-7),(-3,-9),(-1,-9),(-1,-7),(-4,-6),(-7,-4)],4)
        p.line([(-6,-6),(-4,-8),(-2,-8)],5)
        p.line([(-6,-4),(-3,-6)],2)
        p.line([(1,-10),(1,-5)],6)
        p.line([(0,-10),(0,-5)],4)
        if dragon:
            for x in (-6,-2,3,6):
                p.line([(x-1,-6),(x,-5),(x+1,-6)],2)
            for s in (-1,1):
                def flip(ps):return [(s*x,y) for x,y in ps]
                p.shape(flip([(7,-4),(10,-7),(12,-10),(12,-13),(13,-13),(13,-9),(11,-5),(9,-3)]),HORN[0],"horn")
                p.line(flip([(8,-5),(10,-6),(12,-10)]),HORN[2],"horn")
                p.line(flip([(10,-7),(12,-10),(12,-12)]),HORN[3],"horn")
        p.shape([(-9,-3),(-6,-4),(6,-4),(9,-3),(9,0),(7,3),(3,4),(-4,4),(-8,2)],0)
        p.shape([(-8,-2),(-5,-3),(5,-3),(8,-2),(7,0),(-7,0)],3)
        p.line([(-7,-3),(-4,-4),(4,-4),(7,-3)],7,"trim" if dragon else "metal")
        p.rivet(-7,-2);p.rivet(7,-2)
        p.line([(-7,1),(-3,2),(4,2),(7,1)],2)
        p.line([(-4,2),(2,2)],4)
        if dragon:
            for x in (-4,0,4):
                p.line([(x-1,0),(x,1),(x+1,0)],2)
                p.dot(x,2,4)


def coif(p, side, back):
    if not side and not back:
        p.direct((3,60),(-12,12),[(5,18,-10,-4),(19,41,-3,5),(42,60,6,11)],
                 hole=[(25,20),(32,18),(37,20),(42,25),(43,34),(40,39),(35,42),(26,42),(21,40),(18,36),(18,29),(20,23)])
        return
    skirt=[(-11,7),(-9,5),(-9,-5),(-6,-9),(-3,-10),(3,-10),(7,-7),(9,-4),(9,5),(12,8),(12,10),(9,11),(-9,11),(-12,10)]
    if side:
        skirt=[(-12,8),(-10,4),(-10,-4),(-8,-7),(-4,-9),(3,-9),(7,-7),(9,-4),(9,-1),(6,0),(3,-2),(0,0),(-1,5),(2,7),(0,10),(-7,11),(-12,10)]
    p.shape(skirt,0)
    # Stagger small interlocking C-shapes. Three-lit/two-dark links are sampled
    # from the actual light and shadow sides of the mail, including the gilded one.
    mask=p.image.getchannel("A")
    for y in range(-9,11):
        for x in range(-12,13):
            if not mask.getpixel((24+p.sign*x,32+y)):
                continue
            if not all(mask.getpixel((24+p.sign*(x+dx),32+y+dy)) for dx,dy in ((0,-1),(-1,0),(1,0),(0,1))):
                continue
            # A broken, staggered loop. The bright half at left still has a dark hole
            # per link; the shadowed half gets a short steel glint on each loop.
            link=(x+(2 if (y//2)%2 else 0))%4
            if x < 2:
                shades = (4,5,3,6) if y%2==0 else (6,2,3,4)
            else:
                shades = (3,4,6,2) if y%2==0 else (1,6,2,3)
            tone = shades[link]
            # Foreshortened links under a fold break the regular diagonal.
            if x < -2 and link == 1 and y % 4 == 0:
                tone = 10
            elif (y + 4) % 5 == 0 and (x + 10) % 7 in (0, 1):
                tone = 2 if x > 0 else 3
            p.dot(x,y,tone)
    p.line([(-8,7),(-5,8),(-2,8)],3)
    if back:
        p.line([(-7,8),(-3,9),(4,9),(8,8)],2)


def ranger(p,side,back):
    sallet=p.form=="waywatch_sallet"
    if side and sallet:
        p.direct((2,61),(-13,10),[(10,27,-10,-5),(28,39,-4,0),(40,53,1,5)])
        return
    if not back and not side and not sallet:
        p.direct((5,61),(-10,10),[(10,25,-12,-6),(26,39,-5,-2),(40,51,-1,2)])
        return
    if sallet:
        p.shape([(-10,2),(-10,-4),(-6,-8),(-2,-9),(3,-10),(7,-7),(9,-4),(10,1),(8,2)],0)
        p.shape([(-9,-3),(-6,-7),(-2,-8),(3,-9),(7,-6),(8,-4),(6,-3)],3)
        p.line([(-7,-6),(-3,-8),(2,-8)],5)
        p.line([(-8,-4),(-3,-5),(2,-7),(5,-7)],6)
        p.line([(-7,-5),(-3,-6),(1,-7)],4)
        p.shape([(-9,-3),(-4,-4),(4,-4),(8,-3),(9,-1),(8,1),(-9,1)],2)
        p.line([(-8,-3),(-3,-4),(4,-4),(8,-3)],4)
        p.line([(-8,-1),(-3,0),(4,0),(8,-1)],1)
        if back:
            p.shape([(-9,1),(8,1),(7,3),(3,5),(-3,5),(-8,3)],0)
            p.line([(-7,2),(-3,3),(3,3),(6,2)],2)
    else:
        p.shape([(-9,1),(-9,-3),(-5,-7),(1,-12),(3,-12),(5,-8),(8,-5),(10,-2),(9,1)],0)
        p.shape([(-8,-2),(-5,-6),(1,-11),(3,-11),(5,-7),(8,-3),(8,-2)],3)
        p.line([(-6,-5),(-1,-6),(5,-6)],6)
        p.line([(-5,-6),(0,-7),(4,-7)],4)
        p.line([(-1,-9),(1,-10),(2,-10)],5)
        p.line([(-5,-3),(-4,-5)],4);p.line([(5,-4),(6,-3)],2)
        p.shape([(-9,-2),(-6,-3),(5,-3),(8,-2),(9,0),(8,2),(-8,2)],1)
        p.line([(-7,-2),(-4,-2),(5,-2),(7,-1)],4)
        p.line([(-7,1),(-3,1)],10);p.line([(3,1),(6,1)],9)
        if back:p.line([(-7,2),(-3,3),(4,3),(7,2)],0)


def piece(form, item, row, mask=False):
    p=Painting(form,item,row,mask)
    if form in ("bevel_plate","dragon_keel"): plate(p,row in (1,3),row==0)
    elif form=="mail_coif": coif(p,row in (1,3),row==0)
    else: ranger(p,row in (1,3),row==0)
    return p.image
