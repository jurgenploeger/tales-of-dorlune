#!/usr/bin/env python3
"""One-time rescale of the game's levels from 1..200 to 1..100 (the user, 2026-12-05: "I want heroes to
reach max lvl 100. Every 5 levels they earn a skill point to spend").

A new level L stands for the old levels 2L-1 and 2L: every level in content/ becomes ceil(old / 2), and
each class's and monster's growth per level doubles, so a monster or hero at new level L has the stats it
had at old level 2L-1 (GameSession.expToNext adds the two old levels' EXP together, so each land takes
as many fights as before). Level gaps in content (seal tiers, a card's levels per step) halve, gold per
level doubles, and a bounty's share of a level's EXP halves. Text naming a level is rewritten, with its
translations' keys. Run once; `--check` reports what it would change without writing.
"""
import json, math, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = ROOT / "content"
I18N = CONTENT / "i18n"

def half(level):
    return max(1, min(100, math.ceil(level / 2)))

def load(name):
    return json.loads((CONTENT / name).read_text())

def doubled(stats):
    return {k: v * 2 for k, v in stats.items()}

texts = {}  # old English text -> new

def retext(obj, key, old, new):
    if obj.get(key) and old in obj[key]:
        before = obj[key]
        obj[key] = before.replace(old, new)
        texts[before] = obj[key]

def main(write):
    changed = {}

    items = load("items.json")
    for item in items["items"]:
        if isinstance(item.get("level"), int):
            item["level"] = half(item["level"])
        retext(item, "description", "level 200", "level 100")
    changed["items.json"] = items

    quests = load("quests.json")
    for quest in quests["quests"]:
        if isinstance(quest.get("minLevel"), int):
            quest["minLevel"] = half(quest["minLevel"])
        retext(quest, "description", "Reach level 10,", "Reach level 5,")
        retext(quest, "description", "near level 200", "near level 100")
        retext(quest, "description", "Level 200!", "Level 100!")
    changed["quests.json"] = quests

    classes = load("classes.json")
    classes["classChoiceLevel"] = half(classes["classChoiceLevel"])
    for cls in classes["classes"]:
        if "growth" in cls:
            cls["growth"] = doubled(cls["growth"])
        for unlock in cls.get("skills", []):
            unlock["level"] = half(unlock["level"])
    changed["classes.json"] = classes

    monsters = load("monsters.json")
    for monster in monsters["monsters"]:
        monster["growth"] = doubled(monster["growth"])
    changed["monsters.json"] = monsters

    maps = load("maps.json")
    for m in maps["maps"]:
        enc = m.get("encounters")
        if isinstance(enc, dict) and "levels" in enc:
            enc["levels"] = [half(x) for x in enc["levels"]]
        for npc in m.get("npcs", []):
            if isinstance(npc.get("level"), int):
                npc["level"] = half(npc["level"])
    changed["maps.json"] = maps

    titles = load("titles.json")
    for title in titles["titles"]:
        if title.get("kind") == "level":
            title["count"] = half(title["count"])
    changed["titles.json"] = titles

    rewards = load("rewards.json")
    for gift in rewards["dailyGifts"]:
        if "goldPerLevel" in gift:
            gift["goldPerLevel"] *= 2
    rewards["bounties"]["goldPerLevel"] *= 2
    rewards["bounties"]["exp"] = round(rewards["bounties"]["exp"] / 2, 4)
    rewards["bounties"]["bonus"]["exp"] = round(rewards["bounties"]["bonus"]["exp"] / 2, 4)
    rewards["chests"]["goldPerLevel"] *= 2
    rewards["cards"]["levelsPerStep"] = half(rewards["cards"]["levelsPerStep"])
    for tier in rewards["seals"]["tiers"]:
        tier["above"] = half(tier["above"])
    for prize in rewards["prizes"]:
        if isinstance(prize.get("level"), int):
            prize["level"] = half(prize["level"])
    changed["rewards.json"] = rewards

    print(f"{len(texts)} texts rewritten")
    for old, new in texts.items():
        print(" -", old[:70], "->", new[:70])
    if not write:
        return
    for name, data in changed.items():
        raw = (CONTENT / name).read_text()
        (CONTENT / name).write_text(reindent(raw, data))
    # Translations are keyed by the English text: move each key, and the numbers in its value.
    swaps = [("200", "100"), ("10", "5")]
    for path in sorted(I18N.glob("*.json")):
        if path.name in ("languages.json", "fields.json"):
            continue
        doc = json.loads(path.read_text())
        table = doc["strings"]
        for old, new in texts.items():
            if old in table:
                value = table.pop(old)
                if "level 10" in old.lower():
                    value = re.sub(r"(?<!\d)10(?!\d)", "5", value)
                else:
                    value = re.sub(r"(?<!\d)200(?!\d)", "100", value)
                table[new] = value
        path.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n")

def reindent(raw, data):
    """The file's own layout is kept where its values are only numbers changed: each changed number is
    written back in place, the rest of the text untouched."""
    return replace_values(raw, json.loads(raw), data)

def replace_values(raw, old, new):
    # Walk both trees in step, rewriting each changed scalar at its place in the text.
    pieces = []
    cursor = 0
    tokens = list(scalar_spans(raw))
    flat_old = list(flatten(old))
    flat_new = list(flatten(new))
    assert len(tokens) == len(flat_old) == len(flat_new), (len(tokens), len(flat_old), len(flat_new))
    for (start, end), a, b in zip(tokens, flat_old, flat_new):
        if a != b:
            pieces.append(raw[cursor:start])
            pieces.append(json.dumps(b, ensure_ascii=False))
            cursor = end
    pieces.append(raw[cursor:])
    return "".join(pieces)

def flatten(node):
    """Scalars in document order: object keys are skipped, values only."""
    if isinstance(node, dict):
        for v in node.values():
            yield from flatten(v)
    elif isinstance(node, list):
        for v in node:
            yield from flatten(v)
    else:
        yield node

def scalar_spans(raw):
    """(start, end) of every scalar value in the JSON text (not keys), in order."""
    i, n = 0, len(raw)
    stack = []  # 'o' or 'a'
    expect_key = False
    while i < n:
        c = raw[i]
        if c in " \t\r\n,:":
            if c == ",":
                expect_key = bool(stack) and stack[-1] == "o"
            i += 1
            continue
        if c == "{":
            stack.append("o"); expect_key = True; i += 1; continue
        if c == "[":
            stack.append("a"); expect_key = False; i += 1; continue
        if c in "}]":
            stack.pop(); expect_key = False; i += 1; continue
        start = i
        if c == '"':
            i += 1
            while raw[i] != '"':
                i += 2 if raw[i] == "\\" else 1
            i += 1
        else:
            while i < n and raw[i] not in ",]} \t\r\n":
                i += 1
        if expect_key:
            expect_key = False
            continue
        yield (start, i)

if __name__ == "__main__":
    main(write="--check" not in sys.argv)
