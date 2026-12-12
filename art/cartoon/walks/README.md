Walk art staged for the distance-driven walk hook (not read by code yet).
- npcs/: Art Designer 2 villager walks, review-02 (still + motion passed) and review-03 (still passed; motion re-check pending). 1152x768, rows N E S W, 6 frames, 192 px cells, sole (96,183), 3 px rise on frames 2 and 5. Advance by scene distance from registration.json; static sheet at rest.
- monsters/: Art Designer 2 grounded walks, reviews 43 44 47 50 51 52-55 (motion GO). 480x480, rows N E S W, 4 keys, 120 px cells, foot (60,111), 3 px/pt, trialDistancesPx and loopPx per row, no extra bob or Y scaling. 52-55 replace 45 46 48 49.
- hover/: reviews 04-06 procedural hover keys for wisp-family statics (art/cartoon/statics), applied as accents over travel.
- npcs/npc_wanderer_pell_lotus_land: teal fix review-04 (walk sheet and art/cartoon/statics standing pose swapped together).
- battle/jelly/: Art Designer 3 Jelly Puff review-01 (time-driven 1200 ms hover, idle/attack/cast/defeat) with review-02 hurt (monster_jelly_hurt.png, registration-hurt.json) replacing review-01's hurt and the start of defeat. Its 20 review-01 strips are in battle/jelly/strips/ (staged 2026-12-12); the hurt sheet and the opening hurt of a lethal hit come from review-02, not the review-01 *-hurt strips.

## battle/pineapple, battle/bun (Art Designer 3, PASS on stills 2026-12-12)
- pineapple: review-03 (row 12). Walk sheet, strips per facing (idle, attack, cast, hurt, defeat), registration.json with
  trialDistancesPx/loopPx; battle keys Lunge strike 110 ms, Pine Needles release 300 ms.
- bun: review-04 (row 15). A bound walk, loopPx 72; battle Bounce lands at 380 ms, no cast.
- Walks wait for the ground-walk hook (0.9.355); battle keys wait for step two.

## Pineapple fast map walk (AD3 review-05, cleared)
`battle/pineapple/fast/` is the 110 pt/s map walk only (keyIndices: N/S keys 0,1,3,4 over 44 px, E/W all six over 80 px).
review-03 (`battle/pineapple/`) stays for 48 pt/s and all battle. Motion retest passed (3,600 updates at 110 pt/s, no skips or stance drift): use it for the fast map walk once the ground-walk hook lands.

## 11 more AD3 sets (reviews 06-16, PASS on stills 2026-12-12)
One folder each under `battle/`, the same layout as jelly and bun: `<monster>_walk.png`, `strips/` (NW, W, S, E: idle,
attack, hurt, defeat, plus cast where drawn) and `registration.json` (cell 120, foot (60,111), 3 px/pt).
- Jellies, time-driven hover (1200 ms, liftPx per key, loopPx 396): frost_puff (06), ember_puff (07), shade_puff (08),
  mud_slime (10), golden_slime (11), candy_puff (12), nebula_puff (13), temple_jelly (14). 960x480 walk sheets.
- Buns, distance-driven bound (loopPx 72, leap contact 380 ms): cotton_bun (09), night_bun (15), ember_bun (16, has a cast). 720x480.
- Motion timing GO pending (the buns' 380 ms contact, Ember Bun's cast). Staged for the walk and battle hook after 0.9.355; not read by code yet.

## 5 more AD3 sets (reviews 17-21, PASS on stills 2026-12-12)
dragonfruit (monster_pineapple_dragon), frost_pineapple (monster_pineapple_frost), golden_hamster,
light_mouse (monster_golden_hamster_light), azure_golden_hamster (monster_golden_hamster_azure).
Slow walk and battle strips from exports/, the fast walk in `<id>/fast/` with its own registration.json.
Don't hardcode one loop: read each direction from the registration. Slow E/W 72 px, N/S 40; fast E/W 80,
N/S 44 with keyIndices 0,1,3,4. Cell 120, foot (60,111) on every heading, no extra lift. NW/W party,
S/E enemy; shadow, then body, then FX. Lunge 110/240/390 ms, cast release at 300 ms.

