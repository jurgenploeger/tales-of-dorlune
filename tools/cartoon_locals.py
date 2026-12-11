#!/usr/bin/env python3
"""Which cartoon villager each map's local wears in the cartoon world (`art/cartoon/locals.json`).

    python3 tools/cartoon_locals.py

Art Designer 1's eight generic villagers (Designer PASS, 2026-12-10) stand in for the 132 locals
(maps.json `locals`, seed `<map>/local/<index>`) until each gets art of their own. Each local is matched
by what its entry says: a child by name (Little, Boy, Girl), an elf, an elder by white or grey hair or
name, else an adult by gender; within a land the least-used fitting body is taken, so neighbours differ.
A local with cartoon art of their own (`OWN`) keeps it. A local nothing fits yet is listed in `gaps`
and stays the paper doll. Dwarves are drawn as humans while the race is paused, so they take a human body.
"""

import csv
import hashlib
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OWN = {"goldburg/local/0": "npc_miner_dunmore_dwarf", "meadowbrook/local/0": "npc_little_lou"}
# The art list (Shared/Design/cartoon-npcs-todo) names each local's own art; one drawn and brought in
# (art/cartoon/statics) wins over a generic villager.
TODO = os.path.expanduser("~/OpenBot/Shared/Design/cartoon-npcs-todo/cartoon-npcs-todo.csv")
V = {n: f"npc_villager_{n}" for n in ("01_farmhand", "02_apron", "03_elder_man", "04_elder_woman",
                                     "05_elf_ponytail", "06_child_ponytail", "07_hatted_man", "08_broad_adult")}
MALE = [V["01_farmhand"], V["07_hatted_man"]]
FEMALE = [V["02_apron"], V["08_broad_adult"]]
CHILD_WORDS = ("little", "boy", "girl")
ELDER_WORDS = ("old ", "granny", "grandpa", "grandma", "elder", "gran ")


def candidates(local):
    name = local["name"].lower()
    gender = local.get("gender")
    if any(w in name.split() or name.startswith(w) for w in CHILD_WORDS) or " boy" in name or "-girl" in name:
        if gender == "male" or "boy" in name:
            return None, "child boy: no generic boy yet (only the ponytail girl, 06)"
        return [V["06_child_ponytail"]], None
    if local.get("race") == "elf":
        return [V["05_elf_ponytail"]], None
    if local.get("hair") in ("white", "grey", "gray") or any(w in name + " " for w in ELDER_WORDS):
        if gender == "female":
            return [V["04_elder_woman"]], None
        if gender == "male":
            return [V["03_elder_man"]], None
        return [V["03_elder_man"], V["04_elder_woman"]], None
    if gender == "male":
        return MALE, None
    if gender == "female":
        return FEMALE, None
    return MALE + FEMALE, None


def main():
    maps = json.load(open(os.path.join(ROOT, "content", "maps.json")))["maps"]
    drawn = set(json.load(open(os.path.join(ROOT, "art", "cartoon", "statics.json")))["statics"])
    if os.path.exists(TODO):
        for row in csv.DictReader(open(TODO)):
            if row["group"].startswith("Local") and row["proposed_cartoon_id"] in drawn:
                OWN.setdefault(row["npc_id"], row["proposed_cartoon_id"])
    out, gaps = {}, {}
    for m in maps:
        used = {}
        for index, local in enumerate(m.get("locals") or []):
            seed = f"{m['id']}/local/{index}"
            if seed in OWN:
                out[seed] = OWN[seed]
                continue
            pool, gap = candidates(local)
            if gap:
                gaps[seed] = f"{local['name']}: {gap}"
                continue
            tie = lambda art: int(hashlib.sha1(f"{seed}/{art}".encode()).hexdigest(), 16)
            art = min(pool, key=lambda a: (used.get(a, 0), tie(a)))
            used[art] = used.get(art, 0) + 1
            out[seed] = art
    with open(os.path.join(ROOT, "art", "cartoon", "locals.json"), "w") as f:
        json.dump({"_about": "Each map's local's cartoon art by seed <map>/local/<index> (tools/cartoon_locals.py); "
                             "gaps stay paper dolls till drawn.",
                   "locals": dict(sorted(out.items())), "gaps": dict(sorted(gaps.items()))}, f, indent=2)
        f.write("\n")
    counts = {}
    for art in out.values():
        counts[art] = counts.get(art, 0) + 1
    print(f"{len(out)} locals in cartoon art, {len(gaps)} gaps")
    for art, n in sorted(counts.items()):
        print(f"  {n:3d} {art}")
    for seed, why in gaps.items():
        print(f"  gap {seed}: {why}")


if __name__ == "__main__":
    main()
