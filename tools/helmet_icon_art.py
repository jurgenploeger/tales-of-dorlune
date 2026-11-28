"""Fit the inventory crowns to the open, angular worn helmets at native resolution.

The source paintings supply the highlights, metal rivets, horn points and mail links.
Only the upper shell is fitted to a new contour. The brow is the fixed lower seam.
"""
from pathlib import Path
import json
import colorsys

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
# Front-view silhouettes, listed left to right across the fixed brow seam.
PROFILES = {
    "iron_plate": (24, [(7,24),(9,22),(10,14),(19,6),(23,5),(39,5),(44,7),(52,14),(54,21),(54,24)]),
    "dragon_mail": (25, [(8,25),(10,19),(17,16),(21,11),(25,8),(30,2),(32,2),(36,7),(43,12),(47,16),(52,19),(54,25)]),
    "chain_mail": (18, [(14,18),(15,12),(21,7),(25,5),(39,5),(43,7),(48,12),(50,18)]),
    "sallet": (33, [(9,33),(12,24),(19,15),(25,12),(41,10),(46,12),(55,23),(59,30),(59,33)]),
}


def fit_crown(original, family):
    """Retain the paint in each column, meeting the untouched band at the seam."""
    original = original.convert("RGBA")
    seam, ceiling = PROFILES[family]
    source = np.array(original)
    subject = source[:, :, 3] != 0
    horn = np.zeros(subject.shape, dtype=bool)
    if family == "dragon_mail":
        # The selected base's gold is independent of the red scale panels.
        # Mask before recolouring so every material inherits the same plotted horns.
        r, g, b = source[:, :, :3].astype(int).transpose(2, 0, 1)
        yy, xx = np.indices(subject.shape)
        horn = subject & (yy <= 19) & ((xx < 18) | (xx > 45)) & (g > r * .32) & (b * 2.8 < g)
        subject = subject & ~horn

    mask = Image.new("1", original.size)
    ImageDraw.Draw(mask).polygon(ceiling + [(ceiling[-1][0], seam),(ceiling[0][0], seam)], fill=1)
    mask = np.asarray(mask)
    shaped = source.copy()
    shaped[:seam] = 0
    for x in range(64):
        target = np.flatnonzero(mask[:seam+1, x])
        if not len(target):
            continue
        source_col = np.flatnonzero(subject[:seam+1, x])
        if not len(source_col):
            continue
        top, bottom = int(target[0]), seam
        near = int(source_col[0])
        for y in range(top,bottom):
            sy = round(near + (seam-near) * (y-top) / (bottom-top))
            shaped[y,x] = source[sy,x]
    shaped[horn] = source[horn]
    image = Image.fromarray(shaped, 'RGBA')
    if family == 'sallet':
        # The riveted nape sweeps back to the left. The long ridge above it tips
        # forward into the brow. Avoid a glint sticking up across that ridge.
        roof = ImageDraw.Draw(image)
        roof.polygon([(18,20),(24,14),(39,11),(43,12),(45,14),(42,15),(28,16),(22,19)],
                     fill=(118,155,175))
        roof.line([(23,16),(26,14),(38,12)], fill=(181,216,233))
        roof.line([(26,21),(38,17),(46,16),(52,22)], fill=(118,155,175))
        roof.line([(27,22),(39,18),(46,17)], fill=(70,99,118))
    elif family == 'iron_plate':
        # The top plane of the copper painting, between the flat cap and the
        # two sloping cheek plates, catches one unbroken bevel under the rim.
        top = ImageDraw.Draw(image)
        top.polygon([(14,15),(20,9),(24,7),(29,7),(29,8),(23,9),(18,12)],
                    fill=(252,178,110))
        top.line([(17,13),(21,9),(26,8)], fill=(252,211,152))
        top.line([(35,7),(40,8),(46,12)], fill=(218,115,58))
    return image


