# NPC portraits for the speech window (ChatGPT, weekend run)

The user, 2026-11-27: a detailed portrait of every NPC, in the app icon's style, shown big in the speech
window's bottom-right corner while you talk to them, in a few emotions so it can change as the conversation
goes. 87 portraits cover every NPC you can talk to (quest givers, healers, bankers, shopkeepers, barbers, smiths,
guild masters, the weaver). Several NPCs share one look in the game (the four healers, the five bankers...), so
they share one portrait; their LIST line says so.

## What's in here

| Path | What |
| --- | --- |
| `style/app_icon_style_reference.png` | The look to match: the app icon. |
| `batchNN/` | One batch: `LIST.txt` (each NPC: its portrait id, name, what they do, where, what they say, their quests), `batchNN_sprites_sheet.png` (their game sprites side by side with names), and each NPC's sprite at 8× (`NN_<id>_sprite_8x.png`), the character to draw. |
| `batch00/` | **Run first**: Elder Oak and Mother Sheep, a person and a creature, to set the style. |
| `PROMPT.txt` | The prompt, the same for every batch. |

## How to run it

1. New chat (in the ChatGPT project). Attach `style/app_icon_style_reference.png`, the batch's sheet and its
   `_sprite_8x.png` files. Paste `PROMPT.txt`, with the batch's `LIST.txt` in place of `[LIST]`.
2. Batch 00 first. Look at the two characters' four faces; redo until they're right. Those become the **style
   anchors**: from batch 01 on, also attach Elder Oak's and Mother Sheep's picked neutral portraits, and add to
   the prompt: "The attached portrait_elder_neutral and portrait_mother_sheep_neutral are approved: match their
   size, framing, outline, shading and level of detail exactly."
3. Batches 01 to 09, ten characters each (the last five). Send "next" between characters if it stops.
4. Save each batch's zip (not screenshots) and bring them to a Claude session in the repo.

## When they come back

Each is checked at the speech window's size (the speaker about 130 points across, cut off by the screen's edge),
light and dark, beside its walking sprite; then wired in: a portrait per NPC art, and a mood per speech line
(neutral by default) so a line can switch the face. That's a small content and Swift change, made once the
portraits are in.

## Results (2026-11-28)

All 87 in, four emotions each: `art-variants/npc_portraits/` (348 PNGs, 128 × 160, hard alpha, 32 to 38 colours;
ChatGPT's `asset_checks.json`). Checked: every portrait id is one of ours, none missing; each character's happy,
worried and surprised differ from its neutral only round the face (about 600 pixels, the mouth and eyes; the
ox's and Stardust's lower snouts reach row 113). `results_all_87.png`: each sprite over its neutral portrait;
`results_emotions_sample.png`: ten with all four faces. They keep who each is (hair, ears, beard, clothes,
species). Not in the game yet: the speech window shows the walking sprite big; wiring a portrait per NPC art and a
mood per line is the next step.

## Batch 10: the paused dwarves as humans (2026-12-02)

The user, 2026-12-02: "Trader Bo doesn't have a NPC pixelart yet". While dwarves are paused
(`Content.pausedAppearanceRaces`), 22 dwarf townsfolk walk about as humans (`GameSession.temporaryHumanNPCLooks`),
and their dwarf portraits no longer fit, so the speech window showed their walking sprite big. `batch10_humans/`:
each one's old portrait (`NN_<id>_dwarf.png`), the approved anchors, Trader Bo as he looks in the game now, and
`PROMPT.txt` with the list filled in. Attach all of it to a new chat in the project and paste `PROMPT.txt`.

When the zip is back: its PNGs (`portrait_<id>_human_<mood>.png`) go in `art-variants/npc_portraits/`, then
`python3 tools/portrait_art.py` (portraits.json already maps each art to its `_human` portrait). The game shows a
paused dwarf's human portrait (`ArtLibrary.npcConversationPortrait`), and the walking sprite while there's none.

