# The cartoon hero: the starter outfit's model sheet (proposed 2026-12-05)

The user, 2026-12-05, after the cartoon test (../cartoon-test): "I do eventually want to move in this
direction, but all the sizes of everything in the world needs to be correct then, so the hero size vs
trees vs buildings. I want the heroes to have curated outfits instead of the doll setup. Just the hair and
face need to stay consistent between all outfits. Let's start with the starter outfit with short and long
hair (so no gender), and normal ear and elf ear."

## The world's scale

`scale_lineup.png`: today's sizes beside proposed ones, in points (the art's pixels times its scale; a
walker's pixel is a point). Today the world is small beside the hero: a tree is 1.2 times her height, a
cottage 1.8, the town gate 1.06 (she barely fits under it) and the city wall 0.77 (lower than she is).
Proposed, the hero staying 48 points (the 44-point cell and the walking don't change):

| thing      | today | proposed | × hero |
|------------|-------|----------|--------|
| hero       | 48    | 48       | 1      |
| bush       | 21    | 24       | 0.5    |
| fence      | 21    | 29       | 0.6    |
| tree       | 56    | 96       | 2      |
| big tree   | 95    | 144      | 3      |
| cottage    | 86    | 132      | 2.75   |
| house      | 107   | 156      | 3.25   |
| town gate  | 51    | 86       | 1.8    |
| city wall  | 37    | 67       | 1.4    |

Bigger buildings need bigger lots (maps.json `size`, in cells), and town layouts with them. That is
part of the move, not this step: this step only fixes the numbers new art is drawn to.

## The art's resolution

3 pixels a point, an iPhone's own screen: the art is drawn at the size it shows, never scaled. The
hero, 48 points, is 144 pixels in a 192-pixel cell (the 64-point cell of today's outfit sheets, feet at
(96, 183) for today's (32, 61)), so the outfit sheets keep their layout (art/outfits/outfits.json: rows
N NE E SE S SW W NW; idle 4, walk 8, battle 6).

## Curated outfits, one face

Each outfit is a whole drawing of the hero (as today's outfit sheets, tools/outfit_art.py), no paper
doll. What keeps the hero the same is the face and hair: this model sheet is drawn first, and every later
outfit's face and hair are held to it, cell by cell (a check to write once there are two outfits).
Recolouring keeps working by masks (hair, skin, the cloth's main and trim), now on cel-shaded tones
with anti-aliased edges, not the pixel art's exact four shades: OutfitArt will need a tone-mapping
recolour instead of exact colour lookups.

## Steps

1. `1_starter_model_sheet.txt`: the four standing sheets (short and long hair, human and elf), their
   masks, and the scale lineup drawn in the style. Attach `today_starter_4x8.png`, `scale_lineup.png`
   and the cartoon test's `hero_down.png`, `hero_left.png` and `scene_meadow.png` (renamed
   `cartoon_style_*`).
2. Once the model sheet is picked: the idle, walk and battle frames, and `idle_shut` for the blink.
3. Then the world drawn to the scale, a land at a time, beside the new hero.
