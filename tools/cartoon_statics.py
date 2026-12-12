#!/usr/bin/env python3
"""The designers' final cartoon statics, brought into the game (`CartoonStatics.swift`).

    python3 tools/cartoon_statics.py

Reads the handoffs the art designers mark final (Designer PASS) in ~/OpenBot/Shared/Art, checks each
file's SHA-256 and geometry (one row of 8 square cells, 192 or 120 px; portraits 384 x 480), and copies:

    art/cartoon/statics/<art>.png                    the 8-facing standing row
    art/cartoon/statics/icons/<art>.png              a creature's single south picture (Monster Book, cards)
    art/cartoon/portraits/portrait_<art>_neutral.png a person's speech-window bust

and records where each came from in art/cartoon/statics.json. Only what's listed in HANDOFFS and CREATURES
comes in: a candidate still in review never does.
The directories are emptied first, so a row dropped from a handoff leaves the game too.
"""

import hashlib
import json
import os
import shutil
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHARED = os.path.expanduser("~/OpenBot/Shared/Art")
NPCS = os.path.join(SHARED, "cartoon-npcs-20261205")
# NPC handoffs: {"items": [{"id", "sheet", "portrait", "sheetSHA256", "portraitSHA256"}]}.
HANDOFFS = [
    "static-completion/existing-compliant-handoff.json",
    "static-completion/corrected-final-handoff.json",
    "static-completion/new-final-handoff.json",
    "static-completion/TOP-FINAL-HANDOFF.json",
    # Ingothold's service dwarves (Art Designer 1, Designer PASS e1c0a5d7), the same shape.
    "ingothold-dwarves/art-designer-1-services/HANDOFF.json",
]
# Every creature (118 monsters, 16 bosses), Art Designer 1's final index (2026-12-08): it supersedes the
# batch mappings, and its six shared NPC/monster rows (batch-09, the NPCs' cardinals and portraits kept) win
# over the NPC handoffs'. {"art_id", "sheet", "sheet_sha256", "icon_S", "icon_sha256"?, "portrait"?, "portrait_sha256"?}.
CREATURE_INDEX = "cartoon-remaining-20261207/creatures/FINAL-CREATURE-INDEX.json"
# Single passed sets with no handoff file: (art, sheet, portrait, review receipt).
SINGLES = [
    ("npc_chief_dwarf", "ingothold-dwarves/review-02-chief-static/npc_chief_dwarf_stand.png",
     "ingothold-dwarves/review-02-chief-static/portrait_npc_chief_dwarf_neutral.png", "Designer PASS 3ad66139"),
    ("npc_smith_dwarf", "ingothold-dwarves/review-06-smith-static/npc_smith_dwarf_stand.png",
     "ingothold-dwarves/review-06-smith-static/portrait_npc_smith_dwarf_neutral.png", "Designer PASS cf37704a"),
    ("npc_trader_dwarf", "ingothold-dwarves/review-07-forge-static/npc_trader_dwarf_stand.png",
     "ingothold-dwarves/review-07-forge-static/portrait_npc_trader_dwarf_neutral.png", "Designer PASS cf37704a"),
    # A local: no portrait (locals have none).
    ("npc_miner_dunmore_dwarf", "ingothold-dwarves/review-08-dunmore-static/npc_miner_dunmore_dwarf_stand.png", None, "Designer PASS cf37704a"),
    # Meadowbrook's Little Lou, his wooden sword drawn in (NPC-PROGRESS.md NPC-2: eight standing directions PASS).
    ("npc_little_lou", "little-lou-standing-r1/sheets/npc_little_lou.png", None, "Designer PASS, NPC-PROGRESS.md NPC-2"),
]
# Passed 2026-12-10 under Shared/Art (not cartoon-npcs-20261205): (art, sheet, portrait, review receipt).
# Art Designer 1's eight generic villagers, the locals' stand-ins (tools/cartoon_locals.py), and Art Designer 2's
# Lotus Land, all eight rows (review-02-complete; Thumbelina and Pipkin as review-01, Sorrel redrawn in teal),
# and Marionette Rise's eight (review-01).
VILLAGERS = "cartoon-npcs-20261210/designer1"
LOTUS = "cartoon-npcs-all-lands-20261210/designer2/lotus-land/review-02-complete/exports"
MARIONETTE = "cartoon-npcs-all-lands-20261210/designer2/marionette-rise/review-01/exports"
LAKE = "cartoon-npcs-all-lands-20261210/designer2/ingothold-lake/review-01/exports"
DOZYWICK = "cartoon-npcs-all-lands-20261210/designer2/dozywick/review-01/exports"
REMAINING = "cartoon-npcs-remaining-20261212/designer2"
PASSED = [
    *[(f"npc_villager_{n}", f"{VILLAGERS}/review-01-generic-villagers/sheets/npc_villager_{n}.png", None,
       "Designer PASS, generic villagers review 01")
      for n in ("01_farmhand", "02_apron", "03_elder_man", "04_elder_woman", "05_elf_ponytail", "06_child_ponytail")],
    *[(f"npc_villager_{n}", f"{VILLAGERS}/review-02-generic-villagers-07-08/sheets/npc_villager_{n}.png", None,
       "Designer PASS, generic villagers review 02")
      for n in ("07_hatted_man", "08_broad_adult")],
    *[(f"npc_{n}", f"{LOTUS}/npc_{n}.png", f"{LOTUS}/portrait_npc_{n}_neutral.png", "Designer PASS, Lotus Land review 02")
      for n in ("thumbelina", "mayor_pipkin", "dewdrop_sorrel")],
    *[(f"npc_{n}", f"{LOTUS}/npc_{n}.png", None, "Designer PASS, Lotus Land review 02")
      for n in ("kip", "mister_mole", "ferryman_oswin", "snail_keeper_mopsy", "wanderer_pell_lotus_land")],
    # Marionette Rise, all eight rows (Designer PASS, review 01; Wren is still the farmhand, a hat or cloak to come).
    *[(f"npc_{n}", f"{MARIONETTE}/npc_{n}.png", f"{MARIONETTE}/portrait_npc_{n}_neutral.png", "Designer PASS, Marionette Rise review 01")
      for n in ("hermit_will", "puppeteer_gianna", "toymender_otto")],
    *[(f"npc_{n}", f"{MARIONETTE}/npc_{n}.png", None, "Designer PASS, Marionette Rise review 01")
      for n in ("old_carver_beppo", "fiddler_rook", "little_mirabel", "woodcarver_fenna", "traveller_wren_puppet_hill")],
    # Ingothold Lake, all eight rows (Designer PASS, review 01, 2026-12-10).
    *[(f"npc_{n}", f"{LAKE}/npc_{n}.png", f"{LAKE}/portrait_npc_{n}_neutral.png", "Designer PASS, Ingothold Lake review 01")
      for n in ("hamini", "smelter_bruna", "harbourmaster_fitch")],
    *[(f"npc_{n}", f"{LAKE}/npc_{n}.png", None, "Designer PASS, Ingothold Lake review 01")
      for n in ("hilde_the_fisher", "scholar_wendel", "raftsman_edric", "little_smudge", "wanderer_isa_goldburg_lake")],
    # Dozywick, all eight rows (Designer PASS, review 01, 2026-12-11; Jory keeps his id npc_thomas).
    *[(f"npc_{n}", f"{DOZYWICK}/npc_{n}.png", f"{DOZYWICK}/portrait_npc_{n}_neutral.png", "Designer PASS, Dozywick review 01")
      for n in ("thomas", "nightowl_nettie", "roaster_bastian")],
    *[(f"npc_{n}", f"{DOZYWICK}/npc_{n}.png", None, "Designer PASS, Dozywick review 01")
      for n in ("sleepwalker_mabel", "watchman_ollie", "sleepless_sid", "knitting_gran_wink", "farmer_odette_sleepy_town")],
    # Art Designer 1's named NPCs (Design wiring PASS a497f83a, 2026-12-12): Pineapple Shore's Oskar (review 03),
    # Starfall Isle's four (review 01; Pip a 120-pixel wisp in a 192 cell) and Sunny Meadow's Mother Sheep (review 01).
    *[(f"npc_{n}", f"{VILLAGERS}/{review}/sheets/npc_{n}.png", f"{VILLAGERS}/{review}/portraits/portrait_npc_{n}_neutral.png",
       f"Design wiring PASS a497f83a, {review}")
      for review, names in (("review-03-pineapple-shore", ("netmender_oskar",)),
                            ("starfall-isle/review-01", ("mother_lumen", "dewdrop", "thistle", "pip")),
                            ("sunny-meadow/review-01", ("mother_sheep",)))
      for n in names],
    # Art Designer 2's remaining named NPCs and the generic boy (Designer PASS 3073096a, 2026-12-12): Captain Brine
    # (review 01, with his portrait) and thirteen more (review 02; villager_09_child_boy the locals' boys).
    (f"npc_captain", f"{REMAINING}/review-01/exports/npc_captain.png",
     f"{REMAINING}/review-01/exports/portrait_npc_captain_neutral.png", "Designer PASS 3073096a, review 01"),
    *[(f"npc_{n}", f"{REMAINING}/review-02/exports/npc_{n}.png", None, "Designer PASS 3073096a, review 02")
      for n in ("chandler_mabbott", "charcoal_hettie", "cooper_beatrix", "drummaker_saba", "emerald_guard",
                "ferrywoman_brigid", "foreman_barrowby", "foreman_dobbs", "grandmother_hazel", "icecarver_sigrun",
                "innkeeper_bartholomew", "kitewright_bryn", "villager_09_child_boy")],
]
# Eight bosses' new faces (Jurgen, 2026-12-09: "The new ones look good"): their portraits and their E, SE, S, SW and W
# cells (N, NE and NW as before) and south icons, over the creature index's. Fallen Star and the other seven keep theirs.
BOSS_FACES = "boss-face-review-20261209/combined-review-01/manifest.json"
OUT = os.path.join(ROOT, "art", "cartoon")


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def check_sheet(path):
    w, h = Image.open(path).size
    assert h in (120, 192) and w == h * 8, f"{path}: {w}x{h} isn't one row of 8 cells of 120 or 192"


