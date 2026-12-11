import UIKit

/// A piece of scenery a land sets down (`LandPlanner`): what, on which cell, nudged off the grid
/// how far, how big, and how it sways, all settled before anything's drawn.
struct Placement {
    /// Its art id; a land's own cartoon twin's once drawn (`ArtLibrary.cartoonTwin`).
    var art: String
    let cell: GridPoint
    /// How far it's nudged off the middle of its cell, so groves look planted by nature.
    var nudge: CGVector?
    var scale: CGFloat = 1
    var sway: Sway?
    /// A prop from a land's theme (`MapDef.PropPlacement`): it may bob, cast a shadow and glow.
    var prop: MapDef.PropPlacement?
    /// Its glow, if its prop glows: how bright, and how long a pulse takes.
    var glow: (alpha: CGFloat, duration: TimeInterval)?
    /// A land next door's prop on this side of the line (`Seam`): graded with that land's palette.
    var land: MapDef?

    struct Sway {
        let duration: TimeInterval
        let lean: CGFloat
        /// The angle it starts at.
        let start: CGFloat
    }
}

/// Everything a land sets down on its ground, on which cells, decided before any of it is drawn,
/// so where you can walk is settled first (docs/continuous-world.md, step 1b).
struct LandPlan {
    /// Lily pads: the pond cell each floats on, and how far it's drifted off its middle.
    var lilyPads: [(cell: GridPoint, drift: CGVector)] = []
    /// What floats on its lakes, rivers and ponds besides: petals, a blossom, a leaf (`tools/float_art.py`),
    /// the water cell each is on, how far off its middle, and its art (`LandStage.placeFloaters`).
    var floaters: [(cell: GridPoint, drift: CGVector, art: String)] = []
    var reeds: [Placement] = []
    /// Waterfalls where the rivers spring (`planWaterfalls`), played frame by frame (`LandStage.placeWaterfalls`).
    var waterfalls: [Placement] = []
    /// Waterfalls over terraces' faces (`planCliffFalls`): where each lands at the face's foot and
    /// leaves its lip, in cells (`LandStage.placeCliffFalls`).
    var cliffFalls: [(foot: CGPoint, lip: CGPoint)] = []
    /// A town's houses, street lamps and benches, and the land's own buildings.
    var lots: [Placement] = []
    var streetDecor: [Placement] = []
    var buildings: [Placement] = []
    var decor: [Placement] = []
    var npcs: [(npc: NPCDef, cell: GridPoint)] = []
    /// The people who live here, for the crowd to bring to life, and their things round home.
    var locals: [Crowd.Local] = []
    var localProps: [Placement] = []
    /// The middle of each fairy ring.
    var fairyRings: [GridPoint] = []
    var outcrops: [Placement] = []
    var props: [Placement] = []
    /// How many of each of the theme's props were set down, in its order (`MapDef.Theme.props`): a
    /// test holds them to what's asked (`LandPlanTests`).
    var propCounts: [Int] = []
    var seamProps: [Placement] = []
    var signposts: [(exit: MapDef.Exit, cell: GridPoint)] = []
    /// What lines stretches of its roads (`LandPlanner.planRoadsides`). A row's props are among
    /// `props`.
    var roadsides: [RoadsideLine] = []
}

/// A stretch of a land's road lined (`LandPlanner.planRoadsides`): a picket fence, a low wall, or a
/// row of its props, on the cells beside the road.
struct RoadsideLine {
    enum Kind: String { case fence, wall, row }
    let kind: Kind
    /// The cells beside the road it stands on, one after another along it.
    let cells: [GridPoint]
}

/// Decides where a land's scenery goes, taking the cells it stands on (`WorldMap.occupy`), in the
/// order `WorldScene.build` always set it down and with the same random draws, so a land looks as it
/// did. Nothing's drawn here: `WorldScene` draws the plan.
final class LandPlanner {
    private let def: MapDef
    private let map: WorldMap
    private let art: ArtLibrary
    /// The land's own stream for where its props go and how each is nudged and sways ("/props").
    private var rng: SeededRandom
    private(set) var plan = LandPlan()

    init(def: MapDef, map: WorldMap, art: ArtLibrary) {
        self.def = def
        self.map = map
        self.art = art
        rng = SeededRandom(text: def.id + "/props")
    }

    /// The plan's first part, up to the people who live here (`plan.locals`, for the crowd, which
    /// `WorldScene.build` makes before the rest). `pause`: called every so often, for a land built
    /// in the background to give the frame back (`WorldScene.breathe`).
    func planUpToLocals(pause: () async -> Void) async {
        planLilyPads()
        occupyBridgeBanks()
        planReeds()
        await pause()
        occupyFence()
        planBuildings()
        planDecor()
        planNPCs()
        await pause()
        planLocals()
    }

    /// The rest: what lines its roads, fairy rings, outcrops, the theme's props and the lands next
    /// door's, and signposts.
    func planTheRest(pause: () async -> Void) async {
        planPlaces()
        planRoadsides()
        await pause()
        planFairyRings()
        planOutcrops()
        planCliffFeet()
        await pause()
        await planProps(pause: pause)
        await planSeamProps(pause: pause)
        planSignposts()
        clearGateGround()
    }

    /// Takes away what the plan set down on the bare ground round the town's gates (`WorldMap.keptBareByGate`),
    /// after the rest is planned, so nothing else moves (`WorldMap.gateRuleDeferred`).
    private func clearGateGround() {
        defer {
            map.gateRuleDeferred = false
            let moving = !map.movedTo.isEmpty
            map.commitLotMoves()
            // `planBuildings` drew the lots before they moved: draw them where they stand now (0.9.349 drew
            // Prismhaven's red house on its old plot, across the main gate, its cells already moved).
            if moving {
                plan.lots = map.lots.map { scenery($0.art, at: $0.anchor, scale: CGFloat(BuildingScale.factor($0.art, in: def.id))) }
            }
        }
        let movedTo = map.movedTo, movedDoors = map.movedDoors
        func keep(_ list: inout [Placement]) {
            list.removeAll { item in
                // On a moved lot's new plot the building keeps the cell.
                guard map.keptBareByGate(item.cell) || movedTo.contains(item.cell) || movedDoors.contains(item.cell) else { return false }
                map.release(item.cell)
                return true
            }
        }
        keep(&plan.reeds); keep(&plan.streetDecor); keep(&plan.decor); keep(&plan.localProps)
        keep(&plan.outcrops); keep(&plan.props); keep(&plan.seamProps)
        plan.roadsides = plan.roadsides.compactMap { line in
            let gone = { (cell: GridPoint) in self.map.keptBareByGate(cell) || movedTo.contains(cell) || movedDoors.contains(cell) }
            let cells = line.cells.filter { !gone($0) }
            for cell in line.cells where gone(cell) { map.release(cell) }
            return cells.isEmpty ? nil : RoadsideLine(kind: line.kind, cells: cells)
        }
    }

    /// A piece of scenery on `cell`, nudged and swaying as asked: the draws from the stream, in the
    /// order `WorldScene.addScenery` always made them.
    private func scenery(_ art: String, at cell: GridPoint, sway: Bool = false, nudge: Bool = false, scale: CGFloat = 1) -> Placement {
        var placement = Placement(art: art, cell: cell, scale: scale)
        if nudge {
            let dx = CGFloat.random(in: -7...7, using: &rng)
            let dy = CGFloat.random(in: -5...5, using: &rng)
            placement.nudge = CGVector(dx: dx, dy: dy)
        }
        if sway {
            let duration = TimeInterval.random(in: 1.8...2.8, using: &rng)
            let lean = CGFloat.random(in: 0.018...0.03, using: &rng)
            let start = CGFloat.random(in: -lean...lean, using: &rng)
            placement.sway = Placement.Sway(duration: duration, lean: lean, start: start)
        }
        return placement
    }

    private func planLilyPads() {
        // Frozen ponds and chocolate ones don't grow lily pads.
        let water = def.theme.water ?? ""
        guard !water.contains("ice"), def.theme.frozen != true, !water.contains("chocolate") else { return }
        var padRNG = SeededRandom(text: def.id + "/lilies")
        for pond in map.ponds {
            // A few on a pond, more on a lake.
            for _ in 0..<min(max(4, pond.count / 60), max(1, pond.count / 8)) {
                guard let cell = pond.randomElement(using: &padRNG), !map.bridgeCells.contains(cell) else { continue }
                let dx = CGFloat.random(in: -6...6, using: &padRNG)
                let dy = CGFloat.random(in: -6...6, using: &padRNG)
                plan.lilyPads.append((cell: cell, drift: CGVector(dx: dx, dy: dy)))
            }
        }
        planFloaters()
    }

    /// Petals, blossoms and leaves floating on the lakes, ponds and rivers (the user, 2026-11-25: "Our
    /// lakes, rivers and ponds should also have the floating petals"): one to about every ten cells of
    /// a pond or lake, every fourteen of a river, never on a bridge or a lily pad's cell. Their own
    /// random numbers, so nothing else in the land moves.
    private func planFloaters() {
        var rng = SeededRandom(text: def.id + "/floaters")
        let pads = Set(plan.lilyPads.map(\.cell))
        let kinds: [(art: String, weight: Double)] = [("float_petals", 0.35), ("float_petals_white", 0.2), ("float_blossom", 0.2), ("float_leaf", 0.25)]
        func pick() -> String {
            var roll = Double.random(in: 0..<1, using: &rng)
            for kind in kinds {
                roll -= kind.weight
                if roll < 0 { return kind.art }
            }
            return kinds[0].art
        }
        let river = map.river.sorted(by: WorldMap.inOrder)
        for (waters, per) in map.ponds.map({ ($0, 10) }) + [(river, 14)] where !waters.isEmpty {
            for _ in 0..<max(1, waters.count / per) {
                guard let cell = waters.randomElement(using: &rng), !map.bridgeCells.contains(cell), !pads.contains(cell) else { continue }
                let drift = CGVector(dx: CGFloat.random(in: -9...9, using: &rng), dy: CGFloat.random(in: -5...5, using: &rng))
                plan.floaters.append((cell: cell, drift: drift, art: pick()))
            }
        }
    }

