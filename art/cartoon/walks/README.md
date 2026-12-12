Walk art staged for the distance-driven walk hook (not read by code yet).
- npcs/: Art Designer 2 villager walks, review-02 (still + motion passed) and review-03 (still passed; motion re-check pending). 1152x768, rows N E S W, 6 frames, 192 px cells, sole (96,183), 3 px rise on frames 2 and 5. Advance by scene distance from registration.json; static sheet at rest.
- monsters/: Art Designer 2 grounded walks, reviews 43 44 47 50 51 52-55 (motion GO). 480x480, rows N E S W, 4 keys, 120 px cells, foot (60,111), 3 px/pt, trialDistancesPx and loopPx per row, no extra bob or Y scaling. 52-55 replace 45 46 48 49.
- hover/: reviews 04-06 procedural hover keys for wisp-family statics (art/cartoon/statics), applied as accents over travel.
- npcs/npc_wanderer_pell_lotus_land: teal fix review-04 (walk sheet and art/cartoon/statics standing pose swapped together).
- battle/jelly/: Art Designer 3 Jelly Puff review-01 (time-driven 1200 ms hover, idle/attack/cast/defeat) with review-02 hurt (monster_jelly_hurt.png, registration-hurt.json) replacing review-01's hurt and the start of defeat.

## battle/pineapple, battle/bun (Art Designer 3, PASS on stills 2026-12-12)
- pineapple: review-03 (row 12). Walk sheet, strips per facing (idle, attack, cast, hurt, defeat), registration.json with
  trialDistancesPx/loopPx; battle keys Lunge strike 110 ms, Pine Needles release 300 ms.
- bun: review-04 (row 15). A bound walk, loopPx 72; battle Bounce lands at 380 ms, no cast.
- Walks wait for the ground-walk hook (0.9.355); battle keys wait for step two.

## Pineapple fast map walk (AD3 review-05, cleared)
`battle/pineapple/fast/` is the 110 pt/s map walk only (keyIndices: N/S keys 0,1,3,4 over 44 px, E/W all six over 80 px).
review-03 (`battle/pineapple/`) stays for 48 pt/s and all battle. Motion retest passed (3,600 updates at 110 pt/s, no skips or stance drift): use it for the fast map walk once the ground-walk hook lands.
