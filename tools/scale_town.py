#!/usr/bin/env python3
"""Scale a walled town, and its land, in one scripted pass (the cartoon world's scale,
docs/ai-sprite-test/cartoon-hero/2_world_scale_plan.md, step 3).

    python3 tools/scale_town.py meadowbrook 1.3 --area 3300 [--dry-run] [--python /tmp/wlvenv/bin/python]

What it moves, in content/maps.json, all out from the land's middle by `factor`:
- the town's walled square (`town.size`) and its streets' ends (`town.streets`); a street's width, the
  plaza's radius and the gate are left as they are (3 cells, as before);
- every building, decoration and local (`buildings`, `decor`, `locals`), by its spot;
- the terraces (`town.terraces`) by their middles, their size kept (it's the drawn wall's);
- every NPC with the building it stands by (within `NEAR` cells): by that building's own move, so it
  still stands at its door; the rest by their spot.
In content/world.json it grows the land's `design` by `--area` cells (its `area`, and its lobes by the
same linear factor), then reruns tools/world_layout.py for the boxes and crossings and keeps only what
that changes: each land's maps.json `width`/`height` (its whole-file reformat dropped) and world.json.
A crossing the painter drops for a land this pass doesn't touch (a cave's mouth by a hamlet: the
painter finds no room once the hamlets stand by it) is put back as it was; `--check` holds it after.

It prints every move, so the change can be read before it's kept (`--dry-run` writes nothing).
"""
import argparse
import json
import math
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAPS = ROOT / "content/maps.json"
WORLD = ROOT / "content/world.json"
NEAR = 3  # an NPC this close to a building (cells, either way) moves with it


def scaled(v, f):
    """Rounded half away from zero, so the town stays symmetric about its middle."""
    s = v * f
    return int(math.floor(abs(s) + 0.5)) * (1 if s >= 0 else -1)


def span(text, start):
    """The end of the JSON value starting at `start` (a [ or {), by bracket matching outside strings."""
    depth, i, in_str = 0, start, False
    while i < len(text):
        c = text[i]
        if in_str:
            if c == "\\":
                i += 1
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c in "[{":
            depth += 1
        elif c in "]}":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise ValueError("unbalanced JSON")


def map_block(text, land):
    """(start, end) of the land's object in maps.json's `maps`."""
    at = text.index(f'"id": "{land}"')
    start = text.rindex("{", 0, at)
    return start, span(text, start)


def replace_key(block, key, value, indent):
    """`block` with `key`'s value (its first occurrence at this indent) replaced by `value`, in the file's
    own style: indent=2, nested by the key's own indent."""
    m = re.search(r'\n' + " " * indent + re.escape(json.dumps(key)) + r": ", block)
    if not m:
        raise KeyError(key)
    start = m.end()
    end = span(block, start)
    body = json.dumps(value, indent=2, ensure_ascii=False).replace("\n", "\n" + " " * indent)
    return block[:start] + body + block[end:]


def scale_land(data, f, log):
    town = data["town"]
    moves = {}
    new_buildings = []
    for b in data.get("buildings", []):
        nb = dict(b)
        nb["x"], nb["y"] = scaled(b["x"], f), scaled(b["y"], f)
        moves[id(b)] = (nb["x"] - b["x"], nb["y"] - b["y"])
        new_buildings.append(nb)
        log.append(f"building {b['art']:22} ({b['x']:4},{b['y']:4}) -> ({nb['x']:4},{nb['y']:4})")
    new_npcs = []
    for n in data.get("npcs", []):
        nn = dict(n)
        near = [b for b in data.get("buildings", []) if abs(b["x"] - n["x"]) <= NEAR and abs(b["y"] - n["y"]) <= NEAR]
        if near:
            b = min(near, key=lambda b: (b["x"] - n["x"]) ** 2 + (b["y"] - n["y"]) ** 2)
            dx, dy = moves[id(b)]
            nn["x"], nn["y"] = n["x"] + dx, n["y"] + dy
            how = f"with {b['art']}"
        else:
            nn["x"], nn["y"] = scaled(n["x"], f), scaled(n["y"], f)
            how = "scaled"
        new_npcs.append(nn)
        log.append(f"npc      {n['id']:22} ({n['x']:4},{n['y']:4}) -> ({nn['x']:4},{nn['y']:4}) {how}")
    new_decor = []
    for d in data.get("decor", []):
        nd = dict(d)
        nd["x"], nd["y"] = scaled(d["x"], f), scaled(d["y"], f)
        new_decor.append(nd)
        log.append(f"decor    {d['art']:22} ({d['x']:4},{d['y']:4}) -> ({nd['x']:4},{nd['y']:4})")
    new_locals = []
    for l in data.get("locals", []):
        nl = dict(l)
        nl["x"], nl["y"] = scaled(l["x"], f), scaled(l["y"], f)
        new_locals.append(nl)
        log.append(f"local    {l['name']:22} ({l['x']:4},{l['y']:4}) -> ({nl['x']:4},{nl['y']:4})")
    new_town = dict(town)
    new_town["size"] = [scaled(v, f) for v in town["size"]]
    log.append(f"town size {town['size']} -> {new_town['size']}")
    new_town["streets"] = [[scaled(v, f) for v in s] for s in town.get("streets", [])]
    for a, b in zip(town.get("streets", []), new_town["streets"]):
        log.append(f"street   {a} -> {b}")
    terraces = []
    for t in town.get("terraces", []):
        nt = dict(t)
        cx, cy = t["x"] + t["width"] / 2, t["y"] + t["height"] / 2
        nt["x"] = scaled(cx, f) - t["width"] // 2
        nt["y"] = scaled(cy, f) - t["height"] // 2
        terraces.append(nt)
        log.append(f"terrace  ({t['x']},{t['y']}) {t['width']}x{t['height']} -> ({nt['x']},{nt['y']})")
    if terraces:
        new_town["terraces"] = terraces
    return {"buildings": new_buildings, "npcs": new_npcs, "decor": new_decor, "locals": new_locals, "town": new_town}


