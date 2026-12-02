#!/usr/bin/env python3
"""A mock-up of an illustrated world map and minimap, with round pins, for the user to pick from before the
game's map is rebuilt (the user, 2026-12-02, with a reference: a soft painted map, cream roads, rivers with a
pale bank, a foamy coast, little trees and houses, and round portrait pins with a point under them).

Drawn from the real world (content/world.json, maps.json): each land's shape and ground, the rivers, the
roads and trails as world_layout.py lays them out roughly, a town's streets and walls. Not drawn from it (the
game makes them as it lays a land out, so they're stood in for here): the hills (painted from noise), where
the trees stand and where a town's houses go. The pins are on the land's real NPCs: a person's pin their
portrait (art/sprites/portrait_npc_*), a thing's its map icon (map_poi_*). Fonts are stand-ins (DejaVu Sans
Bold for SF Pro Rounded and Allo).

    python3 tools/map_style_preview.py OUT_DIR [--land meadowbrook]

writes OUT_DIR/map_style.png (now and proposed, world map and minimap) and the proposal's pieces.
"""
import json
import math
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import world_layout as wl  # noqa: E402

SPRITES = ROOT / "art" / "sprites"
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# Each ground's base colour on the map: soft, light and a little warm, as a painted map is.
GROUND = {
    "tile_grass": (141, 196, 96), "tile_dark_grass": (112, 168, 84), "tile_forest_floor": (104, 158, 86),
    "tile_swamp": (122, 150, 98), "tile_sand": (238, 218, 158), "tile_desert": (232, 198, 132),
    "tile_snow": (236, 242, 246), "tile_scree": (178, 174, 162),
}
SEA, SHALLOW, FOAM = (58, 140, 214), (108, 186, 236), (236, 248, 252)
RIVER, BANK = (70, 152, 222), (238, 236, 206)
ROAD, ROAD_EDGE = (244, 236, 204), (214, 200, 152)
STONE = (222, 214, 196)
WOOD_DARK, WOOD, WOOD_LIGHT = (66, 40, 24), (110, 70, 40), (168, 120, 74)

S = 8          # pixels a world cell, drawn at; shown at half
TREES = {"tile_forest_floor": 0.02, "tile_dark_grass": 0.014, "tile_grass": 0.007, "tile_swamp": 0.012,
         "tile_snow": 0.007, "tile_sand": 0.002, "tile_desert": 0.001, "tile_scree": 0.003}


def noise(shape, scales, seed):
    rng = np.random.default_rng(seed)
    out = np.zeros(shape)
    for sigma, weight in scales:
        out += weight * ndimage.gaussian_filter(rng.standard_normal(shape), sigma, mode="wrap") * sigma
    out -= out.min()
    return out / max(out.max(), 1e-9)


