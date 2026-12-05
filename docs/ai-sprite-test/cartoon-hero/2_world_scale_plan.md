# The cartoon hero: the game side, and the plan for the world's scale (2026-12-05)

The hero master is approved (revision 3, `~/OpenBot/Shared/Art/cartoon-starter-20261205/revision-3/`: four
standing sheets, short and long hair, human and elf, and their hair, skin and dye masks). This note says what the
game does with it now and how the world grows to match it. No map changes yet.

## What the game does now (0.9.308, behind the debug flag `cartoon`)

- `tools/cartoon_art.py import <package>` turns each 1536 × 192 row of eight standing cells into one column of
  eight rows (`art/outfits/native/k_<length>_<race>_stand.png`, masks beside it), the layout `OutfitArt` reads, and
  adds the outfit `cartoon_starter` (prefix k) to `art/outfits/outfits.json`: `cell` 192, `smooth`, `stand`
  (every pose from the one standing frame until idle, walk and battle are drawn) and `tone`. No pixel of the art
  changes.
- 3 pixels a point: a 192-pixel cell is drawn in the same 64-point cell as today's sheets (`ChibiMotion.size`),
  so the hero is 144 pixels = 48 points, feet at (96, 183) = today's anchor (3/64 of the cell). On a 3x iPhone
  one art pixel is one screen pixel: nothing is scaled. Smooth art is sampled linearly (`.linear`), pixel art
  keeps `.nearest`, so the anti-aliased lines stay clean when the camera zooms or a sprite lands between pixels.
- Recolouring by tone (`OutfitArt.toneRecolour`, `ToneMap`): every pixel a mask touches takes its luminance,
  placed among the luminances of that colour table's own source shades (ginger hair, fair skin, the starter's
  green tunic and gold clasps), and the colour between those shades' targets. The tone steps and the dark
  outline (outside the masks) stay, a dark cloth stays dark in any dye, and no drawn orange is left at an edge.
  The same 9 hair colours, 5 skins and 9 dyes, the same tables and the same save data: nothing in a save changes.
- Old saves and the 48-pixel pixel outfits are untouched: without the flag the hero is drawn exactly as before.
- Test: `OutfitTests.theCartoonStarterDrawsAtThreePixelsAPointAndRecoloursByTone`.

Still to do on the hero, once the art comes: idle, walk and battle frames and `idle_shut` (drop `stand`), eye
boxes for the blink, a HUD portrait square for the 192 cell (today's square scaled by 3), the weapon in hand,
then turning it on for players (the starter first, `GameSession.outfitFitting`).

## The world's scale: the plan

The hero stays 48 points; the 44-point cell, walking speed and collision stay. Everything else grows to the
README's table: bush 0.5 × the hero, fence 0.6, tree 2, big tree 3, cottage 2.75, house 3.25, town gate 1.8,
city wall 1.4.

1. **Art at 3 pixels a point, drawn at its size.** Each new prop and building is drawn at its shown size × 3
   (a tree 96 points = 288 pixels tall, a cottage 132 = 396, a house 156 = 468), its `scale` in art/assets.json
   1/3 and its texture `.linear`, like the hero. `tools/pixel_scale.py` learns a `smooth` kind so the one-size rule
   (docs/sprite-acceptance.md) holds per art style, not per pixel.
2. **Footprints in cells.** A building's footprint (maps.json building `size`) grows with its width: a cottage
   about 3 × 3 cells (today 2 × 2), a house 4 × 3, a grand hall 5 × 4 or more. Its blocked cells and door cell
   are read from the new art's base, as today.
3. **Town layouts.** Lots (maps.json town `lots`) get bigger and fewer per street; streets stay two cells wide
   so two people pass. Each town's `size` grows by about a third (Meadowbrook 80 × 60 → about 104 × 78), its walls,
   gate and terraces moved out with it; `tools/world_layout.py` reruns for the boxes and `--check` holds nothing
   off its land or on a river.
4. **Gates and walls.** The town gate's opening 1.8 × the hero (86 points, about 2 cells across), city walls 67
   points to the merlons; `TownFence` spaces towers by the new widths. A road's width stays.
5. **Scenery density.** With trees twice as tall, each land's prop counts (maps.json theme props) drop by about
   a half so the ground still reads, and `LandPlanTests.everyPropIsSetDown` keeps every prop set down.
6. **Shade and light.** Canopy shade, lit windows and reflections take their sizes from the art, so they follow;
   `tools/window_art.py` reruns for each new building.
7. **One land first.** Meadowbrook and Sunny Meadow first, beside the cartoon hero, behind a debug flag, captured
   and reviewed before the next land. Saves keep working: a save's position is in cells, and a town that grows
   keeps its old cells walkable or moves a saved hero to the nearest walkable cell on load.

Nothing in maps.json, the towns or the lands changes until the user picks the first land's art.

## The town pass, done (2026-12-05): Meadowbrook at 1.2×

`tools/scale_town.py meadowbrook 1.2 --no-repaint`: the town's square 80 × 60 → 96 × 72, every building, decoration,
local, street end and terrace (by its middle) moved out from the middle; each NPC moved with the building it stands by,
so it keeps its place at the door; streets 3 cells, the plaza and gate as they were. world.json untouched: 1.2× is the
most that fits Meadowbrook's land as painted (1.25× and up: "walled square isn't all its own"). The designer picked 1.2×
over 1.3× with a repaint (B). Guards: `LandPlanTests.startingLandLayout` (counts before and after: buildings 59/59,
lots 14 → 24 of 54, nothing newly dropped, every NPC, signpost and exit reachable; Sunny Meadow unchanged),
`savedSpotsInTheGrownTownLandOnOpenGround` (every cell of the square as a saved spot lands on open walkable ground,
`World.landing`, at most 3 cells off; pet and companions only on walkable cells, `ContinentScene.beside`).

### Tech debt found on the way (why 1.3× needs its own task)

- world.json was last painted by `tools/world_layout.py` on 2026-10-25; maps.json has changed a lot since (hamlets,
  locals, trails). A repaint with nothing changed already moves 19 lands' boxes, so every land's world cells shift.
- The painter can't find northern_grassland's slime_cave mouth again with today's content (every candidate fails
  the room, summit or path rules; leaving the hamlets out of its count doesn't help), so a repaint drops that
  crossing. `scale_town.py` puts a dropped crossing back as it was, but `--check` then finds its hill too near the
  land's edge.
- Growing Meadowbrook by about 3,300 cells (for 1.3×) squeezes Northern Grassland and Pineapple Shore: hamlet houses
  and a local end up off their land in every lobe and middle tried, even with those lands' middles moved 4 to 8 cells.
  1.3× needs: their middles moved, `place_hamlets.py` rerun for both, Old Shepherd Tam moved, the slime_cave mouth
  placed by hand, and the painter's diff (about 4,900 lines of world.json) reviewed.