def boxes(maps_data):
    return {m["id"]: (m["width"], m["height"]) for m in maps_data["maps"]}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("land")
    ap.add_argument("factor", type=float)
    ap.add_argument("--area", type=int, default=0, help="cells to add to the land's world.json design area")
    ap.add_argument("--lobes", help="the land's lobes after, as JSON (default: its own, grown with --area)")
    ap.add_argument("--at", help="the land's middle after, as JSON [x, y] (default: where it is)")
    ap.add_argument("--nudge", action="append", help="move a neighbour's middle aside, land:dx,dy (repeatable)")
    ap.add_argument("--no-repaint", action="store_true", help="only maps.json's town: world.json and the boxes as they are")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--python", default=sys.executable, help="a Python with numpy and scipy, for world_layout.py")
    args = ap.parse_args()

    text = MAPS.read_text()
    data = json.loads(text)
    land = next(m for m in data["maps"] if m["id"] == args.land)
    log = []
    new = scale_land(land, args.factor, log)
    start, end = map_block(text, args.land)
    block = text[start:end]
    for key in ("locals", "buildings", "decor", "npcs", "town"):
        if key in land:
            block = replace_key(block, key, new[key], 6)
    maps_text = text[:start] + block + text[end:]
    json.loads(maps_text)  # still JSON

    world_text = WORLD.read_text()
    world = json.loads(world_text)
    spec = world["design"][args.land]
    new_spec = dict(spec)
    if args.area:
        grow = math.sqrt((spec["area"] + args.area) / spec["area"])
        new_spec["area"] = spec["area"] + args.area
        new_spec["lobes"] = [[l[0], l[1], round(l[2] * grow), round(l[3] * grow), *l[4:]] for l in spec["lobes"]]
    if args.at:
        new_spec["at"] = json.loads(args.at)
    if args.lobes:
        new_spec["lobes"] = json.loads(args.lobes)
    log.append(f"design   {json.dumps(spec)} -> {json.dumps(new_spec)}")
    line = f'    {json.dumps(args.land)}: {json.dumps(spec)}'
    if line not in world_text:
        sys.exit(f"world.json: design line for {args.land} not as world_layout.py writes it")
    world_text = world_text.replace(line, f'    {json.dumps(args.land)}: {json.dumps(new_spec)}')
    # Neighbours moved aside for the town's new rows (`--nudge land:dx,dy`), their shapes and areas kept.
    for nudge in args.nudge or []:
        other, delta = nudge.split(":")
        dx, dy = (int(v) for v in delta.split(","))
        o = world["design"][other]
        moved = dict(o, at=[o["at"][0] + dx, o["at"][1] + dy])
        old = f'    {json.dumps(other)}: {json.dumps(o)}'
        if old not in world_text:
            sys.exit(f"world.json: design line for {other} not as world_layout.py writes it")
        world_text = world_text.replace(old, f'    {json.dumps(other)}: {json.dumps(moved)}')
        log.append(f"nudge    {other} at {o['at']} -> {moved['at']}")

    print("\n".join(log))
    if args.dry_run:
        return
    if args.no_repaint:
        MAPS.write_text(maps_text)
        return
    before_boxes = boxes(data)
    before_world = world
    MAPS.write_text(maps_text)
    WORLD.write_text(world_text)
    run = subprocess.run([args.python, str(ROOT / "tools/world_layout.py")], capture_output=True, text=True)
    print(run.stdout + run.stderr)
    painted = json.loads(MAPS.read_text())
    # Keep the file's own formatting: only each land's box from the painter.
    after_boxes = boxes(painted)
    for land_id, (w, h) in after_boxes.items():
        if (w, h) == before_boxes.get(land_id):
            continue
        print(f"box      {land_id}: {before_boxes.get(land_id)} -> {(w, h)}")
        s, e = map_block(maps_text, land_id)
        b = maps_text[s:e]
        b = re.sub(r'(\n      "width": )\d+', rf"\g<1>{w}", b, count=1)
        b = re.sub(r'(\n      "height": )\d+', rf"\g<1>{h}", b, count=1)
        maps_text = maps_text[:s] + b + maps_text[e:]
    MAPS.write_text(maps_text)
    # Put back a crossing the painter couldn't place again for a land that isn't this one.
    world_text = WORLD.read_text()
    painted_world = json.loads(world_text)
    for land_id, roads in before_world["roads"].items():
        for to, road in roads.items():
            if to in painted_world["roads"].get(land_id, {}) or args.land in (land_id, to):
                continue
            entry = f'      {json.dumps(to)}: {json.dumps(road, separators=(", ", ": "))}'
            m = re.search(r'\n    ' + re.escape(json.dumps(land_id)) + r': \{\n', world_text)
            if not m:
                sys.exit(f"world.json: no roads block for {land_id}")
            close = world_text.index("\n    }", m.end())
            world_text = world_text[:close] + ",\n" + entry + world_text[close:]
            print(f"kept     {land_id} -> {to} crossing {road} (painter found no room)")
    json.loads(world_text)
    WORLD.write_text(world_text)


if __name__ == "__main__":
    main()