def render(land_id, cols=250, rows=480):
    maps = {m["id"]: m for m in json.load(open(ROOT / "content" / "maps.json"))["maps"]}
    world = json.load(open(ROOT / "content" / "world.json"))
    lands = {k: v for k, v in maps.items() if "cave" not in v["theme"]}
    own, _, wet, _ = wl.unpack(world, lands)
    x0, y0 = world["lands"][land_id]
    mc, mr = world["middles"][land_id]
    cx, cy = x0 + mc, y0 + mr
    left, top = cx - cols // 2, cy + rows // 2      # world y runs up; the picture's rows down
    owner = np.full((rows, cols), -1)
    ids = sorted(own)
    for n, lid in enumerate(ids):
        for x, y in own[lid]:
            c, r = x - left, top - 1 - y
            if 0 <= c < cols and 0 <= r < rows:
                owner[r, c] = n
    river = np.zeros((rows, cols), bool)
    for cells in wet.values():
        for x, y in cells:
            c, r = x - left, top - 1 - y
            if 0 <= c < cols and 0 <= r < rows:
                river[r, c] = True

    H, W = rows * S, cols * S
    def up(a, sigma):
        big = np.kron(a.astype(float), np.ones((S, S)))
        return ndimage.gaussian_filter(big, sigma)

    # The land's ground, each land's blended into the next's over a few cells.
    base = np.zeros((rows, cols, 3))
    for n, lid in enumerate(ids):
        base[owner == n] = GROUND.get(maps[lid]["theme"]["ground"], (150, 190, 100))
    base[owner < 0] = GROUND["tile_sand"]
    colour = np.stack([up(base[..., k], S * 1.6) for k in range(3)], -1)
    land = up(owner >= 0, S * 0.9) > 0.5

    # Painted hills: soft rounded humps, lit from the top left in three flat tones.
    h = noise((H // 4, W // 4), [(10, 1.0), (5, 0.45), (2.5, 0.15)], 7)
    h = np.kron(h, np.ones((4, 4)))[:H, :W]
    h = ndimage.gaussian_filter(h, 3)
    gy, gx = np.gradient(h * 900)
    lit = -(gx * -0.7 + gy * -0.7)
    tone = np.where(lit > 1.2, 1.07, np.where(lit < -1.0, 0.86, 1.0))
    tone = np.where(h > 0.55, tone, 1.0)
    tone = ndimage.gaussian_filter(tone, 1.2)
    img = colour * tone[..., None]

    # The coast: sand along the land's edge, the sea paler in the shallows and a broken line of foam.
    dist_out = ndimage.distance_transform_edt(~land)
    dist_in = ndimage.distance_transform_edt(land)
    t = np.clip(dist_out / (S * 4), 0, 1)[..., None]
    sea = np.array(SHALLOW) * (1 - t) + np.array(SEA) * t
    ripple = noise((H // 2, W // 2), [(6, 1.0)], 3)
    ripple = np.kron(ripple, np.ones((2, 2)))[:H, :W]
    foam = (dist_out > 2) & (dist_out < 2 + 3 + 3 * ripple) & (ripple > 0.35)
    sea[foam] = FOAM
    waves = (np.abs(((dist_out + ripple * 18) % (S * 3.2)) - S * 1.6) < 1.1) & (dist_out > S * 1.2) & (dist_out < S * 6)
    sea[waves] = sea[waves] * 0.6 + np.array(FOAM) * 0.4
    beach = land & (dist_in < S * 0.9)
    img[beach] = img[beach] * 0.35 + np.array((242, 228, 182)) * 0.65
    img = np.where(land[..., None], img, sea)

    # The rivers: a pale bank round blue water.
    riv = up(river, S * 0.55) > 0.42
    bank = ndimage.binary_dilation(riv, iterations=3) & ~riv
    img[bank & land] = BANK
    img[riv] = RIVER
    shine = riv & (ndimage.distance_transform_edt(riv) > S * 0.55)
    img[shine] = img[shine] * 0.8 + np.array((150, 205, 245)) * 0.2

    pic = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    draw = ImageDraw.Draw(pic)
    P = lambda x, y: ((x - left + 0.5) * S, (top - 1 - y + 0.5) * S)

    # The roads and trails: cream with a darker edge, joined round.
    paths = []
    for lid in ids:
        lx, ly = world["lands"][lid]
        mx, my = lx + world["middles"][lid][0], ly + world["middles"][lid][1]
        roads = world["roads"].get(lid, {})
        crossings = {to: (lx + r["at"][0], ly + r["at"][1]) for to, r in roads.items()}
        intos = {to: r["into"] for to, r in roads.items() if "into" in r}
        for what, stops in wl.road_lines(lid, maps[lid], (mx, my), crossings, {to: r.get("via") for to, r in roads.items()}, intos):
            paths.append(([P(*s) for s in smooth(stops)], 1.5 if "road" in what else 0.9))
    town = maps[land_id].get("town")
    streets = []
    if town:
        for a, b, c, d in town.get("streets", []):
            streets.append([P(cx + a, cy + b), P(cx + c, cy + d)])
    for pts, w in paths:
        line(draw, pts, int(S * w * 2 + 5), ROAD_EDGE)
    for pts in streets:
        line(draw, pts, int(S * 2 + 5), ROAD_EDGE)
    for pts, w in paths:
        line(draw, pts, int(S * w * 2), ROAD)
    for pts in streets:
        line(draw, pts, int(S * 2), ROAD)

    # A town: its wall round its square, houses along its streets.
    occupied = np.zeros((rows, cols), bool)
    if town:
        tw, th = town["size"]
        a = P(cx - tw // 2, cy + th // 2)
        b = P(cx + tw // 2, cy - th // 2)
        draw.rounded_rectangle([a, b], radius=10, outline=(150, 140, 126), width=6)
        draw.rounded_rectangle([a, b], radius=10, outline=(206, 198, 180), width=3)
        r0, c0 = top - 1 - (cy + th // 2), cx - tw // 2 - left
        occupied[max(0, r0):r0 + th, max(0, c0):c0 + tw] = True
        rng = np.random.default_rng(5)
        roofs = [(160, 96, 200), (204, 84, 106), (86, 140, 186), (220, 130, 70), (120, 160, 90)]
        houses = []
        for (sa, sb, sc, sd) in town.get("streets", []):
            length = max(abs(sc - sa), abs(sd - sb))
            for k in range(4, length - 1, 9):
                t_ = k / max(1, length)
                px, py = sa + (sc - sa) * t_, sb + (sd - sb) * t_
                horizontal = sb == sd
                for side in (-1, 1):
                    hx, hy = (px, py + side * 3.2) if horizontal else (px + side * 3.2, py)
                    if abs(hx) < tw / 2 - 2 and abs(hy) < th / 2 - 2 and all(math.dist((hx, hy), q) > 6 for q in houses):
                        houses.append((hx, hy))
        for hx, hy in sorted(houses, key=lambda q: -q[1]):
            house(draw, P(cx + hx, cy + hy), roofs[int(rng.integers(len(roofs)))])

    # Little round trees, more in the woods, kept off the roads, the water and the town.
    road_mask = np.array(Image.new("L", (W, H)))
    rm = Image.new("L", (W, H))
    rd = ImageDraw.Draw(rm)
    for pts, w in paths:
        line(rd, pts, int(S * w * 2 + 14), 255)
    road_mask = np.array(rm) > 0
    rng = np.random.default_rng(11)
    trees = []
    for r in range(rows):
        for c in range(cols):
            n = owner[r, c]
            if n < 0 or river[r, c] or occupied[r, c]:
                continue
            ground = maps[ids[n]]["theme"]["ground"]
            px, py = int((c + 0.5) * S), int((r + 0.5) * S)
            if road_mask[py, px] or dist_in[py, px] < S * 2 or ndimage_any(riv, py, px, S * 2):
                continue
            clump = 0.5 + h[py, px]
            if rng.random() < TREES.get(ground, 0.01) * clump:
                trees.append((px + rng.uniform(-3, 3), py + rng.uniform(-3, 3), ground))
    for px, py, ground in sorted(trees, key=lambda q: q[1]):
        tree(draw, px, py, ground, rng)
    return pic, (left, top), maps, world


def ndimage_any(mask, py, px, reach):
    r = int(reach)
    return mask[max(0, py - r):py + r, max(0, px - r):px + r].any()


def smooth(stops):
    """A line through the stops, rounded at its turns (Chaikin), as the game's roads curve."""
    pts = [tuple(map(float, s)) for s in stops]
    for _ in range(3):
        out = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            out += [(a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25), (a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75)]
        pts = out + [pts[-1]]
    return pts


def line(draw, pts, width, fill):
    draw.line(pts, fill=fill, width=width, joint="curve")
    for x, y in (pts[0], pts[-1]):
        draw.ellipse([x - width / 2, y - width / 2, x + width / 2, y + width / 2], fill=fill)


def tree(draw, x, y, ground, rng):
    snow = ground == "tile_snow"
    crown = (70, 140, 92) if not snow else (60, 120, 100)
    if ground in ("tile_sand", "tile_desert"):
        crown = (96, 160, 80)
    light = tuple(min(255, int(v * 1.25)) for v in crown)
    dark = tuple(int(v * 0.6) for v in crown)
    r = S * rng.uniform(1.5, 1.9)
    draw.ellipse([x - r * 0.2, y + r * 0.35, x + r * 1.5, y + r * 1.0], fill=(70, 110, 60))
    draw.rectangle([x - 1.5, y, x + 1.5, y + r * 0.9], fill=(120, 80, 52))
    if snow:
        draw.polygon([(x, y - r * 1.9), (x - r, y + r * 0.4), (x + r, y + r * 0.4)], fill=dark)
        draw.polygon([(x, y - r * 1.6), (x - r * 0.75, y + r * 0.2), (x + r * 0.6, y + r * 0.2)], fill=crown)
        draw.polygon([(x, y - r * 1.6), (x - r * 0.35, y - r * 0.7), (x + r * 0.3, y - r * 0.8)], fill=(246, 250, 252))
        return
    draw.ellipse([x - r - 1, y - r * 1.7 - 1, x + r + 1, y + 0.3 * r + 1], fill=dark)
    draw.ellipse([x - r, y - r * 1.7, x + r, y + 0.3 * r], fill=crown)
    draw.ellipse([x - r * 0.65, y - r * 1.5, x + r * 0.2, y - r * 0.6], fill=light)


def house(draw, at, roof):
    x, y = at
    w, h = S * 3.0, S * 2.0
    wall, wall_dark = (246, 236, 214), (214, 198, 170)
    draw.ellipse([x - w * 0.7, y + h * 0.2, x + w * 0.9, y + h * 0.8], fill=(96, 140, 76))
    draw.rectangle([x - w / 2, y - h * 0.1, x + w / 2, y + h * 0.55], fill=wall, outline=(120, 96, 72))
    draw.rectangle([x + w * 0.15, y - h * 0.1, x + w / 2, y + h * 0.55], fill=wall_dark)
    dark = tuple(int(v * 0.72) for v in roof)
    draw.polygon([(x - w * 0.62, y), (x, y - h * 0.85), (x + w * 0.62, y)], fill=roof, outline=dark)
    draw.polygon([(x, y - h * 0.85), (x + w * 0.62, y), (x + w * 0.2, y)], fill=dark)
    draw.rectangle([x - w * 0.12, y + h * 0.2, x + w * 0.04, y + h * 0.55], fill=(126, 84, 56))


def pin(icon, disc, size=64, portrait=False):
    """A round pin: a carved-wood ring round a coloured disc holding a portrait or an icon, a point under
    it, and a soft shadow; drawn at 4x and shrunk."""
    k = 4
    R = size * k // 2
    W, H = size * k, int(size * k * 1.25)
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy = W // 2, R
    d.ellipse([cx - R * 0.55, H - k * 10, cx + R * 0.55, H - k * 2], fill=(0, 0, 0, 60))
    d.polygon([(cx - R * 0.34, cy + R * 0.78), (cx + R * 0.34, cy + R * 0.78), (cx, H - k * 6)], fill=WOOD_DARK)
    d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=WOOD_DARK)
    d.ellipse([cx - R * 0.9, cy - R * 0.9, cx + R * 0.9, cy + R * 0.9], fill=WOOD)
    d.arc([cx - R * 0.9, cy - R * 0.9, cx + R * 0.9, cy + R * 0.9], 150, 300, fill=WOOD_LIGHT, width=k * 2)
    inner = R * 0.74
    d.ellipse([cx - inner - k, cy - inner - k, cx + inner + k, cy + inner + k], fill=WOOD_DARK)
    d.ellipse([cx - inner, cy - inner, cx + inner, cy + inner], fill=disc)
    hi = tuple(min(255, int(v * 1.18)) for v in disc)
    d.pieslice([cx - inner, cy - inner, cx + inner, cy + inner], 180, 270, fill=hi)
    art = Image.open(icon).convert("RGBA")
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).ellipse([cx - inner, cy - inner, cx + inner, cy + inner], fill=255)
    if portrait:
        # The face: the portrait's head and shoulders, nearest neighbour, filling the disc.
        face = art.crop((14, 6, 114, 106))
        side = int(inner * 2.1)
        face = face.resize((side, side), Image.NEAREST)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.alpha_composite(face, (int(cx - side / 2), int(cy - inner * 0.92)))
        im.paste(layer, (0, 0), Image.composite(layer, Image.new("RGBA", (W, H)), mask).getchannel("A"))
    else:
        side = int(inner * 1.25) // art.width * art.width
        big = art.resize((side, side), Image.NEAREST)
        im.alpha_composite(big, (int(cx - side / 2), int(cy - side / 2)))
    return im.resize((size, int(size * 1.25)), Image.LANCZOS)


def label(draw, xy, text, size):
    font = ImageFont.truetype(BOLD, size)
    draw.text(xy, text, font=font, fill=(255, 248, 228), stroke_width=max(2, size // 6), stroke_fill=(70, 44, 26), anchor="mm")


def main(argv):
    out = pathlib.Path(argv[0]) if argv else pathlib.Path(".")
    out.mkdir(parents=True, exist_ok=True)
    land_id = argv[argv.index("--land") + 1] if "--land" in argv else "meadowbrook"
    pic, (left, top), maps, world = render(land_id)
    x0, y0 = world["lands"][land_id]
    cx, cy = x0 + world["middles"][land_id][0], y0 + world["middles"][land_id][1]
    P = lambda x, y: ((x - left + 0.5) * S, (top - 1 - y + 0.5) * S)
    pic = pic.convert("RGBA")
    bare = pic.copy()
    draw = ImageDraw.Draw(pic)

    # The lands' names where their middles are.
    for lid in world["lands"]:
        if lid not in maps or "cave" in maps[lid]["theme"]:
            continue
        lx, ly = world["lands"][lid]
        mx, my = P(lx + world["middles"][lid][0], ly + world["middles"][lid][1])
        if 0 < mx < pic.width and 0 < my < pic.height:
            label(draw, (mx, my - (S * 34 if lid == land_id else 0)), maps[lid]["name"], 54 if lid == land_id else 44)

    # Pins on the land's NPCs: people by their portrait, things by their icon.
    kinds = {"healer": (232, 120, 140), "shop": (120, 196, 120), "smith": (236, 160, 70), "bank": (240, 200, 90),
             "quests": (246, 200, 90), "guild": (170, 140, 220), "barber": (120, 180, 230), "weaver": (210, 150, 210)}
    placed = []
    for npc in maps[land_id].get("npcs", []):
        role = npc.get("role")
        if role not in kinds or "x" not in npc:
            continue
        x, y = P(cx + npc["x"], cy + npc["y"])
        if any(math.dist((x, y), q) < 160 for q in placed):
            continue
        portrait = SPRITES / f"portrait_{npc.get('art', '')}_neutral.png"
        icon = portrait if portrait.exists() else SPRITES / f"map_poi_{role if role != 'quests' else 'quest'}.png"
        p = pin(icon, kinds[role], 150, portrait=portrait.exists())
        pic.alpha_composite(p, (int(x - p.width / 2), int(y - p.height)))
        placed.append((x, y))
    # A cave and a waystone as things.
    for to, road in world["roads"].get(land_id, {}).items():
        if "into" in road:
            x, y = P(x0 + road["at"][0], y0 + road["at"][1])
            p = pin(SPRITES / "map_poi_cave.png", (150, 150, 170), 150)
            pic.alpha_composite(p, (int(x - p.width / 2), int(y - p.height)))
    # You: a gold ring, pulsing in the game.
    yx, yy = P(cx + 2, cy - 40)
    for r, col in ((30, (255, 214, 90, 70)), (18, (255, 255, 255, 255)), (13, (240, 180, 40, 255))):
        draw.ellipse([yx - r, yy - r, yx + r, yy + r], fill=col)
    bd = ImageDraw.Draw(bare)
    for r, col in ((22, (255, 214, 90, 90)), (13, (255, 255, 255, 255)), (9, (240, 180, 40, 255))):
        bd.ellipse([yx - r, yy - r, yx + r, yy + r], fill=col)
    pic.save(out / "map_style_full.png")
    return pic, bare, (yx, yy)


def compose(out, pic, bare, you):
    """The world map and minimap now (the latest screenshots) beside the proposal, at the phone's size."""
    shots = out
    now_map = Image.open(shots / "now_worldmap.png").convert("RGBA")
    now_hud = Image.open(shots / "now_hud.png").convert("RGBA")
    # The world map's canvas in the window (its frame, title and buttons kept from the shot).
    box = (46, 330, 1162, 2446)
    proposal = now_map.copy()
    # About as many cells across as the window shows today (the town's 80 cells a third of its width).
    zoom = 1.6
    vw, vh = (box[2] - box[0]) * zoom, (box[3] - box[1]) * zoom
    view = pic.crop((int(you[0] - vw / 2), int(you[1] - vh * 0.62), int(you[0] + vw / 2), int(you[1] + vh * 0.38)))
    view = view.resize((box[2] - box[0], box[3] - box[1]), Image.LANCZOS)
    mask = Image.new("L", view.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, view.width - 1, view.height - 1], radius=28, fill=255)
    proposal.paste(view, box[:2], mask)
    # The map's own controls over it, as they are: cut from the shot by their shapes.
    keep = Image.new("L", now_map.size, 0)
    k = ImageDraw.Draw(keep)
    for x in (780, 925, 1073):
        k.ellipse([x - 70, 2372 - 70, x + 70, 2372 + 70], fill=255)
    k.rounded_rectangle([66, 2306, 432, 2440], radius=66, fill=255)
    k.ellipse([1028 - 106, 460 - 120, 1028 + 106, 460 + 106], fill=255)
    k.rounded_rectangle([82, 378, 356, 462], radius=42, fill=255)
    proposal.paste(now_map, (0, 0), keep)

    # The minimap: its ring from the HUD shot, the proposal's map inside.
    ring_box = (757, 196, 1185, 638)
    hud = now_hud.crop(ring_box)
    cxr, cyr, rr = 968 - ring_box[0], 410 - ring_box[1], 172
    mini = bare.crop((int(you[0] - 260), int(you[1] - 260), int(you[0] + 260), int(you[1] + 260))).resize((rr * 2, rr * 2), Image.LANCZOS)
    m = Image.new("L", mini.size, 0)
    ImageDraw.Draw(m).ellipse([0, 0, rr * 2 - 1, rr * 2 - 1], fill=255)
    mini_new = hud.copy()
    mini_new.paste(mini, (cxr - rr, cyr - rr), m)
    # The ring's carved wood back over the edge.
    a = np.array(hud).astype(int)
    yy, xx = np.mgrid[:hud.height, :hud.width]
    outside = np.hypot(xx - cxr, yy - cyr) > rr - 4
    keep = Image.fromarray((outside * 255).astype(np.uint8))
    mini_new.paste(hud, (0, 0), keep)

    W = now_map.width
    scale = 0.5
    sheet = Image.new("RGBA", (int(W * 2 * scale) + 90, int(now_map.height * scale) + 560), (40, 30, 22, 255))
    d = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(BOLD, 30)
    d.text((30, 20), "World map: now", font=font, fill=(255, 240, 210))
    d.text((int(W * scale) + 60, 20), "Proposed", font=font, fill=(255, 240, 210))
    sheet.alpha_composite(now_map.resize((int(W * scale), int(now_map.height * scale)), Image.LANCZOS), (30, 70))
    sheet.alpha_composite(proposal.resize((int(W * scale), int(now_map.height * scale)), Image.LANCZOS), (int(W * scale) + 60, 70))
    y = int(now_map.height * scale) + 100
    d.text((30, y), "Minimap: now", font=font, fill=(255, 240, 210))
    d.text((int(W * scale) + 60, y), "Proposed", font=font, fill=(255, 240, 210))
    sheet.alpha_composite(hud, (30, y + 45))
    sheet.alpha_composite(mini_new, (int(W * scale) + 60, y + 45))
    sheet.save(out / "map_style.png")
    proposal.save(out / "map_style_window.png")
    mini_new.save(out / "map_style_minimap.png")

    # The pins on their own, at game size and 3x.
    pins = Image.new("RGBA", (6 * 140 + 40, 200), (141, 196, 96, 255))
    entries = [("portrait_npc_elder_neutral", (246, 200, 90), True), ("portrait_npc_smith_neutral", (236, 160, 70), True),
               ("portrait_npc_healer_neutral", (232, 120, 140), True), ("map_poi_shop", (120, 196, 120), False),
               ("map_poi_cave", (150, 150, 170), False), ("map_poi_waystone", (120, 180, 230), False)]
    for n, (name, disc, portrait) in enumerate(entries):
        p = pin(SPRITES / f"{name}.png", disc, 120, portrait)
        pins.alpha_composite(p, (20 + n * 140, 20))
    pins.save(out / "map_style_pins.png")


if __name__ == "__main__":
    out = pathlib.Path(sys.argv[1])
    pic, bare, you = main(sys.argv[1:])
    if (out / "now_worldmap.png").exists() and (out / "now_hud.png").exists():
        compose(out, pic, bare, you)