def ink_edge(image):
    """A one-pixel material-coloured line, with a midtone on the inside bevel."""
    pixels = np.array(image)
    solid = pixels[:,:,3] > 0
    offsets = ((0,1),(0,-1),(1,0),(-1,0))
    def inside(mask):
        return mask & np.logical_and.reduce([np.roll(mask,(dy,dx),(0,1)) for dy,dx in offsets])
    interior = inside(solid)
    edge = solid & ~interior
    inner_rim = interior & ~inside(interior)
    # The original dark-on-dark cheeks and the blackened steel variants had a heavy rim.
    # Preserve the original colours beyond the one-pixel material edge and inner bevel.
    rgb = pixels[:,:,:3].astype(float)
    for y,x in zip(*np.nonzero(inner_rim)):
        yy = slice(max(0,y-2),min(64,y+3)); xx = slice(max(0,x-2),min(64,x+3))
        cluster = rgb[yy,xx][interior[yy,xx]]
        target = np.percentile(cluster.max(axis=1), 65)
        c = rgb[y,x]
        v = c.max()
        if v < target*.65:
            pixels[y,x,:3] = np.round(c * (target*.65 / max(v,1))).clip(0,255)
    # Keep the bevel between the dark edge and the polished face.
    yy,xx = np.indices(solid.shape)
    cy,cx = np.nonzero(solid)
    lit_rim = inner_rim & ((xx-cx.mean())+(yy-cy.mean())<0)
    value = pixels[:,:,:3].max(axis=2)
    cap = np.percentile(value[interior & ~inner_rim],90)*.80
    bright = lit_rim & (value > cap)
    pixels[bright,:3] = np.rint(pixels[bright,:3] * (cap/value[bright])[:,None])
    rgb = pixels[:,:,:3].astype(float)
    for y,x in zip(*np.nonzero(edge)):
        # Pick a contiguous inside sample, so gold horn edges remain gold ink.
        choices = [(y+dy,x+dx) for dy,dx in offsets if interior[y+dy,x+dx]]
        if choices:
            c = rgb[choices[0]]
        else:
            c = rgb[y,x]
        peak = max(c)
        if not peak:
            continue
        level = min(36, round(peak*.26))
        pixels[y,x,:3] = np.rint(c * level/peak)
    return Image.fromarray(pixels, 'RGBA')


def items():
    catalogue = json.loads((ROOT / "content/items.json").read_text())["items"]
    return {
        item["id"]: item for item in catalogue
        if item["type"] == "head" and (
            item.get("headgear") in ("iron_plate", "dragon_mail")
            or item["id"] in ("chain_coif", "gilded_chain_coif")
        )
    }


def make(item, catalogue):
    from item_art import recolour_set, tint_grey
    family = item['headgear']
    base = {'iron_plate':'copper_helm','dragon_mail':'dragon_helm','chain_mail':'chain_coif'}[family]
    name = 'chatgpt_1.png' if base == 'chain_coif' else 'open_face.png'
    original = Image.open(ROOT / 'art-variants' / ('item_' + base) / name)
    fitted = fit_crown(original, family)
    if item['id'] != base:
        if family == 'chain_mail':
            fitted = tint_grey(fitted,item['color'])
        else:
            fitted = recolour_set(fitted,catalogue[base]['color'],item['color'],keep_dark=.36)
    result = ink_edge(fitted)
    from pixel_kit import limit_palette
    result = limit_palette(result, 19 if family == 'chain_mail' else 29 if family == 'dragon_mail' else 33)
    if family == 'chain_mail':
        # Weld isolated glints to the nearest adjacent link of a similar value.
        a = np.array(result)
        filtered = a.copy()
        for y,x in zip(*np.nonzero(a[:,:,3])):
            adjacent = a[[y-1,y+1,y,y],[x,x,x-1,x+1]]
            if (adjacent[:,3] == 255).all() and not np.any(np.all(adjacent == a[y,x],axis=1)):
                distance = np.linalg.norm(adjacent[:,:3].astype(int) - a[y,x,:3],axis=1)
                closest = np.argmin(distance)
                if distance[closest] < 62:
                    filtered[y,x] = adjacent[closest]
        result = Image.fromarray(filtered, 'RGBA')
    if item['id'] != base:
        # Alloy and dyed scales pick up warm light on the upper facets, cooler
        # in the folds. Tint the ramp, leaving neutral steel and black alone.
        a = np.array(result)
        for color in np.unique(a[a[:,:,3] != 0, :3], axis=0):
            hue, sat, value = colorsys.rgb_to_hsv(*(color/255))
            if sat < .12:
                continue
            angle = (50 - hue*360 + 180)%360 - 180
            if abs(angle) < 2:
                continue
            step = np.sign(angle) * (value-.48) * 24
            rgb = colorsys.hsv_to_rgb((hue + step/360)%1, sat, value)
            selected = (a[:,:,:3] == color).all(axis=2) & (a[:,:,3] != 0)
            a[selected,:3] = np.rint(np.array(rgb)*255)
        result = Image.fromarray(a,'RGBA')
    return result
