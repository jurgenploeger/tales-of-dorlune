#!/usr/bin/env python3
"""Art Designer 2's round HUD and battle buttons and hero plate, brought into the game (`FairyHUD.swift`).

    python3 tools/cartoon_hud.py

Fits the pieces of the HUD review set (review-03-designer2-layout-fixes/sources) to 3 pixels a point in
art/cartoon/hud/. Fitting only: nothing repainted. Each round face is cut to its drawing, set square and
scaled to 56 points (168 pixels); the level badge's gold ring the same; the pane and the capsule cut to
their drawing and scaled, as the review study draws them (a pane's caps 16 points, a capsule 44 tall).

    attack, guard, items, chat, bag, more   the dedicated faces (blue ring, cream pictogram)
    ring                                    `more` with its three dots filled from the face above and
                                            below them: the blank face other buttons draw their picture on
    level                                   the gold ring round a blank blue middle (the level badge)
    pane                                    the blue glass pane at half size (hero plate): its 16-point corners and a strip
                                            of its middle, nine-sliced in the game
    capsule                                 the blue capsule (pills), three-sliced in the game
    <face>_warm, ring_warm, level_warm      the round faces and level badge with their blue recoloured to the
                                            HUD's warm brown, by brightness (Jurgen, 2026-12-08: "more light
                                            brown like before"); cream pictures and gold rings kept
"""

import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-home-hud-plan/review-03-designer2-layout-fixes/sources")
OUT = os.path.join(ROOT, "art", "cartoon", "hud")
ROUND = 168
FACES = ["attack", "guard", "items", "chat", "bag", "more", "level"]


def drawn(path):
    image = Image.open(path).convert("RGBA")
    return image.crop(image.getchannel("A").point(lambda a: 255 if a > 30 else 0).getbbox())


def square(image, side=ROUND):
    edge = max(image.size)
    canvas = Image.new("RGBA", (edge, edge))
    canvas.alpha_composite(image, ((edge - image.width) // 2, (edge - image.height) // 2))
    return canvas.resize((side, side), Image.Resampling.LANCZOS)


def blank(more):
    """`more` with the dots gone: in each column across the inner disc, the rows holding the dots (and
    their dark outline) laid as a straight blend between the face just above and just below them."""
    image = more.copy()
    px = image.load()
    w, h = image.size
    cx, cy = w / 2, h / 2
    inner = 0.34 * min(w, h)

    def marked(x, y):
        r, g, b, a = px[x, y]
        return a > 0 and (r > 150 and g > 130) or (r > 60 and r > b + 10)  # cream, or the warm outline

    rows = [y for y in range(h) for x in range(w)
            if (x - cx) ** 2 + (y - cy) ** 2 < inner ** 2 and marked(x, y)]
    y0, y1 = min(rows) - 12, max(rows) + 12
    for x in range(w):
        if (x - cx) ** 2 + (y0 - cy) ** 2 > inner ** 2 and (x - cx) ** 2 + (y1 - cy) ** 2 > inner ** 2 \
                and abs(x - cx) > inner:
            continue
        # The face a few rows above and below, averaged, so no stray shadow pixel streaks down the blend.
        def mean(ys):
            return [sum(px[x, y][i] for y in ys) / len(ys) for i in range(4)]
        top, bottom = mean(range(y0 - 6, y0)), mean(range(y1 + 1, y1 + 7))
        for y in range(y0, y1 + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 > inner ** 2:
                continue
            t = (y - y0 + 1) / (y1 - y0 + 2)
            px[x, y] = tuple(round(top[i] * (1 - t) + bottom[i] * t) for i in range(4))
    return image


# The warm brown the blue goes to, dark to light (the carved HUD's walnut to honey).
WARM = [(0.0, (38, 20, 8)), (0.25, (82, 46, 20)), (0.5, (139, 88, 44)), (0.75, (196, 146, 86)), (1.0, (246, 222, 170))]


def warm(image):
    """`image` with every blue pixel laid on `WARM` by its brightness; the rest (cream, gold) as drawn."""
    out = image.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a == 0 or b < r + 12:
                continue
            level = min(1.0, (0.3 * r + 0.59 * g + 0.11 * b) / 255 * 1.25 + 0.04)
            for (l0, c0), (l1, c1) in zip(WARM, WARM[1:]):
                if level <= l1:
                    t = (level - l0) / (l1 - l0)
                    px[x, y] = tuple(round(c0[i] + (c1[i] - c0[i]) * t) for i in range(3)) + (a,)
                    break
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in FACES:
        square(drawn(os.path.join(SRC, f"{name}.png"))).save(os.path.join(OUT, f"{name}.png"))
    blank(square(drawn(os.path.join(SRC, "more.png")), 4 * ROUND)).resize((ROUND, ROUND), Image.Resampling.LANCZOS) \
        .save(os.path.join(OUT, "ring.png"))
    pane = drawn(os.path.join(SRC, "window-original.png"))
    # At half size (its bevel some 7 points), its 48-pixel corners (16 points, the round and all) and a 60-pixel
    # strip of its middle, which the game stretches; its title rule, lower than the top corners, left out.
    pane = pane.resize((pane.width // 2, pane.height // 2), Image.Resampling.LANCZOS)
    cap, mid = 48, 60
    small = Image.new("RGBA", (2 * cap + mid, 2 * cap + mid))
    xs = [(0, cap), ((pane.width - mid) // 2, (pane.width + mid) // 2), (pane.width - cap, pane.width)]
    ys = [(0, cap), ((pane.height - mid) // 2, (pane.height + mid) // 2), (pane.height - cap, pane.height)]
    at = [0, cap, cap + mid]
    for i, (x0, x1) in enumerate(xs):
        for j, (y0, y1) in enumerate(ys):
            small.alpha_composite(pane.crop((x0, y0, x1, y1)), (at[i], at[j]))
    small.save(os.path.join(OUT, "pane.png"))
    capsule = drawn(os.path.join(SRC, "capsule-original.png"))
    capsule.resize((round(capsule.width * 132 / capsule.height), 132), Image.Resampling.LANCZOS) \
        .save(os.path.join(OUT, "capsule.png"))
    for name in FACES + ["ring"]:
        warm(Image.open(os.path.join(OUT, f"{name}.png")).convert("RGBA")) \
            .save(os.path.join(OUT, f"{name}_warm.png"))
    for name in sorted(os.listdir(OUT)):
        print(f"art/cartoon/hud/{name}", Image.open(os.path.join(OUT, name)).size)


if __name__ == "__main__":
    main()