    /// Nothing grows right beside a bridge's deck either, on the bank its planks and rails reach
    /// over, where a fern or a tree would stand on the bridge.
    private func occupyBridgeBanks() {
        for bridge in map.bridges {
            for cell in bridge.cells {
                for dc in -1...1 {
                    for dr in -1...1 { map.occupy(GridPoint(col: cell.col + dc, row: cell.row + dr), blocking: false) }
                }
            }
        }
    }

    /// The lakes' and the river's shores dressed where the water isn't frozen or chocolate: reeds, tufts
    /// of long grass and a few mossy stones on the bank, drawn out to the water's edge so they overlap
    /// it (the user, 2026-11-16: "grass sprites on the sides, to make it look more natural [...] also
    /// little details like rocks"; `tools/scenery_art.py` draws `shore_grass` and `shore_stones`).
    private func planReeds() {
        planWaterfalls()
        planCliffFalls()
        let water = def.theme.water ?? ""
        // Reeds and the shallows' rocks stand in frozen water too (the snow and ice article's rocks do).
        guard !water.contains("ice"), !water.contains("chocolate"), !map.lakes.isEmpty || !map.river.isEmpty else { return }
        var reedRNG = SeededRandom(text: def.id + "/reeds")
        var seen: Set<GridPoint> = []
        for shore in map.lakes.map({ $0.water }) + [map.river] {
            for cell in shore.sorted(by: WorldMap.inOrder) {
                for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    let land = GridPoint(col: cell.col + dc, row: cell.row + dr)
                    guard map.contains(land), map.ground[land.row][land.col] != .water, seen.insert(land).inserted else { continue }
                    guard Double.random(in: 0..<1, using: &reedRNG) < 0.55, map.isFreeForScenery(land, blocking: false) else { continue }
                    map.occupy(land, blocking: false)
                    let pick = Double.random(in: 0..<1, using: &reedRNG)
                    let art = pick < 0.35 ? "reeds" : pick < 0.82 ? "shore_grass" : "shore_stones"
                    // Its own size: every art pixel the size of its neighbours' (the user, 2026-11-26, "stop the random
                    // scaling"). The size once drawn here is still drawn, so the plan's other draws stay as they were.
                    _ = CGFloat.random(in: 0.75...1, using: &reedRNG)
                    let scale: CGFloat = 1
                    // Nudged as before (the plan's own random numbers drawn as they were, so nothing else
                    // in the land moves), then set toward the water.
                    var placement = scenery(art, at: land, nudge: true, scale: scale)
                    // A third of a cell toward the water it borders, give or take, so it stands at the edge.
                    let reach = WorldMap.tileSize * CGFloat.random(in: 0.26...0.4, using: &reedRNG)
                    let toward = WorldMap.project(CGPoint(x: CGFloat(-dc) * reach, y: CGFloat(-dr) * reach))
                    placement.nudge = CGVector(dx: toward.x + CGFloat.random(in: -5...5, using: &reedRNG), dy: toward.y)
                    plan.reeds.append(placement)
                }
            }
        }
        // Mossy rocks standing in the shallows (the user, 2026-11-16: "We should also have some rocks"),
        // a few to a lake, in the water just off its shore; not where a lily pad is, nor within two cells
        // of a bridge or jetty: one stood in front of a jetty's post and hid it (the user, 2026-11-18).
        let pads = Set(plan.lilyPads.map(\.cell))
        let bridges = map.bridgeCells
        func nearBridge(_ cell: GridPoint) -> Bool {
            for dc in -2...2 {
                for dr in -2...2 where bridges.contains(GridPoint(col: cell.col + dc, row: cell.row + dr)) { return true }
            }
            return false
        }
        var rockRNG = SeededRandom(text: def.id + "/water-rocks")
        for shore in map.lakes.map({ $0.water }) + [map.river] {
            for cell in shore.sorted(by: WorldMap.inOrder) where !nearBridge(cell) && !pads.contains(cell) {
                let banks = [(1, 0), (-1, 0), (0, 1), (0, -1)].filter { offset in
                    let land = GridPoint(col: cell.col + offset.0, row: cell.row + offset.1)
                    return map.contains(land) && map.ground[land.row][land.col] != .water
                }
                guard let bank = banks.first, Double.random(in: 0..<1, using: &rockRNG) < 0.07 else { continue }
                // Of a few shapes (the user, 2026-11-25: "I also like the rocks in different shapes").
                let shape = ["water_rock", "water_rock_2", "water_rock_3", "water_rock_4"][Int.random(in: 0..<4, using: &rockRNG)]
                // Its own size: every art pixel the size of its neighbours' (the user, 2026-11-26, "stop the random
                // scaling"). The size once drawn here is still drawn, so the plan's other draws stay as they were.
                _ = CGFloat.random(in: 0.85...1.25, using: &rockRNG)
                var placement = Placement(art: shape, cell: cell)
                // Toward the shore it's off, a little, so it stands in the shallows.
                let reach = WorldMap.tileSize * 0.18
                let toward = WorldMap.project(CGPoint(x: CGFloat(bank.0) * reach, y: CGFloat(bank.1) * reach))
                placement.nudge = CGVector(dx: toward.x + CGFloat.random(in: -6...6, using: &rockRNG), dy: toward.y)
                plan.reeds.append(placement)
            }
        }
    }

    /// A waterfall where each river springs in this land (the user, 2026-11-16: "We should also have some
    /// waterfalls in the map"), not where its water is frozen or chocolate: a rocky ledge half a cell
    /// back the way the river comes from, so it pours into the river's head (`tools/waterfall_art.py`).
    /// Nothing else grows on the cells round it.
    private func planWaterfalls() {
        let water = def.theme.water ?? ""
        guard let region = map.region, !water.contains("ice"), def.theme.frozen != true, !water.contains("chocolate") else { return }
        for line in region.rivers where line.count > 8 {
            // Its first cell that's laid as river: the spring's own may be narrower than a cell.
            guard let first = line.prefix(4).firstIndex(where: { point in
                let cell = GridPoint(col: Int(point.x.rounded(.down)), row: Int(point.y.rounded(.down)))
                return map.contains(cell) && map.owns(cell) && map.river.contains(cell)
            }) else { continue }
            let spring = line[first], ahead = line[first + 4]
            let cell = GridPoint(col: Int(spring.x.rounded(.down)), row: Int(spring.y.rounded(.down)))
            let back = CGVector(dx: spring.x - ahead.x, dy: spring.y - ahead.y)
            let length = max(0.001, (back.dx * back.dx + back.dy * back.dy).squareRoot())
            // Only where a narrow river rises out of the land on its own: with open water round
            // it (a lake's end) the ledge stood out in the water, a rock with a trickle down it,
            // and by a road or a bridge it made no sense beside them (the user, 2026-11-17).
            let behind = GridPoint(col: Int((spring.x + back.dx / length * 2).rounded(.down)), row: Int((spring.y + back.dy / length * 2).rounded(.down)))
            guard map.contains(behind), map.ground[behind.row][behind.col] != .water else { continue }
            var wet = 0, byRoad = false
            for dr in -5...5 {
                for dc in -5...5 {
                    let near = GridPoint(col: cell.col + dc, row: cell.row + dr)
                    guard map.contains(near) else { continue }
                    if map.ground[near.row][near.col] == .path || map.bridgeCells.contains(near) { byRoad = true }
                    if abs(dc) <= 3, abs(dr) <= 3, map.ground[near.row][near.col] == .water { wet += 1 }
                }
            }
            guard !byRoad, wet <= 14 else { continue }
            let reach = WorldMap.tileSize * 0.5 / length
            let toward = WorldMap.project(CGPoint(x: back.dx * reach, y: back.dy * reach))
            var placement = Placement(art: "waterfall", cell: cell, scale: 1.15)
            placement.nudge = CGVector(dx: toward.x, dy: toward.y)
            plan.waterfalls.append(placement)
            for dc in -1...1 {
                for dr in -1...1 { map.occupy(GridPoint(col: cell.col + dc, row: cell.row + dr), blocking: false) }
            }
        }
    }

    /// Waterfalls over the terraces' faces (the user, 2026-11-17: "Also add the waterfalls over the
    /// cliffs"): up to two a range, each where a face turns straight toward you and drops a step,
    /// a stream running to its lip on the level above and a pool at its foot, the pool's cell not
    /// walked through and nothing set down by its lip. Draws of its own, so the rest of the land is
    /// as it was.
    private func planCliffFalls() {
        let water = def.theme.water ?? ""
        // Nor in the dry lands, off a mesa of sand or desert rock.
        guard !water.contains("ice"), def.theme.frozen != true, !water.contains("chocolate"),
              def.theme.ground != "tile_desert", def.theme.ground != "tile_sand" else { return }
        for hill in map.hills where hill.terrace != nil {
            var draw = SeededRandom(text: def.id + "/cliff falls \(hill.origin.col) \(hill.origin.row)")
            let cells = hill.cells.sorted { ($0.row, $0.col) < ($1.row, $1.col) }.shuffled(using: &draw)
            func height(_ x: Double, _ y: Double) -> Double { Double(hill.height(atCells: x, y)) }
            // How fast it climbs up the screen (along the map's diagonal), in points a cell.
            let step = 0.05 / 2.0.squareRoot()
            func climb(_ x: Double, _ y: Double) -> Double { (height(x + step, y + step) - height(x - step, y - step)) / 0.1 }
            var falls: [(foot: CGPoint, lip: CGPoint)] = []
            for cell in cells where falls.count < 2 {
                let x = Double(cell.col) + 0.5, y = Double(cell.row) + 0.5, e = 0.125
                let gx = (height(x + e, y) - height(x - e, y)) / (2 * e)
                let gy = (height(x, y + e) - height(x, y - e)) / (2 * e)
                // A face turned toward you: climbing fast up the screen, near enough straight.
                guard gx > 0, gy > 0, gx + gy > 2 * WorldMap.faceSlope, abs(gx - gy) < 0.4 * (gx + gy) else { continue }
                // Down to its foot and up to its lip, where the ground levels off.
                var foot = (x: x, y: y), lip = (x: x, y: y)
                var footFound = false, lipFound = false
                for _ in 0..<40 where !footFound {
                    foot = (foot.x - step, foot.y - step)
                    footFound = climb(foot.x, foot.y) < 12
                }
                for _ in 0..<40 where !lipFound {
                    lip = (lip.x + step, lip.y + step)
                    lipFound = climb(lip.x, lip.y) < 12
                }
                let drop = height(lip.x, lip.y) - height(foot.x, foot.y)
                guard footFound, lipFound, drop > 20, drop < 48 else { continue }
                // The pool a little out in front of the foot; its cell open ground, kept for it.
                let pool = GridPoint(col: Int((foot.x - 0.2).rounded(.down)), row: Int((foot.y - 0.2).rounded(.down)))
                let top = GridPoint(col: Int((lip.x + 0.3).rounded(.down)), row: Int((lip.y + 0.3).rounded(.down)))
                // Not on a mountain's stairs (`WorldMap.carveStairs`) or beside them.
                let nearStairs = (-2...2).contains { dr in (-2...2).contains { dc in map.trailCells.contains(GridPoint(col: pool.col + dc, row: pool.row + dr)) } }
                guard !nearStairs, map.contains(pool), map.isWalkable(pool), map.ground[pool.row][pool.col] == .ground,
                      falls.allSatisfy({ abs(Double($0.foot.x) - foot.x) + abs(Double($0.foot.y) - foot.y) > 6 }) else { continue }
                map.occupy(pool, blocking: true)
                // The pond is wider than a cell, across the screen (along x - y), and its spring sits a
                // cell back on the level above: nothing set down on them (`LandStage.placeCliffFalls`).
                let beside = [GridPoint(col: pool.col + 1, row: pool.row - 1), GridPoint(col: pool.col - 1, row: pool.row + 1)]
                let spring = GridPoint(col: Int((lip.x + 1.1).rounded(.down)), row: Int((lip.y + 1.1).rounded(.down)))
                for cell in [top, spring] + beside where map.contains(cell) && map.isFreeForScenery(cell) {
                    map.occupy(cell, blocking: false)
                }
                falls.append((foot: CGPoint(x: foot.x, y: foot.y), lip: CGPoint(x: lip.x, y: lip.y)))
            }
            plan.cliffFalls += falls
        }
    }

    private func occupyFence() {
        let opened = TownFence.openedEnds(map: map)
        for cell in map.fenceCells where !opened.contains(cell) { map.occupy(cell, blocking: true) }
        for cell in TownFence.pillarCells(map: map) where map.contains(cell) { map.occupy(cell, blocking: true) }
    }

    /// Houses take a 3×2 footprint above their anchor tile; the map's own buildings are already set
    /// down clear of the roads (`WorldMap.placeOwnBuildings`).
    private func planBuildings() {
        plan.lots = map.lots.map { scenery($0.art, at: $0.anchor, scale: CGFloat(BuildingScale.factor($0.art, in: def.id))) }
        plan.streetDecor = map.streetDecor.map { scenery($0.art, at: $0.cell) }
        plan.buildings = map.buildings.map { scenery($0.art, at: $0.anchor, scale: CGFloat(BuildingScale.factor($0.art, in: def.id))) }
    }

    /// Hand-placed decorations (fountains, blossom trees) from the map's `decor` list.
    private func planDecor() {
        for decor in def.decor ?? [] {
            let anchor = map.spot(x: decor.x, y: decor.y, summit: decor.summit)
            let sprite = art.sprite(decor.art)
            let blocking = decor.blocking ?? true
            let footprint = max(1, Int(sprite.size.width / WorldMap.tileSize * 0.75))
            if let size = decor.size, size.count == 2, size[0] > 0, size[1] > 0 {
                // A landmark: its whole footprint, anchor first, east and north of it.
                var cells: [GridPoint] = []
                for dr in 0..<size[1] {
                    for dc in 0..<size[0] {
                        let cell = GridPoint(col: anchor.col + dc, row: anchor.row + dr)
                        map.occupy(cell, blocking: blocking)
                        cells.append(cell)
                    }
                }
                // Kept in sight: nothing in the way grows round it (`WorldMap.nearLandmark`).
                map.reserveLandmark(cells)
            } else {
                for dc in 0..<footprint {
                    map.occupy(GridPoint(col: anchor.col + dc - footprint / 2, row: anchor.row), blocking: blocking)
                }
            }
            plan.decor.append(scenery(decor.art, at: anchor, sway: decor.art.contains("tree") || decor.art.contains("flower")))
        }
    }

    private func planNPCs() {
        for npc in def.npcs ?? [] {
            let cell = map.spot(of: npc)
            map.occupy(cell, blocking: true)
            plan.npcs.append((npc: npc, cell: cell))
            planLair(of: npc, at: cell)
        }
    }

    /// A boss's lair (`NPCDef.lair`; playtesting 2026-10-23: bosses stood about on open ground): its
    /// pieces set down round it, turned so its way in (the pieces' south, y below 0) faces the way you
    /// come, up its trail (else from the land's middle, where the roads come from), a piece that would
    /// land on a road, water or the land next door, a cave's rock or a cliff left out. Round it its
    /// ring (`NPCDef.lairRing`; playtesting 2026-10-24: a lair was a few pieces and an empty space),
    /// a wall of trees, rocks or pillars open toward the way in; out from that opening, what lines the
    /// way in (`lairApproach`); a warning by its trail near where it starts (`lairSign`, a sign by
    /// the lair itself was missed); then a clearing inside where no tree grows, so it stands in a
    /// place of its own. Its own stream ("/lair/"), so the rest of the land's draws stay as they were.
    private func planLair(of npc: NPCDef, at cell: GridPoint) {
        guard let lair = npc.lair, !lair.isEmpty else { return }
        var random = SeededRandom(text: def.id + "/lair/" + npc.id)
        let trail = trailInto(cell)
        let toward = trail.map { (col: Double($0.last.col - cell.col), row: Double($0.last.row - cell.row)) }
            ?? (col: Double(map.center.col - cell.col), row: Double(map.center.row - cell.row))
        let length = max(0.001, hypot(toward.col, toward.row))
        let heading = (col: toward.col / length, row: toward.row / length)
        // Where the way in points after 0 to 3 quarter turns (y up is a row up).
        let ways: [(col: Double, row: Double)] = [(0, -1), (1, 0), (0, 1), (-1, 0)]
        func facing(_ turn: Int) -> Double { ways[turn].col * heading.col + ways[turn].row * heading.row }
        let turns = (0..<4).max { facing($0) < facing($1) } ?? 0
        func turned(_ x: Int, _ y: Int) -> (Int, Int) {
            var (dx, dy) = (x, y)
            for _ in 0..<turns { (dx, dy) = (-dy, dx) }
            return (dx, dy)
        }
        func ahead(_ step: Double, across: Double = 0) -> GridPoint {
            GridPoint(col: cell.col + Int((step * heading.col - across * heading.row).rounded()),
                      row: cell.row + Int((step * heading.row + across * heading.col).rounded()))
        }
        let radius = Double(max(3, npc.lairRing?.radius ?? 6))
        // The way in stays clear: straight on from the boss, and on toward where you come from.
        var taken: Set<GridPoint> = [cell]
        for step in 1...3 {
            let (dx, dy) = turned(0, -step)
            taken.insert(GridPoint(col: cell.col + dx, row: cell.row + dy))
        }
        for step in 1...Int(radius) + 1 { taken.insert(ahead(Double(step))) }
        func fits(_ at: GridPoint, blocking: Bool) -> Bool {
            !taken.contains(at) && map.owns(at) && map.isWalkable(at) && map.isFreeForLair(at, blocking: blocking)
        }
        // Each piece at its spot, else pulled in toward the boss (a summit's top or a cave's chamber
        // has less room than open ground); one that mayn't block where it fits (by a cave's passage)
        // stands there to be walked through.
        var chosen: [(art: String, cell: GridPoint, blocking: Bool, natural: Bool)] = []
        for piece in lair {
            let (dx, dy) = turned(piece.x, piece.y)
            let wantsToBlock = piece.blocking ?? true
            for scale in [1.0, 0.7, 0.45, 0.25] {
                let at = GridPoint(col: cell.col + Int((Double(dx) * scale).rounded()), row: cell.row + Int((Double(dy) * scale).rounded()))
                guard !taken.contains(at), map.owns(at), map.isWalkable(at) else { continue }
                let blocking = wantsToBlock && map.isFreeForLair(at, blocking: true)
                guard blocking || map.isFreeForLair(at, blocking: false) else { continue }
                chosen.append((art: piece.art, cell: at, blocking: blocking, natural: false))
                taken.insert(at)
                break
            }
        }
        // Its ring, every cell or so round it but the opening toward the way in (37° either side); in
        // front of the boss on screen (lower, its column and row less than its own) only the low
        // things, where a tree would stand over it.
        if let ring = npc.lairRing {
            let reach = Int(radius.rounded(.up)) + 1
            for dr in -reach...reach {
                for dc in -reach...reach {
                    let distance = hypot(Double(dc), Double(dr))
                    guard abs(distance - radius) < 0.5, (Double(dc) * heading.col + Double(dr) * heading.row) / distance < 0.8 else { continue }
                    let front = dc + dr < -1
                    let kinds = front || ring.tall.isEmpty ? ring.low : ring.tall
                    guard !kinds.isEmpty, Double.random(in: 0..<1, using: &random) < (front ? 0.85 : 0.75) else { continue }
                    let at = GridPoint(col: cell.col + dc, row: cell.row + dr)
                    let art = kinds[Int.random(in: 0..<kinds.count, using: &random)]
                    guard fits(at, blocking: true) else { continue }
                    chosen.append((art: art, cell: at, blocking: true, natural: true))
                    taken.insert(at)
                }
            }
        }
        // What lines the way in, in pairs either side of it every third cell out from the opening.
        if let approach = npc.lairApproach, !approach.isEmpty {
            let first = (npc.lairRing == nil ? 4.0 : radius + 2)
            for index in 0..<4 {
                let art = approach[index % approach.count]
                for side in [-1.0, 1.0] {
                    let spot = [2.0, 3.0].map { ahead(first + Double(index * 3), across: side * $0) }.first { fits($0, blocking: true) }
                    guard let at = spot else { continue }
                    chosen.append((art: art, cell: at, blocking: true, natural: false))
                    taken.insert(at)
                }
            }
        }
        // Never walled in: if what blocks would shut the boss in, nothing of the lair blocks.
        let walls = Set(chosen.filter { $0.blocking }.map { $0.cell })
        if !walls.isEmpty, !leavesRoom(around: cell, walls: walls) {
            chosen = chosen.map { (art: $0.art, cell: $0.cell, blocking: false, natural: $0.natural) }
        }
        for piece in chosen {
            map.occupy(piece.cell, blocking: piece.blocking)
            var placement = Placement(art: piece.art, cell: piece.cell)
            if piece.natural {
                // A ring of trees or rocks grown, not built: nudged off the grid and in its sizes.
                placement.nudge = CGVector(dx: CGFloat.random(in: -5...5, using: &random), dy: CGFloat.random(in: -3...3, using: &random))
                _ = CGFloat.random(in: 0.85...1.1, using: &random)   // its size, drawn as before; set down at its own
            }
            plan.localProps.append(placement)
        }
        if let sign = npc.lairSign, let trail { planLairSign(sign, along: trail) }
        // Inside the ring nothing grows, nor on the ground in front of the boss (lower on screen).
        let inside = npc.lairRing == nil ? 3.2 : radius - 0.5
        let reach = Int(inside.rounded(.up))
        for dr in -max(5, reach)...reach {
            for dc in -max(5, reach)...reach where hypot(Double(dc), Double(dr)) <= inside || (dc <= 1 && dr <= 1) {
                let at = GridPoint(col: cell.col + dc, row: cell.row + dr)
                if map.contains(at) { map.occupy(at, blocking: false) }
            }
        }
    }

    /// The trail that ends at a boss in `cell` (`MapDef.Trail`, its end within 8 cells of it): where
    /// it starts, the stop after that, and the stop before its end, the way you come.
    private func trailInto(_ cell: GridPoint) -> (start: GridPoint, next: GridPoint, last: GridPoint)? {
        for trail in def.trails ?? [] {
            let end = map.offset(trail.to[0], trail.to[1])
            guard max(abs(end.col - cell.col), abs(end.row - cell.row)) <= 8 else { continue }
            let stops = [trail.from ?? def.hub ?? [0, 0]] + (trail.via ?? []) + [trail.to]
            let cells = stops.map { map.offset($0[0], $0[1]) }
            return (start: cells[0], next: cells[1], last: cells[cells.count - 2])
        }
        return nil
    }

    /// A warning by a boss's trail (`NPCDef.lairSign`), 6 cells on from where it starts: beside the
    /// trail as it was carved (it wanders), on a cell that closes no way past it.
    private func planLairSign(_ art: String, along trail: (start: GridPoint, next: GridPoint, last: GridPoint)) {
        let dx = Double(trail.next.col - trail.start.col), dy = Double(trail.next.row - trail.start.row)
        let length = max(1, hypot(dx, dy))
        let along = min(6, length / 2)
        let aim = GridPoint(col: trail.start.col + Int((dx / length * along).rounded()), row: trail.start.row + Int((dy / length * along).rounded()))
        func path(_ at: GridPoint) -> Bool { map.owns(at) && map.ground[at.row][at.col] == .path }
        var best: GridPoint?
        var nearest = Int.max
        for dr in -4...4 {
            for dc in -4...4 {
                let at = GridPoint(col: aim.col + dc, row: aim.row + dr)
                guard dc * dc + dr * dr < nearest, map.owns(at), !path(at), map.isWalkable(at), map.isFreeForScenery(at),
                      [(1, 0), (-1, 0), (0, 1), (0, -1)].contains(where: { path(GridPoint(col: at.col + $0.0, row: at.row + $0.1)) }),
                      keepsTheWayOpen(at) else { continue }
                best = at
                nearest = dc * dc + dr * dr
            }
        }
        guard let at = best else { return }
        map.occupy(at, blocking: true)
        plan.localProps.append(Placement(art: art, cell: at))
    }

    /// Whether, with `walls` blocked too, you can still walk to everything you could without them but
    /// the walls' own cells (up to 400 cells; a boss near its land's edge walks on into the next land,
    /// so its own land may hold fewer): a lair mustn't shut its boss in.
    private func leavesRoom(around cell: GridPoint, walls: Set<GridPoint>) -> Bool {
        let without = reach(from: cell, walls: [])
        return without >= 400 ? reach(from: cell, walls: walls) >= 400 : reach(from: cell, walls: walls) + walls.count >= without
    }

    /// How many cells (up to 400) you can walk to from beside `cell`, `walls` blocked too.
    private func reach(from cell: GridPoint, walls: Set<GridPoint>) -> Int {
        let steps = [(0, 1), (1, 0), (0, -1), (-1, 0)]
        let starts = steps.map { GridPoint(col: cell.col + $0.0, row: cell.row + $0.1) }.filter { map.isWalkable($0) && !walls.contains($0) }
        var reached = Set(starts)
        var queue = starts
        while let at = queue.popLast(), reached.count < 400 {
            for (dc, dr) in steps {
                let next = GridPoint(col: at.col + dc, row: at.row + dr)
                if map.isWalkable(next), !walls.contains(next), reached.insert(next).inserted { queue.append(next) }
            }
        }
        return min(400, reached.count)
    }

    /// The people who live here (`MapDef.Local`): where each lives and walks to, their things set
    /// down around home and home kept clear of scenery.
    private func planLocals() {
        for (index, local) in (def.locals ?? []).enumerated() {
            guard let home = map.spot(of: local.home) else { continue }
            for prop in local.props ?? [] {
                let cell = GridPoint(col: home.col + prop.x, row: home.row + prop.y)
                let blocking = prop.blocking ?? true
                guard cell != home, map.isFreeForScenery(cell, insideFence: true, blocking: blocking) else { continue }
                map.occupy(cell, blocking: blocking)
                plan.localProps.append(scenery(prop.art, at: cell))
            }
            map.occupy(home, blocking: false)
            let walk = local.walk.flatMap { map.spot(of: $0) }
            for spot in [home] + (walk.map { [$0] } ?? []) { keepInSight(spot) }
            plan.locals.append(Crowd.Local(def: local, index: index, home: home, walk: walk))
        }
    }

    /// Keeps scenery off the ground round where someone stands, a cell behind and beside them and
    /// three in front (lower on screen), where a tree would stand over them: a big tree is about three
    /// cells tall on screen (playtesting 2026-10-20: two of the Seven Hearths' dwarfs stood hidden
    /// behind trees).
    private func keepInSight(_ spot: GridPoint) {
        for dr in -3...1 {
            for dc in -3...1 where dc + dr >= -5 {
                let cell = GridPoint(col: spot.col + dc, row: spot.row + dr)
                if map.contains(cell) { map.occupy(cell, blocking: false) }
            }
        }
    }

    #if DEBUG
    /// Debug launches only (`roadside=`): the plan up to what lines the roads, at once, in the
    /// order `planUpToLocals` and `planTheRest` take it (without their pauses).
    func planRoadsidesForDebug() -> [RoadsideLine] {
        planLilyPads()
        occupyBridgeBanks()
        planReeds()
        occupyFence()
        planBuildings()
        planDecor()
        planNPCs()
        planLocals()
        planRoadsides()
        return plan.roadsides
    }

    /// The middles of its fairy rings, planned as the land plans them (debug `ring=`).
    func planFairyRingsForDebug() -> [GridPoint] {
        _ = planRoadsidesForDebug()
        planFairyRings()
        return plan.fairyRings
    }

    /// Its waterfalls over the terraces' faces, foot and lip in cells (debug `falls=`).
    func planCliffFallsForDebug() -> [(foot: CGPoint, lip: CGPoint)] {
        planCliffFalls()
        return plan.cliffFalls
    }
    #endif

    /// How many cells a lined stretch of road runs, fewest to most.
    private static let roadsideLength = 4...12
    /// The chance each stretch of a road's edge is lined, where it could be.
    private static let roadsideShare = 0.5
    /// How far in from the lands next door a road's lined, in cells: clear of where the ground gives
    /// way most to theirs, so no fence stops short at the border.
    private static let roadsideBorderGap = 6.0
    /// How far from where a road crosses the border it's lined, in cells: its signpost stands there.
    private static let roadsideCrossingGap = 6
    /// How far off a town's wall or fence its roads are lined, in cells: its gates stand clear.
    private static let roadsideWallGap = 3

    /// Stretches of the land's roads lined here and there (`theme.roadside`; playtesting
    /// 2026-10-15: roads with fences, walls or other scenery along them): along a road's edge, a
    /// picket fence, a low wall of field stones, or a row of one of the land's own props (a hedge of
    /// bushes, an avenue of trees, lanterns), on the cells beside it. A row follows the edge, a
    /// cell out or in where the road shifts; a fence or a wall runs straight, and where the edge
    /// steps it ends and starts again a cell on, leaving a gap (one that jogged with the edge
    /// zigzagged; along a road that runs corner to corner, as Frog Swamp's do, only a row fits).
    /// Only along a road wider than a footpath, on open ground with nothing on it, off the hills
    /// and the shore, and well in from the lands next door and the roads' crossings; in a town
    /// only out in its countryside, a few cells off its wall. A cell's kept clear either end, and
    /// behind it, so you can always step off the road round it. Its own stream ("/roadside"), so
    /// the draws for everything else stay as they were. The first try (straight edges only, a
    /// third of them) lined next to nothing on most lands: their roads wander. The second (every
    /// kind straight three cells at least between steps, a fence jogging with each) lined nothing
    /// on Frog Swamp, whose roads all run corner to corner, and its fences zigzagged.
    private func planRoadsides() {
        guard let kinds = def.theme.roadside, !kinds.isEmpty, def.theme.cave == nil else { return }
        let total = kinds.reduce(0.0) { $0 + max(0, $1.weight ?? 1) }
        guard total > 0 else { return }
        var random = SeededRandom(text: def.id + "/roadside")
        let crossings = map.region?.roads.values.map(\.at) ?? []
        // A town's wall or fence, and the cells within `roadsideWallGap` of it.
        var nearWall: Set<GridPoint> = []
        let gap = Self.roadsideWallGap
        for cell in map.fenceCells {
            for dr in -gap...gap {
                for dc in -gap...gap { nearWall.insert(GridPoint(col: cell.col + dc, row: cell.row + dr)) }
            }
        }
        func isRoad(_ cell: GridPoint) -> Bool {
            map.owns(cell) && map.ground[cell.row][cell.col] == .path
        }
        func isOpen(_ cell: GridPoint) -> Bool {
            guard map.owns(cell), map.isFreeForScenery(cell), map.hillIndex(at: cell) == nil, !map.isSunken(cell),
                  !nearWall.contains(cell) else { return false }
            switch map.ground[cell.row][cell.col] {
            case .ground, .accent, .border: break
            default: return false
            }
            if map.seams.contains(where: { ($0.side(cell) ?? .infinity) < Self.roadsideBorderGap }) { return false }
            return !crossings.contains { max(abs($0.col - cell.col), abs($0.row - cell.row)) < Self.roadsideCrossingGap }
        }
        /// Whether `cell` is beside the road on its `side`: the road at least two cells deep the
        /// other way, open ground on it and behind it, and ground you can walk on behind that.
        func besideRoad(_ cell: GridPoint, _ side: Edge) -> Bool {
            isRoad(cell.stepped(side.opposite)) && isRoad(cell.stepped(side.opposite, by: 2)) && isOpen(cell) && isOpen(cell.stepped(side))
                && map.isWalkable(cell.stepped(side, by: 2))
        }
        /// Keeps the two cells behind a line you can't walk through clear of anything that blocks,
        /// so the way round behind it from either end stays open, its steps too.
        func keepBehindClear(_ cells: [GridPoint], _ side: Edge) {
            for cell in cells {
                for depth in 1...2 where map.isFreeForScenery(cell.stepped(side, by: depth)) {
                    map.occupy(cell.stepped(side, by: depth), blocking: false)
                }
            }
        }
        /// How far `b` lies out past `a` toward `side`, in cells.
        func outward(_ a: GridPoint, _ b: GridPoint, _ side: Edge) -> Int {
            switch side {
            case .north: b.row - a.row
            case .south: a.row - b.row
            case .east: b.col - a.col
            case .west: a.col - b.col
            }
        }
        /// The straight runs of `cells` a fence or a wall stands on: it ends where the road's edge
        /// steps out or in and starts again a cell on, a gap you can walk through, as a fence
        /// jogging with each step zigzagged. Runs shorter than a lined stretch's least are left out.
        func runs(_ cells: [GridPoint], _ side: Edge) -> [[GridPoint]] {
            var found: [[GridPoint]] = [], run = [cells[0]]
            for (a, b) in zip(cells, cells.dropFirst()) {
                if outward(a, b, side) == 0 {
                    run.append(b)
                } else {
                    found.append(run)
                    run = []
                }
            }
            found.append(run)
            return found.filter { $0.count >= Self.roadsideLength.lowerBound }
        }
        /// A kind to line a stretch with, by weight; only a row unless it runs `straight` long
        /// enough for a fence or a wall (along a road that runs corner to corner the edge steps
        /// every cell), nil if the land has none.
        func pick(straight: Bool) -> MapDef.Roadside? {
            let fits = straight ? kinds : kinds.filter { $0.kind == "row" }
            let weight = fits.reduce(0.0) { $0 + max(0, $1.weight ?? 1) }
            guard weight > 0 else { return nil }
            var left = Double.random(in: 0..<weight, using: &random)
            for kind in fits {
                left -= max(0, kind.weight ?? 1)
                if left < 0 { return kind }
            }
            return fits[fits.count - 1]
        }
        /// Sets `kind` down on `cells`, beside the road on its `side` one after another; false if
        /// something's taken one of them meanwhile.
        func line(_ cells: [GridPoint], _ side: Edge, with kind: MapDef.Roadside) -> Bool {
            guard kind.kind == "row" else {
                let fences = runs(cells, side)
                guard !fences.isEmpty, cells.allSatisfy({ map.isFreeForScenery($0) }) else { return false }
                for fence in fences {
                    for cell in fence { map.occupy(cell, blocking: true) }
                    plan.roadsides.append(RoadsideLine(kind: kind.kind == "wall" ? .wall : .fence, cells: fence))
                }
                // Its gaps stay open, and the ground behind it all along.
                for cell in cells where map.isFreeForScenery(cell) { map.occupy(cell, blocking: false) }
                keepBehindClear(cells, side)
                return true
            }
            guard let art = kind.art, let prop = def.theme.props.first(where: { $0.art == art }),
                  cells.allSatisfy({ map.isFreeForScenery($0) }) else { return false }
            let every = max(1, kind.every ?? 1)
            // One size down the row, as if planted together: the middle of the prop's sizes.
            let sizes = prop.size.flatMap { $0.count == 2 && $0[0] <= $0[1] ? $0 : nil } ?? [1, 1]
            let size = (sizes[0] + sizes[1]) / 2
            // An avenue of trees only where they don't stand over the road: on its far side.
            for (index, cell) in cells.enumerated() where index % every == 0 {
                if hidesRoad(art, at: cell, scale: CGFloat(size)) { return false }
            }
            plan.roadsides.append(RoadsideLine(kind: .row, cells: cells))
            for (index, cell) in cells.enumerated() {
                guard index % every == 0 else {
                    map.occupy(cell, blocking: false)
                    continue
                }
                map.occupy(cell, blocking: prop.blocking)
                // One size down the row, its own unless the prop has a fixed one (the size once drawn
                // round it still drawn, so the row's other draws stay as they were).
                _ = Double.random(in: 0.95...1.05, using: &random)
                var planted = Placement(art: art, cell: cell, scale: CGFloat(size))
                planted.prop = prop
                if prop.sway == true {
                    let duration = TimeInterval.random(in: 1.8...2.8, using: &random)
                    let lean = CGFloat.random(in: 0.018...0.03, using: &random)
                    planted.sway = Placement.Sway(duration: duration, lean: lean, start: CGFloat.random(in: -lean...lean, using: &random))
                }
                if let hex = prop.glow, UIColor(hex: hex) != nil {
                    planted.glow = (alpha: CGFloat.random(in: 0.3...0.45, using: &random), duration: Double.random(in: 1.4...2.6, using: &random))
                }
                plan.props.append(planted)
            }
            // A hedge you can't walk through is a fence too.
            if every == 1, prop.blocking { keepBehindClear(cells, side) }
            return true
        }
        /// Lines stretches of `chain`, the cells beside a road's edge on its `side` one after
        /// another, here and there, keeping a cell clear before each and after (and behind those).
        func lineStretches(of chain: [GridPoint], _ side: Edge) {
            var start = 1
            while start + Self.roadsideLength.lowerBound < chain.count {
                let longest = min(Self.roadsideLength.upperBound, chain.count - 1 - start)
                let length = Int.random(in: Self.roadsideLength.lowerBound...longest, using: &random)
                let cells = Array(chain[start..<(start + length)])
                if Double.random(in: 0..<1, using: &random) < Self.roadsideShare,
                   let kind = pick(straight: !runs(cells, side).isEmpty), line(cells, side, with: kind) {
                    for end in [chain[start - 1], chain[start + length]] {
                        map.occupy(end, blocking: false)
                        map.occupy(end.stepped(side), blocking: false)
                    }
                }
                start += length + Int.random(in: 2...6, using: &random)
            }
        }
        // The cells already in a chain: beside a road that runs corner to corner, a cell lies beside
        // it two ways (north of it and west of it, say), so it's lined from one of them only.
        var used: Set<GridPoint> = []
        for side in [Edge.north, .east, .south, .west] {
            // The cells beside the road on this side, by how far along the row (north or south of
            // it) or the column they lie.
            let eastward = side == .north || side == .south
            let length = eastward ? map.columns : map.rows
            func cell(_ along: Int, _ across: Int) -> GridPoint {
                eastward ? GridPoint(col: along, row: across) : GridPoint(col: across, row: along)
            }
            var beside = [[Int]](repeating: [], count: length + 1)
            for across in 0..<(eastward ? map.rows : map.columns) {
                for along in 0..<length where besideRoad(cell(along, across), side) { beside[along].append(across) }
            }
            // Chains along the edge, from where each begins: on along it a cell at a time, a cell
            // out or in where the edge steps (every cell along a road that runs corner to corner).
            for along in 0..<length {
                for first in beside[along] where !used.contains(cell(along, first)) {
                    var chain = [cell(along, first)]
                    used.insert(chain[0])
                    var across = first, at = along
                    while at + 1 < length {
                        let options = beside[at + 1]
                        let step = [across, across - 1, across + 1].first { options.contains($0) }
                        guard let next = step, !used.contains(cell(at + 1, next)) else { break }
                        across = next
                        at += 1
                        chain.append(cell(at, across))
                        used.insert(chain[chain.count - 1])
                    }
                    if chain.count >= Self.roadsideLength.lowerBound + 2 { lineStretches(of: chain, side) }
                }
            }
        }
    }

    /// Circles of mushrooms with a sparkle in the middle, like the ones fairies dance in.
    private func planFairyRings() {
        guard let rings = def.theme.fairyRings else { return }
        for _ in 0..<rings.count {
            for _ in 0..<30 {
                guard let middle = map.randomFreeCell(using: &rng) else { break }
                let area = (-2...2).flatMap { dr in (-2...2).map { dc in GridPoint(col: middle.col + dc, row: middle.row + dr) } }
                guard area.allSatisfy({ map.isFreeForScenery($0) && map.height(at: map.center(of: $0)) == 0 }) else { continue }
                area.forEach { map.occupy($0, blocking: false) }
                plan.fairyRings.append(middle)
                break
            }
        }
    }

    /// Boulders on the slopes of rocky hills (`WorldMap.rockiness`), the more the rockier: the
    /// map's own rocks (its props named for a boulder or rock), on the steeper cells, off the trails.
    /// Grassy hills on the gentlest maps get none.
    private func planOutcrops() {
        let rocky = map.rockiness
        guard rocky >= 0.3, !map.hills.isEmpty else { return }
        var kinds = def.theme.props.map(\.art).filter { $0.contains("boulder") || $0.hasSuffix("rock") }
        if kinds.isEmpty { kinds = ["boulder", "small_boulder"] }
        var rocks = SeededRandom(text: def.id + "/outcrops")
        for hill in map.hills {
            for cell in hill.cells.sorted(by: { ($0.row, $0.col) < ($1.row, $1.col) }) {
                guard map.rise(across: cell) >= 6, map.isFreeForScenery(cell), !map.nearBuilding(cell),
                      Double.random(in: 0..<1, using: &rocks) < 0.08 * rocky else { continue }
                let kind = kinds[Int.random(in: 0..<kinds.count, using: &rocks)]
                map.occupy(cell, blocking: true)
                _ = CGFloat.random(in: 0.7...1.1, using: &rocks)   // its size, drawn as before; set down at its own
                plan.outcrops.append(scenery(kind, at: cell, nudge: true))
            }
        }
    }

    /// What lies at the foot of the terraces' faces (the cliffs preview: "a few rocks fallen at the
    /// walls' feet"): on the cells in front of a face, kept clear of anything tall
    /// (`WorldMap.blockFaces`), now and then one of the land's own low things, a fern, flowers,
    /// or pebbles (nothing in your way), so the rock doesn't meet bare grass all along. Only what
    /// the land's theme has among its props; draws of its own.
    private func planCliffFeet() {
        guard map.hills.contains(where: { $0.terrace != nil }) else { return }
        let low = ["fern_clump", "flower_patch", "pebbles"]
        let kinds = low.filter { kind in def.theme.props.contains { $0.art == kind } }
        guard !kinds.isEmpty else { return }
        var draw = SeededRandom(text: def.id + "/cliff feet")
        for hill in map.hills where hill.terrace != nil {
            let faces = Set(hill.cells.filter { !map.isWalkable($0) && map.rise(across: $0) > 14 })
            var feet: Set<GridPoint> = []
            for face in faces {
                for (dc, dr) in [(-1, 0), (0, -1), (-1, -1)] {
                    let front = GridPoint(col: face.col + dc, row: face.row + dr)
                    if !faces.contains(front), map.isWalkable(front),
                       map.ground[front.row][front.col] == .ground { feet.insert(front) }
                }
            }
            for cell in feet.sorted(by: { ($0.row, $0.col) < ($1.row, $1.col) }) {
                guard Double.random(in: 0..<1, using: &draw) < 0.3 else { continue }
                let kind = kinds[Int.random(in: 0..<kinds.count, using: &draw)]
                // None in tall grass (`WorldMap.tallGrass`): ferns stood up out of it.
                guard !map.tallGrass.contains(cell) else { continue }
                _ = CGFloat.random(in: 0.75...1.05, using: &draw)   // its size, drawn as before; set down at its own
                var placement = Placement(art: kind, cell: cell)
                placement.nudge = CGVector(dx: CGFloat.random(in: -7...7, using: &draw), dy: CGFloat.random(in: -5...5, using: &draw))
                plan.outcrops.append(placement)
            }
        }
    }

    // MARK: Places

    /// The pieces of the land's places to find (`WorldMap.layPlaces` kept their ground and laid
    /// their earth and footpaths): a farm's crop in rows on its field (to walk through), a scarecrow
    /// behind it and haystacks by its yard; a ruin's ring of standing stones round a fallen pillar,
    /// open where its footpath comes in; a camp's tent, its fire and what its people left about; a
    /// graveyard's stones and lantern; a rest's well, benches and lamp.
    /// Nothing that's in the way stands on its earth or its footpath. Draws of their own.
    private func planPlaces() {
        guard !map.places.isEmpty else { return }
        var draw = SeededRandom(text: def.id + "/place pieces")
        // Two cells clear round everyone who stands here, so no piece crowds them or their speech
        // bubble (Design, 2026-12-10: Gumdrop's farmer stood among the lollipops). A piece left out
        // still draws its nudge, so the others keep theirs.
        let people = plan.npcs.map(\.cell) + plan.locals.flatMap { [$0.home] + ($0.walk.map { [$0] } ?? []) }
        func crowds(_ cell: GridPoint) -> Bool {
            people.contains { max(abs($0.col - cell.col), abs($0.row - cell.row)) <= 2 }
        }
        func put(_ art: String, _ cell: GridPoint, blocking: Bool, scale: CGFloat = 1, nudged: Bool = true) {
            guard map.owns(cell), !blocking || map.ground[cell.row][cell.col] != .path else { return }
            let nudge = nudged ? CGVector(dx: CGFloat.random(in: -4...4, using: &draw), dy: CGFloat.random(in: -3...3, using: &draw)) : nil
            guard !crowds(cell) else { return }
            if blocking { map.occupy(cell, blocking: true) }
            var placement = Placement(art: art, cell: cell, scale: scale)
            if let nudge { placement.nudge = nudge }
            plan.outcrops.append(placement)
        }
        for place in map.places {
            let m = place.middle
            let own = place.def.art ?? [:]
            func at(_ dc: Int, _ dr: Int) -> GridPoint { GridPoint(col: m.col + dc, row: m.row + dr) }
            switch place.def.kind {
            case "farm":
                // Its crop in rows over the field (its back corners left to the grass), the scarecrow
                // behind it, haystacks round the yard's rim.
                let crop = own["crop"] ?? "pumpkin_patch"
                let spacing = place.def.spacing ?? 1
                for dc in stride(from: -2, through: 2, by: spacing) {
                    for dr in 0...2 where !(abs(dc) == 2 && dr == 2) { put(crop, at(dc, dr), blocking: false, scale: 0.9, nudged: false) }
                }
                put(own["scarecrow"] ?? "scarecrow", at(0, 3), blocking: true)
                let stack = own["stack"] ?? "haystack"
                put(stack, at(3, -1), blocking: true)
                put(stack, at(2, -3), blocking: true, scale: 0.85)
                put(stack, at(-3, 1), blocking: true, scale: 0.9)
            case "ruin":
                // A ring of stones round the rim of its round, one or two fallen; its pillar in the middle.
                let ring = own["ring"] ?? "standing_stone"
                for (dc, dr) in [(0, 3), (2, 2), (3, 0), (2, -2), (0, -3), (-2, -2), (-3, 0), (-2, 2)] {
                    guard Double.random(in: 0..<1, using: &draw) < 0.85 else { continue }
                    _ = CGFloat.random(in: 0.85...1.05, using: &draw)   // its size, drawn as before; set down at its own
                    put(ring, at(dc, dr), blocking: true)
                }
                put(own["centre"] ?? "broken_pillar", m, blocking: true, nudged: false)
            case "graveyard":
                // A memorial in the middle of its oval; graves in a row along the back of it and a few
                // along the front, a lantern by the way in and a dead tree at its corner.
                put(own["centre"] ?? "statue", m, blocking: true, nudged: false)
                let stone = own["stone"] ?? "tombstone"
                for (dc, dr) in [(-2, 2), (-1, 2), (0, 2), (1, 2), (2, 2), (-3, 1), (3, 1), (-2, -2), (-1, -2), (1, -2), (2, -2), (-3, -1), (3, -1)] {
                    guard Double.random(in: 0..<1, using: &draw) < (dr > 0 ? 0.9 : 0.55) else { continue }
                    _ = CGFloat.random(in: 0.9...1.05, using: &draw)   // its size, drawn as before; set down at its own
                    put(stone, at(dc, dr), blocking: true)
                }
                put(own["light"] ?? "spooky_lantern", at(4, 0), blocking: true, nudged: false)
                put(own["tree"] ?? "dead_tree", at(-4, 2), blocking: true)
            case "rest":
                // A well (or a fountain, a statue) in the middle of its round, benches either side of
                // it on the rim, a lamp and stores behind.
                put(own["centre"] ?? "water_well", m, blocking: true, nudged: false)
                let bench = own["bench"] ?? "bench"
                put(bench, at(-3, 0), blocking: true, nudged: false)
                put(bench, at(3, 0), blocking: true, nudged: false)
                put(own["lamp"] ?? "street_lamp", at(2, 2), blocking: true, nudged: false)
                put(own["stores"] ?? "barrels", at(-2, 2), blocking: true)
            default:
                // Its fire in the middle of the trodden ground, the tent behind, stores and seats round it.
                put(own["fire"] ?? "brazier", m, blocking: true, nudged: false)
                // A traveller's tent, whole and lived in (ChatGPT's `camp_tent`, 48 pixels, 2026-11-26; the torn
                // one is for the lairs), set down as it is; a land's own tent (a beach umbrella) at 1.3, as before.
                put(own["tent"] ?? "camp_tent", at(0, 3), blocking: true, scale: own["tent"] == nil ? 1 : 1.3, nudged: false)
                let stores = own["stores"] ?? "barrels"
                put(stores, at(-2, 2), blocking: true)
                put(own["seat"] ?? "tree_stump", at(2, -2), blocking: true)
                put(own["seat"] ?? "tree_stump", at(-2, -2), blocking: true)
            }
        }
    }

    // MARK: Groves

    /// How wooded a cell is, about -1 to 1 (theme `groves`): slow waves across the land, its own by
    /// its name, so there are woods where it's high and clearings where it's low.
    private lazy var groveWaves: [(x: Double, y: Double, phase: Double, weight: Double)] = {
        var draw = SeededRandom(text: self.def.id + "/groves")
        return (0..<4).map { index -> (x: Double, y: Double, phase: Double, weight: Double) in
            let angle = Double.random(in: 0..<(2 * Double.pi), using: &draw)
            let pace = Double.random(in: 0.6...1.4, using: &draw) / 7 * (1 + Double(index) * 0.7)
            return (x: cos(angle) * pace, y: sin(angle) * pace, phase: Double.random(in: 0..<(2 * Double.pi), using: &draw),
                    weight: 1 / Double(index + 1))
        }
    }()

    private func grove(_ cell: GridPoint) -> Double {
        var sum = 0.0
        for wave in groveWaves { sum += sin(Double(cell.col) * wave.x + Double(cell.row) * wave.y + wave.phase) * wave.weight }
        return sum / 2.1
    }

    /// Where a prop may start a group in a land with `groves`: what's tall and in the way (trees)
    /// only in the woods, flowers only out in the clearings, the rest anywhere.
    private func suits(_ placement: MapDef.PropPlacement, _ cell: GridPoint) -> Bool {
        guard def.theme.groves == true, placement.within == nil else { return true }
        switch placement.family {
        case "tree" where placement.blocking: return grove(cell) > -0.12
        case "flower" where !placement.blocking: return grove(cell) < 0.05
        default: return true
        }
    }

    /// The cells of the theme's props set down so far, by kind and by art (`near`).
    private var placedCells: [String: [GridPoint]] = [:]
    private var placedSets: [String: Set<GridPoint>] = [:]

    /// The land's own water, sea, paths and buildings, the cells of each, worked out the first time a
    /// prop keeps near one.
    private var groundCells: [String: (list: [GridPoint], set: Set<GridPoint>)] = [:]

    private func remember(_ placement: MapDef.PropPlacement, at cell: GridPoint) {
        for key in Set([placement.family, placement.art]) {
            placedCells[key, default: []].append(cell)
            placedSets[key, default: []].insert(cell)
        }
    }

    /// The cells of what a prop keeps near (`MapDef.PropPlacement.near`): a kind of prop or an art
    /// set down so far, or the land's own "water", "sea", "path" or "building" cells.
    private func anchors(_ key: String) -> (list: [GridPoint], set: Set<GridPoint>) {
        let ground: Ground? = switch key {
        case "water": .water
        case "sea": .sea
        case "path": .path
        default: nil
        }
        guard ground != nil || key == "building" else {
            return (placedCells[key] ?? [], placedSets[key] ?? [])
        }
        if let known = groundCells[key] { return known }
        var list: [GridPoint] = []
        if key == "building" {
            list = map.buildingCells.sorted { ($0.row, $0.col) < ($1.row, $1.col) }
        } else {
            for row in 0..<map.rows {
                for col in 0..<map.columns where map.ground[row][col] == ground {
                    let cell = GridPoint(col: col, row: row)
                    // The sea is everyone's; water, paths and buildings only the land's own.
                    if ground == .sea || map.owns(cell) { list.append(cell) }
                }
            }
        }
        let found = (list: list, set: Set(list))
        groundCells[key] = found
        return found
    }

    /// Whether `cell` lies within reach of one of what a prop keeps near.
    private func isNear(_ cell: GridPoint, _ near: [String: Int]) -> Bool {
        for (key, reach) in near {
            let set = anchors(key).set
            guard !set.isEmpty else { continue }
            let reach = max(1, reach)
            for dr in -reach...reach {
                for dc in -reach...reach where set.contains(GridPoint(col: cell.col + dc, row: cell.row + dr)) {
                    return true
                }
            }
        }
        return false
    }

    /// A free cell near one of what a prop keeps near, for a group's middle: beside one of them picked
    /// at random. None if there's nothing of the kind, or no room round what there is.
    private func cellNear(_ near: [String: Int], blocking: Bool) -> GridPoint? {
        // Sorted: a dictionary's order changes from one launch to the next, and the land must not.
        let keys = near.keys.sorted()
        guard !keys.isEmpty else { return nil }
        for _ in 0..<60 {
            let key = keys[Int.random(in: 0..<keys.count, using: &rng)]
            let list = anchors(key).list
            guard !list.isEmpty else { continue }
            let anchor = list[Int.random(in: 0..<list.count, using: &rng)]
            let reach = max(1, near[key] ?? 1)
            let cell = GridPoint(col: anchor.col + Int.random(in: -reach...reach, using: &rng),
                                 row: anchor.row + Int.random(in: -reach...reach, using: &rng))
            if map.owns(cell), map.isFreeForScenery(cell, blocking: blocking) { return cell }
        }
        return nil
    }

    /// Scenery from the theme. Props with `cluster` grow in groves around a random centre. None
    /// past the lines the land meets the lands beside it along (`WorldMap.foreign`), where theirs
    /// grows (`planSeamProps`).
    private func planProps(pause: () async -> Void) async {
        for placement in def.theme.props {
            let groupSize = max(1, placement.cluster ?? 1)
            let spread = max(1, placement.spread ?? Int(Double(groupSize).squareRoot().rounded()) + 1)
            let gap = pathGap(placement)
            var placed = 0
            defer { plan.propCounts.append(placed) }
            var attempts = 0
            // In a land with groves a group that doesn't suit where it fell is tried again elsewhere. In a
            // town's square (`within`), crowded with streets and buildings, a few tries left a statue, a
            // well or the daisies out altogether when the draws before them changed (LandPlanTests,
            // 2026-11-26): it's tried till it fits.
            let tries = placement.within != nil ? 20 : def.theme.groves == true ? 6 : 3
            while placed < placement.count, attempts < placement.count * tries {
                attempts += 1
                await pause()
                let found: GridPoint? = if let radius = placement.within {
                    map.randomFreeCell(within: radius, using: &rng)
                } else if let near = placement.near {
                    cellNear(near, blocking: placement.blocking)
                } else {
                    map.randomFreeCell(blocking: placement.blocking, using: &rng)
                }
                // What keeps near something tries again while it has tries left: its spots are few and
                // crowded, and stopping at the first miss left some lands with none (LandPlanTests, 2026-11-26).
                guard let middle = found else {
                    if placement.near != nil { continue }
                    break
                }
                guard suits(placement, middle) else { continue }
                let wanted = min(groupSize, placement.count - placed)
                var inGroup = 0
                for index in 0..<(wanted * 5) where inGroup < wanted {
                    let cell = index == 0 ? middle : GridPoint(
                        col: middle.col + Int.random(in: -spread...spread, using: &rng),
                        row: middle.row + Int.random(in: -spread...spread, using: &rng)
                    )
                    // Nothing in the way set down against a building: a well stood in the corner of a house
                    // in town (the user, 2026-11-17), and out at a hamlet a boulder before a tent (2026-11-26).
                    // Out in the lands, not what keeps near something (`near`: a milestone by the road, a
                    // clam by the water), whose few spots the hamlets along the roads would take.
                    guard map.isFreeForScenery(cell, insideFence: placement.within != nil, blocking: placement.blocking),
                          index == 0 || suits(placement, cell),
                          !placement.blocking || (placement.within == nil && placement.near != nil) || !map.nearBuilding(cell),
                          !placement.blocking || !map.nearLandmark(cell),
                          map.foreign[cell] == nil, !isCoast(cell), !placement.blocking || roomOnIsland(cell),
                          gap == 0 || !nearPath(cell, within: gap),
                          placement.near.map({ isNear(cell, $0) }) ?? true else { continue }
                    var scale: CGFloat = 1
                    if let range = placement.size, range.count == 2, range[0] <= range[1] {
                        scale = CGFloat(Double.random(in: range[0]...range[1], using: &rng))
                    }
                    // Not over a road (what keeps near something chose to: a milestone by the road; and a town
                    // square's well, statue or tree stands by its streets).
                    guard placement.near != nil || placement.within != nil || !hidesRoad(placement.art, at: cell, scale: scale) else { continue }
                    guard let planted = plant(placement, at: cell, scale: scale) else { continue }
                    plan.props.append(planted)
                    remember(placement, at: cell)
                    inGroup += 1
                }
                placed += inGroup
            }
        }
    }

    /// How many cells a prop in the way keeps off the paths: as far as it spreads past its own cell
    /// at its biggest (playtesting 2026-10-20: big snowy trees beside a forest path closed it in).
    /// None for an ordinary tree; a cell for the big ones.
    private func pathGap(_ placement: MapDef.PropPlacement) -> Int {
        guard placement.blocking else { return 0 }
        let width = art.sprite(placement.art).size.width * CGFloat(placement.size?.last ?? 1)
        return max(0, Int(((width / WorldMap.tileSize - 1) / 2).rounded()))
    }

    /// Whether something tall (a tree) set down at `cell` at `scale` would stand over the land's roads:
    /// its crown, as drawn up the screen from its foot, over the middle of a road cell. The view looks
    /// down the land at a slant, so a tree on the near side of a road (lower on the screen) rises over
    /// two or three of its cells, while one on the far side rises away from it (the user, 2026-11-26:
    /// "These trees are covering too much of the road"). What's under `tallEnough` is let be.
    private func hidesRoad(_ id: String, at cell: GridPoint, scale: CGFloat) -> Bool {
        let size = art.sprite(id).size
        let width = size.width * scale, height = size.height * scale
        guard height >= Self.tallEnough else { return false }
        let foot = map.base(of: cell)
        // The crown: the middle of its width (its edges are leaves thinning out), from a little above
        // its foot (the trunk at the road's edge is fine) to near its top.
        let left = foot.x - width * 0.38, right = foot.x + width * 0.38
        let bottom = foot.y + 10, top = foot.y + height * 0.92
        // A road cell's middle, its painted part (a cell's diamond is 62 by 31 points).
        let halfWidth: CGFloat = 19, halfHeight: CGFloat = 9
        let reach = Int((max(width, height) / (WorldMap.tileSize * 0.7)).rounded(.up)) + 1
        for dr in -reach...reach {
            for dc in -reach...reach {
                let other = GridPoint(col: cell.col + dc, row: cell.row + dr)
                guard map.owns(other), map.ground[other.row][other.col] == .path else { continue }
                let middle = map.center(of: other)
                if middle.x + halfWidth > left, middle.x - halfWidth < right, middle.y + halfHeight > bottom, middle.y - halfHeight < top {
                    return true
                }
            }
        }
        return false
    }

    /// The drawn roads' curves by cell (`WorldMap.roadSpots`), for `rootsOnRoad`.
    private lazy var roadSpotsByCell: [GridPoint: [(x: Double, y: Double, half: Double)]] = {
        var cells: [GridPoint: [(x: Double, y: Double, half: Double)]] = [:]
        for spot in map.roadSpots {
            cells[GridPoint(col: Int(spot.x.rounded(.down)), row: Int(spot.y.rounded(.down))), default: []]
                .append((spot.x, spot.y, spot.half))
        }
        return cells
    }()

    /// How far past a road's painted half width its edge is drawn (`GroundTiles.roadVerge`), and a
    /// little more for the blades and pebbles along it, in cells.
    private static let drawnVerge = 0.28

    /// Whether a tall prop's trunk and roots, set down at `cell` moved by `nudge`, touch a road as
    /// drawn: its curve's half width plus the verge, not only the road's cells (`isFreeForScenery`).
    private func rootsOnRoad(_ id: String, at cell: GridPoint, nudge: CGVector?, scale: CGFloat) -> Bool {
        let size = art.sprite(id).size
        // Out in the open lands only: a cave's tunnels and a town's streets are all road, and their
        // props stand by them by design (LandPlanTests.everyPropIsSetDown).
        guard def.theme.cave == nil, !map.inTownSquare(cell),
              size.height * scale >= Self.tallEnough, !map.roadSpots.isEmpty else { return false }
        let foot = map.base(of: cell) + (nudge ?? .zero)
        // The trunk's foot and its roots either side: a narrow ellipse on the ground.
        let radius = max(4, size.width * scale * 0.1)
        let samples = [CGPoint.zero, CGPoint(x: -radius, y: 0), CGPoint(x: radius, y: 0),
                       CGPoint(x: 0, y: -radius * 0.5), CGPoint(x: 0, y: radius * 0.5)]
        for offset in samples {
            let grid = WorldMap.unproject(CGPoint(x: foot.x + offset.x, y: foot.y + offset.y))
            let x = Double(grid.x / WorldMap.tileSize), y = Double(grid.y / WorldMap.tileSize)
            let col = Int(x.rounded(.down)), row = Int(y.rounded(.down))
            for dr in -2...2 {
                for dc in -2...2 {
                    for spot in roadSpotsByCell[GridPoint(col: col + dc, row: row + dr)] ?? [] {
                        let reach = spot.half + Self.drawnVerge
                        let dx = x - spot.x, dy = y - spot.y
                        if dx * dx + dy * dy < reach * reach { return true }
                    }
                }
            }
        }
        return false
    }

    /// How tall, in points, something must be before it's kept from standing over a road (`hidesRoad`):
    /// a tree, not a bush, a lamp's post or a flower.
    private static let tallEnough: CGFloat = 40

    /// Whether a road or path of the land's own runs within `reach` cells of `cell`.
    private func nearPath(_ cell: GridPoint, within reach: Int) -> Bool {
        for dr in -reach...reach {
            for dc in -reach...reach {
                let other = GridPoint(col: cell.col + dc, row: cell.row + dr)
                if map.owns(other), map.ground[other.row][other.col] == .path { return true }
            }
        }
        return false
    }

    /// Past the lines the land meets the lands beside it along (`Seam`), where their ground has come
    /// over onto this one, their scenery (graded as it is there), as thick as it grows there, so the
    /// woods and the meadows run on over the line as the ground does.
    private func planSeamProps(pause: () async -> Void) async {
        guard !map.foreign.isEmpty else { return }
        var random = SeededRandom(text: def.id + "/seams")
        let lands = map.seams.map { Content.shared.map($0.neighbour) }
        for (number, cell) in map.foreign.keys.sorted(by: { ($0.row, $0.col) < ($1.row, $1.col) }).enumerated() {
            if number % 8 == 7 { await pause() }
            guard let seam = map.foreign[cell], let land = lands[seam] else { continue }
            // In the cartoon world a land with drawn ground takes no pixel scenery over from a land next door
            // still in pixels (runtime-04, the designer, 2026-12-11: green bushes and autumn trees on the candy
            // ground), till that land's own is drawn.
            if DebugLaunch.cartoonWorld, !CartoonGround.versions(def.theme.ground, land: def.id).isEmpty,
               CartoonGround.versions(land.theme.ground, land: land.id).isEmpty { continue }
            let area = Double(land.width * land.height)
            for placement in land.theme.props where placement.within == nil {
                guard Double.random(in: 0..<1, using: &random) < Double(placement.count) / area else { continue }
                guard map.isFreeForScenery(cell, blocking: placement.blocking), !isCoast(cell),
                      !placement.blocking || roomOnIsland(cell),
                      placement.near.map({ isNear(cell, $0) }) ?? true else { break }
                var scale: CGFloat = 1
                if let range = placement.size, range.count == 2, range[0] <= range[1] {
                    scale = CGFloat(Double.random(in: range[0]...range[1], using: &random))
                }
                guard placement.near != nil || !hidesRoad(placement.art, at: cell, scale: scale) else { break }
                guard var planted = plant(placement, at: cell, scale: scale) else { break }
                planted.land = land
                plan.seamProps.append(planted)
                break
            }
        }
    }

    /// The lakes' islands (`WorldMap.lakes`).
    private lazy var islands: Set<GridPoint> = Set(map.lakes.flatMap { $0.island })

    /// Whether something in the way may stand in `cell`: anywhere off the lakes' islands, but on one
    /// only here and there round its shore and not beside its footbridge, so you can walk about on it
    /// (it grew into a thicket, playtesting 2026-10-16). Flowers and the like grow all over it.
    private func roomOnIsland(_ cell: GridPoint) -> Bool {
        guard islands.contains(cell) else { return true }
        var shore = false
        for dr in -1...1 {
            for dc in -1...1 {
                let next = GridPoint(col: cell.col + dc, row: cell.row + dr)
                if map.bridgeCells.contains(next) { return false }
                if !islands.contains(next) { shore = true }
            }
        }
        // One shore cell in five, the same ones every visit.
        return shore && (cell.col * 2 + cell.row * 3) % 5 == 0
    }

    /// Whether a cell is the coast's own, beside the sea, which the shoreline curves through (its tile
    /// cut along it, `GroundTiles`): no prop there, or it stood in the sea (playtesting 2026-10-15).
    private func isCoast(_ cell: GridPoint) -> Bool {
        for dr in -1...1 {
            for dc in -1...1 {
                let next = GridPoint(col: cell.col + dc, row: cell.row + dr)
                let sea = map.contains(next) ? map.ground[next.row][next.col] == .sea : map.isOpenSea(next)
                if sea { return true }
            }
        }
        return false
    }

    /// A prop set down at `cell` as its placement says: taking the cell, nudged, swaying, and how it
    /// glows (the draws in the order `WorldScene` always made them: its nudge and sway, then its glow).
    private func plant(_ placement: MapDef.PropPlacement, at cell: GridPoint, scale: CGFloat) -> Placement? {
        var planted = scenery(placement.art, at: cell, sway: placement.sway == true, nudge: true, scale: scale)
        // A tree's trunk stands on grass, never on a road's drawn edge (the user, 2026-12-01: roots in the
        // road under a garden cottage): checked where it ends up after its nudge; if the nudge put it
        // there, set down in its cell's middle; if even that touches the road, not here at all. Its crown
        // may still lean over the road.
        if rootsOnRoad(placement.art, at: cell, nudge: planted.nudge, scale: scale) {
            guard !rootsOnRoad(placement.art, at: cell, nudge: nil, scale: scale) else { return nil }
            planted.nudge = nil
        }
        map.occupy(cell, blocking: placement.blocking)
        planted.prop = placement
        if let hex = placement.glow, UIColor(hex: hex) != nil {
            let alpha = CGFloat.random(in: 0.3...0.45, using: &rng)
            let duration = Double.random(in: 1.4...2.6, using: &rng)
            planted.glow = (alpha: alpha, duration: duration)
        }
        return planted
    }

    /// A small sign where each road leaves the map, just off the side of the road. Never where you
    /// arrive, nor where it would close the way (playtesting 2026-10-16: in the Rat Cavern's narrow
    /// tunnels there was no room beside the road, so the sign stood where you came in from Lotus Land
    /// and shut you in); with no room for it anywhere near, the road has none.
    private func planSignposts() {
        // Where you arrive by each road, before any sign's set down.
        let arrivals = def.exits.map { map.entryCell(from: $0.edge) }
        for exit in def.exits where Content.shared.map(exit.to) != nil {
            var spot: GridPoint?
            for depth in Self.signDepths where spot == nil {
                spot = signCell(near: exit, depth: depth, clearOf: arrivals)
            }
            guard let cell = spot else { continue }
            plan.signposts.append((exit: exit, cell: cell))
            map.occupy(cell, blocking: true)
        }
    }

    /// How many cells in from where a road leaves its signpost may stand, the likeliest first.
    private static let signDepths = [4, 5, 6, 3, 7, 8]

    /// Whether something standing in `cell` leaves every way past it open: the cells you could step
    /// to from it still reach each other round it. You walk one way at a time (`canStand` is tried
    /// across, then up or down), so only cells side by side join; corner to corner doesn't.
    private func keepsTheWayOpen(_ cell: GridPoint) -> Bool {
        // The eight cells round it, in order round the ring: those beside it at the even places.
        let ring = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
        let open: [Bool] = ring.map { step in
            let next = GridPoint(col: cell.col + step.0, row: cell.row + step.1)
            return map.isWalkable(next) && map.ground[next.row][next.col] != .water
        }
        guard let shut = open.firstIndex(of: false) else { return true }
        // The open cells make runs round the ring, broken where one's shut; the cells beside it that
        // are open must all be in one run.
        var run = 0
        var runsBeside: Set<Int> = []
        for offset in 1...8 {
            let index = (shut + offset) % 8
            if !open[index] { run += 1 } else if index % 2 == 0 { runsBeside.insert(run) }
        }
        return runsBeside.count <= 1
    }

    /// A free cell just off the side of the road out by `exit`, `depth` tiles in from where it leaves
    /// (on the continent, from where it crosses the border, or for a road into a cave inland from
    /// its mouth; else from the edge), for its signpost: not beside where you arrive (`arrivals`),
    /// and closing no way past it.
    private func signCell(near exit: MapDef.Exit, depth: Int, clearOf arrivals: [GridPoint]) -> GridPoint? {
        let edge = exit.edge
        let line: [GridPoint]
        if let road = map.region?.roads[exit.to] {
            let way = road.into ?? edge
            let alongColumns = way == .north || way == .south
            let middle = road.at.stepped(way.opposite, by: depth)
            line = (-12...12).map { alongColumns ? GridPoint(col: middle.col + $0, row: middle.row) : GridPoint(col: middle.col, row: middle.row + $0) }
        } else {
            line = switch edge {
            case .north: (0..<map.columns).map { GridPoint(col: $0, row: map.rows - 1 - depth) }
            case .south: (0..<map.columns).map { GridPoint(col: $0, row: depth) }
            case .east: (0..<map.rows).map { GridPoint(col: map.columns - 1 - depth, row: $0) }
            case .west: (0..<map.rows).map { GridPoint(col: depth, row: $0) }
            }
        }
        let road = line.indices.filter { map.owns(line[$0]) && map.ground[line[$0].row][line[$0].col] == .path }
        guard let first = road.first, let last = road.last else { return nil }
        for index in [first - 1, last + 1, first - 2, last + 2] where line.indices.contains(index) {
            let cell = line[index]
            guard map.isWalkable(cell), map.ground[cell.row][cell.col] != .water, keepsTheWayOpen(cell) else { continue }
            if arrivals.contains(where: { max(abs($0.col - cell.col), abs($0.row - cell.row)) <= 1 }) { continue }
            return cell
        }
        return nil
    }
}