def copy(src, digest, dest):
    assert os.path.exists(src), src
    if digest:
        assert sha(src) == digest, f"{src}: SHA-256 differs from its handoff"
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    shutil.copyfile(src, dest)
    return os.path.relpath(src, SHARED)


def main():
    book = {}
    for sub in ("statics", "portraits"):
        shutil.rmtree(os.path.join(OUT, sub), ignore_errors=True)
    for name in HANDOFFS:
        handoff = json.load(open(os.path.join(NPCS, name)))
        for item in handoff["items"]:
            art = item["id"]
            check_sheet(item["sheet"])
            entry = {"sheet": copy(item["sheet"], item.get("sheetSHA256"), f"{OUT}/statics/{art}.png"), "handoff": name}
            if item.get("portrait"):
                w, h = Image.open(item["portrait"]).size
                assert (w, h) == (384, 480), f"{item['portrait']}: {w}x{h}"
                entry["portrait"] = copy(item["portrait"], item.get("portraitSHA256"),
                                         f"{OUT}/portraits/portrait_{art}_neutral.png")
            book[art] = entry
    for art, sheet, portrait, receipt in SINGLES:
        sheet = os.path.join(NPCS, sheet)
        check_sheet(sheet)
        book[art] = {"sheet": copy(sheet, None, f"{OUT}/statics/{art}.png"), "review": receipt}
        if portrait:
            portrait = os.path.join(NPCS, portrait)
            assert Image.open(portrait).size == (384, 480), portrait
            book[art]["portrait"] = copy(portrait, None, f"{OUT}/portraits/portrait_{art}_neutral.png")
    for art, sheet, portrait, receipt in PASSED:
        sheet = os.path.join(SHARED, sheet)
        check_sheet(sheet)
        book[art] = {"sheet": copy(sheet, None, f"{OUT}/statics/{art}.png"), "review": receipt}
        if portrait:
            portrait = os.path.join(SHARED, portrait)
            assert Image.open(portrait).size == (384, 480), portrait
            book[art]["portrait"] = copy(portrait, None, f"{OUT}/portraits/portrait_{art}_neutral.png")
    for m in json.load(open(os.path.join(SHARED, CREATURE_INDEX))):
        art = m["art_id"]
        check_sheet(m["sheet"])
        entry = {"sheet": copy(m["sheet"], m.get("sheet_sha256"), f"{OUT}/statics/{art}.png"),
                 "handoff": CREATURE_INDEX, "kind": m.get("kind")}
        if m.get("icon_S"):
            entry["icon"] = copy(m["icon_S"], m.get("icon_sha256"), f"{OUT}/statics/icons/{art}.png")
        if m.get("portrait"):
            assert Image.open(m["portrait"]).size == (384, 480), m["portrait"]
            entry["portrait"] = copy(m["portrait"], m.get("portrait_sha256"), f"{OUT}/portraits/portrait_{art}_neutral.png")
        elif art in book and book[art].get("portrait"):
            entry["portrait"] = book[art]["portrait"]
        book[art] = entry
    faces = os.path.join(SHARED, BOSS_FACES)
    for m in json.load(open(faces)):
        art = "boss_" + m["id"]
        assets = {kind: (os.path.join(os.path.dirname(faces), a["file"]), a["sha256"]) for kind, a in m["assets"].items()}
        check_sheet(assets["body"][0])
        assert Image.open(assets["portrait"][0]).size == (384, 480), assets["portrait"][0]
        book[art] = dict(book.get(art, {}),
                         sheet=copy(*assets["body"], f"{OUT}/statics/{art}.png"),
                         icon=copy(*assets["icon"], f"{OUT}/statics/icons/{art}.png"),
                         portrait=copy(*assets["portrait"], f"{OUT}/portraits/portrait_{art}_neutral.png"),
                         handoff=BOSS_FACES)
    with open(f"{OUT}/statics.json", "w") as f:
        json.dump({"_about": "Final cartoon statics and where they came from (tools/cartoon_statics.py).",
                   "statics": dict(sorted(book.items()))}, f, indent=2)
        f.write("\n")
    print(f"{len(book)} cartoon statics: " + ", ".join(sorted(book)))


if __name__ == "__main__":
    main()
