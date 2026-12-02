Critters redrawn by ChatGPT (75 frames, 29 critters, in three batches; today drawn in code by tools/critter_art.py).

For each batch, a new chat in the ChatGPT project:
1. Attach critters_today_sheet.png and the batch's _8x pictures.
2. Paste the batch's PROMPT.txt as it is (its list is filled in). Send "next" if it stops.
3. Bring back its zip.

Same canvas sizes as today, so the game places them as before; the colour variants are recolours of the first.
They're judged at 1× on the map's grass beside the trees and walkers, then copied in as the other ChatGPT art is
(critter_art.py taking the picked PNGs over its drawings).

Results (2026-11-28): batch 1 in, 12 critters, 28 frames (chick, four bunnies, squirrel, frog, mouse, sheep, two
cows, crab), in art-variants/critters/: every canvas exactly today's size, hard alpha, every frame's feet on the
same row, the frames of each critter differing only where they move. batch1_results.png: today's (top) and
ChatGPT's (bottom) at 4x on grass. Batches 2 and 3 (birds, butterflies, flocks; lizard, rat, spider, scorpion,
wisp) still to run.

Batch 4 (2026-12-02, the user: "The cows kinda look too small in comparison with the hero"): the cows and sheep
again, bigger. The hero stands 31 pixels; the cow stood 17 and the sheep 16. New canvases: cow 45 × 33 (about 25
tall), sheep 33 × 25 (about 20). Attach size_reference.png and batch4's _8x pictures (ChatGPT's own frames from
batch 1), paste batch4/PROMPT.txt. Bring back the zip: its PNGs go in art-variants/critters/ over the old ones, then
python3 tools/critter_art.py. The game takes each critter's size from its PNG (Critters.swift), so nothing else
changes. Not scaled in the game instead: at 1.45 their pixels wouldn't match the hero's (docs/sprite-acceptance.md
*One art pixel, one size*).