## pets/bunny (Art Designer 1, review-05, still PASS + Motion GO 2026-12-12, motion/ad1-bunnies-05/QA.md)
Plain and sakura bunny walks (sheets/pet_walk_walk.png, sheets/pet_walk_sakura_walk.png), replacing review-04.
Rows N E S W, 4 frames at 90 ms, 120 px cells, foot (60,111). Read the loop per row from registration.json
(keys `bunny`, `sakura_bunny`): N/S 48 px, E/W 80 px.

## battle/yellow_butterfly (Art Designer 3, review-23, design PASS + Motion GO 2026-12-12; replaces the review-22 wing pilot, which is not staged)
Time-driven flight: rows N E S W, four 100 ms keys (400 ms period), 120 px cells, foot (60,111) with the lift baked in:
no extra offset or bob. NW/W party, S/E enemy; shadow, then body, then effect. Wingbeat 150/275/350/430 ms,
Flash release 300/450/575/700 ms, exactly as in registration.json. Use reducedIndices under Reduce Motion.

## battle/star_moth, crimson_yellow_butterfly, red_butterfly, dawn_starmoth (Art Designer 3, reviews 24b, 25, 26b, 27; design PASS + Motion GO 2026-12-12, motion/ad3-24-27/QA.md)
Same layout and playback as yellow_butterfly (review-23): time-driven, N E S W, 4 x 100 ms, 120 px, foot (60,111),
lift baked in; NW/W party, S/E enemy; shadow, body, FX; Wingbeat 150/275/350/430, cast 300/450/575/700,
reducedIndices and each species' castSupport as in its registration.json. Star Moth and Red Butterfly are the
speck clean-ups 24b and 26b (only those pixels changed); reviews 24 and 26 are not staged.

## companions (Art Designer 2, companion battle review-10, PASS + Motion GO 2026-12-12, motion/review-10/QA.md)
Fighter, novice, mage and tamer: attack, cast, area and heal (exports/<class>_<action>.png). Rows NW and W (party side),
192 px cells, anchor (96,183), frame times and release_ms per class in registration.json; Reduce Motion holds its
frame. Every action starts from attack cell 0. Review-10 replaces review-09: only frame 5 of each row redrawn, timing and registration
unchanged. Reviews 05-08 lost the class weapon and are not staged.
S walk row (2026-12-12): keys 2 and 4 of these four's walk sheets replaced by AD3's reviews 24c, 25b, 26c and 27b
(design PASS + Motion GO, motion/ad3-24c-27b/QA.md): the Open face held through Up and Beat. Only those cells changed;
registration and timing as before. The earlier Motion HOLD on the S row is cleared.

## 40 regular enemies (Art Designer 2, reviews 68-117, design PASS + Motion GO 2026-12-12, motion/ad2-regular-68-118/QA.md)
Battle only (no map walk): one folder per enemy under `battle/<id>/` with `monster_<art>_battle.png` (rows S and E,
120 px cells at 3 px/pt, anchor (60,111), 6 or 7 columns), `strips/` (S and E: idle, attack, hurt, defeat, cast where
drawn) and `registration.json`. `battle/regular-active-40.json` is the source of truth for timing: per enemy its clock
family, hit/recovery/ready/release ms, keys per row, contact and origin, castRecovery, hurtBlend, defeatOpacity and
reduceMotion; Wingbeat idles cycle in 900 ms. fire_crab is review-73b and flame_wolf review-85b (baked offsets).
AD3's art wins for rows 70, 72, 75, 81, 82, 83, 92, 93, 94, 116 and 118, which are not staged here. S/E is the enemy
side; shadow, then body, then FX. Not read by code until the battle playback hook lands.
