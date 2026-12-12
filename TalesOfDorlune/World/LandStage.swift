import SpriteKit

/// What a land's things on the continent are kept in (`LandStage.world`): whoever walks in it stands
/// on that land's ground (`Walker.settle`).
final class StageNode: SKNode {
    weak var stage: LandStage?
}

/// A land's own things on the continent (`ContinentScene`), set down in its own points where its
/// plan put them (`LandPlanner`), as its own scene sets them down (`WorldScene.build`): its scenery
/// and buildings, its town's fence and terraces, lamps and fountains, the crags round a cave's mouth,
/// lily pads, fairy rings, its bridges' rails, its people, signposts, and the fences along the
/// borders a quest keeps closed; and its passers-by and animals, going about as you come near. Its
/// ground, hills and shore are the continent's (`ContinentScene.draw`).
///
/// Kept in pieces of the screen (`chunk(at:)`), only those near the camera in the scene (`show`),
/// as its own scene keeps them: a wooded land's thousands of trees cost nothing out of sight.
final class LandStage {
    let def: MapDef
    let map: WorldMap
    /// Everything of it, at its shift on the continent: its points are the land's own, and its depth
    /// too (`-y` in its own points, less its shift's), so it sorts among everything else there.
    let world = StageNode()
    /// The people who stand about it (`placeNPCs`), with their quest marks.
    private(set) var npcs: [(def: NPCDef, node: Walker, marker: NameTag)] = []
    /// Its passers-by, traders and locals (`Crowd`), and its animals (`Critters`).
    private(set) var crowd: Crowd?
    private var critters: Critters?
    /// Its tall grass you wade through (`GrassField`), if it grows any.
    private var grass: GrassField?
    /// Whether it's the land you're in: only then do its passers-by's chats reach yours.
    var isHere = false
    /// Where its own points lie in the continent's.
    let shift: CGVector
    private let art: ArtLibrary
    private let session: GameSession
    /// What it set down, for the map's trees and buildings too (`MapArt`).
    let plan: LandPlan
    private let tiles: GroundTiles
    /// Each pictured entrance occupies its actual face and extends toward the road. Characters
    /// walking in front of its high jamb still need to draw in front of the same single sprite.
    private struct EntranceLayer {
        let horizontalReach: ClosedRange<CGFloat>
        let gridFoot: CGPoint
        let inward: CGVector
        let characterDepth: CGFloat
    }
    private var entranceLayers: [EntranceLayer] = []

    func walkerDepth(at point: CGPoint) -> CGFloat {
        var depth = map.depth(at: point)
        for layer in entranceLayers where depth < layer.characterDepth && layer.horizontalReach.contains(point.x) {
            let cellPoint = WorldMap.unproject(point)
            let fromFoot = cellPoint - layer.gridFoot
            let inward = fromFoot.dx * layer.inward.dx + fromFoot.dy * layer.inward.dy
            if inward <= 0.04 * WorldMap.tileSize {
                // Preserve the order among party members who overlap the same jamb.
                depth = layer.characterDepth + (depth - layer.characterDepth) * 0.0001
            }
        }
        return depth
    }

    private var chunks: [GridPoint: SKNode] = [:]
    /// Each chunk's layers that keep a depth of the continent's own (`layer(at:lift:)`).
    private var layers: [GridPoint: [CGFloat: SKNode]] = [:]
    private var shownChunks: (low: GridPoint, high: GridPoint)?
    private var feet: [ObjectIdentifier: CGFloat] = [:]
    /// Shadows cast by its scenery on a hill or the sunk shore (`Lighting.Shadow`).
    private var shadows: [Lighting.Shadow] = []
    private var shadowSun = Sun.noon
    /// Debug flag `off=crags+shade+lighting+ambience+sky+ground+variation+sea`: those layers left
    /// out, to see which one draws something on screen (it found the Valley of Fear's pale patch,
    /// 2026-11-19: the sea's shallows over the ground, `ContinentScene.shallows`).
    static var offForDebug: Set<String> = []
    static func isOffForDebug(_ name: String) -> Bool {
        if GameSettings.devOff.contains(name) { return true }
        #if DEBUG
        return offForDebug.contains(name)
        #else
        return false
        #endif
    }

    /// The shade cast by everything it sets down on flat ground (`CanopyShade`), away from the sun
    /// (`follow`), stopping at its town's wall or fence (`WorldMap.fenceCells`).
    private lazy var canopy = CanopyShade(size: Self.chunkSize, walls: Set(map.fenceCells), map: map) { [unowned self] point in
        self.layer(at: point)
    }
    /// The walls along its borders that come down once you can cross (`placeBorders`): the border,
    /// and what's taken away (a gate's bar, or the whole fence).
    private var gates: [(neighbour: Continent.Neighbour, bar: [SKNode])] = []
    /// The walls still standing along its borders, lit over the dark at a land's edge
    /// (`ContinentScene.liftOutOfTheDark`).
    var closedWalls: [SKNode] { gates.flatMap(\.bar) }
    /// Its scenery tall enough to hide someone: nobody's set down behind it (`SeeThrough`).
    private let see = SeeThrough()
    private static let chunkSize: CGFloat = 400
    /// How far past the screen's edges a chunk is kept (`WorldScene.chunkMargin`).
    private static let chunkMargin: CGFloat = 360
    /// How far over everything that stands on the continent its layers above everything are lifted:
    /// past the deepest anything stands there (`ContinentScene`, about ±25,000).
    private static let above: CGFloat = 40_000
    /// How far its air is lifted (`air`, and the sparkles over a fairy ring or a fountain): with
    /// their own depths (20,000 to 30,000) past the deepest anything stands, and still under the
    /// night's shade over the screen (`Sky`, 43,000), as on a land's own map. Lifted `above`, the
    /// butterflies and sparkles stayed as bright at night as by day (playtesting 2026-10-16).
    private static let airLift: CGFloat = 10_000

    init(def: MapDef, map: WorldMap, plan: LandPlan, tiles: GroundTiles, art: ArtLibrary, session: GameSession, shift: CGVector) {
        self.def = def
        self.map = map
        self.plan = plan
        self.tiles = tiles
        self.art = art
        self.session = session
        self.shift = shift
        world.position = CGPoint(x: shift.dx, y: shift.dy)
        world.zPosition = -shift.dy
        world.stage = self
    }

    /// A layer of its own over everything that stands on the continent, for its air's parts that a
    /// land's scene puts over everything (`Ambience`'s butterflies and clouds' shadows, `Lighting`'s
    /// pools of light and sunbeams, and the particles drifting about): their depths, lifted
    /// `airLift`, keep their order there.
    private(set) lazy var air: SKNode = {
        let node = SKNode()
        node.zPosition = self.shift.dy + Self.airLift
        self.world.addChild(node)
        return node
    }()

    /// A point of its box brought onto the land itself, as `WorldScene.onLand` does: one past an
    /// edge mirrored back in, one off its shape moved in toward its middle.
    func onLand(_ point: CGPoint) -> CGPoint {
        let tile = WorldMap.tileSize
        let grid = WorldMap.unproject(point)
        func fold(_ value: CGFloat, _ length: CGFloat) -> CGFloat {
            value < 0 ? min(length, -value) : value > length ? max(0, 2 * length - value) : value
        }
        var spot = WorldMap.project(CGPoint(x: fold(grid.x, CGFloat(map.columns) * tile), y: fold(grid.y, CGFloat(map.rows) * tile)))
        let middle = map.center(of: map.center)
        for _ in 0..<6 where !map.owns(map.rawCell(at: spot)) {
            spot = CGPoint(x: (spot.x + middle.x) / 2, y: (spot.y + middle.y) / 2)
        }
        return spot
    }

    /// How high its ground stands under a point of its own (a hilltop, a terrace, down the shore).
    func groundHeight(at point: CGPoint) -> CGFloat { map.height(at: point) }

    /// A point of the continent's in its own points.
    func local(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - shift.dx, y: point.y - shift.dy) }

    /// Its tall scenery (signposts, trees, houses) standing in front of a walker whose feet are at
    /// `feet` (its own points) sorted at `depth` (its own depth): over a walker's frame, so a walker
    /// lifted over the edge fog lifts these with it and stays behind them (IMG_8339: the hero drew over
    /// a signpost he stood behind, near the land's edge).
    func scenery(inFrontOf feet: CGPoint, depth: CGFloat) -> [SKSpriteNode] {
        see.standing(over: CGRect(x: feet.x - 22, y: feet.y, width: 44, height: 60), nearerThan: depth)
    }

    /// Sets it all down, a piece at a time (`pause` between them: grading with its own palette).
    /// `step`: says which step it's at (Settings → Developer's frame timing, `ContinentScene.breathe`). The
    /// frame's given back after every step (`pause`): between a dozen of them at once, one frame took 720 ms
    /// (the user's gauges, 2026-11-26).
    /// `pause` is cheap till the frame's slice of time is spent (`ContinentScene.breathe`), so the loops
    /// call it after every piece: every 32 or 40, a swamp's props, each by the water with a reflection
    /// painted, held one frame for 640 ms, frame after frame (the user's gauges, 2026-11-26, Frog Swamp).
    func build(pause: @escaping () async -> Void, step: @escaping (String) -> Void = { _ in }) async {
        func next(_ name: String) async {
            await pause()
            step(name)
        }
        step("water")
        placeLilyPads(plan.lilyPads)
        if !Self.isOffForDebug("water") { placeFloaters(plan.floaters) }
        await next("bridges")
        placeBridges()
        placeHarbors()
        await next("reeds")
        for reed in plan.reeds {
            await pause()
            let node = addScenery(reed)
            // The rocks cast one where the shade can't fall (the user, 2026-11-16: "The rocks in the water
            // should also have the shadows"): a lake and its shore lie sunk.
            if reed.art.hasPrefix("water_rock") || reed.art == "shore_stones" { roundShadow(under: node, at: reed.cell) }
            // The water's pale line round a rock's foot, lapping: brighter and fainter by turns.
            if reed.art.hasPrefix("water_rock") {
                if let line = waterline(for: reed.art, size: node.size, anchor: node.anchorPoint) {
                    line.zPosition = -0.01
                    node.addChild(line)
                    // With a key: in this async function a bare `run` is SKNode's async one, awaiting the
                    // action's end, which a forever action never reaches.
                    line.run(.sequence([.wait(forDuration: .random(in: 0...2)), .repeatForever(.sequence([
                        .fadeAlpha(to: 0.55, duration: 0), .wait(forDuration: 1.1), .fadeAlpha(to: 1, duration: 0), .wait(forDuration: 1.6),
                    ]))]), withKey: "lap")
                }
            }
        }
        await next("falls")
        placeWaterfalls(plan.waterfalls)
        placeCliffFalls(plan.cliffFalls)
        await next("pond motion")
        placePondMotion()
        await next("ground decals")
        placeGroundDecals()
        await next("fence")
        placeFence()
        await next("buildings")
        placeBuildings()
        await next("decor")
        placeDecor(plan.decor)
        await next("npcs")
        placeNPCs(plan.npcs)
        await next("local props")
        for prop in plan.localProps {
            await pause()
            addScenery(prop)
        }
        await next("fairy rings")
        placeFairyRings(plan.fairyRings)
        await next("outcrops")
        for rock in plan.outcrops {
            await pause()
            addScenery(rock)
        }
        await next("props")
        await placeProps(plan.props, seams: plan.seamProps, pause: pause)
        await next("tall grass")
        placeTallGrass()
        await next("roadsides")
        placeRoadsides()
        await next("signposts")
        placeSignposts(plan.signposts)
        await next("crags")
        placeCrags()
        placeTerraceKit()
        await next("plateaus")
        placePlateaus()
        await next("borders")
        placeBorders()
        await next("panes")
        hidePanesBehindScenery()
        await next("into view")
        bringIntoView()
        for npc in npcs { npc.node.settle() }
        await next("crowd")
        // A town's market traders sell what they have today, around your level.
        let market = Crowd.Market(sign: { [weak session] in session?.marketSign(for: $0) },
                                  shout: { [weak session] in session?.marketShout(for: $0) },
                                  level: session.data.hero.level)
        // Your friends who are here now come along among its adventurers (`GameSession.friendsIn`).
        let crowd = Crowd(def: def, map: map, world: world, heroLevel: session.data.hero.level, friends: session.friendsIn(def.id),
                          market: market, locals: plan.locals, hides: { [see, map] in see.hides($0, on: map) })
        // Its locals stand where the plan put them: off to a spot nothing hides, if something does.
        crowd.moveOutOfHiding()
        crowd.onChat = { [weak self, weak session] speaker, text, kind, art, adventurer in
            guard self?.isHere == true else { return }
            session?.postChat(text, from: speaker, kind: kind, art: art, adventurer: adventurer)
        }
        crowd.dares = { [weak session] rival in session?.dares(rival) ?? false }
        self.crowd = crowd
        await next("critters")
        critters = Critters(def.ambience, world: world, map: map, seed: def.id)
        step("done")
    }

    /// What each chest shows now, opened or not (`showChest`).
    private var chestShown: [String: Bool] = [:]

    /// A chest closed in its land's style till it's opened, then open (`ChestLook`); with no closed
    /// drawing for the land, faded while it's empty.
    private func showChest(_ chest: NPCDef, _ node: Walker) {
        let opened = session.isOpened(chest.id)
        guard let closed = ChestLook.closed(in: def, art: art) else {
            if opened == (node.alpha > 0.5) { node.run(.fadeAlpha(to: opened ? 0.35 : 1, duration: 0.3)) }
            return
        }
        guard chestShown[chest.id] != opened else { return }
        chestShown[chest.id] = opened
        node.setCycle(art.walkCycle(opened ? ChestLook.open(in: def, art: art, fallback: chest.art) : closed))
        node.alpha = 1
    }

    /// Whether any of its chunks is in the scene, near the camera (`show`).
    private(set) var onScreen = false

    /// A frame of its life (`player` and `camera` in the continent's points, the screen at
    /// `scale`): its people stroll and its animals mind you as you come near, and its pieces near the
    /// camera are in the scene. Its birds cross the sky only while you're in it (`isHere`). Its people
    /// wait while none of it is near the screen (the speed audit, 2026-11-17: every land round you,
    /// most of them out of sight, walked and found its ways every frame).
    func update(dt: TimeInterval, player: CGPoint, camera: CGPoint, scale: CGFloat, screen: CGSize, isHere: Bool = true) {
        let you = local(player), eye = local(camera)
        if onScreen || isHere { crowd?.update(dt: dt, player: you) }
        FrameTiming.shared.lap("crowd")
        let visible = CGRect(x: eye.x - screen.width / 2 * scale, y: eye.y - screen.height / 2 * scale,
                             width: screen.width * scale, height: screen.height * scale)
        critters?.update(dt: dt, player: you, visible: visible, flocks: isHere) { [map] in map.isWalkable(map.rawCell(at: $0)) }
        FrameTiming.shared.lap("critters")
        show(around: camera, scale: scale, screen: screen)
        FrameTiming.shared.lap("chunks")
        if let grass, isHere || onScreen { wade(through: grass, dt: dt, you: you) }
        FrameTiming.shared.lap("grass")
        let shadeOff = Self.isOffForDebug("shade")
        canopy.setOff(shadeOff)
        if !shadeOff { canopy.draw() }
        FrameTiming.shared.lap("shade")
        coverPanes(dt)
        FrameTiming.shared.lap("panes")
    }

    /// Lays the shade under its scenery away from `sun` (`CanopyShade.follow`).
    func follow(_ sun: Sun) {
        guard !Self.isOffForDebug("shade") else { return }
        canopy.follow(sun)
        if sun != shadowSun {
            shadowSun = sun
            for shadow in shadows { shadow.fall(from: sun) }
        }
    }

    /// Its people's quest marks (`!` news, `?` done), opened chests and beaten bosses, and its
    /// townsfolk turning to watch you pass (`player` in the continent's points), as
    /// `WorldScene.updateNotices` has them. The one nearest you within `reach`, if any, and how near.
    func updateNotices(player: CGPoint, reach: CGFloat) -> (npc: NPCDef, distance: CGFloat)? {
        let you = local(player)
        var nearest: (npc: NPCDef, distance: CGFloat)?
        for npc in npcs {
            npc.node.isNear = npc.node.position.distance(to: you) < Walker.nameRange
            // A chest stands closed in its land's style (`ChestLook`) till it's opened, then open; with no
            // closed drawing for its land, faded while it's empty, and back as something new turns up in it.
            if npc.def.role == .chest { showChest(npc.def, npc.node) }
            // A waystone stands faded while it sleeps, and comes back once its quest wakes it.
            if npc.def.role == .waystone, session.isAwake(npc.def) == (npc.node.alpha < 0.9) {
                npc.node.run(.fadeAlpha(to: session.isAwake(npc.def) ? 1 : 0.55, duration: 0.3))
            }
            if npc.def.role == .boss, session.isBeatenHere(npc.def) {
                if !npc.node.isHidden {
                    SkillEffects.smoke(at: npc.node.position, in: world)
                    npc.node.isHidden = true
                }
                continue
            }
            let notice = session.notice(for: npc.def.id)
            npc.marker.isHidden = notice == nil
            if let notice { npc.marker.setText(notice == .ready ? "?" : "!") }
            let distance = you.distance(to: npc.node.position)
            if distance <= reach, distance < (nearest?.distance ?? .infinity) { nearest = (npc.def, distance) }
            // Townsfolk at their posts turn to watch you pass, and glance around otherwise.
            if !npc.def.role.isObject, npc.def.role != .boss {
                if distance < 130 {
                    npc.node.face(toward: you - npc.node.position)
                } else if Int.random(in: 0..<12) == 0 {
                    npc.node.face(Direction.allCases.randomElement() ?? .down)
                }
            }
        }
        return nearest
    }

    /// Everyone else about it, for the minimap (in its cells): the adventurers walking about (friends
    /// and those spoiling for a fight marked so) and the folk who live here (`WorldScene.minimapDots`).
    func minimapDots(friends: Set<UUID>, party: Set<UUID> = []) -> [GameSession.MinimapDot] {
        let walkers = (crowd?.adventurerPositions ?? []).map { profile, position in
            GameSession.MinimapDot(cell: map.cell(at: position), kind: GameSession.MinimapDot.kind(of: profile, friends: friends, party: party))
        }
        let folk = (crowd?.folkPositions ?? []).map { GameSession.MinimapDot(cell: map.cell(at: $0), kind: .folk) }
        return folk + walkers
    }

    /// Who does what about it, for the minimap's icons (`WorldScene.minimapMarks`): quest givers as
    /// their marks say, the healer, the shop, the smith, the guilds, a chest still to open, a boss
    /// still to beat.
    func minimapMarks() -> [GameSession.MinimapMark] {
        npcs.compactMap { npc -> GameSession.MinimapMark? in
            guard !npc.node.isHidden else { return nil }
            guard let kind = session.minimapKind(for: npc.def) else { return nil }
            return GameSession.MinimapMark(cell: map.cell(at: npc.node.position), kind: kind, art: npc.def.art)
        }
    }

    /// Whoever of its people was tapped at `point` (the continent's): one of its own, by where they
    /// stand (and how high), unless they've gone.
    func npc(tappedAt point: CGPoint) -> (def: NPCDef, node: Walker)? {
        let spot = local(point)
        return npcs.first { !$0.node.isHidden && ($0.node.position + CGVector(dx: 0, dy: 24 + $0.node.lift)).distance(to: spot) < 34 }
            .map { ($0.def, $0.node) }
    }

    // MARK: Seeing through

    /// Moves anyone it set down where a building or tall scenery in front of them hides them (put by
    /// hand behind a shop, or a tree planted before them) to the nearest cell nothing hides
    /// (playtesting 2026-10-31: Spectacle-Maker Fennimore stood behind the shop on Emerald Road,
    /// only his name showing).
    private func bringIntoView() {
        var taken = Set(npcs.map { map.cell(at: $0.node.position) })
        for npc in npcs {
            guard let spot = see.clearSpot(near: npc.node.position, size: npc.node.sprite.size, map: map, taken: taken) else { continue }
            taken.remove(map.cell(at: npc.node.position))
            taken.insert(spot)
            npc.node.position = map.center(of: spot)
            npc.node.zPosition = map.depth(at: npc.node.position)
        }
    }

    // MARK: Chunks

    /// The piece of the land holding what's drawn at `position` (its own points).
    private func chunk(at position: CGPoint) -> SKNode {
        let key = Self.key(position.x, position.y)
        if let known = chunks[key] { return known }
        let node = SKNode()
        chunks[key] = node
        shownChunks = nil
        return node
    }

    /// A layer of the chunk at `position` for things with a depth of the continent's own, not the
    /// land's: the ground's shadows and lily pads (`lift` 0, just over the ground at -100,000), or,
    /// lifted `airLift` or `above`, the sparkles, mist and signs over everything that stands.
    private func layer(at position: CGPoint, lift: CGFloat = 0) -> SKNode {
        let key = Self.key(position.x, position.y)
        if let known = layers[key]?[lift] { return known }
        let node = SKNode()
        // Undoes the land's own depth (`world`'s).
        node.zPosition = shift.dy + lift
        chunk(at: position).addChild(node)
        layers[key, default: [:]][lift] = node
        return node
    }

    private static func key(_ x: CGFloat, _ y: CGFloat) -> GridPoint {
        GridPoint(col: Int((x / chunkSize).rounded(.down)), row: Int((y / chunkSize).rounded(.down)))
    }

    /// Puts its chunks near the camera (`camera` in the continent's points, showing `screen` at
    /// `scale`) in the scene, and takes the rest out (their actions wait).
    func show(around camera: CGPoint, scale: CGFloat, screen: CGSize) {
        let local = CGPoint(x: camera.x - shift.dx, y: camera.y - shift.dy)
        let reach = CGSize(width: screen.width / 2 * scale + Self.chunkMargin, height: screen.height / 2 * scale + Self.chunkMargin)
        let low = Self.key(local.x - reach.width, local.y - reach.height)
        let high = Self.key(local.x + reach.width, local.y + reach.height)
        if let shown = shownChunks, shown.low == low, shown.high == high { return }
        shownChunks = (low, high)
        defer { onScreen = chunks.values.contains { $0.parent != nil } }
        canopy.show(low: low, high: high)
        for (spot, node) in chunks {
            let near = spot.col >= low.col && spot.col <= high.col && spot.row >= low.row && spot.row <= high.row
            if near, node.parent == nil {
                world.addChild(node)
            } else if !near, node.parent != nil {
                node.removeFromParent()
            }
        }
    }

    // MARK: Scenery

    /// A piece of scenery as the plan set it down: its own sprite, or `sprite` (a land next door's,
    /// graded as it is there).
    @discardableResult
    private func addScenery(_ planned: Placement, sprite: SpriteArt? = nil) -> SKSpriteNode {
        var placement = planned
        if sprite == nil, let twin = art.cartoonTwin(planned.art, land: (planned.land ?? def).id) { placement.art = twin }
        var drawn = sprite ?? art.sprite(placement.art)
        // Snow on its top near a snowy land's border, as the ground there is snowed over
        // (`GroundTiles.snowCover`, `ArtLibrary.capped`; the user, 2026-11-25), unless it's a snowy land's
        // own (already drawn in snow) or a building.
        let snowyOwn = (placement.land ?? def).theme.ground.contains("snow")
        if !snowyOwn, art.asset(placement.art)?.kind != "building", drawn.size.height >= 12 {
            let cover = tiles.snowCover(placement.cell)
            let stage = cover > 0.75 ? 3 : cover > 0.45 ? 2 : cover > 0.15 ? 1 : 0
            if stage > 0, let tones = tiles.snowTones(placement.cell) {
                drawn = SpriteArt(texture: art.capped(drawn.texture, stage: stage, tones: tones), size: drawn.size)
            }
        }
        let node = addScenery(drawn, at: placement.cell, nudge: placement.nudge, sway: placement.sway, scale: placement.scale,
                              wind: placement.art)
        reflect(node, picture: drawn.texture, art: placement.art, cell: placement.cell)
        // A cartoon repaint (art/cartoon/props) takes none of what's cut from its pixel twin's picture: the
        // fire, lit windows, smoke holes and lamp-lit edges were all found on the pixel art's own pixels.
        let cartoon = art.isCartoon(placement.art)
        if !cartoon {
            addFire(to: node, art: placement.art)
            addWindows(to: node, art: placement.art, colour: placement.prop?.glow.flatMap { UIColor(hex: $0) })
        }
        if placement.art == "lighthouse" { addBeam(to: node) }
        // A cartoon lamp's glow on its lantern (`lampHeads`), every lamp kind's.
        if cartoon, let head = Self.lampHeads[placement.art] {
            let colour = placement.prop?.glow.flatMap { UIColor(hex: $0) } ?? UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 1)
            addLampGlow(to: node, head: head, colour: colour)
        }
        if placement.art == "brazier" {
            addSmoke(to: node)
        } else if !cartoon, let hole = Self.smokeHoles[placement.art] {
            addSmoke(to: node, from: hole, colour: Self.smokeColours[placement.art])
        }
        // Lit by a lamp nearby at night (`LampLight`): not a light itself, nor what moves in the wind
        // (its picture changes, the light's copy wouldn't).
        if !cartoon, !lamps.isEmpty, node.texture === drawn.texture, node.shader == nil, !lights.contains(placement.art), placement.prop?.glow == nil {
            LampLight.shared.light(node, picture: art.picture(of: drawn.texture), key: "\(placement.art)@\(placement.land?.id ?? def.id)",
                                   from: lamps)
        }
        return node
    }

    /// Where each cartoon lamp's light is (its lantern, flame or jar), as a fraction of its picture from
    /// the top left, measured on art/cartoon/props: the glow goes there, whatever size the picture is
    /// drawn at (Jurgen, 2026-12-10, IMG_8346: a fixed 34 points over the cell's middle put it on the
    /// cartoon street lamp's pole, the old pixel lamp's lantern height).
    static let lampHeads: [String: CGPoint] = [
        "street_lamp": CGPoint(x: 0.47, y: 0.21), "stone_lantern": CGPoint(x: 0.47, y: 0.51),
        "moon_lantern_post": CGPoint(x: 0.6, y: 0.4), "mine_lantern_post": CGPoint(x: 0.71, y: 0.5),
        "firefly_jar_post": CGPoint(x: 0.66, y: 0.59), "spooky_lantern": CGPoint(x: 0.42, y: 0.68),
        "wisp_lantern": CGPoint(x: 0.43, y: 0.54), "tiki_torch": CGPoint(x: 0.47, y: 0.14),
    ]
    /// The pixel street lamp's lantern (art/sprites/street_lamp.png, rows 9 to 16 of 48).
    static let pixelLampHead = CGPoint(x: 0.5, y: 0.26)

    /// A warm glow on `lamp`'s light at `head` (a fraction of its picture from the top left), from the
    /// node as drawn (its size, anchor and scale), just behind it: whoever stands in front hides it,
    /// whoever is behind is lit.
    private func addLampGlow(to lamp: SKSpriteNode, head: CGPoint, colour: UIColor) {
        let frame = lamp.frame
        let x = lamp.xScale < 0 ? 1 - head.x : head.x
        let glow = SKSpriteNode(texture: SoftTextures.glow, size: CGSize(width: 70, height: 50))
        glow.color = colour
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.alpha = 0.35
        glow.position = CGPoint(x: frame.minX + x * frame.width, y: frame.maxY - head.y * frame.height)
        glow.zPosition = lamp.zPosition - 0.5
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.5, duration: 1.4), .fadeAlpha(to: 0.3, duration: 1.4)])))
        (lamp.parent ?? chunk(at: glow.position)).addChild(glow)
    }

    /// Where smoke rises from a building whose picture has a smoke hole or chimney, as a fraction of
    /// its picture from the top left: the yurt's smoke hole at the tip of its cone, the teapot's
    /// spout, the smokehouse's stack, the genie lamp's spout (ChatGPT's drawings, their drawn smoke
    /// cut out so it moves; the user, 2026-11-21: "the smoke needs to be animated", 2026-11-22: "Any
    /// house that has something with smoke needs to be animated"), and the top of every chimney.
    private static let smokeHoles: [String: CGPoint] = [
        "yurt": CGPoint(x: 63.5 / 130, y: 35.0 / 130),
        "teapot_house": CGPoint(x: 110.0 / 130, y: 63.0 / 130),
        "smokehouse": CGPoint(x: 95.0 / 130, y: 28.0 / 130),
        "lamp_house": CGPoint(x: 113.5 / 130, y: 73.0 / 130),
        // Chimneys with nothing coming out (the user, 2026-11-22: "make everything feel more alive"). Those over 130 on
        // ChatGPT's 1:1 redraws (2026-11-27), the acorn's and beekeeper's chimneys new in them.
        "inn": CGPoint(x: 87.5 / 130, y: 16.0 / 130),
        "inn_red": CGPoint(x: 87.5 / 130, y: 16.0 / 130),
        "inn_teal": CGPoint(x: 87.5 / 130, y: 16.0 / 130),
        "thatched_cottage": CGPoint(x: 86.0 / 130, y: 37.0 / 130),
        "painter_studio": CGPoint(x: 91.0 / 130, y: 26.0 / 130),
        "woodcutter_cabin": CGPoint(x: 95.0 / 130, y: 24.0 / 130),
        "stump_house": CGPoint(x: 95.5 / 130, y: 22.0 / 130),
        "ice_fishing_hut": CGPoint(x: 90.5 / 130, y: 29.0 / 130),
        "brick_house": CGPoint(x: 90.0 / 130, y: 25.0 / 130),
        "toymaker_workshop": CGPoint(x: 93.0 / 130, y: 30.0 / 130),
        "stone_townhouse": CGPoint(x: 92.0 / 130, y: 13.0 / 130),
        "coral_house": CGPoint(x: 44.0 / 130, y: 28.0 / 130),
        "snow_cabin": CGPoint(x: 39.0 / 130, y: 31.0 / 130),
        "post_office": CGPoint(x: 36.5 / 130, y: 30.0 / 130),
        "timber_house": CGPoint(x: 95.5 / 130, y: 28.0 / 130),
        "apothecary": CGPoint(x: 97.0 / 130, y: 16.0 / 130),
        "acorn_cottage": CGPoint(x: 81.0 / 130, y: 38.0 / 130),
        "beekeeper_cottage": CGPoint(x: 40.0 / 130, y: 31.0 / 130),
        "emerald_shop": CGPoint(x: 44.0 / 130, y: 23.0 / 130),
        "glass_lantern_shop": CGPoint(x: 86.0 / 130, y: 18.0 / 130),
        // Shiverdell's cauldron, its brew steaming.
        "bubbling_cauldron": CGPoint(x: 16.0 / 32, y: 9.0 / 32),
    ]

    /// A smoke hole's own colour where it isn't grey smoke: the teapot's white steam, the genie
    /// lamp's purple wisp, as drawn.
    private static let smokeColours: [String: UIColor] = [
        "teapot_house": UIColor(white: 0.95, alpha: 1),
        "lamp_house": UIColor(red: 0.66, green: 0.52, blue: 0.8, alpha: 1),
        "bubbling_cauldron": UIColor(red: 0.62, green: 0.85, blue: 0.55, alpha: 1),
    ]

    /// Smoke rising from a fire (a camp's or a lair's brazier, from the top of its picture) or a
    /// building's smoke hole (`hole`, `smokeHoles`): a soft grey puff every half second or so that
    /// drifts up, swells and fades; only while its chunk is in the scene.
    private func addSmoke(to node: SKSpriteNode, from hole: CGPoint? = nil, colour: UIColor? = nil) {
        let top: CGPoint
        if let hole {
            top = CGPoint(x: (hole.x - node.anchorPoint.x) * node.size.width,
                          y: (1 - hole.y - node.anchorPoint.y) * node.size.height)
        } else {
            top = CGPoint(x: 0, y: node.size.height * (1 - node.anchorPoint.y) - 4)
        }
        let puff = SKAction.run { [weak node] in
            guard let node else { return }
            let smoke = SKSpriteNode(texture: SoftTextures.glow, size: CGSize(width: 12, height: 12))
            smoke.color = colour ?? UIColor(white: 0.55, alpha: 1)
            smoke.colorBlendFactor = 1
            smoke.alpha = 0.5
            smoke.position = CGPoint(x: top.x + .random(in: -3...3), y: top.y)
            smoke.zPosition = 0.02
            node.addChild(smoke)
            smoke.run(.sequence([
                .group([.scale(to: .random(in: 2...2.8), duration: 2.4), .moveBy(x: .random(in: 4...12), y: 34, duration: 2.4),
                        .fadeOut(withDuration: 2.4)]),
                .removeFromParent(),
            ]))
        }
        node.run(.repeatForever(.sequence([puff, .wait(forDuration: 0.55, withRange: 0.3)])))
    }

    /// A building's windows lit at night (`tools/window_art.py`, the user, 2026-11-18: "during the
    /// night the lights in houses should be brighter"): its windows' own picture laid over it above
    /// the night's shade (`Sky`, 43 000 up), so they glow as drawn while the house dims; in as it
    /// grows dark and out by day with the lamps' light (`LampLight.follow`).
    /// Each window is a sprite of its own (`windowBoxes`), put out while someone stands in front of
    /// it (`coverPanes`): drawn above the shade, a pane would show over their head (the user,
    /// 2026-11-18: "the lit panes shouldn't be over the hero's head").
    /// A light's own bright parts are cut the same way (a lamp's, a lantern's, a torch's or a
    /// crystal's: `windows_<id>` too), and every one shines a soft glow round it, as real light does
    /// (the user, 2026-11-22: "anything else that could have light in the evening/night should be lit
    /// up. There should also be a soft glow around it"), in the light's own colour (`colour`, its
    /// prop's `glow`) or a lamp's warm one.
    private func addWindows(to node: SKSpriteNode, art id: String, colour: UIColor? = nil) {
        let name = "windows_\(id)"
        guard art.asset(name) != nil else { return }
        let texture = art.sprite(name).texture
        let picture = art.picture(of: texture)
        let width = CGFloat(picture.width), height = CGFloat(picture.height)
        guard width > 0, height > 0 else { return }
        let lit = SKSpriteNode(color: .clear, size: .zero)
        lit.zPosition = 43_100 - node.zPosition
        node.addChild(lit)
        LampLight.shared.follow(lit)
        let sx = node.size.width / width, sy = node.size.height / height
        let left = -node.anchorPoint.x * node.size.width, bottom = -node.anchorPoint.y * node.size.height
        // Crystals glow softer than a window or a flame (the user, 2026-11-25: "a bit too bright and
        // obvious at night"): their lit copy a little dimmer, their glow fainter and closer.
        let mineral = Self.minerals.contains { id.contains($0) }
        var cut = 0
        for box in windowBoxes(of: name, picture: picture) {
            cut += 1
            let part = SKTexture(rect: CGRect(x: box.minX / width, y: 1 - box.maxY / height, width: box.width / width,
                                              height: box.height / height), in: texture)
            part.filteringMode = .nearest
            let pane = SKSpriteNode(texture: part, size: CGSize(width: box.width * sx, height: box.height * sy))
            pane.position = CGPoint(x: left + box.midX * sx, y: bottom + (height - box.midY) * sy)
            if mineral {
                pane.color = .black
                pane.colorBlendFactor = 0.3
            }
            lit.addChild(pane)
            // Its glow: soft light spilling round it, behind it, added to what's under it.
            let reach = max(pane.size.width, pane.size.height) * (mineral ? 0.7 : 1)
            let halo = SKSpriteNode(texture: SoftTextures.glow, size: CGSize(width: pane.size.width * 1.6 + reach * 1.4 + 14,
                                                                             height: pane.size.height * 1.6 + reach * 1.4 + 14))
            halo.color = colour ?? UIColor(red: 1, green: 0.78, blue: 0.45, alpha: 1)
            halo.colorBlendFactor = 1
            halo.blendMode = .add
            halo.alpha = mineral ? 0.2 : 0.42
            halo.position = pane.position
            halo.zPosition = -0.01
            // Steady: a land can hold hundreds of lights (Twilight Woods' glowing mushrooms), each
            // pulsing would cost the frame. Beside its pane, not on it: it stays while the pane fades
            // for someone standing in front (`coverPanes`; the user, 2026-11-25: the glow went too).
            lit.addChild(halo)
            litPanes.append(LitPane(pane: pane, halo: halo, building: node, box: box, picture: picture,
                                    left: left, bottom: bottom, sx: sx, sy: sy, height: height))
            // Where it shows in the land's points, and how far down the screen its building stands.
            let middle = CGPoint(x: node.position.x + pane.position.x * node.xScale, y: node.position.y + pane.position.y)
            panes.append(Pane(node: pane, box: CGRect(x: middle.x - pane.size.width / 2, y: middle.y - pane.size.height / 2,
                                                      width: pane.size.width, height: pane.size.height), foot: node.position.y))
        }
        // Its warm pool of light on the ground at its foot (`addPool`): a street lamp's wide, a house's
        // just before its door and windows. Props that glow (crystals, glowing mushrooms, lanterns) keep
        // to their own glow: a pool under each of a wood's hundreds washed it out (the user, 2026-12-03).
        let glowingProp = colour != nil || (lights.contains(id) && id != "street_lamp")
        if !mineral, !glowingProp, cut > 0 {
            let lamp = id == "street_lamp"
            let size = lamp ? CGSize(width: 170, height: 85) : CGSize(width: min(140, node.size.width * 0.9), height: 42)
            addPool(to: lit, of: node, size: size, colour: lamp ? Self.lampWarm : Self.windowWarm, strength: lamp ? 0.32 : 0.24)
        }
    }

    /// Lamps' and fires' light on the ground (warm amber), and windows' (paler).
    private static let lampWarm = UIColor(red: 1, green: 190 / 255, blue: 110 / 255, alpha: 1)
    private static let windowWarm = UIColor(red: 1, green: 215 / 255, blue: 150 / 255, alpha: 1)

    /// A light's pool on the ground round its foot at night (the user, 2026-12-03: warm pools of
    /// light, then smooth rather than stepped): `SoftTextures.pool`, added to what's under it above the night's shade, in
    /// `lit` (in with the dark, out by day, as its windows are), all at one depth so every pool on
    /// the land draws at once. Under its own lit panes.
    @discardableResult
    private func addPool(to lit: SKNode, of node: SKSpriteNode, size: CGSize, colour: UIColor, strength: CGFloat) -> SKSpriteNode {
        let pool = SKSpriteNode(texture: SoftTextures.pool, size: size)
        pool.position = CGPoint(x: (0.5 - node.anchorPoint.x) * node.size.width, y: 4)
        pool.color = colour
        pool.colorBlendFactor = 1
        pool.blendMode = .add
        pool.alpha = strength
        pool.zPosition = -60
        lit.addChild(pool)
        return pool
    }

    /// A building's lit window: its sprite, where it shows in the land's points, and its building's foot.
    private struct Pane {
        let node: SKSpriteNode
        let box: CGRect
        let foot: CGFloat
    }
    private var panes: [Pane] = []
    private var paneTimer: TimeInterval = 0
    private static let coverKey = "cover"
    /// What's a crystal by its art's name (`addWindows`): lit softer than windows and flames.
    private static let minerals = ["crystal", "spire", "geode", "shard", "ice_cluster", "amethyst"]

    /// Something set down that can stand in front of a lit window (`hidePanesBehindScenery`): its
    /// node and the picture it was set down with.
    private struct Occluder {
        let node: SKSpriteNode
        let picture: CGImage
    }
    private var occluders: [Occluder] = []

    /// A lit window as `addWindows` cut it: its sprite and glow, its building, its box in the windows
    /// picture's pixels (from the top left) and how that picture lies on the building.
    private struct LitPane {
        let pane: SKSpriteNode
        let halo: SKSpriteNode
        let building: SKSpriteNode
        let box: CGRect
        let picture: CGImage
        let left: CGFloat
        let bottom: CGFloat
        let sx: CGFloat
        let sy: CGFloat
        let height: CGFloat
    }
    private var litPanes: [LitPane] = []

    /// Cuts out of each lit window whatever stands in front of it (the user, 2026-11-25: "whenever
    /// another building sits in front of it, it doesn't block the window"): drawn above the night's
    /// shade, a pane showed through a house, a tree or a wall nearer you. Once, after everything is
    /// set down: each pane pixel under an opaque pixel of something sorted in front of its building
    /// is cleared; a pane hidden whole is taken away, and a glow dimmed by how much of its pane is left.
    private func hidePanesBehindScenery() {
        defer {
            litPanes = []
            occluders = []
        }
        guard !litPanes.isEmpty else { return }
        var cache: [ObjectIdentifier: (w: Int, h: Int, bytes: [UInt8])] = [:]
        func pixels(_ image: CGImage) -> (w: Int, h: Int, bytes: [UInt8])? {
            let key = ObjectIdentifier(image)
            if let known = cache[key] { return known }
            guard image.width > 0, image.height > 0,
                  let bytes = PixelImage.pixels(of: image, width: image.width, height: image.height) else { return nil }
            let made = (w: image.width, h: image.height, bytes: bytes)
            cache[key] = made
            return made
        }
        // Whether `o` has an opaque pixel at `point` (in the land's points). Only upright, unscaled ones.
        func covers(_ o: Occluder, _ point: CGPoint) -> Bool {
            let n = o.node
            guard n.xScale == 1, n.yScale == 1, n.size.width > 0, n.size.height > 0 else { return false }
            let u = (point.x - n.position.x) / n.size.width + n.anchorPoint.x
            let v = (point.y - n.position.y) / n.size.height + n.anchorPoint.y
            guard u >= 0, u < 1, v >= 0, v < 1, let px = pixels(o.picture) else { return false }
            let x = Int(u * CGFloat(px.w)), y = Int((1 - v) * CGFloat(px.h))
            guard x >= 0, x < px.w, y >= 0, y < px.h else { return false }
            return px.bytes[(y * px.w + x) * 4 + 3] > 127
        }
        var gone: Set<ObjectIdentifier> = []
        for lit in litPanes {
            let building = lit.building
            guard building.xScale == 1, building.yScale == 1 else { continue }
            func land(_ px: CGFloat, _ py: CGFloat) -> CGPoint {
                CGPoint(x: building.position.x + lit.left + px * lit.sx, y: building.position.y + lit.bottom + (lit.height - py) * lit.sy)
            }
            let a = land(lit.box.minX, lit.box.minY), b = land(lit.box.maxX, lit.box.maxY)
            let area = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            let front = occluders.filter {
                $0.node !== building && $0.node.zPosition > building.zPosition && $0.node.frame.intersects(area)
            }
            guard !front.isEmpty, let own = pixels(lit.picture) else { continue }
            let x0 = Int(lit.box.minX), y0 = Int(lit.box.minY)
            let cols = Int(lit.box.width), rows = Int(lit.box.height)
            guard cols > 0, rows > 0 else { continue }
            var out = [UInt8](repeating: 0, count: cols * rows * 4)
            var shown = 0, total = 0
            for j in 0..<rows {
                for i in 0..<cols {
                    let sx = x0 + i, sy = y0 + j
                    guard sx >= 0, sx < own.w, sy >= 0, sy < own.h else { continue }
                    let source = (sy * own.w + sx) * 4
                    guard own.bytes[source + 3] > 0 else { continue }
                    total += 1
                    let at = land(CGFloat(sx) + 0.5, CGFloat(sy) + 0.5)
                    if front.contains(where: { covers($0, at) }) { continue }
                    shown += 1
                    for c in 0..<4 { out[(j * cols + i) * 4 + c] = own.bytes[source + c] }
                }
            }
            guard shown < total else { continue }
            if shown == 0 {
                lit.pane.removeFromParent()
                lit.halo.removeFromParent()
                gone.insert(ObjectIdentifier(lit.pane))
                continue
            }
            guard let image = PixelImage.make(out, width: cols, height: rows) else { continue }
            let texture = SKTexture(cgImage: image)
            texture.filteringMode = .nearest
            lit.pane.texture = texture
            lit.halo.alpha *= CGFloat(shown) / CGFloat(total)
        }
        if !gone.isEmpty { panes.removeAll { gone.contains(ObjectIdentifier($0.node)) } }
    }
    /// The windows of each windows picture, in its pixels from its top left: panes within two pixels
    /// of each other are one window.
    private var windowBoxCache: [String: [CGRect]] = [:]

    private func windowBoxes(of name: String, picture: CGImage) -> [CGRect] {
        if let known = windowBoxCache[name] { return known }
        let w = picture.width, h = picture.height
        var boxes: [CGRect] = []
        if let pixels = PixelImage.pixels(of: picture, width: w, height: h) {
            var seen = [Bool](repeating: false, count: w * h)
            for y0 in 0..<h {
                for x0 in 0..<w where pixels[(y0 * w + x0) * 4 + 3] > 0 && !seen[y0 * w + x0] {
                    var stack = [(x: x0, y: y0)]
                    seen[y0 * w + x0] = true
                    var minX = x0, maxX = x0, minY = y0, maxY = y0
                    while let spot = stack.popLast() {
                        minX = min(minX, spot.x); maxX = max(maxX, spot.x)
                        minY = min(minY, spot.y); maxY = max(maxY, spot.y)
                        for dy in -2...2 {
                            for dx in -2...2 {
                                let nx = spot.x + dx, ny = spot.y + dy
                                guard nx >= 0, ny >= 0, nx < w, ny < h, !seen[ny * w + nx], pixels[(ny * w + nx) * 4 + 3] > 0 else { continue }
                                seen[ny * w + nx] = true
                                stack.append((x: nx, y: ny))
                            }
                        }
                    }
                    boxes.append(CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
                }
            }
        }
        windowBoxCache[name] = boxes
        return boxes
    }

    /// Puts out the lit windows someone stands in front of (lower on the screen than the building's
    /// foot, their body over the pane), and lights them again once they've moved on. A few times a
    /// second, and only by night.
    private func coverPanes(_ dt: TimeInterval) {
        guard !panes.isEmpty, LampLight.shared.isNight else { return }
        paneTimer -= dt
        guard paneTimer <= 0 else { return }
        paneTimer = 0.12
        let people = Walker.standing(in: world)
        for pane in panes where pane.node.scene != nil {
            let covered = people.contains { at in
                at.y < pane.foot + 2 && CGRect(x: at.x - 13, y: at.y, width: 26, height: 54).intersects(pane.box)
            }
            // Faded, not put out at once (the user, 2026-11-25: it "turns off immediately, which looks
            // weird"), its glow left shining round it.
            let alpha: CGFloat = covered ? 0 : 1
            if pane.node.action(forKey: Self.coverKey) == nil, pane.node.alpha != alpha {
                pane.node.run(.fadeAlpha(to: alpha, duration: 0.3), withKey: Self.coverKey)
            }
        }
    }

    /// A building's fire moving (`tools/fire_art.py`, the user, 2026-11-17: a forge's fire stood
    /// still): its flame's frames, cut from its own picture at its own size, laid over it and played on
    /// a loop, each building from a moment of its own so they don't flicker in step.
    private func addFire(to node: SKSpriteNode, art id: String) {
        let names = (0..<4).map { "fire_\(id)_\($0)" }
        guard names.allSatisfy({ art.asset($0) != nil }) else { return }
        let frames = names.map { art.sprite($0).texture }
        let flame = SKSpriteNode(texture: frames[0], size: node.size)
        flame.anchorPoint = node.anchorPoint
        flame.zPosition = 0.01
        node.addChild(flame)
        let start = TimeInterval.random(in: 0...0.33)
        flame.run(.sequence([.wait(forDuration: start), .repeatForever(.animate(with: frames, timePerFrame: 0.11))]))
        // By night it burns as bright as by day, and glows: the same flame again above the night's
        // shade, as lit windows are (`addWindows`), put out while someone stands in front of it.
        let lit = SKSpriteNode(color: .clear, size: .zero)
        lit.zPosition = 43_100 - node.zPosition
        node.addChild(lit)
        LampLight.shared.follow(lit)
        let bright = SKSpriteNode(texture: frames[0], size: node.size)
        bright.anchorPoint = node.anchorPoint
        lit.addChild(bright)
        bright.run(.sequence([.wait(forDuration: start), .repeatForever(.animate(with: frames, timePerFrame: 0.11))]))
        let halo = SKSpriteNode(texture: SoftTextures.glow, size: CGSize(width: node.size.width * 0.9, height: node.size.height * 0.7))
        halo.position = CGPoint(x: (0.5 - node.anchorPoint.x) * node.size.width, y: (0.3 - node.anchorPoint.y) * node.size.height)
        halo.color = UIColor(red: 1, green: 0.55, blue: 0.2, alpha: 1)
        halo.colorBlendFactor = 1
        halo.blendMode = .add
        halo.alpha = 0.4
        halo.zPosition = -0.01
        lit.addChild(halo)
        halo.run(.repeatForever(.sequence([.fadeAlpha(to: 0.3, duration: 0.5), .fadeAlpha(to: 0.45, duration: 0.4)])))
        // Its pool on the ground, flickering a step now and then (steady with Reduce Motion).
        let pool = addPool(to: lit, of: node, size: CGSize(width: min(160, node.size.width * 1.3), height: 76), colour: Self.lampWarm,
                           strength: 0.34)
        if !UIAccessibility.isReduceMotionEnabled {
            let dim = SKAction.fadeAlpha(to: 0.28, duration: 0.25), bright = SKAction.fadeAlpha(to: 0.36, duration: 0.25)
            pool.run(.repeatForever(.sequence([.wait(forDuration: 0.4, withRange: 0.3), dim, .wait(forDuration: 0.4, withRange: 0.3), bright])))
        }
        // Put out for someone in front only where its flame is (the user, 2026-11-25: the whole
        // building's frame put the forge's fire out while its healer stood anywhere before it).
        var frame = CGRect(x: node.position.x - node.anchorPoint.x * node.size.width, y: node.position.y - node.anchorPoint.y * node.size.height,
                           width: node.size.width, height: node.size.height)
        if let flame = Self.opaqueBounds(art.picture(of: frames[0])) {
            frame = CGRect(x: frame.minX + flame.minX * node.size.width, y: frame.maxY - flame.maxY * node.size.height,
                           width: flame.width * node.size.width, height: flame.height * node.size.height)
        }
        panes.append(Pane(node: bright, box: frame, foot: node.position.y))
    }

    /// Where a picture's opaque pixels lie, as fractions of it from its top left; nil if it has none.
    private static func opaqueBounds(_ image: CGImage) -> CGRect? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let pixels = PixelImage.pixels(of: image, width: w, height: h) else { return nil }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where pixels[(y * w + x) * 4 + 3] > 0 {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX else { return nil }
        return CGRect(x: CGFloat(minX) / CGFloat(w), y: CGFloat(minY) / CGFloat(h),
                      width: CGFloat(maxX - minX + 1) / CGFloat(w), height: CGFloat(maxY - minY + 1) / CGFloat(h))
    }

    /// The lighthouse's light turning at night (the user, 2026-11-22: "make everything feel more
    /// alive"): a glow in its lamp room and a long soft beam swinging round from it, out to the
    /// right, gone as it turns toward you or away, out to the left and back, a turn every six
    /// seconds; above the night's shade and faded in with the dark, as lit windows are.
    private func addBeam(to node: SKSpriteNode) {
        // The lamp room's middle, in the picture's pixels from its top left (130 across, ChatGPT's 1:1 redraw).
        let lamp = CGPoint(x: 65.0 / 130, y: 46.0 / 130)
        let light = SKSpriteNode(color: .clear, size: .zero)
        light.position = CGPoint(x: (lamp.x - node.anchorPoint.x) * node.size.width,
                                 y: (1 - lamp.y - node.anchorPoint.y) * node.size.height)
        light.zPosition = 43_100 - node.zPosition
        node.addChild(light)
        LampLight.shared.follow(light)
        let warm = UIColor(red: 1, green: 0.93, blue: 0.72, alpha: 1)
        let halo = SKSpriteNode(texture: SoftTextures.glow, size: CGSize(width: 56, height: 30))
        halo.color = warm
        halo.colorBlendFactor = 1
        halo.blendMode = .add
        halo.alpha = 0.7
        light.addChild(halo)
        // A soft glow stretched long, brightest a little out from the lamp.
        let beam = SKSpriteNode(texture: SoftTextures.glow, size: CGSize(width: 320, height: 26))
        beam.anchorPoint = CGPoint(x: 0.18, y: 0.5)
        beam.color = warm
        beam.colorBlendFactor = 1
        beam.blendMode = .add
        light.addChild(beam)
        let turn: TimeInterval = 6
        let start = Double.random(in: 0..<1)
        beam.run(.repeatForever(.customAction(withDuration: turn) { beam, elapsed in
            let angle = 2 * Double.pi * (start + Double(elapsed) / turn)
            // Seen from the side: as long as it reaches out across the screen, brighter swinging
            // toward you than away.
            beam.xScale = CGFloat(cos(angle))
            beam.alpha = CGFloat(0.32 + 0.16 * sin(angle))
        }))
        halo.run(.repeatForever(.customAction(withDuration: turn) { halo, elapsed in
            let angle = 2 * Double.pi * (start + Double(elapsed) / turn)
            halo.alpha = CGFloat(0.55 + 0.35 * max(0, sin(angle)))
        }))
    }

    /// What's a light itself, wherever the plan set it down: the street lamp, and every art some land's
    /// props give a glow to. A rest's lamp, a lair's lanterns, a roadside row or a story's decor carry
    /// no glow of their own (`Placement.prop`), and lit by the lamps round them (`LampLight`) a lantern
    /// turned into a pale copy of itself (playtesting 2026-11-21, Starfall Isle's moon lanterns).
    private lazy var lights: Set<String> = {
        var lights: Set<String> = ["street_lamp"]
        for land in Content.shared.maps {
            for prop in land.theme.props where prop.glow != nil { lights.insert(prop.art) }
        }
        return lights
    }()

    /// Its lights at night (`LampLight`): its town's street lamps, where their glow is, and its props
    /// that glow (lanterns, crystals, glowing mushrooms), in their glow's colour.
    private lazy var lamps: [LampLight.Lamp] = {
        var lamps: [LampLight.Lamp] = []
        for decor in plan.streetDecor where decor.art == "street_lamp" {
            lamps.append(LampLight.Lamp(point: map.center(of: decor.cell) + CGVector(dx: 0, dy: 34), color: (r: 1, g: 0.85, b: 0.5)))
        }
        for prop in plan.props + plan.decor + plan.localProps {
            guard let hex = prop.prop?.glow, let color = Lighting.rgb(hex) else { continue }
            lamps.append(LampLight.Lamp(point: map.center(of: prop.cell) + CGVector(dx: 0, dy: 16), color: color))
        }
        return lamps
    }()

    /// As `WorldScene.addScenery`: on its cell, nudged, up on the ground there, shaded on a hill's
    /// shaded side (by the midday sun, for now), moving in the wind if it's a tree or bush with a rig
    /// (`wind`, its art: `WindField`), else swaying if asked.
    @discardableResult
    private func addScenery(_ sprite: SpriteArt, at cell: GridPoint, nudge: CGVector? = nil, sway: Placement.Sway? = nil, scale: CGFloat = 1,
                            wind: String? = nil) -> SKSpriteNode {
        let node = SKSpriteNode(texture: sprite.texture, size: CGSize(width: sprite.size.width * scale, height: sprite.size.height * scale))
        node.anchorPoint = CGPoint(x: 0.5, y: min(0.5, 0.05 + foot(of: sprite.texture)))
        var position = map.base(of: cell)
        if let nudge {
            position.x += nudge.dx
            position.y += nudge.dy
        }
        let ground = position.y
        position.y += map.height(at: map.center(of: cell))
        node.position = position
        node.zPosition = -ground
        // Not a building: its walls are drawn lit already, and it stands on a level its lot was cleared on,
        // so a slope's shade under its one cell (or a face beside it) dimmed the whole house (the user,
        // 2026-12-02: a cottage on a hill by a cave stood out darker).
        if wind.flatMap({ art.asset($0)?.kind }) != "building" {
            // A wide prop takes the brightest light under it: its one foot cell on a cliff's edge put the
            // whole of a tripod on a cave's hill in the steep face's shade (the iOS App Designer, 2026-12-04).
            let reach = max(0, Int((node.size.width / WorldMap.tileSize / 2).rounded(.down)))
            shade(node, standingOn: cell, reach: reach)
        }
        if let wind, art.isCartoon(wind) {
            // A cartoon tree or bush bends in the gusts; a cartoon building, or a prop that isn't a plant (the lands'
            // carts, lanterns, statues), stands still: never its pixel twin's frames, cut from the wrong picture.
            // It bends by `WindField.addBender`: its pixel twin's rig, cut at 3 pixels a point, would have been some
            // 200 MB of frames. A tree's top bows about 4 points, a bush's 2, on the springs the rigged ones use
            // (tools/wind_art.py KINDS).
            if node.colorBlendFactor == 0, art.asset(wind)?.kind != "building", art.isPlant(wind) {
                let bush = node.size.height < 40
                WindField.shared.addBender(node, at: CGPoint(x: position.x + shift.dx, y: position.y + shift.dy),
                                           points: bush ? 2 : 4, period: bush ? 1.0 : 2.2, land: world)
            }
        } else if let wind, let frames = art.windFrames(wind, texture: sprite.texture) {
            // Timed by where it stands on the continent, so the wind runs on across the border.
            WindField.shared.add(node, frames: frames, at: CGPoint(x: position.x + shift.dx, y: position.y + shift.dy), land: world)
        } else if let sway {
            let left = SKAction.rotate(toAngle: sway.lean, duration: sway.duration, shortestUnitArc: true)
            let right = SKAction.rotate(toAngle: -sway.lean, duration: sway.duration, shortestUnitArc: true)
            left.timingMode = .easeInEaseOut
            right.timingMode = .easeInEaseOut
            node.zRotation = sway.start
            node.run(.repeatForever(.sequence([left, right])))
        }
        chunk(at: node.position).addChild(node)
        see.note(node)
        occluders.append(Occluder(node: node, picture: art.picture(of: sprite.texture)))
        // Everything set down on flat ground casts shade, merged and cast away from the sun (on a hill
        // or the sunk shore, a prop with `shadow` keeps its round one: `plant`).
        if map.hillIndex(at: cell) == nil, !map.isSunken(cell) {
            // A building's walls cast it, not a crown's rounds (`CanopyPainter.Caster.walls`).
            canopy.add(node, picture: art.picture(of: sprite.texture),
                       walls: wind.flatMap { art.asset($0)?.kind } == "building" || wind.map(CanopyShade.isRock) == true,
                       flatBase: wind.map { CanopyShade.flatBases.contains($0) } ?? false)
        }
        return node
    }

    /// Darkens scenery on a hill's shaded side with the ground there, as `WorldScene.shade` does, by
    /// the midday sun; one `reach` cells wide in each direction by the lightest of the cells it spans.
    private func shade(_ node: SKSpriteNode, standingOn cell: GridPoint, reach: Int = 0) {
        guard let index = map.hillIndex(at: cell) else { return }
        let hill = map.hills[index]
        let tile = Double(WorldMap.tileSize)
        let ambient = hill.isCrag || hill.hasMountain ? HillLooks.cragShade : HillArt.ambient(rocky: map.rockiness)
        var darkness: Double?
        for dr in -reach...reach {
            for dc in -reach...reach {
                let x = Double(cell.col + dc) + 0.5, y = Double(cell.row + dr) + 0.5, e = 0.25
                let gx = Double(hill.height(atCells: x + e, y) - hill.height(atCells: x - e, y)) / (2 * e)
                let gy = Double(hill.height(atCells: x, y + e) - hill.height(atCells: x, y - e)) / (2 * e)
                let light = HillArt.sunlight(hx: gx / tile / 0.866, hy: gy / tile / 0.866, ambient: ambient, sun: .noon)
                let shadowed = min(1, max(0, (0.15 - light.lambert) / 0.15))
                let here = light.shade < 1 ? Double(1 - light.shade) * (0.6 + 0.4 * shadowed) : 0
                darkness = min(darkness ?? here, here)
            }
        }
        guard let darkness, darkness > 0 else { return }
        node.color = .black
        node.colorBlendFactor = CGFloat(darkness)
    }

    /// How far up its picture a sprite's lowest opaque pixel sits (0...1), so scenery drawn with
    /// empty rows under it stands on its cell (`WorldScene.foot(of:)`).
    private func foot(of texture: SKTexture) -> CGFloat {
        let key = ObjectIdentifier(texture)
        if let known = feet[key] { return known }
        let image = art.picture(of: texture)
        let width = image.width, height = image.height
        var foot: CGFloat = 0
        if width > 0, height > 0,
           let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
           let data = context.data {
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
            // The bitmap's rows run top to bottom, so search up from the last one.
            search: for row in stride(from: height - 1, through: 0, by: -1) {
                for col in 0..<width where pixels[(row * width + col) * 4 + 3] > 127 {
                    foot = CGFloat(height - 1 - row) / CGFloat(height)
                    break search
                }
            }
        }
        feet[key] = foot
        return foot
    }

    /// How deep something lying flat on the ground at `point` sorts, in the land's own depth: on a
    /// hill just over the strip of raised ground it lies on, on the shore over the sunk ground
    /// (`WorldScene.flatZ`); nil elsewhere, where it lies on the ground under everything.
    private func flatZ(at point: CGPoint) -> CGFloat? {
        let cell = map.cell(at: point)
        if map.hillIndex(at: cell) != nil { return HillArt.strip(at: point.y).z + 0.2 }
        if map.isSunken(cell) { return HillArt.strip(at: point.y, depth: HillArt.sunkenDepth).z + 0.2 }
        return nil
    }


    // MARK: What it sets down

    /// The water's pale line where it meets something sitting in it (`rim_<art>`, `tools/float_art.py`): a
    /// sprite the same size and anchor as it, nil if the art has none.
    private func waterline(for id: String, size: CGSize, anchor: CGPoint) -> SKSpriteNode? {
        guard art.asset("rim_" + id) != nil else { return nil }
        let line = SKSpriteNode(texture: art.sprite("rim_" + id).texture, size: size)
        line.anchorPoint = anchor
        return line
    }

    /// Petals, blossoms and leaves floating on the water (`LandPlan.planFloaters`; the user, 2026-11-25,
    /// after ZeFrost's pond): each bobbing a whole pixel down and up again, slowly and in its own time,
    /// over the water's pale line round it, which stays put, so it rides on the water.
    private func placeFloaters(_ floaters: [(cell: GridPoint, drift: CGVector, art: String)]) {
        for floater in floaters {
            let sprite = art.sprite(floater.art)
            let spot = map.center(of: floater.cell) + floater.drift
            let at = CGPoint(x: spot.x.rounded(), y: (spot.y + map.height(at: spot)).rounded())
            let holder = SKNode()
            holder.position = at
            if let line = waterline(for: floater.art, size: sprite.size, anchor: CGPoint(x: 0.5, y: 0.5)) { holder.addChild(line) }
            let node = SKSpriteNode(texture: sprite.texture, size: sprite.size)
            node.zPosition = 0.01
            holder.addChild(node)
            let rise = TimeInterval.random(in: 2.2...3.2), fall = TimeInterval.random(in: 1.8...2.6)
            node.run(.sequence([.wait(forDuration: .random(in: 0...5)), .repeatForever(.sequence([
                .moveBy(x: 0, y: -PondMotion.pixel, duration: 0), .wait(forDuration: fall),
                .moveBy(x: 0, y: PondMotion.pixel, duration: 0), .wait(forDuration: rise),
            ]))]))
            if map.isSunken(floater.cell), let z = flatZ(at: spot) {
                holder.zPosition = z
                chunk(at: holder.position).addChild(holder)
            } else {
                holder.zPosition = -99_000
                layer(at: holder.position).addChild(holder)
            }
        }
    }

    /// The cartoon ground's variety (the designers' Gumdrop review 10 and 12, 2026-12-10; AD1's Meadow spec): soft
    /// cool and warm zones over the grass from one slow world field (`CartoonGround.zone`, up to `zoneStrength`),
    /// and loose top-down decals on plain grass (moss, lush tufts and leaves mostly in the cool zones; flowers, dirt
    /// and pebbles sparse in the warm), at most one in a 2 × 2 cell block, kept a cell clear of roads, water and
    /// buildings. Only where the land's decals are drawn; flat ground only (not hills or the sunk shore).
    /// How strongly the ground's cool and warm zones tint it at their hearts (the Designer, 2026-12-10: 0.30/0.25 barely
    /// showed on Gumdrop's purple, "push the cool/warm field to about 0.4").
    private static let zoneStrength = 0.40
    /// A decal's final opacity and the share of its picks kept. Review 13's outlined moss and leaves (AD2, 2026-12-10):
    /// about 85% and sparse, so they read as ground detail rather than placed objects.
    private static let decalLook: [String: (alpha: CGFloat, keep: Double)] = [
        "decal_moss": (0.85, 0.5),
        "decal_leaves": (0.85, 0.5),
    ]

    private func placeGroundDecals() {
        let land = def.id
        let cool = ["decal_moss", "decal_lush", "decal_leaves"].compactMap { name in CartoonGround.decal(name, land: land).map { (name, $0) } }
        let warm = ["decal_flowers", "decal_dirt", "decal_pebbles"].compactMap { name in CartoonGround.decal(name, land: land).map { (name, $0) } }
        guard !cool.isEmpty || !warm.isEmpty else { return }
        let origin = Continent.origin(of: def) ?? GridPoint(col: 0, row: 0)
        let square = def.town != nil ? map.townSquare : nil
        func inSquare(_ cell: GridPoint) -> Bool {
            guard let square else { return false }
            return cell.col >= square.origin.col - 1 && cell.col < square.origin.col + square.width + 1
                && cell.row >= square.origin.row - 1 && cell.row < square.origin.row + square.height + 1
        }
        func grass(_ cell: GridPoint) -> Bool {
            guard map.owns(cell) else { return false }
            let kind = map.ground[cell.row][cell.col]
            return (kind == .ground || kind == .accent) && !inSquare(cell) && map.hillIndex(at: cell) == nil && !map.isSunken(cell)
        }
        func clear(_ cell: GridPoint) -> Bool {
            guard grass(cell), !map.nearBuilding(cell, reach: 0) else { return false }
            for dr in -1...1 { for dc in -1...1 where !grass(GridPoint(col: cell.col + dc, row: cell.row + dr)) { return false } }
            return true
        }
        // Laid flat in the ground's own plane, as its tiles are (`WorldMap.project`: turned an eighth and squashed to
        // half its height), one plane in each chunk's layer.
        var planes: [GridPoint: SKNode] = [:]
        func lay(_ node: SKNode, grid: CGPoint) {
            let spot = WorldMap.project(grid)
            let key = Self.key(spot.x, spot.y)
            let plane: SKNode
            if let known = planes[key] { plane = known } else {
                let squash = SKNode()
                squash.yScale = 0.5
                squash.zPosition = -99_950
                let turn = SKNode()
                turn.zRotation = .pi / 4
                squash.addChild(turn)
                layer(at: spot).addChild(squash)
                planes[key] = turn
                plane = turn
            }
            node.position = grid
            plane.addChild(node)
        }
        // The zones' tint: a sprite a block of 8 × 8 cells, 4 pixels a cell, smoothed, clear off the grass.
        let block = 8, per = 4, side = block * per
        let tile = WorldMap.tileSize
        for by in stride(from: 0, to: map.rows, by: block) {
            for bx in stride(from: 0, to: map.columns, by: block) {
                var pixels = [UInt8](repeating: 0, count: side * side * 4)
                var any = false
                for py in 0..<side {
                    for px in 0..<side {
                        let fx = Double(bx) + (Double(px) + 0.5) / Double(per) - 0.5
                        let fy = Double(by) + (Double(side - 1 - py) + 0.5) / Double(per) - 0.5
                        let cell = GridPoint(col: Int((fx + 0.5).rounded(.down)), row: Int((fy + 0.5).rounded(.down)))
                        guard grass(cell) else { continue }
                        let z = CartoonGround.zone(x: fx + Double(origin.col), y: fy + Double(origin.row))
                        func ease(_ v: Double) -> Double { let t = max(0, min(1, (v - 0.05) / 0.6)); return t * t * (3 - 2 * t) }
                        let (rgb, alpha): ((Double, Double, Double), Double) = z < 0
                            ? ((0.16, 0.40, 0.44), ease(-z) * Self.zoneStrength)
                            : ((1.0, 0.86, 0.46), ease(z) * Self.zoneStrength)
                        guard alpha > 0.004 else { continue }
                        any = true
                        let k = (py * side + px) * 4
                        pixels[k] = UInt8((rgb.0 * alpha * 255).rounded())
                        pixels[k + 1] = UInt8((rgb.1 * alpha * 255).rounded())
                        pixels[k + 2] = UInt8((rgb.2 * alpha * 255).rounded())
                        pixels[k + 3] = UInt8((alpha * 255).rounded())
                    }
                }
                guard any, let provider = CGDataProvider(data: Data(pixels) as CFData),
                      let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                          provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { continue }
                let texture = SKTexture(cgImage: image)
                texture.filteringMode = .linear
                let node = SKSpriteNode(texture: texture, size: CGSize(width: CGFloat(block) * tile, height: CGFloat(block) * tile))
                node.anchorPoint = .zero
                node.zPosition = 0.5
                lay(node, grid: CGPoint(x: CGFloat(bx) * tile, y: CGFloat(by) * tile))
            }
        }
        // The decals: one block of 2 × 2 cells at a time, its chance by the zone.
        for row in stride(from: 0, to: map.rows, by: 2) {
            for col in stride(from: 0, to: map.columns, by: 2) {
                let wc = col + origin.col, wr = row + origin.row
                let z = CartoonGround.zone(col: wc, row: wr)
                let chance = z < 0 ? 0.16 + 0.30 * (-z) : max(0.05, 0.16 - 0.14 * z)
                guard Double(CartoonGround.pick(1_000, col: wc &* 3, row: wr &* 5)) / 1_000 < chance else { continue }
                let cell = GridPoint(col: col + CartoonGround.pick(2, col: wc, row: wr &+ 11), row: row + CartoonGround.pick(2, col: wc &+ 13, row: wr))
                guard clear(cell) else { continue }
                let coolPick = Double(CartoonGround.pick(1_000, col: wc &+ 7, row: wr &+ 3)) / 1_000 < (z < 0 ? 0.85 : 0.25)
                let set = (coolPick && !cool.isEmpty) || warm.isEmpty ? cool : warm
                let (name, texture) = set[CartoonGround.pick(set.count, col: wc &+ 17, row: wr &+ 19)]
                let look = Self.decalLook[name] ?? (alpha: 1, keep: 1)
                guard look.keep >= 1 || Double(CartoonGround.pick(1_000, col: wc &+ 37, row: wr &+ 41)) / 1_000 < look.keep else { continue }
                let node = SKSpriteNode(texture: texture, size: CGSize(width: texture.size().width / 3, height: texture.size().height / 3))
                node.alpha = look.alpha
                let jitter = CGVector(dx: CGFloat(CartoonGround.pick(17, col: wc, row: wr &+ 23)) - 8,
                                      dy: CGFloat(CartoonGround.pick(17, col: wc &+ 29, row: wr)) - 8)
                if CartoonGround.pick(2, col: wc &+ 31, row: wr) == 1 { node.xScale = -1 }
                node.zPosition = 0
                lay(node, grid: CGPoint(x: (CGFloat(cell.col) + 0.5) * tile + jitter.dx, y: (CGFloat(cell.row) + 0.5) * tile + jitter.dy))
            }
        }
    }

    private func placeLilyPads(_ pads: [(cell: GridPoint, drift: CGVector)]) {
        guard !pads.isEmpty else { return }
        let sprite = art.sprite("lily_pad")
        for (cell, drift) in pads {
            let node = SKSpriteNode(texture: sprite.texture, size: sprite.size)
            let spot = map.center(of: cell) + drift
            // On a lake sunk with the shore, down on its water.
            node.position = CGPoint(x: spot.x, y: spot.y + map.height(at: spot))
            // The water's pale line round it, staying put as it bobs and turns (the user, 2026-11-25).
            let line = waterline(for: "lily_pad", size: sprite.size, anchor: node.anchorPoint)
            line?.position = node.position
            node.run(.repeatForever(.sequence([
                .rotate(toAngle: 0.08, duration: 2.2, shortestUnitArc: true),
                .rotate(toAngle: -0.08, duration: 2.2, shortestUnitArc: true),
            ])))
            // Bobbing a whole pixel down and up again, each in its own time (the pond water article's:
            // down while sin(t + 1.7k) > 0.4, about three eighths of a 5-second turn).
            node.run(.sequence([.wait(forDuration: .random(in: 0...5)), .repeatForever(.sequence([
                .moveBy(x: 0, y: -PondMotion.pixel, duration: 0), .wait(forDuration: 1.85),
                .moveBy(x: 0, y: PondMotion.pixel, duration: 0), .wait(forDuration: 3.15),
            ]))]))
            if map.isSunken(cell), let z = flatZ(at: spot) {
                node.zPosition = z
                chunk(at: node.position).addChild(node)
            } else {
                node.zPosition = -99_000
                layer(at: node.position).addChild(node)
            }
            if let line {
                line.zPosition = node.zPosition - 0.01
                node.parent?.addChild(line)
            }
        }
    }

    /// The water moving on the land's own lakes and rivers (`PondMotion`; not ice or chocolate): along the
    /// near and side shores (down the screen, south and west of the water) a light dash lapping a pixel in
    /// and out every 1.25 seconds, showing a while and gone a while; along the far shore (north and east)
    /// the waterline creeping a pixel up the bank now and then; and out on the open water, a chunk at a
    /// time, glints flickering (one every half second or so) and a drop rippling out every few seconds.
    /// Unseeded: the land's layout stays what it was.
    private func placePondMotion() {
        // The cartoon water moves by itself (`CartoonWater`); the pixel dashes and glints read as specks on it.
        guard !Self.isOffForDebug("water"), CartoonGround.waterField(land: def.id) == nil else { return }
        let water = def.theme.water ?? "tile_water"
        // Nothing laps, glints or rings on ice.
        guard ArtLibrary.isPondWater(water), def.theme.frozen != true else { return }
        // Chocolate's glints and rings in a creamy sheen, not the water's pale blue.
        let tint: UIColor? = water == "tile_water" ? nil : UIColor(red: 1, green: 0.86, blue: 0.7, alpha: 1)
        func make(_ texture: SKTexture) -> SKSpriteNode {
            let node = PondMotion.sprite(texture)
            if let tint {
                node.color = tint
                node.colorBlendFactor = 0.6
            }
            return node
        }
        var cells = map.river
        for lake in map.lakes { cells.formUnion(lake.water) }
        // The small ponds too (the user, 2026-11-25: "Lakes and ponds are too lifeless"): they had none.
        for pond in map.ponds { cells.formUnion(pond) }
        guard !cells.isEmpty else { return }
        let tile = WorldMap.tileSize
        var open: [GridPoint: [(point: CGPoint, cell: GridPoint, shore: Bool)]] = [:]
        for cell in cells.sorted(by: WorldMap.inOrder) where !map.bridgeCells.contains(cell) {
            var shore = false
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let next = GridPoint(col: cell.col + dc, row: cell.row + dr)
                guard map.contains(next), !cells.contains(next) else { continue }
                let ground = map.ground[next.row][next.col]
                guard ground != .water, ground != .sea, ground != .away else { continue }
                shore = true
                // Up the screen is north and east at once: a shore that way is the far bank.
                let far = dc + dr > 0
                guard Double.random(in: 0..<1) < (far ? 0.4 : 0.6) else { continue }
                // Along the edge, toward the land: the near shore's dashes two or three pixels out on
                // the water, the far shore's creep at the waterline.
                let along = Double.random(in: -0.3...0.3), inset = far ? 0.47 : 0.36
                let offset = CGPoint(x: (Double(dc) * inset - Double(dr) * along) * tile, y: (Double(dr) * inset + Double(dc) * along) * tile)
                let point = map.center(of: cell) + CGVector(dx: WorldMap.project(offset).x, dy: WorldMap.project(offset).y)
                if far {
                    let node = make(PondMotion.creep)
                    node.alpha = 0
                    node.run(.sequence([.wait(forDuration: .random(in: 0...6)), .repeatForever(.sequence([
                        .fadeAlpha(to: 1, duration: 0), .wait(forDuration: 2.5, withRange: 2),
                        .fadeAlpha(to: 0, duration: 0), .wait(forDuration: 4, withRange: 4),
                    ]))]))
                    onWater(node, at: point, cell: cell)
                } else {
                    // A pixel out toward the open water and back, as the ring of dashes steps out and in.
                    let toward = WorldMap.project(CGPoint(x: -Double(dc), y: -Double(dr)))
                    let length = max(0.001, (toward.x * toward.x + toward.y * toward.y).squareRoot())
                    let step = CGVector(dx: (toward.x / length * PondMotion.pixel).rounded(), dy: (toward.y / length * PondMotion.pixel).rounded())
                    let node = make(PondMotion.lap)
                    node.alpha = 0
                    node.run(.repeatForever(.sequence([
                        .wait(forDuration: 1.25), .moveBy(x: step.dx, y: step.dy, duration: 0),
                        .wait(forDuration: 1.25), .moveBy(x: -step.dx, y: -step.dy, duration: 0),
                    ])))
                    node.run(.sequence([.wait(forDuration: .random(in: 0...5)), .repeatForever(.sequence([
                        .fadeAlpha(to: 1, duration: 0), .wait(forDuration: 1.5, withRange: 1.5),
                        .fadeAlpha(to: 0, duration: 0), .wait(forDuration: 2, withRange: 2),
                    ]))]))
                    onWater(node, at: point, cell: cell)
                }
            }
            // Down on the water, with its height, for the glints, drops and rings set round it: every
            // cell of it, a shore's kept nearer its middle (only open water's, a pond or a narrow river
            // had none, and no rain fell on it).
            let point = map.center(of: cell)
            open[Self.key(point.x, point.y), default: []].append((CGPoint(x: point.x, y: point.y + map.height(at: point)), cell, shore))
        }
        // Glints and drops, a spawner for each chunk of open water.
        for spots in open.values {
            guard let first = spots.first else { continue }
            let spawner = SKNode()
            onWater(spawner, at: map.center(of: first.cell), cell: first.cell)
            let base = spawner.position
            let places = spots.map { (point: $0.point, reach: $0.shore ? 0.22 : 0.4) }
            let spot: () -> CGPoint = {
                let pick = places[Int.random(in: 0..<places.count)]
                let jitter = WorldMap.project(CGPoint(x: Double.random(in: -pick.reach...pick.reach) * tile,
                                                      y: Double.random(in: -pick.reach...pick.reach) * tile))
                return CGPoint(x: (pick.point.x + jitter.x - base.x).rounded(), y: (pick.point.y + jitter.y - base.y).rounded())
            }
            let glint = SKAction.run { [weak spawner] in
                guard let spawner else { return }
                let node = make(PondMotion.glint[0].texture)
                node.position = spot()
                spawner.addChild(node)
                var steps: [SKAction] = []
                for frame in PondMotion.glint {
                    steps.append(.setTexture(frame.texture))
                    steps.append(.wait(forDuration: frame.time))
                }
                steps.append(.removeFromParent())
                node.run(.sequence(steps))
            }
            let drop = SKAction.run { [weak spawner] in
                guard let spawner, let first = PondMotion.ripple.first else { return }
                let node = make(first)
                node.position = spot()
                spawner.addChild(node)
                node.run(.sequence([.animate(with: PondMotion.ripple, timePerFrame: 0.2), .removeFromParent()]))
            }
            // As lively over a big lake as a small pond: as often for every ten cells of it.
            let busy = max(1, Double(spots.count) / 10)
            // A wavelet drifting across: a light dash, two pixels downwind in steps, then gone.
            let drift = SKAction.run { [weak spawner] in
                guard let spawner else { return }
                let node = make(PondMotion.lap)
                node.position = spot()
                node.alpha = 0.8
                spawner.addChild(node)
                let step = PondMotion.pixel.rounded()
                node.run(.sequence([.wait(forDuration: 0.6), .moveBy(x: step, y: 0, duration: 0), .wait(forDuration: 0.6),
                                    .moveBy(x: step, y: 0, duration: 0), .fadeAlpha(to: 0.45, duration: 0), .wait(forDuration: 0.5),
                                    .removeFromParent()]))
            }
            spawner.run(.repeatForever(.sequence([.wait(forDuration: 0.55 / busy, withRange: 0.6 / busy), glint])))
            spawner.run(.repeatForever(.sequence([.wait(forDuration: 3.5 / busy, withRange: 3 / busy), drop])))
            spawner.run(.repeatForever(.sequence([.wait(forDuration: 0.9 / busy, withRange: 0.8 / busy), drift])))
            // In the rain, drops ring the water many times a second (the user, 2026-11-18).
            let rain = SKAction.run { [weak spawner] in
                guard let spawner, PondMotion.raining, let first = PondMotion.rainRipple.first else { return }
                let node = make(first)
                node.position = spot()
                spawner.addChild(node)
                node.run(.sequence([.animate(with: PondMotion.rainRipple, timePerFrame: 0.12), .removeFromParent()]))
            }
            spawner.run(.repeatForever(.sequence([.wait(forDuration: max(0.03, 0.22 / busy), withRange: max(0.03, 0.25 / busy)), rain])))
        }
    }

    /// How many reflections a land lays (`reflect`): a lake's banks are lined with trees, and each one
    /// has a shader and a mask of its own.
    private static let reflectionsAtMost = 160
    private var reflections = 0

    /// What stands just above the water on screen mirrored in it (after SpriteCook's pond water article,
    /// its reflections; the user, 2026-11-17: "Start on the reflections"): its picture flipped about its
    /// foot and squashed to 0.55, in three of the pond's darkest tones by how bright each pixel is (the
    /// darkest 15% tone 0, below 110 tone 1, the rest 2), always a step darker than the water it lies on,
    /// only where it lies on the land's own water (`GroundTiles.pondTone`, baked in a mask), its rows
    /// shifted a whole pixel by a slow wave in four steps over 2.5 seconds (none in the first 3 rows over
    /// the foot, then one, two past 16), a third of the thing's own colour kept (the user, 2026-11-17: "a
    /// bit of the water color"). Painted into four pictures here: a shader did it, and on a phone it
    /// didn't take and the reflections lay over the land. Not what stands in the water.
    private func reflect(_ node: SKSpriteNode, picture texture: SKTexture, art id: String, cell: GridPoint) {
        // Not on the cartoon water: painted in the pond's pixel tones they lay on it as brown blots.
        guard !Self.isOffForDebug("water"), CartoonGround.waterField(land: def.id) == nil, reflections < Self.reflectionsAtMost, !id.hasPrefix("waterfall"), id != "water_rock", id != "lily_pad",
              map.contains(cell), map.ground[cell.row][cell.col] != .water else { return }
        // Water down the screen from it (south and west) within reach of its reflection.
        var nearWater = false
        for dc in 0...3 where !nearWater {
            for dr in 0...3 where dc + dr > 0 {
                let below = GridPoint(col: cell.col - dc, row: cell.row - dr)
                if map.contains(below), map.ground[below.row][below.col] == .water { nearWater = true; break }
            }
        }
        guard nearWater, tiles.pondColours.count >= 3 else { return }
        let image = art.picture(of: texture)
        let width = image.width, height = image.height
        guard width > 0, height > 0, let pixels = PixelImage.pixels(of: image, width: width, height: height) else { return }
        // Its lowest opaque row, from the top.
        var footRow = -1
        search: for row in stride(from: height - 1, through: 0, by: -1) {
            for col in 0..<width where pixels[(row * width + col) * 4 + 3] > 127 {
                footRow = row
                break search
            }
        }
        guard footRow > 0 else { return }
        let pixelWidth = node.size.width / CGFloat(width), pixelHeight = node.size.height / CGFloat(height)
        let footY = node.position.y - node.anchorPoint.y * node.size.height + CGFloat(height - 1 - footRow) * pixelHeight
        let left = node.position.x - node.anchorPoint.x * node.size.width
        // Where each of its pixels falls in the water, mirrored: the water's tone there (as 32 a step in
        // red), or clear where it isn't water. The water lies down the screen by its depth on a sunk
        // lake: found again from where the ground there lies.
        var mask = [UInt8](repeating: 0, count: width * height * 4)
        var lowest: CGPoint?
        let tile = Double(WorldMap.tileSize)
        for row in 0...footRow {
            let y = footY - (CGFloat(footRow - row) + 0.5) * pixelHeight * Self.squash
            for col in 0..<width {
                let x = left + (CGFloat(col) + 0.5) * pixelWidth
                var grid = WorldMap.unproject(CGPoint(x: x, y: y))
                for _ in 0..<2 {
                    let depth = map.height(at: WorldMap.project(grid))
                    grid = WorldMap.unproject(CGPoint(x: x, y: y - depth))
                }
                guard let tone = tiles.pondTone(atCells: Double(grid.x) / tile, Double(grid.y) / tile) else { continue }
                let o = (row * width + col) * 4
                mask[o] = UInt8(min(7, tone) * 32)
                mask[o + 3] = 255
                if lowest == nil || y < (lowest?.y ?? 0) { lowest = CGPoint(x: x, y: y) }
            }
        }
        guard let lowest else { return }
        // Its brightness's darkest 15%, the cut to its darkest tone.
        var bright: [Double] = []
        for i in stride(from: 0, to: width * height * 4, by: 4) where pixels[i + 3] > 127 {
            bright.append(0.3 * Double(pixels[i]) + 0.59 * Double(pixels[i + 1]) + 0.11 * Double(pixels[i + 2]))
        }
        bright.sort()
        let darkCut = bright.isEmpty ? 0 : bright[bright.count * 15 / 100]
        // Painted here, a picture for each of the wave's four steps, not by a shader on the device:
        // the shader didn't take on a phone, and every reflection showed whole, over the land as
        // well as the water (the user, 2026-11-17: "There are tree reflections that go on on the
        // land"). Each pixel the mask clears stays clear, whatever the GPU does.
        let colours = tiles.pondColours
        let tones = (0..<3).map { k in (r: colours[k].r * 255, g: colours[k].g * 255, b: colours[k].b * 255) }
        var steps: [SKTexture] = []
        for step in 0..<4 {
            let turn = Double(step) * Double.pi / 2
            var out = [UInt8](repeating: 0, count: width * height * 4)
            for row in 0...footRow {
                // How far above its foot this row of the picture is, and how far the wave moves it.
                let down = Double(footRow - row) + 0.5
                let reach = (down >= 3 ? 1.0 : 0) + (down >= 16 ? 1.0 : 0)
                let aside = Int((reach * sin(down * 1.36 - turn) + 0.5).rounded(.down))
                for col in 0..<width {
                    let o = (row * width + col) * 4
                    guard mask[o + 3] > 127 else { continue }
                    let from = min(width - 1, max(0, col - aside))
                    let p = (row * width + from) * 4
                    let alpha = Double(pixels[p + 3])
                    guard alpha > 127 else { continue }
                    let red = Double(pixels[p]) * 255 / alpha, green = Double(pixels[p + 1]) * 255 / alpha
                    let blue = Double(pixels[p + 2]) * 255 / alpha
                    let lum = 0.3 * red + 0.59 * green + 0.11 * blue
                    let band = (lum >= darkCut ? 1 : 0) + (lum >= 110 ? 1 : 0)
                    let shade = max(0, min(Int(mask[o]) / 32 - 1, band))
                    let tone = tones[shade]
                    out[o] = UInt8(min(255, max(0, red * 0.32 + tone.r * 0.68)))
                    out[o + 1] = UInt8(min(255, max(0, green * 0.32 + tone.g * 0.68)))
                    out[o + 2] = UInt8(min(255, max(0, blue * 0.32 + tone.b * 0.68)))
                    out[o + 3] = 255
                }
            }
            guard let picture = PixelImage.make(out, width: width, height: height) else { return }
            let texture = SKTexture(cgImage: picture)
            texture.filteringMode = .nearest
            steps.append(texture)
        }
        reflections += 1
        // Its picture turned over about its foot and squashed, still as the tree stands (not moving
        // in the wind with it: a picture for every frame of the wind was too many), its rows rippling.
        let mirror = SKSpriteNode(texture: steps[0], size: node.size)
        mirror.anchorPoint = CGPoint(x: node.anchorPoint.x, y: CGFloat(height - 1 - footRow) / CGFloat(height))
        mirror.position = CGPoint(x: node.position.x, y: footY)
        mirror.yScale = -Self.squash
        mirror.run(.repeatForever(.animate(with: steps, timePerFrame: 0.625)))
        // Over the water it lies on: on a sunk lake, over its lowest strip of it.
        if let z = flatZ(at: lowest), map.isSunken(map.cell(at: lowest)) {
            mirror.zPosition = z - 0.1
            chunk(at: lowest).addChild(mirror)
        } else {
            mirror.zPosition = -99_020
            layer(at: mirror.position).addChild(mirror)
        }
    }

    /// How much shorter a reflection is than what it mirrors (the article's 0.55).
    private static let squash: CGFloat = 0.55

    /// Sets `node` down on the water at `point` (`cell`'s), as the lily pads are: down on a lake sunk with
    /// the shore, just under the pads.
    private func onWater(_ node: SKNode, at point: CGPoint, cell: GridPoint) {
        node.position = CGPoint(x: point.x.rounded(), y: (point.y + map.height(at: point)).rounded())
        if map.isSunken(cell), let z = flatZ(at: point) {
            node.zPosition = z - 0.05
            chunk(at: node.position).addChild(node)
        } else {
            node.zPosition = -99_010
            layer(at: node.position).addChild(node)
        }
    }

    /// The bridges' posts and rails (`BridgeArt`; their decks lie with the ground).
    private func placeBridges() {
        guard !map.bridges.isEmpty else { return }
        let pixels = art.picture(of: art.tileTexture(def.theme.ground)).width
        for bridge in map.bridges {
            BridgeArt.rails(for: bridge, pixels: pixels, palette: def.theme.palette, in: world) { [map] in map.height(at: $0) }
        }
    }

    /// How far across from its harbor's road its ship lies, up the screen from the pier (cells, its
    /// middle: past the pier's far side and a little water), and how far out along it.
    static let shipAcross: CGFloat = 2.9
    static let shipAlong: CGFloat = 4

    /// Its harbors (`WorldMap.harbors`): a pier of planks out over the sea, a little over the water
    /// (`WorldMap.pierHeight`) on posts, and a ship moored alongside, up the screen from it, rocking
    /// gently, its gangplank down to the pier. You walk aboard at the pier's end
    /// (`Region.Road.boarding`, `ContinentScene.checkCell`).
    private func placeHarbors() {
        let harbors = map.harbors
        guard !harbors.isEmpty else { return }
        let pixels = art.picture(of: art.tileTexture(def.theme.ground)).width
        let tile = WorldMap.tileSize
        for harbor in harbors {
            let road = harbor.road
            guard let pier = road.pier, let first = road.pierCell(along: 1, across: -1),
                  let last = road.pierCell(along: Region.Road.pierLength, across: -1) else { continue }
            let northward = pier == .north || pier == .south, outward = pier == .north || pier == .east
            let a = northward ? first.row : first.col, b = northward ? last.row : last.col
            let bridge = WorldMap.Bridge(kind: .jetty, northward: northward, lane: northward ? first.col : first.row, lanes: 3,
                                         start: min(a, b), end: max(a, b), landsAtStart: outward, landsAtEnd: !outward)
            // Its deck, under whoever walks it: under the lowest of them on the screen.
            var top: CGFloat = 0
            if let picture = BridgeArt.deckPicture(for: bridge, pixels: pixels, palette: def.theme.palette) {
                let texture = SKTexture(cgImage: picture.image)
                texture.filteringMode = .nearest
                let deck = SKSpriteNode(texture: texture, size: CGSize(width: picture.frame.width * tile, height: picture.frame.height * tile))
                deck.anchorPoint = .zero
                deck.position = CGPoint(x: picture.frame.minX * tile, y: picture.frame.minY * tile)
                let flat = ContinentScene.projected(deck)
                flat.position.y = WorldMap.pierHeight
                let frame = picture.frame
                top = [CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.minY),
                       CGPoint(x: frame.minX, y: frame.maxY), CGPoint(x: frame.maxX, y: frame.maxY)]
                    .map { WorldMap.project(CGPoint(x: $0.x * tile, y: $0.y * tile)).y }.max() ?? 0
                flat.zPosition = -top - 1
                world.addChild(flat)
            }
            BridgeArt.rails(for: bridge, pixels: pixels, palette: def.theme.palette, in: world, railed: false) { _ in WorldMap.pierHeight }
            // The ship, behind the pier and all on it.
            let side = northward ? CGVector(dx: 1, dy: 0) : CGVector(dx: 0, dy: 1)
            let out = Self.step(pier)
            let middle = CGPoint(x: CGFloat(road.at.col) + 0.5 + out.dx * Self.shipAlong + side.dx * Self.shipAcross,
                                 y: CGFloat(road.at.row) + 0.5 + out.dy * Self.shipAlong + side.dy * Self.shipAcross)
            let sprite = art.sprite("ship")
            let ship = SKSpriteNode(texture: sprite.texture, size: sprite.size)
            // Drawn lying along the east; its mirror image lies along the north.
            if northward { ship.xScale = -1 }
            ship.position = WorldMap.project(CGPoint(x: middle.x * tile, y: middle.y * tile)) + CGVector(dx: 0, dy: -WorldMap.seaDrop)
            ship.zPosition = -top - 2
            let rise = SKAction.moveBy(x: 0, y: 1.5, duration: 1.9)
            rise.timingMode = .easeInEaseOut
            let lean = SKAction.rotate(byAngle: 0.012, duration: 2.6)
            lean.timingMode = .easeInEaseOut
            ship.run(.repeatForever(.sequence([rise, rise.reversed()])))
            ship.run(.repeatForever(.sequence([lean, lean.reversed(), lean.reversed(), lean])))
            world.addChild(ship)
            placeShipInWater(ship, picture: art.picture(of: sprite.texture), rise: rise)
        }
    }

    /// The ship's shadow on the sea and its reflection in it (the user, 2026-11-20: it sat on the
    /// water with neither): the reflection the ship flipped about its keel, squashed and in the
    /// sea's dark tones, bobbing against it; the shadow a soft dark oval along its hull, away from
    /// the sun. Both only over the sea's cells, so neither lies over the shore by its stern.
    private func placeShipInWater(_ ship: SKSpriteNode, picture: CGImage, rise: SKAction) {
        let width = picture.width, height = picture.height
        guard width > 0, height > 0, let pixels = PixelImage.pixels(of: picture, width: width, height: height) else { return }
        // Its keel: its lowest opaque row, from the top.
        var footRow = height - 1
        search: for row in stride(from: height - 1, through: 0, by: -1) {
            for col in 0..<width where pixels[(row * width + col) * 4 + 3] > 127 {
                footRow = row
                break search
            }
        }
        let tile = WorldMap.tileSize
        let up = CGFloat(height - 1 - footRow) / CGFloat(height)
        let foot = CGPoint(x: ship.position.x, y: ship.position.y + (up - ship.anchorPoint.y) * ship.size.height)
        // The sea's cells round it, as the ground shows them.
        let path = CGMutablePath()
        let middle = map.rawCell(at: CGPoint(x: ship.position.x, y: ship.position.y + WorldMap.seaDrop))
        for dr in -12...12 {
            for dc in -12...12 {
                let cell = GridPoint(col: middle.col + dc, row: middle.row + dr)
                guard !map.contains(cell) || map.ground[cell.row][cell.col] == .sea else { continue }
                let corners = [(0, 0), (1, 0), (1, 1), (0, 1)].map {
                    WorldMap.project(CGPoint(x: CGFloat(cell.col + $0.0) * tile, y: CGFloat(cell.row + $0.1) * tile))
                }
                path.addLines(between: corners)
                path.closeSubpath()
            }
        }
        let mask = SKShapeNode(path: path)
        mask.fillColor = .white
        mask.strokeColor = .white
        mask.lineWidth = 1
        mask.position = CGPoint(x: 0, y: -WorldMap.seaDrop)
        let water = SKCropNode()
        water.maskNode = mask
        water.zPosition = ship.zPosition - 0.5
        // Its shadow, down the screen and a little right of its hull.
        let shadow = SKSpriteNode(texture: PixelShadow.contact, size: CGSize(width: ship.size.width * 0.85, height: 26))
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.35
        shadow.position = CGPoint(x: foot.x + 8, y: foot.y + 2)
        water.addChild(shadow)
        // Its reflection, flipped about its keel.
        let mirror = SKSpriteNode(texture: ship.texture, size: ship.size)
        mirror.anchorPoint = CGPoint(x: 0.5, y: up)
        mirror.position = foot
        mirror.xScale = ship.xScale
        mirror.yScale = -0.55
        mirror.color = UIColor(red: 0.04, green: 0.16, blue: 0.28, alpha: 1)
        mirror.colorBlendFactor = 0.8
        mirror.alpha = 0.45
        mirror.run(.repeatForever(.sequence([rise.reversed(), rise])))
        water.addChild(mirror)
        world.addChild(water)
    }

    /// A step the way `edge` faces, in cells.
    private static func step(_ edge: Edge) -> CGVector {
        switch edge {
        case .east: CGVector(dx: 1, dy: 0)
        case .west: CGVector(dx: -1, dy: 0)
        case .north: CGVector(dx: 0, dy: 1)
        case .south: CGVector(dx: 0, dy: -1)
        }
    }

    private func placeFence() {
        guard !map.fenceCells.isEmpty else { return }
        let before = Set(world.children.map { ObjectIdentifier($0) })
        let stone = def.town?.walls == "stone"
        let placed = TownFence.place(cells: map.fenceCells, map: map, world: world, art: art, stone: stone)
        // A city's stone walls and towers stand tall enough to hide someone too.
        for case let node as SKSpriteNode in world.children where !before.contains(ObjectIdentifier(node)) { see.note(node) }
        // Their shade on the ground away from the sun, as everything's is (the user, 2026-11-18: "The
        // walls also need shadows cast in the floor depending on the light. Same with the gates"): a
        // stone wall as rounds a few points apart all along its line, from each cell's middle to the
        // next one's, its height up; its towers by their outline; every gate (a village's too) by its
        // arch's, laid as bands as a building's are.
        if stone {
            let opened = TownFence.openedEnds(map: map)
            let walled = map.fenceCells.filter { !opened.contains($0) }, fence = Set(walled)
            var feet: [CGPoint] = []
            for cell in walled {
                let middle = map.center(of: cell)
                feet.append(middle)
                for next in [GridPoint(col: cell.col + 1, row: cell.row), GridPoint(col: cell.col, row: cell.row + 1)] where fence.contains(next) {
                    let far = map.center(of: next)
                    for k in 1..<4 {
                        let t = CGFloat(k) / 4
                        feet.append(CGPoint(x: middle.x + (far.x - middle.x) * t, y: middle.y + (far.y - middle.y) * t))
                    }
                }
            }
            canopy.addBlock(feet: feet, height: BorderArt.wallHeight - 6, half: 5, throughWalls: true)
            for tower in placed.towers {
                guard let texture = tower.texture else { continue }
                canopy.add(tower, picture: art.picture(of: texture), throughWalls: true)
            }
        }
        for gate in placed.gates { addGateShade(gate) }
    }

    /// A gate's shade, cast from each of its columns' own feet along its line (`CanopyShade.addGate`).
    private func addGateShade(_ gate: SKNode) {
        if let gate = gate as? SKSpriteNode, let whole = gate.userData?["frontalGate"] {
            // A face-on gate (`TownFence.frontalGate`) casts its whole picture's outline, as a tower does.
            canopy.add(gate, picture: whole as! CGImage, throughWalls: true)
            return
        }
        guard let gate = gate as? SKSpriteNode, let texture = gate.texture,
              let span = (gate.userData?["gateSpan"] as? NSValue)?.cgVectorValue,
              let back = (gate.userData?["gateBack"] as? NSValue)?.cgVectorValue else { return }
        canopy.addGate(gate, picture: texture.cgImage(), span: span, back: back)
    }

    /// The picket fences and low walls along stretches of its roads (`LandPlanner.planRoadsides`),
    /// joined from cell to cell as a town's fence is, each piece in the chunk it stands in.
    private func placeRoadsides() {
        TownFence.placeRoadsides(plan.roadsides, map: map, art: art) { node in
            self.chunk(at: node.position).addChild(node)
            if let sprite = node as? SKSpriteNode { self.see.note(sprite) }
        }
    }

    /// Houses, the street's lamps (glowing) and decor, the terraces' railings, and the land's own
    /// buildings.
    private func placeBuildings() {
        for lot in plan.lots { addScenery(lot) }
        for decor in plan.streetDecor {
            let lamp = addScenery(decor)
            // The pixel street lamp's glow (a cartoon one has its own, from `addScenery`).
            guard decor.art == "street_lamp", !art.isCartoon(decor.art) else { continue }
            addLampGlow(to: lamp, head: Self.pixelLampHead, colour: UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 1))
        }
        placeTerraces()
        for building in plan.buildings { addScenery(building) }
    }

    static let stairSteps = 6

    /// How tall a terrace's balustrade stands (`tools/terrace_art.py` `RAIL`).
    static let railHeight: CGFloat = 14

    /// Stone terraces' balustrades, up on their tops round every edge but the stairs, and a post at
    /// each corner and either side of each stair (`tools/terrace_art.py`; the land's caves keep
    /// `WorldScene.placeTerraces`). Each stretch is one cell's edge, its picture sheared along it as
    /// the walls' are. Those along the front stand in front of whoever is on the edge's cell, those
    /// along the back behind them.
    private func placeTerraces() {
        guard !map.terraces.isEmpty else { return }
        let tile = WorldMap.tileSize
        let southRail = art.sprite("terrace_rail_s").texture, westRail = art.sprite("terrace_rail_w").texture
        let post = art.sprite("terrace_post")
        let up = CGVector(dx: 0, dy: WorldMap.terraceHeight)
        func corner(_ col: Int, _ row: Int) -> CGPoint { WorldMap.project(CGPoint(x: CGFloat(col) * tile, y: CGFloat(row) * tile)) }
        func place(_ texture: SKTexture, from a: CGPoint, to b: CGPoint, front: Bool) {
            let node = SKSpriteNode(texture: texture, size: CGSize(width: abs(b.x - a.x), height: abs(b.y - a.y) + Self.railHeight))
            node.anchorPoint = .zero
            node.position = CGPoint(x: min(a.x, b.x), y: min(a.y, b.y)) + up
            node.zPosition = front ? -min(a.y, b.y) : -max(a.y, b.y)
            chunk(at: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)).addChild(node)
        }
        func standPost(at point: CGPoint) {
            let node = SKSpriteNode(texture: post.texture, size: post.size)
            node.anchorPoint = CGPoint(x: 0.5, y: 0)
            node.position = point + up + CGVector(dx: 0, dy: -2)
            node.zPosition = -point.y + 0.5
            chunk(at: point).addChild(node)
        }
        for terrace in map.terraces {
            let o = terrace.origin
            let last = GridPoint(col: o.col + terrace.width - 1, row: o.row + terrace.height - 1)
            var posts: Set<GridPoint> = [GridPoint(col: o.col, row: o.row), GridPoint(col: last.col + 1, row: o.row),
                                          GridPoint(col: o.col, row: last.row + 1), GridPoint(col: last.col + 1, row: last.row + 1)]
            for col in o.col...last.col {
                // Along the front (south) and the back (north).
                if terrace.heads.contains(GridPoint(col: col, row: o.row)) {
                    posts.insert(GridPoint(col: col, row: o.row))
                    posts.insert(GridPoint(col: col + 1, row: o.row))
                } else {
                    place(southRail, from: corner(col, o.row), to: corner(col + 1, o.row), front: true)
                }
                place(southRail, from: corner(col, last.row + 1), to: corner(col + 1, last.row + 1), front: false)
            }
            for row in o.row...last.row {
                // Along the left (west) and the right (east).
                if terrace.heads.contains(GridPoint(col: o.col, row: row)) {
                    posts.insert(GridPoint(col: o.col, row: row))
                    posts.insert(GridPoint(col: o.col, row: row + 1))
                } else {
                    place(westRail, from: corner(o.col, row), to: corner(o.col, row + 1), front: true)
                }
                place(westRail, from: corner(last.col + 1, row), to: corner(last.col + 1, row + 1), front: false)
            }
            for spot in posts { standPost(at: corner(spot.col, spot.row)) }
        }
    }

    /// A round shadow (`Lighting.Shadow`) under what stands on a hill or on the sunk shore and lakes, where
    /// the shade cast away from the sun isn't laid (`addScenery`), as `plant` gives a prop with `shadow`.
    /// Hides its scenery's shadows on slopes, or shows them again (`Lighting.Shadow.hideForPicture`).
    func hideSlopeShadows(_ hidden: Bool) {
        for shadow in shadows { shadow.hideForPicture(hidden) }
    }

    private func roundShadow(under node: SKSpriteNode, at cell: GridPoint) {
        let layers: [(from: CGFloat, z: CGFloat)]
        if map.hillIndex(at: cell) != nil {
            let strip = HillArt.strip(at: -node.zPosition)
            layers = (0..<3).map { step in
                let start = strip.start - CGFloat(step) * HillArt.stripHeight
                return (from: start + map.height(at: CGPoint(x: node.position.x, y: start)),
                        z: strip.z + CGFloat(step) * HillArt.stripHeight)
            }
        } else if map.isSunken(cell) {
            let strip = HillArt.strip(at: -node.zPosition, depth: HillArt.sunkenDepth)
            layers = [(from: strip.start, z: strip.z)]
        } else {
            return
        }
        let shadow = Lighting.Shadow(under: node, in: chunk(at: node.position), layers: layers)
        shadow.fall(from: shadowSun)
        shadows.append(shadow)
    }

    /// The waterfalls where the rivers spring (`LandPlan.planWaterfalls`): their four frames in turn, the
    /// water running down, and a little spray sparkling over the pool at their foot.
    private func placeWaterfalls(_ planned: [Placement]) {
        guard !planned.isEmpty else { return }
        let frames = ["waterfall", "waterfall_2", "waterfall_3", "waterfall_4"].map { art.sprite($0).texture }
        for fall in planned {
            let node = addScenery(art.sprite(fall.art), at: fall.cell, nudge: fall.nudge, scale: fall.scale)
            node.run(.repeatForever(.animate(with: frames, timePerFrame: 0.11)))
            let spray = node.position + CGVector(dx: 0, dy: 10)
            Ambience.twinkle(around: spray, radius: 20, count: 4, in: layer(at: spray, lift: Self.airLift))
        }
    }

    /// The waterfalls over the terraces' faces (`LandPlan.planCliffFalls`), in three pieces fitted to
    /// each (`tools/waterfall_art.py`): the stream on the level above with its lip, the sheet of water
    /// down the face as tall as the face stands, and the pool at its foot, each in four frames.
    /// Sorted at the foot, in front of the face's own strip and over the level above's.
    private func placeCliffFalls(_ falls: [(foot: CGPoint, lip: CGPoint)]) {
        guard !falls.isEmpty else { return }
        func frames(_ name: String) -> [SKTexture] { ["", "_2", "_3", "_4"].map { art.sprite(name + $0).texture } }
        let tops = frames("cliff_fall_top"), sheets = frames("cliff_fall_sheet"), pools = frames("cliff_fall_pool")
        // The spring pond on the level above that its stream runs out of (the user, 2026-11-25: "there
        // is no water it comes from"), its mouth overlapping the stream's head by a few of its pixels.
        let springs = frames("cliff_fall_spring")
        let topSize = art.sprite("cliff_fall_top").size, springSize = art.sprite("cliff_fall_spring").size
        let overlap = topSize.height * 3 / 12
        let tile = WorldMap.tileSize
        /// A point in cells on the ground (its place on the map) and shown up at its height.
        func spot(_ point: CGPoint) -> (ground: CGPoint, shown: CGPoint) {
            let ground = WorldMap.project(CGPoint(x: point.x * tile, y: point.y * tile))
            return (ground, CGPoint(x: ground.x, y: ground.y + map.height(at: ground)))
        }
        for fall in falls {
            let foot = spot(fall.foot), lip = spot(fall.lip)
            let x = ((foot.shown.x + lip.shown.x) / 2).rounded()
            let z = -foot.ground.y
            let drop = max(8, (lip.shown.y - foot.shown.y).rounded())
            let pieces: [(frames: [SKTexture], size: CGSize, anchor: CGPoint, at: CGPoint, lift: CGFloat)] = [
                (tops, art.sprite("cliff_fall_top").size, CGPoint(x: 0.5, y: 0), CGPoint(x: x, y: foot.shown.y.rounded() + drop - 2), 0.1),
                (sheets, CGSize(width: art.sprite("cliff_fall_sheet").size.width, height: drop), CGPoint(x: 0.5, y: 0),
                 CGPoint(x: x, y: foot.shown.y.rounded()), 0.2),
                (pools, art.sprite("cliff_fall_pool").size, CGPoint(x: 0.5, y: 0.5), CGPoint(x: x, y: foot.shown.y.rounded()), 0.3),
                (springs, springSize, CGPoint(x: 0.5, y: 0), CGPoint(x: x, y: (foot.shown.y.rounded() + drop - 2 + topSize.height - overlap).rounded()), 0.05),
            ]
            for piece in pieces {
                let node = SKSpriteNode(texture: piece.frames[0], size: piece.size)
                node.anchorPoint = piece.anchor
                node.position = piece.at
                node.zPosition = z + piece.lift
                node.run(.repeatForever(.animate(with: piece.frames, timePerFrame: 0.11)))
                chunk(at: foot.shown).addChild(node)
            }
            let spray = foot.shown + CGVector(dx: 0, dy: 6)
            Ambience.twinkle(around: spray, radius: 14, count: 3, in: layer(at: spray, lift: Self.airLift))
        }
    }

    private func placeDecor(_ planned: [Placement]) {
        for decor in planned {
            addScenery(decor)
            if decor.art.contains("fountain") {
                let sparkle = map.center(of: decor.cell) + CGVector(dx: 0, dy: 30)
                Ambience.twinkle(around: sparkle, radius: 30, count: 4, in: layer(at: sparkle, lift: Self.airLift))
            }
        }
    }

    /// The land's people where the plan put them, each with a quest mark over them (hidden till
    /// there's news for you); they stand and idle for now.
    private func placeNPCs(_ planned: [(npc: NPCDef, cell: GridPoint)]) {
        for (npc, cell) in planned {
            let node = Walker(cycle: art.npcWalkCycle(npc, mapID: def.id), label: npc.name)
            node.idles = !npc.role.isObject
            node.tagMode = .onDemand
            if npc.role == .boss { node.motion = IdleMotion.of(art: npc.art) }
            node.position = map.center(of: cell)
            node.zPosition = map.depth(at: node.position)
            let marker = NameTag("!", size: 28)
            marker.position = CGPoint(x: 0, y: node.sprite.size.height + 18)
            marker.zPosition = 6_000
            marker.isHidden = true
            let bob = SKAction.sequence([.moveBy(x: 0, y: 5, duration: 0.4), .moveBy(x: 0, y: -5, duration: 0.4)])
            let pulse = SKAction.sequence([.scale(to: 1.15, duration: 0.4), .scale(to: 1, duration: 0.4)])
            marker.run(.repeatForever(.group([bob, pulse])))
            node.addChild(marker)
            world.addChild(node)
            npcs.append((npc, node, marker))
        }
    }

    /// Circles of mushrooms with a sparkle in the middle, like the ones fairies dance in.
    private func placeFairyRings(_ middles: [GridPoint]) {
        guard let rings = def.theme.fairyRings, !middles.isEmpty else { return }
        let sprite = art.sprite(rings.art)
        for middle in middles {
            let origin = map.center(of: middle)
            for index in 0..<9 {
                let angle = CGFloat(index) / 9 * 2 * .pi
                let node = SKSpriteNode(texture: sprite.texture, size: sprite.size * 0.75)
                node.anchorPoint = CGPoint(x: 0.5, y: 0.1)
                node.position = origin + CGVector(dx: cos(angle) * 52, dy: sin(angle) * 36)
                node.zPosition = -node.position.y
                chunk(at: origin).addChild(node)
            }
            Ambience.twinkle(around: origin, radius: 26, count: 5, in: layer(at: origin, lift: Self.airLift))
        }
    }

    /// The theme's props, and past the lines the land meets the lands beside it along (`Seam`)
    /// theirs, graded as they are there.
    private func placeProps(_ props: [Placement], seams: [Placement], pause: @escaping () async -> Void) async {
        // Its trees' and bushes' wind frames on one texture, so they draw in batches (`packWindFrames`).
        if !Self.isOffForDebug("wind") { await art.packWindFrames(props.map { $0.art }, pause: pause) }
        for prop in props {
            await pause()
            plant(prop)
        }
        var sprites: [String: SpriteArt] = [:]
        for prop in seams {
            await pause()
            guard let land = prop.land else { continue }
            let key = land.id + "|" + prop.art
            let sprite: SpriteArt
            if let known = sprites[key] {
                sprite = known
            } else {
                let own = art.sprite(prop.art)
                let texture = art.gradedTile(prop.art, palette: land.theme.palette).map { image -> SKTexture in
                    let made = SKTexture(cgImage: image)
                    made.filteringMode = art.isCartoon(prop.art) ? .linear : .nearest
                    return made
                } ?? own.texture
                sprite = SpriteArt(texture: texture, size: own.size)
                sprites[key] = sprite
            }
            plant(prop, sprite: sprite)
        }
    }

    /// A prop as its placement says (`WorldScene.plant`): swaying, bobbing, with its shadow and its
    /// glow.
    private func plant(_ planted: Placement, sprite: SpriteArt? = nil) {
        guard let placement = planted.prop else { return }
        let cell = planted.cell
        let node = addScenery(planted, sprite: sprite)
        if placement.bob == true {
            // Unseeded, so the land's layout stays what it was.
            let rise = SKAction.moveBy(x: 0, y: 3, duration: .random(in: 1.3...2))
            rise.timingMode = .easeInEaseOut
            node.run(.repeatForever(.sequence([rise, rise.reversed()])), withKey: "bob")
        }
        // On a hill, the strip it stands on and the two in front, where its shadow and glow reach
        // them (`HillArt.strip(at:)`).
        var layers: [(from: CGFloat, z: CGFloat)] = []
        if map.hillIndex(at: cell) != nil {
            let strip = HillArt.strip(at: -node.zPosition)
            layers = (0..<3).map { step in
                let start = strip.start - CGFloat(step) * HillArt.stripHeight
                return (from: start + map.height(at: CGPoint(x: node.position.x, y: start)),
                        z: strip.z + CGFloat(step) * HillArt.stripHeight)
            }
        }
        if placement.shadow == true {
            if !layers.isEmpty {
                shadows.append(Lighting.Shadow(under: node, in: chunk(at: node.position), layers: layers))
            } else if map.isSunken(cell) {
                // On the shore, over the sunk ground it stands on (`HillArt.sunkenDepth`).
                let strip = HillArt.strip(at: -node.zPosition, depth: HillArt.sunkenDepth)
                shadows.append(Lighting.Shadow(under: node, in: chunk(at: node.position), layers: [(from: strip.start, z: strip.z)]))
            }
            // On flat ground its shade is laid as everything's is (`addScenery`, `CanopyShade`).
        }
        if let hex = placement.glow, let color = UIColor(hex: hex), let glow = planted.glow {
            // A light isn't darkened on a hill's shaded side (`shade`).
            node.colorBlendFactor = 0
            Lighting.glow(behind: node, color: color, in: chunk(at: node.position), alpha: glow.alpha, duration: glow.duration,
                          layers: layers)
        }
    }

    /// A small sign where each road leaves the land, where the plan put it, its words over it
    /// (shown when you come to read it).
    /// Its tall grass bent by you and its people near you, and cut over their legs (`Walker.wade`).
    private func wade(through grass: GrassField, dt: TimeInterval, you: CGPoint) {
        var waders: [GrassField.Wader] = []
        if isHere { waders.append(GrassField.Wader(key: ObjectIdentifier(LandStage.self), feet: you)) }
        for walker in crowd?.walkers ?? [] where walker.position.distance(to: you) < 700 {
            guard grass.grows(near: map.rawCell(at: walker.position)) else {
                walker.wade(nil)
                continue
            }
            waders.append(GrassField.Wader(key: ObjectIdentifier(walker), feet: walker.position))
            walker.wade(grass.cover(feet: walker.position, width: walker.frameWidth))
        }
        grass.update(dt: dt, waders: waders) { map.rawCell(at: $0) }
    }

    /// How much of you the grass in front of you hides (`GrassField.cover`), `point` in the
    /// continent's points; nil out of it.
    func wading(at point: CGPoint, width: Int) -> [CGFloat]? {
        guard let grass else { return nil }
        let feet = local(point)
        guard grass.grows(near: map.rawCell(at: feet)) else { return nil }
        return grass.cover(feet: feet, width: width)
    }

    /// Its tall grass (`GrassField`, theme `tallGrass`) over the patches its layout kept for it
    /// (`WorldMap.tallGrass`), each tuft graded with the land's palette as its ground is.
    private func placeTallGrass() {
        guard let wanted = def.theme.tallGrass, !map.tallGrass.isEmpty, !Self.isOffForDebug("grass") else { return }
        let designs = (0..<4).map { GrassField.frames(of: art.sprite("\(wanted.art)_\($0)").texture) }
        grass = GrassField(cells: map.tallGrass, designs: designs, seed: def.id) { self.chunk(at: $0) }
    }

    private func placeSignposts(_ planned: [(exit: MapDef.Exit, cell: GridPoint)]) {
        for (exit, cell) in planned {
            guard let destination = Content.shared.map(exit.to) else { continue }
            let text = switch map.signWay(for: exit) {
            // Arrows follow the road on screen: north runs up-left, east up-right.
            case .north: "↖ \(destination.name)"
            case .south: "\(destination.name) ↘"
            case .east: "\(destination.name) ↗"
            case .west: "↙ \(destination.name)"
            }
            let post = addScenery(art.sprite("signpost"), at: cell, scale: 1.6)
            let top = map.base(of: cell) + CGVector(dx: 0, dy: post.size.height + 4)
            let label = NameTag(text, color: Nodes.gold, size: 12)
            label.position = top + CGVector(dx: 0, dy: 4)
            label.alpha = 0
            layer(at: top, lift: Self.above).addChild(label)
        }
    }

    /// The crags round a cave's mouth: boulders strewn on the range past the land's edge, and the
    /// mist thickening out past it (`WorldScene.placeCrags`).
    private func placeCrags() {
        guard !map.crags.isEmpty, !Self.isOffForDebug("crags") else { return }
        let tile = WorldMap.tileSize
        let colour = Self.fogColor(from: art.picture(of: art.tileTexture(def.theme.border ?? def.theme.ground)))
        for crag in map.crags {
            let hill = map.hills[crag.hill]
            strewStones(on: hill, inland: crag.inland)
            if let mouth = hill.mouth, mouth.pictured {
                placeMouth(mouth, on: hill, cave: crag.to)
                placeCliffKit(mouth, on: hill)
            }
            // A hill inland stands in the land's own ground: no range past the edge to fade out.
            guard !crag.inland else { continue }
            let length = crag.edge == .north || crag.edge == .south ? map.columns : map.rows
            var span = 0...length
            if map.region != nil, let mouth = hill.mouth {
                let road = Int((crag.edge == .north || crag.edge == .south ? mouth.x : mouth.y).rounded(.down))
                let reach = Int(WorldMap.cragStretch) + 8
                span = max(0, road - reach)...min(length, road + reach)
            }
            let facesYou = crag.edge == .north || crag.edge == .east
            let from: CGFloat = facesYou ? 14 : 13
            let heights = stride(from: span.lowerBound, to: span.upperBound, by: 4).map { along -> CGFloat in
                let cell = map.cell(on: crag.edge, along: along, inward: -Int(from) - 4)
                return hill.height(atCells: Double(cell.col) + 0.5, Double(cell.row) + 0.5)
            }
            let lift = heights.reduce(0, +) / CGFloat(max(1, heights.count))
            func clear(_ alongs: StrideTo<Int>) -> Bool {
                alongs.allSatisfy { along in
                    stride(from: -4, through: -32, by: -7).allSatisfy { inward in
                        !Continent.isLand(map.cell(on: crag.edge, along: along, inward: inward), from: def)
                    }
                }
            }
            let low: CGFloat = clear(stride(from: span.lowerBound - 2, to: span.lowerBound - 22, by: -5)) ? 20 : 0
            let high: CGFloat = clear(stride(from: span.upperBound + 1, to: span.upperBound + 21, by: 5)) ? 20 : 0
            let wide = (CGFloat(span.upperBound - span.lowerBound) + low + high) * tile, deep = 8 * tile, beyond = 8 * tile
            let toward: CGFloat = crag.edge == .north || crag.edge == .west ? 1 : -1
            let off = (high - low) / 2 * tile * toward
            let fog = SKNode()
            let band = SKSpriteNode(texture: Self.fogTexture, color: colour, size: CGSize(width: wide, height: deep))
            band.colorBlendFactor = 1
            let mist = SKSpriteNode(color: colour, size: CGSize(width: wide, height: beyond))
            band.position = CGPoint(x: off, y: (from + 4) * tile)
            mist.position = CGPoint(x: off, y: (from + 8) * tile + beyond / 2)
            let turned = SKNode()
            turned.addChild(band)
            turned.addChild(mist)
            let middle = CGFloat(span.lowerBound + span.upperBound) / 2 * tile
            switch crag.edge {
            case .north: turned.position = CGPoint(x: middle, y: CGFloat(map.rows) * tile)
            case .south: turned.position = CGPoint(x: middle, y: 0); turned.zRotation = .pi
            case .east: turned.position = CGPoint(x: CGFloat(map.columns) * tile, y: middle); turned.zRotation = -.pi / 2
            case .west: turned.position = CGPoint(x: 0, y: middle); turned.zRotation = .pi / 2
            }
            fog.addChild(turned)
            let raised = ContinentScene.projected(fog)
            raised.position.y = lift
            // Over everything that stands, as in the land's own scene (15,000 there).
            raised.zPosition = shift.dy + Self.above + 15_000
            world.addChild(raised)
        }
    }

    /// The cliff kit's stone wall laid over the crag's face either side of a cave's mouth, in the cartoon world
    /// (art/cartoon/cliffs/<land>, `tools/cartoon_cliffs.py`; the Designer, 2026-12-10: the old terraced cobble
    /// wall replaced at every cave entrance). The kit's runs step two cells along the foot a piece at scale 1 and
    /// rise as the face does, so they're scaled to the face's height and laid end to end along its foot line from
    /// where the face stands full height on one side of the mouth to the other, a ground taper at the low end. Each
    /// piece is sorted at its own foot, and whoever stands in front of it is drawn over it (`EntranceLayer`).
    private func placeCliffKit(_ mouth: WorldMap.Hill.Mouth, on hill: WorldMap.Hill) {
        guard DebugLaunch.cartoonWorld, !Self.isOffForDebug("cliffkit") else { return }
        let tile = WorldMap.tileSize
        let toward = WorldMap.project(CGPoint(x: mouth.along.x, y: mouth.along.y))
        // Grid direction that runs to the right on screen.
        let flip: Double = toward.x >= 0 ? 1 : -1
        let e = (x: mouth.along.x * flip, y: mouth.along.y * flip)
        let rising = WorldMap.project(CGPoint(x: e.x, y: e.y)).y > 0
        let land = def.id
        func texture(_ piece: String) -> SKTexture? { Self.cliffTexture(land: land, piece: piece) }
        guard let run = texture(rising ? "run_rising" : "run_falling") else { return }
        func ground(_ t: Double) -> CGFloat {
            hill.height(atCells: mouth.x + e.x * t - mouth.into.x * 0.25, mouth.y + e.y * t - mouth.into.y * 0.25)
        }
        func top(_ t: Double) -> CGFloat {
            hill.height(atCells: mouth.x + e.x * t + mouth.into.x * 1.2, mouth.y + e.y * t + mouth.into.y * 1.2)
        }
        let face = top(0) - ground(0)
        guard face > 24 else { return }
        // Out from the mouth while the face stands near full height over low ground in front of it.
        func reach(_ sign: Double) -> Double {
            var t = 0.0
            while abs(t) < 24 {
                let next = t + 0.25 * sign
                guard top(next) - ground(next) >= face * 0.8 else { break }
                t = next
            }
            return t
        }
        let low = reach(-1), high = reach(1)
        // The rock in a run stands 176 pixels (rising) or 150 (falling) at 3 a point.
        let k = face / (rising ? 176.0 / 3 : 150.0 / 3)
        let footY: CGFloat = rising ? 277 : 156
        let cellsPerRun = 2 * Double(k)
        let count = max(1, Int(((high - low) / cellsPerRun).rounded(.up)))
        // Centre the runs on the face's stretch.
        let start = (low + high) / 2 - Double(count) * cellsPerRun / 2
        let mouthFoot = WorldMap.project(CGPoint(x: mouth.x * tile, y: mouth.y * tile))
        let mouthZ = -mouthFoot.y - 1
        let mouthReach = (mouthFoot.x - Self.mouthWidth * 0.75)...(mouthFoot.x + Self.mouthWidth * 0.75)
        let scale = k / 3
        func screen(_ t: Double) -> CGPoint {
            let p = WorldMap.project(CGPoint(x: (mouth.x + e.x * t) * tile, y: (mouth.y + e.y * t) * tile))
            return CGPoint(x: p.x, y: p.y + ground(t))
        }
        @discardableResult
        func lay(_ texture: SKTexture, topLeft: CGPoint, size factor: CGFloat = 1, from t0: Double, to t1: Double,
                 under: CGFloat = 0, z fixed: CGFloat? = nil) -> SKSpriteNode {
            let source = texture.size()
            let node = SKSpriteNode(texture: texture, size: CGSize(width: source.width * scale * factor,
                                                                    height: source.height * scale * factor))
            node.anchorPoint = CGPoint(x: 0, y: 1)
            node.position = CGPoint(x: topLeft.x.rounded(), y: topLeft.y.rounded())
            let a = screen(t0), b = screen(t1)
            let midFoot = (a.y + b.y) / 2 - (ground(t0) + ground(t1)) / 2
            var z = -midFoot - 1.5 - under
            let span = node.frame.minX...node.frame.maxX
            if span.overlaps(mouthReach) { z = min(z, mouthZ - 0.05 - under) }
            if let fixed { z = fixed }
            node.zPosition = z
            let mid = (t0 + t1) / 2
            entranceLayers.append(EntranceLayer(horizontalReach: (node.frame.minX - 8)...(node.frame.maxX + 8),
                                                gridFoot: CGPoint(x: (mouth.x + e.x * mid) * tile, y: (mouth.y + e.y * mid) * tile),
                                                inward: CGVector(dx: mouth.into.x, dy: mouth.into.y),
                                                characterDepth: z + 0.125 + max(0, under)))
            chunk(at: node.position).addChild(node)
            return node
        }
        // Debug `cavehill`: AD1's cave hill kit (review-03, art/cartoon/cavehill) over a falling range: the
        // live wall's left seam feathered 20 px on both open sides, its right shoulder swapped for the kit's
        // front_right cap and the hill behind covered by the kit's plateau.
        let caveHill = !rising && Self.caveHillOn && Self.caveHillImage("front_right") != nil
        var backZ: CGFloat = 0
        let seamRun = caveHill ? Self.featheredCliff(land: land, piece: rising ? "run_rising" : "run_falling", left: 20, right: 0) : nil
        for i in 0..<count {
            let t0 = start + Double(i) * cellsPerRun, t1 = t0 + cellsPerRun
            let foot = screen(t0)
            let topLeft = CGPoint(x: foot.x, y: foot.y + footY * scale)
            if rising, i == 0, let join = texture("ground_taper_join") {
                // review-04: cut from the board 120 pixels left of and 20 above the first run, in its place.
                lay(join, topLeft: topLeft + CGVector(dx: -120 * scale, dy: 20 * scale), from: t0 - 0.6, to: t1)
                continue
            }
            let laid = lay(i == 0 ? (seamRun ?? run) : run, topLeft: topLeft, from: t0, to: t1)
            if i == 0 { backZ = laid.zPosition }
            if caveHill {
                if i == 0, let taper = Self.featheredCliff(land: land, piece: "taper_left", left: 0, right: 20) {
                    lay(taper, topLeft: topLeft + CGVector(dx: -243 * scale, dy: 46.3 * scale), from: t0 - 1.5, to: t0, under: 0.01)
                }
                if i == count - 1, let cap = Self.caveHillTexture("front_right") {
                    // The cap's own face (x 41: top 17, foot 219) fit to the live face; its feathered left
                    // 56 columns over the run's last ones, its foot on the run's foot line.
                    let capScale = face / (202.0 / 3) / 3
                    let rightX = topLeft.x + run.size().width * scale
                    let alongX = WorldMap.project(CGPoint(x: e.x * tile, y: e.y * tile)).x
                    let tRight = t0 + Double((rightX - foot.x) / max(1, alongX))
                    let capTopLeft = CGPoint(x: rightX - 56 * capScale, y: screen(tRight).y + 226 * capScale)
                    lay(cap, topLeft: capTopLeft, size: capScale / scale, from: tRight - 0.5,
                        to: tRight + Double(cap.size().width * capScale / max(1, alongX)), z: laid.zPosition + 0.01)
                    layCaveHillPlateau(mouth, hill: hill, e: e, from: low - 2, to: high + 2, face: face, under: min(backZ, mouthZ) - 2)
                }
                continue
            }
            if rising, i == count - 1, let shoulder = texture("shoulder_right") {
                // The wall's high end stepping down into the hill: 0.7 the run's size, so its tall left column
                // (x 10, top 24 to foot 275) stands as high as the run's end (x 184, top 14 to foot 184), over it.
                lay(shoulder, topLeft: topLeft + CGVector(dx: 177 * scale, dy: 8.8 * scale), size: 0.7,
                    from: t1 - 0.5, to: t1 + 1.2, z: laid.zPosition + 0.01)
            }
            if !rising, i == 0, let taper = texture("taper_left") {
                // Its tall end (x 253, foot 207) against the run's tenth column, under it.
                lay(taper, topLeft: topLeft + CGVector(dx: -243 * scale, dy: 46.3 * scale), from: t0 - 1.5, to: t0, under: 0.01)
            }
            if !rising, i == count - 1, let shoulder = texture("shoulder_right") {
                // As review-03's board joins it: 0.6 the run's size, 110 pixels right of and below its last run.
                lay(shoulder, topLeft: topLeft + CGVector(dx: 110 * scale, dy: -110 * scale), size: 0.6,
                    from: t1 - 0.5, to: t1 + 1.2, z: laid.zPosition + 0.01)
            }
        }
    }

    /// The kit's pieces for `land`, cut to their ownership clips: in a debug launch from the folder at
    /// `TALES_OF_DORLUNE_GROUNDART` (`<land>/cliffkit/<piece>.png`; art in review stays out of the repo).
    private static var kitTextures: [String: SKTexture] = [:]
    private static func kitTexture(land: String, _ piece: TerraceKit.Piece) -> SKTexture? {
        let key = land + "/" + piece.name
        if let known = kitTextures[key] { return known }
        guard let folder = TerraceKit.folder(land: land),
              let image = UIImage(contentsOfFile: folder + "/" + piece.name + ".png") else { return nil }
        let whole = SKTexture(image: image)
        whole.filteringMode = .linear
        let w = piece.canvas.width
        let texture = SKTexture(rect: CGRect(x: piece.clip.lowerBound / w, y: 0,
                                             width: (piece.clip.upperBound - piece.clip.lowerBound) / w, height: 1), in: whole)
        texture.filteringMode = .linear
        kitTextures[key] = texture
        return texture
    }
    /// A contact shadow's soft band, dark at its top (the kit's foot) and gone 6 points under it.
    private static let kitShadow: SKTexture = {
        let rows = 12
        var bytes = [UInt8](repeating: 0, count: rows * 4)
        for r in 0..<rows {
            let t = Double(r) / Double(rows - 1)
            let a = UInt8((1 - t) * (1 - t) * 255)
            bytes[r * 4] = a; bytes[r * 4 + 1] = a; bytes[r * 4 + 2] = a; bytes[r * 4 + 3] = a
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        let image = CGImage(width: 1, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        return texture
    }()

    /// The review17 modular cliff kit laid along every terraced face that faces you, in the cartoon world (the
    /// designer, decision 5ac718f6, 2026-12-11), as `TerraceKit.plan` lays it out. The shader leaves those faces
    /// to it (`TerraceKit.mask`), so each piece casts its own contact shadow from its foot.
    private func placeTerraceKit() {
        guard DebugLaunch.cartoonWorld, !Self.isOffForDebug("cliffkit") else { return }
        let land = def.id
        guard TerraceKit.isDrawn(land: land) else { return }
        let ink = CartoonGround.cliffColours(land: land)?.ink ?? SIMD3(0.3, 0.16, 0.2)
        let shade = UIColor(red: CGFloat(ink.x), green: CGFloat(ink.y), blue: CGFloat(ink.z), alpha: 1)
        var report: [String] = []
        for hill in map.hills where hill.mouth == nil {
            let plan = TerraceKit.plan(for: hill, land: land)
            report += plan.report
            for face in plan.faces {
                for laid in face.laid {
                    guard let texture = Self.kitTexture(land: land, laid.piece) else { continue }
                    let piece = laid.piece
                    let width = (piece.clip.upperBound - piece.clip.lowerBound) / 3
                    let node = SKSpriteNode(texture: texture, size: CGSize(width: width, height: piece.canvas.height / 3))
                    node.anchorPoint = CGPoint(x: 0, y: 1)
                    node.position = CGPoint(x: laid.leftFoot.x, y: laid.leftFoot.y + piece.left / 3)
                    node.zPosition = -laid.flat - 1.5
                    chunk(at: node.position).addChild(node)
                    // Its contact shadow along its foot, from join to join (a bend's bows 4 points between).
                    let shadow = SKSpriteNode(texture: Self.kitShadow)
                    shadow.color = shade
                    shadow.colorBlendFactor = 1
                    shadow.alpha = 0.4
                    shadow.anchorPoint = CGPoint(x: 0, y: 1)
                    shadow.size = CGSize(width: (width * width + piece.rise * piece.rise).squareRoot(), height: 6)
                    shadow.zRotation = atan2(piece.rise, width)
                    shadow.position = CGPoint(x: laid.leftFoot.x, y: laid.leftFoot.y + 1)
                    shadow.zPosition = node.zPosition - 0.01
                    chunk(at: shadow.position).addChild(shadow)
                }
            }
        }
        if let level = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_KITCONTOUR"].flatMap({ Int($0) }) {
            for hill in map.hills where hill.mouth == nil { drawContours(of: hill, level: level) }
        }
        if let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_KITREPORT"] {
            try? (["land \(land) centre \(map.center.col)_\(map.center.row)"] + report).joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    /// Debug (`TALES_OF_DORLUNE_KITCONTOUR=<level>`): the faces climbing from `level` as two ordered contours over the
    /// ground, the lip (yellow, just under the level above) and the foot (cyan, just over this one), each thick where it
    /// runs along a face and thin where the plateau's edge is a gentle slope, numbered every 88 points from its start
    /// (S); and each traced face's ends: a green ring where it dwindles to the ground, a red cross where it runs on
    /// round the plateau steeper than 45° (a scan break).
    private func drawContours(of hill: WorldMap.Hill, level: Int) {
        guard let stepSize = hill.terrace, stepSize > 0 else { return }
        let step = CGFloat(stepSize), tile = WorldMap.tileSize, c = CGFloat(0.5).squareRoot()
        let n = 8
        let ox = Double(hill.origin.col), oy = Double(hill.origin.row)
        let w = hill.size.columns * n, d = hill.size.rows * n
        func h(_ a: Double, _ b: Double) -> CGFloat { hill.height(atCells: a, b) }
        func screen(_ a: Double, _ b: Double, _ z: CGFloat) -> CGPoint {
            CGPoint(x: CGFloat(a - b) * c * tile, y: CGFloat(a + b + 1) * tile * c * 0.5 + z)
        }
        func contour(_ iso: CGFloat) -> [[(a: Double, b: Double)]] {
            // Marching squares on an eighth-cell grid; segments joined into polylines.
            var segments: [((Double, Double), (Double, Double))] = []
            var values = [CGFloat](repeating: 0, count: (w + 1) * (d + 1))
            for j in 0...d { for i in 0...w { values[j * (w + 1) + i] = h(ox + Double(i) / Double(n), oy + Double(j) / Double(n)) } }
            for j in 0..<d {
                for i in 0..<w {
                    let v = [values[j * (w + 1) + i], values[j * (w + 1) + i + 1], values[(j + 1) * (w + 1) + i + 1], values[(j + 1) * (w + 1) + i]]
                    let corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                    var cuts: [(Double, Double)] = []
                    for e in 0..<4 {
                        let p = v[e], q = v[(e + 1) % 4]
                        guard (p < iso) != (q < iso) else { continue }
                        let t = Double((iso - p) / (q - p))
                        let (pi, pj) = corners[e], (qi, qj) = corners[(e + 1) % 4]
                        cuts.append((ox + (Double(pi) + (Double(qi - pi)) * t) / Double(n), oy + (Double(pj) + Double(qj - pj) * t) / Double(n)))
                    }
                    if cuts.count == 2 { segments.append((cuts[0], cuts[1])) }
                    else if cuts.count == 4 { segments.append((cuts[0], cuts[1])); segments.append((cuts[2], cuts[3])) }
                }
            }
            func key(_ p: (Double, Double)) -> String { String(format: "%.4f_%.4f", p.0, p.1) }
            var byEnd: [String: [Int]] = [:]
            for (k, seg) in segments.enumerated() { byEnd[key(seg.0), default: []].append(k); byEnd[key(seg.1), default: []].append(k) }
            var used = [Bool](repeating: false, count: segments.count)
            var lines: [[(a: Double, b: Double)]] = []
            for k in segments.indices where !used[k] {
                used[k] = true
                var line = [segments[k].0, segments[k].1]
                for forward in [true, false] {
                    while true {
                        let tip = forward ? line[line.count - 1] : line[0]
                        guard let next = byEnd[key(tip)]?.first(where: { !used[$0] }) else { break }
                        used[next] = true
                        let seg = segments[next]
                        let other = key(seg.0) == key(tip) ? seg.1 : seg.0
                        if forward { line.append(other) } else { line.insert(other, at: 0) }
                    }
                }
                if line.count > 4 { lines.append(line.map { (a: $0.0, b: $0.1) }) }
            }
            // Ordered left to right on screen by where each starts.
            return lines.map { l in
                let p0 = screen(l[0].a, l[0].b, iso), p1 = screen(l[l.count - 1].a, l[l.count - 1].b, iso)
                return p0.x <= p1.x ? l : l.reversed()
            }
        }
        let lipIso = CGFloat(level + 1) * step - 3, footIso = CGFloat(level) * step + 3
        var traced: [(kind: String, line: Int, label: Int, p: CGPoint, face: Bool)] = []
        for (iso, colour) in [(lipIso, UIColor.yellow), (footIso, UIColor.cyan)] {
            for (number, line) in contour(iso).enumerated() {
                var walked: CGFloat = 0, nextLabel: CGFloat = 88
                for k in 1..<line.count {
                    let p = line[k - 1], q = line[k]
                    let a = screen(p.a, p.b, iso), b = screen(q.a, q.b, iso)
                    // A face here: the ground climbs a level within half a cell of the contour.
                    let ma = (p.a + q.a) / 2, mb = (p.b + q.b) / 2
                    let gx = h(ma + 0.25, mb) - h(ma - 0.25, mb), gy = h(ma, mb + 0.25) - h(ma, mb - 0.25)
                    let steep = (gx * gx + gy * gy).squareRoot() * 2 > step * 0.9
                    let path = CGMutablePath(); path.move(to: a); path.addLine(to: b)
                    let seg = SKShapeNode(path: path)
                    seg.strokeColor = colour; seg.lineWidth = steep ? 3 : 1; seg.alpha = steep ? 1 : 0.6
                    seg.zPosition = 100_000
                    chunk(at: a).addChild(seg)
                    walked += hypot(b.x - a.x, b.y - a.y)
                    traced.append((iso == lipIso ? "lip" : "foot", number, Int(walked / 88), b, steep))
                    if k == 1 || walked >= nextLabel {
                        let label = SKLabelNode(text: k == 1 ? "S\(number)" : "\(Int(nextLabel / 88))")
                        if k > 1 { nextLabel += 88 }
                        label.fontName = "Menlo-Bold"; label.fontSize = 7; label.fontColor = colour
                        label.position = CGPoint(x: b.x, y: b.y + (iso == lipIso ? 3 : -9))
                        label.zPosition = 100_001
                        chunk(at: b).addChild(label)
                    }
                }
            }
        }
        for end in TerraceKit.plan(for: hill, land: def.id).ends where end.level == level {
            let mark: SKShapeNode
            if end.continues {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: -5, y: -5)); path.addLine(to: CGPoint(x: 5, y: 5))
                path.move(to: CGPoint(x: -5, y: 5)); path.addLine(to: CGPoint(x: 5, y: -5))
                mark = SKShapeNode(path: path); mark.strokeColor = .red
            } else {
                mark = SKShapeNode(circleOfRadius: 5); mark.strokeColor = .green
            }
            mark.lineWidth = end.kitted ? 3 : 1.5
            mark.position = CGPoint(x: end.x, y: end.y + 22)
            mark.zPosition = 100_002
            chunk(at: mark.position).addChild(mark)
        }
        // Each tracer column's actual lip (magenta) and foot (orange) at this level: the face's true top on screen,
        // which on a face climbing two levels stands above the yellow iso.
        for col in TerraceKit.plan(for: hill, land: def.id).columns {
            for k in col.crossings where k.level == level {
                let lip = CGPoint(x: col.x, y: CGFloat(k.sTop) * tile * c * 0.5 + k.topZ), foot = CGPoint(x: col.x, y: k.flat + k.footZ)
                for (p, colour) in [(lip, UIColor.magenta), (foot, UIColor.orange)] {
                    let dot = SKShapeNode(rectOf: CGSize(width: 3, height: 3))
                    dot.fillColor = colour; dot.strokeColor = .black; dot.lineWidth = 0.5
                    dot.position = p; dot.zPosition = 100_003
                    chunk(at: p).addChild(dot)
                }
            }
        }
        if let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_KITCONTOURDUMP"] {
            Self.contourDump += connectorDump(plan: TerraceKit.plan(for: hill, land: def.id), level: level, step: step, traced: traced)
            if let data = try? JSONSerialization.data(withJSONObject: Self.contourDump, options: [.prettyPrinted, .sortedKeys]) {
                try? data.write(to: URL(fileURLWithPath: path))
            }
        }
    }

    private static var contourDump: [[String: Any]] = []

    /// Debug (`TALES_OF_DORLUNE_KITCONTOURDUMP=<file>`): for each face at `level` long enough for the kit that runs on
    /// past its right end, what a connector there has to fit: the traced lip and foot contours past that end, each
    /// tracer column's actual foot and lip, and the two columns it joins, in 3 px a point from the face's last foot
    /// (x right, y down, as a drawing's pixels).
    private func connectorDump(plan: TerraceKit.Plan, level: Int, step: CGFloat, traced: [(kind: String, line: Int, label: Int, p: CGPoint, face: Bool)]) -> [[String: Any]] {
        let tile = WorldMap.tileSize, c = CGFloat(0.5).squareRoot()
        func footY(_ k: TerraceKit.Crossing) -> CGFloat { k.flat + k.footZ }
        func lipY(_ k: TerraceKit.Crossing) -> CGFloat { CGFloat(k.sTop) * tile * c * 0.5 + k.topZ }
        func kind(_ rise: CGFloat) -> String { rise >= step * 0.6 ? "face" : rise >= step * 0.2 ? "low face" : "ramp" }
        var out: [[String: Any]] = []
        let level0 = plan.chains.filter { $0.level == level }
        for chain in level0 where chain.continuesAfter && chain.points.count > 1
            && chain.points[chain.points.count - 1].x - chain.points[0].x >= TerraceKit.capLeft.width + TerraceKit.capRight.width {
            let last = chain.points[chain.points.count - 1]
            let ox = last.x, oy = footY(last.c)
            func local(_ x: CGFloat, _ y: CGFloat) -> [Double] { [Double(((x - ox) * 3).rounded()), Double(((oy - y) * 3).rounded())] }
            let next = level0.filter { $0.points[0].x > ox }.min(by: { $0.points[0].x < $1.points[0].x })
            let reach = (next.map { $0.points[$0.points.count - 1].x } ?? ox + 264) + 22
            let window = (ox - 66)...max(ox + 660, reach)
            func column(_ x: CGFloat, _ k: TerraceKit.Crossing) -> [String: Any] {
                ["x_pt": Double(x), "foot": local(x, footY(k)), "lip": local(x, lipY(k)), "kit_foot_line": local(x, k.y),
                 "rise_pt": Double(k.rise.rounded()), "class": kind(k.rise)]
            }
            var columns: [[String: Any]] = []
            for col in plan.columns where window.contains(col.x) {
                for k in col.crossings where k.level == level {
                    var entry = column(col.x, k)
                    let owner = level0.firstIndex { ch in ch.points.contains { $0.x == col.x && $0.c.sFoot == k.sFoot } }
                    entry["chain"] = owner.map { level0[$0].points[0].x == chain.points[0].x ? "this face" : String(format: "face from x %.0f", Double(level0[$0].points[0].x)) } ?? "none (too faint to chain)"
                    columns.append(entry)
                }
            }
            func contour(_ name: String) -> [[String: Any]] {
                traced.filter { $0.kind == name && window.contains($0.p.x) && abs($0.p.y - oy) < 160 }
                    .map { ["line": "S\($0.line)", "label": $0.label, "at": local($0.p.x, $0.p.y), "class": $0.face ? "face" : "ramp"] }
            }
            var connection: [[String: Any]] = [column(last.x, last.c).merging(["role": "this face's last column (the cap's place now)"]) { a, _ in a }]
            if let next { connection.append(column(next.points[0].x, next.points[0].c).merging(["role": String(format: "next face's first column (%@)", next.laid ? "kit" : "fallback")]) { a, _ in a }) }
            out.append([
                "level": level, "face_x_pt": [Double(chain.points[0].x), Double(ox)],
                "origin_pt": ["x": Double(ox), "y": Double(oy), "note": "this face's actual foot at its last column; local = (x - ox, oy - y) * 3, so x right, y down in drawing pixels"],
                "connection_columns": connection,
                "tracer_columns": columns,
                "lip_contour": contour("lip"),
                "foot_contour": contour("foot"),
                "notes": "lip contour is the iso just under the level above (\(Int(step)) pt step, -3 pt); foot contour just over this level (+3 pt); class face where the ground climbs a level within half a cell of it, else ramp. Tracer columns every 22 pt: foot and lip are the face's actual foot and top on screen; kit_foot_line is where the kit's piece foot sits."
            ])
        }
        return out
    }

    private static var cliffTextures: [String: SKTexture] = [:]
    private static func cliffTexture(land: String, piece: String) -> SKTexture? {
        let key = land + "/" + piece
        if let known = cliffTextures[key] { return known }
        guard let url = Bundle.main.url(forResource: piece, withExtension: "png", subdirectory: "art/cartoon/cliffs/" + land),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        cliffTextures[key] = texture
        return texture
    }

    /// Debug `cavehill`: AD1's cave hill kit (review-03) over the crags' falling walls.
    static let caveHillOn: Bool = {
        let raw = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_DEBUG"] ?? ""
        return raw.split(separator: ",").contains("cavehill")
    }()
    static func caveHillImage(_ piece: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: piece, withExtension: "png", subdirectory: "art/cartoon/cavehill") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
    private static var caveHillTextures: [String: SKTexture] = [:]
    static func caveHillTexture(_ piece: String) -> SKTexture? {
        if let known = caveHillTextures[piece] { return known }
        guard let image = caveHillImage(piece) else { return nil }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        caveHillTextures[piece] = texture
        return texture
    }
    /// A live cliff piece with its open sides faded out over `left`/`right` source pixels (smoothstep), so two
    /// pieces meeting there cross-fade instead of showing a hard seam (the cave hill README's 20 px join feather).
    static func featheredCliff(land: String, piece: String, left: Int, right: Int) -> SKTexture? {
        let key = "feather/\(land)/\(piece)/\(left)/\(right)"
        if let known = caveHillTextures[key] { return known }
        guard let url = Bundle.main.url(forResource: piece, withExtension: "png", subdirectory: "art/cartoon/cliffs/" + land),
              let image = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        func ramp(_ x: Int) -> Double {
            var f = 1.0
            if left > 0, x < left { let u = Double(x) / Double(left); f = min(f, u * u * (3 - 2 * u)) }
            if right > 0, x >= w - right { let u = Double(w - 1 - x) / Double(right); f = min(f, u * u * (3 - 2 * u)) }
            return f
        }
        for x in 0..<w {
            let f = ramp(x)
            guard f < 1 else { continue }
            for y in 0..<h {
                let i = (y * w + x) * 4
                for c in 0..<4 { bytes[i + c] = UInt8((Double(bytes[i + c]) * f).rounded()) }
            }
        }
        guard let faded = context.makeImage() else { return nil }
        let texture = SKTexture(cgImage: faded)
        texture.filteringMode = .linear
        caveHillTextures[key] = texture
        return texture
    }

    /// The cave hill kit's plateau tiled over the range's top behind its front wall (covering the smeared hill),
    /// with its back edge softened and a few of the kit's decals on it. Baked once into one picture.
    private func layCaveHillPlateau(_ mouth: WorldMap.Hill.Mouth, hill: WorldMap.Hill, e: (x: Double, y: Double),
                                    from t0: Double, to t1: Double, face: CGFloat, under z: CGFloat) {
        guard let plateau = Self.caveHillImage("plateau")?.cgImage else { return }
        let cell = WorldMap.tileSize
        let level = hill.height(atCells: mouth.x + mouth.into.x * 1.2, mouth.y + mouth.into.y * 1.2)
        func at(_ t: Double, _ d: Double) -> (point: CGPoint, height: CGFloat) {
            let gx = mouth.x + e.x * t + mouth.into.x * d, gy = mouth.y + e.y * t + mouth.into.y * d
            let p = WorldMap.project(CGPoint(x: gx * cell, y: gy * cell))
            let h = hill.height(atCells: gx, gy)
            return (CGPoint(x: p.x, y: p.y + h), h)
        }
        var front: [CGPoint] = [], back: [CGPoint] = []
        for t in stride(from: t0, through: t1, by: 0.5) {
            let lip = at(t, 0.9)
            guard lip.height >= level - face * 0.3 else { continue }
            var d = 1.5
            while d < 16, at(t, d + 0.5).height >= level - face * 0.3 { d += 0.5 }
            front.append(lip.point); back.append(at(t, d).point)
        }
        guard front.count > 1 else { return }
        let outline = CGMutablePath()
        outline.addLines(between: front + back.reversed())
        outline.closeSubpath()
        let box = outline.boundingBox.insetBy(dx: -2, dy: -2)
        let density: CGFloat = 2, fade: CGFloat = 14
        let k = face / (202.0 / 3)
        let tile = CGFloat(plateau.width) / 3 * k
        let size = CGSize(width: (box.width * density).rounded(.up), height: (box.height * density).rounded(.up))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let g = renderer.cgContext
            // Flip to SpriteKit's y-up points.
            g.translateBy(x: 0, y: size.height)
            g.scaleBy(x: density, y: -density)
            g.translateBy(x: -box.minX, y: -box.minY)
            // A soft clip: the outline stroked in fading bands inward from its back edge.
            g.saveGState()
            g.addPath(outline)
            g.clip()
            g.beginTransparencyLayer(auxiliaryInfo: nil)
            var y = (box.minY / tile).rounded(.down) * tile
            while y < box.maxY {
                var x = (box.minX / tile).rounded(.down) * tile
                while x < box.maxX {
                    g.saveGState()
                    g.translateBy(x: x, y: y + tile)
                    g.scaleBy(x: 1, y: -1)
                    g.draw(plateau, in: CGRect(x: 0, y: 0, width: tile, height: tile))
                    g.restoreGState()
                    x += tile
                }
                y += tile
            }
            // Erase toward the back edge so it melts into the hill.
            g.setBlendMode(.destinationOut)
            let steps = 7
            for s in 0..<steps {
                let a = 1 - CGFloat(s) / CGFloat(steps)
                g.setStrokeColor(UIColor(white: 0, alpha: a * 0.35).cgColor)
                g.setLineWidth(fade * 2 * a)
                g.setLineJoin(.round)
                let edge = CGMutablePath()
                edge.addLines(between: back)
                edge.addLines(between: [back.first!, front.first!])
                edge.move(to: back.last!)
                edge.addLine(to: front.last!)
                g.addPath(edge)
                g.strokePath()
            }
            g.endTransparencyLayer()
            g.restoreGState()
        }
        let texture = SKTexture(image: picture)
        texture.filteringMode = .linear
        let node = SKSpriteNode(texture: texture, size: box.size)
        node.anchorPoint = .zero
        node.position = box.origin
        node.zPosition = z
        chunk(at: CGPoint(x: box.midX, y: box.midY)).addChild(node)
        // The kit's decals, a few along the plateau, each at its own foot.
        let decals = ["moss", "mushrooms", "rocks", "fern", "roots", "crystals"]
        var n = 0
        for t in stride(from: t0 + 1, through: t1 - 1, by: 2.5) {
            for d in [2.2, 4.6] {
                let spot = at(t + (d > 3 ? 1.2 : 0), d)
                guard spot.height >= level - face * 0.3, outline.contains(spot.point) else { continue }
                n += 1
                guard let texture = Self.caveHillTexture(decals[(n * 7 + Int(t * 3)) % decals.count]) else { continue }
                let decal = SKSpriteNode(texture: texture, size: CGSize(width: texture.size().width / 3 * k,
                                                                        height: texture.size().height / 3 * k))
                decal.anchorPoint = CGPoint(x: 0.5, y: 1.0 / texture.size().height)
                decal.position = spot.point
                decal.zPosition = z + 0.5
                chunk(at: spot.point).addChild(decal)
            }
        }
    }

    /// Use the drawing for this face, registered at the cliff foot on the projected road axis.
    private func placeMouth(_ mouth: WorldMap.Hill.Mouth, on hill: WorldMap.Hill, cave: String) {
        let tile = WorldMap.tileSize
        let foot = WorldMap.project(CGPoint(x: mouth.x * tile, y: mouth.y * tile))
        let along = WorldMap.project(CGPoint(x: mouth.along.x, y: mouth.along.y))
        let rightHigh = along.y * along.x > 0
        let original = WorldMap.mouthArt(for: cave)
        let family = cave == "mysterious_cave" ? "cave_mouth_hollow" : original
        // `flipmouth` (debug): the other direction, to see the drawings no land uses.
        let id = family + (rightHigh != DebugLaunch.flipMouth ? "-right" : "-left")
        let node: SKSpriteNode
        let castShadow: SKTexture
        let lift = hill.height(atCells: mouth.x, mouth.y)
        // A cartoon mouth (the cartoon world, review-51) is anchored in its own 3x pixels, and casts only its own
        // mask: the pixel art's, a third its size, would hang off a different anchor.
        let cartoon = art.isCartoon(id)
        if let anchor = cartoon ? art.cartoonAnchor(id) : art.asset(id)?.groundAnchor, let texture = art.generatedTexture(id) {
            // The ground-level apron receives shadows. Only the raised arch casts them.
            let mask = id + "-shadow"
            castShadow = (cartoon && !art.isCartoon(mask) ? nil : art.generatedTexture(mask)) ?? texture
            let source = texture.size()
            // The directional drawings were painted larger than the 128 × 80 gate they replace
            // (the Rat's is 213 × 160), so drawing them a point a pixel made the mouth tower over
            // the road and run far past its wall (the user, 2026-11-30: "the cave entrance should
            // not be so wide and stretched"). Draw them on the gate's own width instead.
            let scale = Self.mouthWidth / max(1, source.width)
            let size = CGSize(width: source.width * scale, height: source.height * scale)
            node = SKSpriteNode(texture: texture, size: size)
            node.anchorPoint = CGPoint(x: anchor.x / source.width, y: 1 - anchor.y / source.height)
            node.position = CGPoint(x: foot.x.rounded(), y: (foot.y + lift).rounded() - Self.mouthSink)
            let reach = (node.frame.minX - 32)...(node.frame.maxX + 32)
            entranceLayers.append(EntranceLayer(horizontalReach: reach,
                                                gridFoot: CGPoint(x: mouth.x * tile, y: mouth.y * tile),
                                                inward: CGVector(dx: mouth.into.x, dy: mouth.into.y),
                                                characterDepth: -foot.y - 0.875))
        } else {
            // Older art bundles contain a front-facing drawing of each cave.
            guard art.asset(original) != nil else { return }
            let picture = art.picture(of: art.sprite(original).texture)
            // The narrower fronts (Pixelart's 100-point fit, the user, 2026-12-01) open from x 35 to 92.
            let opening = Int(Double(picture.width) * 35 / 128)...Int(Double(picture.width) * 92 / 128)
            let slope = abs(along.x) > 0.001 ? along.y / along.x : 0
            guard let (image, footUp) = Self.shear(picture, slope: slope, fade: opening) else { return }
            let texture = SKTexture(cgImage: image)
            texture.filteringMode = .nearest
            castShadow = texture
            let size = CGSize(width: image.width, height: image.height)
            node = SKSpriteNode(texture: texture, size: size)
            node.anchorPoint = CGPoint(x: 0.5, y: footUp / size.height)
            node.position = CGPoint(x: foot.x.rounded(), y: (foot.y + lift).rounded() - Self.mouthSink)
        }
        node.zPosition = -foot.y - 1
        // It stands off the face (the user, 2026-11-25: "add some depth to the cave entrance drawing,
        // because it shows flat now while they are rocks"): its rocks cast a hard shadow on the rock behind,
        // down and to the right, away from the light, in two steps, a near one darker, a far one fainter.
        for (offset, darkness) in [(CGFloat(4), CGFloat(0.16)), (CGFloat(2), CGFloat(0.32))] {
            let shadow = SKSpriteNode(texture: castShadow, size: node.size)
            shadow.anchorPoint = node.anchorPoint
            shadow.color = .black
            shadow.colorBlendFactor = 1
            shadow.alpha = darkness
            shadow.position = CGPoint(x: offset, y: -offset)
            shadow.zPosition = -0.001 * offset
            node.addChild(shadow)
        }
        chunk(at: node.position).addChild(node)
    }

    /// `picture` sheared to lean `slope` points up for each across, in whole pixels about its middle
    /// column, and how far its middle column's bottom stands over the new picture's bottom.
    /// How far a cave mouth's picture is sunk below its foot, onto the road in front, and how many rows up
    /// from its bottom its floor fades out into the land's ground there (`fadeFloor`).
    static let mouthSink: CGFloat = 6
    /// A cave mouth's picture is drawn on the old front-facing art's 128-point gate width, whatever
    /// resolution its drawing was painted at (`placeMouth`).
    static let mouthWidth: CGFloat = 128
    static let mouthFade = 8

    /// A cave mouth's floor faded out into the land's ground under it (the user, 2026-11-25: "The cave
    /// entrance ground should fade/merge better with the world ground"): the picture sunk `mouthSink` onto the
    /// road in front of the face, and across its opening's `columns` its bottom `mouthFade` rows cleared
    /// through an ordered dither, all of the bottom row, fewer and fewer up toward the dark, so the road and
    /// the cave's floor mix in whole pixels, with no edge between them.
    static func fadeFloor(_ pixels: inout [UInt8], width w: Int, height h: Int, columns: ClosedRange<Int>) {
        let bayer: [Double] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map { ($0 + 0.5) / 16 }
        let rows = mouthFade
        for up in 0..<min(rows, h) {
            let y = h - 1 - up
            // The share cleared: all of the bottom row, none `rows` up.
            let clear = 1 - Double(up) / Double(rows)
            for x in max(0, columns.lowerBound)...min(w - 1, columns.upperBound) where bayer[(y % 4) * 4 + x % 4] < clear {
                let at = (y * w + x) * 4
                for k in 0..<4 { pixels[at + k] = 0 }
            }
        }
    }

    static func shear(_ picture: CGImage, slope: CGFloat, fade: ClosedRange<Int>? = nil) -> (CGImage, CGFloat)? {
        let w = picture.width, h = picture.height
        guard w > 0, h > 0 else { return nil }
        let middle = CGFloat(w) / 2
        let lifts = (0..<w).map { Int((slope * (CGFloat($0) + 0.5 - middle)).rounded()) }
        let low = lifts.min() ?? 0, high = lifts.max() ?? 0
        let tall = h + high - low
        var source = [UInt8](repeating: 0, count: w * h * 4)
        var out = [UInt8](repeating: 0, count: w * tall * 4)
        let space = CGColorSpaceCreateDeviceRGB(), info = CGImageAlphaInfo.premultipliedLast.rawValue
        let drawn = source.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: space, bitmapInfo: info) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        if let fade { fadeFloor(&source, width: w, height: h, columns: fade) }
        // Rows from the top in memory: a column lifted `lift` up starts `high - lift` rows down.
        for x in 0..<w {
            let down = high - lifts[x]
            for y in 0..<h {
                let from = (y * w + x) * 4, to = ((y + down) * w + x) * 4
                for k in 0..<4 { out[to + k] = source[from + k] }
            }
        }
        let made = out.withUnsafeMutableBytes { buffer -> CGImage? in
            CGContext(data: buffer.baseAddress, width: w, height: tall, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: space, bitmapInfo: info)?.makeImage()
        }
        guard let made else { return nil }
        // The middle column's lift is about 0: its bottom stands `-low` over the picture's bottom.
        let middleLift = lifts[w / 2]
        return (made, CGFloat(middleLift - low))
    }

    /// Boulders and stones strewn over a range where a road leads into a cave, out past the land's
    /// edge, or over its rock where it's a hill inland (`WorldScene.strewStones`).
    private func strewStones(on hill: WorldMap.Hill, inland: Bool) {
        var random = SeededRandom(text: def.id + "/crag stones")
        for cell in hill.cells.sorted(by: { ($0.row, $0.col) < ($1.row, $1.col) }) where inland ? !map.isWalkable(cell) : !map.contains(cell) {
            if !inland, Continent.isLand(cell, from: def) { continue }
            let x = Double(cell.col) + 0.5, y = Double(cell.row) + 0.5
            if let mouth = hill.mouth {
                let dx = x - mouth.x, dy = y - mouth.y
                let across = dx * mouth.along.x + dy * mouth.along.y, inward = dx * mouth.into.x + dy * mouth.into.y
                if abs(across) < mouth.half + 2, inward < mouth.depth + 3 { continue }
            }
            guard hill.rise(x, y) > 0.15, Double.random(in: 0..<1, using: &random) < 0.06 else { continue }
            let big = Bool.random(using: &random)
            let size = CGFloat.random(in: 0.55...0.85, using: &random)
            let stone = addScenery(art.sprite(big ? "boulder" : "rock"), at: cell, scale: big ? size : size * 1.4)
            stone.position.y += hill.height(atCells: x, y)
        }
    }

    /// Raised terraces (`WorldMap.plateaus`), in stacked sandstone (the user's pick from
    /// `tools/terrace_preview.py`, 2026-11-17; drawn by `tools/terrace_art.py`): each top paved in
    /// flagstones its height up, a wall of sandstone blocks under the edges that face you, stone
    /// steps up from the ground in front, and its shade laid on the ground away from the sun as
    /// everything's is (`CanopyShade.addBlock`) (`WorldScene.placePlateaus`).
    private func placePlateaus() {
        guard !map.plateaus.isEmpty else { return }
        let surfaces = TerraceSurfaces(art: art, palette: def.theme.palette)
        let tile = WorldMap.tileSize
        let flags = ["terrace_flag", "terrace_flag_2", "terrace_flag_3", "terrace_flag_4"].map { art.tileTexture($0) }
        for flag in flags { flag.filteringMode = .nearest }
        // A cell's stretch of wall under a south edge (rising to the right) and a west one, three of each.
        let southWalls = ["terrace_wall_s", "terrace_wall_s_2", "terrace_wall_s_3"].map { art.sprite($0).texture }
        let westWalls = ["terrace_wall_w", "terrace_wall_w_2", "terrace_wall_w_3"].map { art.sprite($0).texture }
        func pick(_ cell: GridPoint, _ count: Int) -> Int { (((cell.col &* 73_856_093) ^ (cell.row &* 19_349_663)) & 0x7fff_ffff) % count }
        func corner(_ col: Int, _ row: Int) -> CGPoint { WorldMap.project(CGPoint(x: CGFloat(col) * tile, y: CGFloat(row) * tile)) }
        func stroke(_ path: CGPath, texture: SKTexture, opacity: CGFloat, width: CGFloat, z: CGFloat) {
            guard !path.isEmpty else { return }
            let node = SKShapeNode(path: path)
            node.strokeTexture = texture
            node.strokeColor = .white
            node.alpha = opacity
            node.lineWidth = width
            node.lineCap = .round
            node.zPosition = z
            world.addChild(node)
        }
        for plateau in map.plateaus {
            let rise = plateau.height
            let topZ = Self.topZ(of: plateau.cells)
            let lips = CGMutablePath(), shadows = CGMutablePath()
            func line(_ path: CGMutablePath, _ from: CGPoint, _ to: CGPoint) {
                path.move(to: from)
                path.addLine(to: to)
            }
            // Its top: flagstones, its height up, a sprite a cell (a tile map here went undrawn on a
            // phone, Ingothold's ground showing through: the user, 2026-11-18). A hair over a cell
            // each, so no seam opens between them as they're turned. The stairs are drawn as steps.
            let grid = SKNode()
            for cell in plateau.cells where plateau.ramps[cell] == nil {
                let flag = SKSpriteNode(texture: flags[pick(cell, flags.count)], size: CGSize(width: tile + 0.5, height: tile + 0.5))
                flag.position = CGPoint(x: (CGFloat(cell.col) + 0.5) * tile, y: (CGFloat(cell.row) + 0.5) * tile)
                grid.addChild(flag)
            }
            let raised = ContinentScene.projected(grid)
            raised.position.y = rise
            raised.zPosition = topZ
            world.addChild(raised)
            // Walls: under each edge of the top facing you (front, left) where the ground beyond is
            // lower, down to it.
            for cell in plateau.cells.sorted(by: { ($0.row, $0.col) < ($1.row, $1.col) }) where plateau.ramps[cell] == nil {
                for front in [true, false] {
                    let beyond = front ? GridPoint(col: cell.col, row: cell.row - 1) : GridPoint(col: cell.col - 1, row: cell.row)
                    if plateau.cells.contains(beyond), plateau.ramps[beyond] == nil { continue }
                    let a = CGPoint(x: CGFloat(cell.col) * tile, y: CGFloat(cell.row) * tile)
                    let b = front ? CGPoint(x: a.x + tile, y: a.y) : CGPoint(x: a.x, y: a.y + tile)
                    let nudge: CGFloat = 0.5
                    let lowA = map.height(atGrid: front ? CGPoint(x: a.x + nudge, y: a.y - nudge) : CGPoint(x: a.x - nudge, y: a.y + nudge))
                    let lowB = map.height(atGrid: CGPoint(x: b.x - nudge, y: b.y - nudge))
                    guard min(lowA, lowB) < rise - 0.5 else { continue }
                    let pa = WorldMap.project(a), pb = WorldMap.project(b)
                    let wall = front ? southWalls[pick(cell, southWalls.count)] : westWalls[pick(cell, westWalls.count)]
                    defer {
                        line(lips, pa + CGVector(dx: 0, dy: rise), pb + CGVector(dx: 0, dy: rise))
                        line(shadows, pa + CGVector(dx: 0, dy: min(rise, lowA)), pb + CGVector(dx: 0, dy: min(rise, lowB)))
                    }
                    if abs(lowA) < 0.5, abs(lowB) < 0.5 {
                        // On level ground: the wall's picture, sheared along the edge as drawn.
                        let face = SKSpriteNode(texture: wall, size: CGSize(width: abs(pb.x - pa.x), height: abs(pb.y - pa.y) + rise))
                        face.anchorPoint = .zero
                        face.position = CGPoint(x: min(pa.x, pb.x), y: min(pa.y, pb.y))
                        face.zPosition = topZ - 0.5
                        world.addChild(face)
                        continue
                    }
                    // Down to a stair's slope beside it: the same picture, cut to the slope.
                    let path = CGMutablePath()
                    path.move(to: pa + CGVector(dx: 0, dy: rise))
                    path.addLine(to: pb + CGVector(dx: 0, dy: rise))
                    path.addLine(to: pb + CGVector(dx: 0, dy: min(rise, lowB)))
                    path.addLine(to: pa + CGVector(dx: 0, dy: min(rise, lowA)))
                    path.closeSubpath()
                    let face = SKShapeNode(path: path)
                    face.fillTexture = wall
                    face.fillColor = .white
                    face.strokeColor = .clear
                    face.lineWidth = 0
                    face.zPosition = topZ - 0.5
                    world.addChild(face)
                }
            }
            // Stairs: steps from the foot on the ground in front up to the head at the top, each a lit
            // tread and a riser in front of it, the nearest drawn last; and their side turned to you,
            // stepped (the user, 2026-11-17: one slope with lines on it read as flat).
            func at(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CGPoint {
                WorldMap.project(CGPoint(x: x * tile, y: y * tile)) + CGVector(dx: 0, dy: z)
            }
            func placeStep(_ points: [CGPoint], texture: SKTexture, z: CGFloat) {
                world.addChild(TerraceSurfaces.face(texture, corners: points, z: z))
            }
            for (cell, ramp) in plateau.ramps {
                let c = CGFloat(cell.col), r = CGFloat(cell.row)
                let count = Self.stairSteps, step = rise / CGFloat(count)
                var side: [CGPoint] = [at(c, r, 0)]
                for k in stride(from: count - 1, through: 0, by: -1) {
                    let near = CGFloat(k) / CGFloat(count), far = CGFloat(k + 1) / CGFloat(count)
                    let low = CGFloat(k) * step, high = CGFloat(k + 1) * step
                    let z = topZ - 0.25 + 0.01 * CGFloat(count - k)
                    if ramp == .south {
                        placeStep([at(c, r + near, high), at(c + 1, r + near, high), at(c + 1, r + far, high), at(c, r + far, high)],
                              texture: k.isMultiple(of: 2) ? surfaces.tread : surfaces.altTread, z: z)
                        placeStep([at(c, r + near, low), at(c + 1, r + near, low), at(c + 1, r + near, high), at(c, r + near, high)],
                              texture: surfaces.southRiser, z: z + 0.005)
                    } else {
                        placeStep([at(c + near, r + 1, high), at(c + near, r, high), at(c + far, r, high), at(c + far, r + 1, high)],
                              texture: k.isMultiple(of: 2) ? surfaces.tread : surfaces.altTread, z: z)
                        placeStep([at(c + near, r + 1, low), at(c + near, r, low), at(c + near, r, high), at(c + near, r + 1, high)],
                              texture: surfaces.westRiser, z: z + 0.005)
                    }
                }
                for k in 0..<count {
                    let near = CGFloat(k) / CGFloat(count), far = CGFloat(k + 1) / CGFloat(count), high = CGFloat(k + 1) * step
                    side += ramp == .south ? [at(c, r + near, high), at(c, r + far, high)] : [at(c + near, r, high), at(c + far, r, high)]
                }
                side.append(ramp == .south ? at(c, r + 1, 0) : at(c + 1, r, 0))
                // The west side of the front stairs is turned to the light, the south side of the side ones away:
                // the wall's own stone turned that way (the user, 2026-11-18: "the sides of the stairs should
                // show the rocks"), its picture over the stepped side as it is over a wall's stretch, the same
                // edge from the ground to the top.
                let outline = CGMutablePath()
                outline.addLines(between: side)
                outline.closeSubpath()
                let cheek = SKShapeNode(path: outline)
                cheek.fillTexture = ramp == .south ? westWalls[pick(cell, westWalls.count)] : southWalls[pick(cell, southWalls.count)]
                cheek.fillColor = .white
                cheek.strokeColor = .clear
                cheek.zPosition = topZ - 0.15
                world.addChild(cheek)
            }
            stroke(lips, texture: surfaces.cap, opacity: 0.2, width: 1, z: topZ + 0.1)
            stroke(shadows, texture: surfaces.foot, opacity: 0.28, width: 2, z: topZ - 0.45)
            // Its shade on the ground away from the sun, a block its height (and its balustrade's).
            canopy.addBlock(feet: plateau.cells.filter { plateau.ramps[$0] == nil }.map { map.center(of: $0) },
                            height: rise + Self.railHeight * 0.5,
                            half: tile * 0.70710678)
        }
    }

    /// The fences and rocks along the borders you can't cross (`BorderArt.place`): where a quest
    /// keeps you out, and where no road you can take joins the two lands.
    private func placeBorders() {
        // Both lands would set the same wall down in the same places (`BorderArt.place`): on the
        // continent, the first of the two by id does.
        // One land at a time (`ContinentScene.singleLand`), the land drawn sets down all of its own.
        for neighbour in Continent.neighbours(of: def) where def.id < neighbour.def.id || ContinentScene.singleLand {
            let joined = Continent.joined(def.id, neighbour.def.id, done: session.hasCompleted)
            guard neighbour.isWalled(done: session.hasCompleted, joined: joined) else { continue }
            let open = neighbour.quest.map(session.hasCompleted) ?? false
            let bar = BorderArt.place(neighbour, of: def, open: open, art: art, ground: { [map] in map.height(at: $0) }) { [weak self] point in
                self?.chunk(at: point) ?? SKNode()
            }
            if !bar.isEmpty { gates.append((neighbour, bar)) }
            // Its arch casts shade as a town's gate does (the bars across it are low pickets).
            for node in bar { addGateShade(node) }
        }
    }

    /// A quest done opened a border of its while you were away in a window: the bar across its gate,
    /// or the fence along it, poofs away (`WorldScene.openBarricades`).
    func openGates() {
        gates.removeAll { gate in
            let joined = Continent.joined(def.id, gate.neighbour.def.id, done: session.hasCompleted)
            guard !gate.neighbour.isWalled(done: session.hasCompleted, joined: joined) else { return false }
            for node in gate.bar {
                if let parent = node.parent { SkillEffects.smoke(at: node.position, in: parent) }
                node.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
            }
            return true
        }
    }

    /// Where a terrace's top is sorted: just behind its back corner (`WorldScene.topZ`).
    private static func topZ(of cells: Set<GridPoint>) -> CGFloat { WorldMap.terraceTopZ(of: cells) }

    /// White, solid along the top row and fading smoothly to clear at the bottom (tinted per land).
    private static let fogTexture: SKTexture = {
        let height = 64
        var pixels = [UInt8](repeating: 0, count: height * 4)
        for row in 0..<height {
            let t = 1 - Double(row) / Double(height - 1)
            let alpha = UInt8((t * t * (3 - 2 * t) * 255).rounded())
            for channel in 0..<4 { pixels[row * 4 + channel] = alpha }
        }
        let texture = PixelImage.make(pixels, width: 1, height: height).map { SKTexture(cgImage: $0) } ?? SKTexture()
        texture.filteringMode = .linear
        return texture
    }()

    /// The land's surrounding ground, averaged and hazed into a pale mist (`WorldScene.fogColor`).
    private static func fogColor(from image: CGImage) -> UIColor {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let average = [CGFloat(pixel[0]) / 255, CGFloat(pixel[1]) / 255, CGFloat(pixel[2]) / 255]
        let haze: [CGFloat] = [0.86, 0.9, 0.94]
        let channel = (0..<3).map { average[$0] + (haze[$0] - average[$0]) * 0.4 }
        return UIColor(red: channel[0], green: channel[1], blue: channel[2], alpha: 1)
    }
}

/// Native cuts from the selected terrace masonry. Grading is explicit because
/// these private material strips have no game object or manifest entry.
struct TerraceSurfaces {
    let tread, altTread, southRiser, westRiser, cap, foot, caveSouth, caveWest: SKTexture

    init(art: ArtLibrary, palette: MapPalette?) {
        func material(_ name: String) -> SKTexture {
            guard let image = art.gradedTile("terrace_" + name, palette: palette) else {
                return art.tileTexture("terrace_flag")
            }
            let texture = SKTexture(cgImage: image)
            texture.filteringMode = .nearest
            return texture
        }
        tread = material("step_top")
        altTread = material("step_top_alt")
        southRiser = material("step_riser_s")
        westRiser = material("step_riser_w")
        cap = material("edge_cap")
        foot = material("edge_foot")
        caveSouth = material("cave_steps_s")
        caveWest = material("cave_steps_w")
    }

    /// The older world renderer builds its walls from the map's own accent
    /// stone. Keep the step relief, shifting its palette to that same stone.
    func localStone(_ stone: CGImage, art: ArtLibrary) -> (SKTexture) -> SKTexture {
        func mean(_ image: CGImage) -> SIMD3<Double> {
            guard let pixels = PixelImage.pixels(of: image, width: image.width, height: image.height) else { return .zero }
            var sum = SIMD3<Double>.zero, count = 0
            for offset in stride(from: 0, to: pixels.count, by: 4) where pixels[offset + 3] == 255 {
                sum += SIMD3(Double(pixels[offset]), Double(pixels[offset + 1]), Double(pixels[offset + 2]))
                count += 1
            }
            return sum / Double(max(1, count))
        }
        let target = mean(stone)
        let source = mean(art.picture(of: caveSouth))
        let anchor = (source.x * 0.299 + source.y * 0.587 + source.z * 0.114)
        return { texture in
            let image = art.picture(of: texture)
            guard var rgba = PixelImage.pixels(of: image, width: image.width, height: image.height) else { return texture }
            for offset in stride(from: 0, to: rgba.count, by: 4) where rgba[offset + 3] == 255 {
                let light = Double(rgba[offset]) * 0.299 + Double(rgba[offset + 1]) * 0.587 + Double(rgba[offset + 2]) * 0.114
                for channel in 0..<3 {
                    rgba[offset + channel] = UInt8(clamping: Int((target[channel] + light - anchor).rounded()))
                }
            }
            guard let fitted = PixelImage.make(rgba, width: image.width, height: image.height) else { return texture }
            let mapped = SKTexture(cgImage: fitted)
            mapped.filteringMode = .nearest
            return mapped
        }
    }

    /// Map the four native texture corners to the original projected face.
    /// The bounds and depth are the same ones used for the walkable ramp.
    static func face(_ texture: SKTexture, corners: [CGPoint], z: CGFloat) -> SKSpriteNode {
        let box = corners.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        let node = SKSpriteNode(texture: texture, size: box.size)
        node.anchorPoint = .zero
        node.position = box.origin
        node.zPosition = z
        let vertices = [0, 1, 3, 2].map { i in
            SIMD2<Float>(Float((corners[i].x - box.minX) / box.width),
                         Float((corners[i].y - box.minY) / box.height))
        }
        node.warpGeometry = SKWarpGeometryGrid(columns: 1, rows: 1).replacingByDestinationPositions(positions: vertices)
        return node
    }
}

/// The review17 modular cliff kit (the designer's, decision 5ac718f6, 2026-12-11) planned along a terraced range's
/// faces, for `LandStage.placeTerraceKit` to lay and `HillArt` to leave to it (`mask`). Each face's foot is traced
/// on screen every half column (down each column the ground's height, a face where it climbs steeply) and linked
/// column to column on its level. A face gets the kit only whole: a cap's rounded end at each of its traced ends
/// (within 11 points, never past them), the caps' 88 points each budgeted first, runs between them a column
/// apart, each the slope that keeps the chain's foot nearest the traced one, a bend where the foot turns at a
/// flat piece. A face too short for both caps keeps the shader's drawing, whole.
enum TerraceKit {
    /// A piece at 3 pixels a point: the face 132 pixels (one 44-point terrace) from lip to foot; `left` and `right`
    /// the foot's row at its two join columns (x 6 and 138, or 270 for a cap), only the columns between them
    /// drawn (its ownership clip), so pieces meet edge to edge with no doubled overlap.
    struct Piece {
        let name: String
        let canvas: CGSize
        let clip: ClosedRange<CGFloat>
        let left: CGFloat, right: CGFloat
        /// How far the foot rises on screen across it, in points.
        var rise: CGFloat { (left - right) / 3 }
        var width: CGFloat { (clip.upperBound - clip.lowerBound) / 3 }
    }
    static let runs: [Piece] = [
        Piece(name: "run_m45", canvas: CGSize(width: 145, height: 277), clip: 6...138, left: 270, right: 138),
        Piece(name: "run_m30", canvas: CGSize(width: 145, height: 215), clip: 6...138, left: 211, right: 135),
        Piece(name: "run_m15", canvas: CGSize(width: 145, height: 172), clip: 6...138, left: 169, right: 134),
        Piece(name: "run_p00", canvas: CGSize(width: 145, height: 133), clip: 6...138, left: 132, right: 132),
        Piece(name: "run_p15", canvas: CGSize(width: 145, height: 172), clip: 6...138, left: 134, right: 169),
        Piece(name: "run_p30", canvas: CGSize(width: 145, height: 215), clip: 6...138, left: 135, right: 211),
        Piece(name: "run_p45", canvas: CGSize(width: 145, height: 277), clip: 6...138, left: 138, right: 270),
    ]
    static let concave = Piece(name: "bend_concave", canvas: CGSize(width: 145, height: 145), clip: 6...138, left: 132, right: 132)
    static let convex = Piece(name: "bend_convex", canvas: CGSize(width: 145, height: 145), clip: 6...138, left: 144, right: 144)
    static let capLeft = Piece(name: "cap_left", canvas: CGSize(width: 277, height: 133), clip: 6...270, left: 132, right: 132)
    static let capRight = Piece(name: "cap_right", canvas: CGSize(width: 277, height: 133), clip: 6...270, left: 132, right: 132)

    struct Laid { let piece: Piece; let leftFoot: CGPoint; let flat: CGFloat }
    /// Where a face crosses a screen column: its foot on screen, the foot before it's lifted (for depth), how high
    /// it climbs there, which level it climbs from, and where it runs up the column (`s`, cells) from foot to lip.
    struct Crossing { var y: CGFloat; var flat: CGFloat; var rise: CGFloat; var level: Int; var sFoot: Double; var sTop: Double
        var footZ: CGFloat = 0; var topZ: CGFloat = 0 }
    struct Face {
        var laid: [Laid]
        /// The half columns it covers, from one cap's end to the other's: where the shader leaves the face to it.
        var covered: [(x: CGFloat, sFoot: Double, sTop: Double)]
    }
    /// A traced face's end: where its foot is, and whether the same face runs on round the plateau past it
    /// (steeper than 45° on screen, a scan break) rather than dwindling to the ground.
    struct End { var x: CGFloat; var y: CGFloat; var level: Int; var continues: Bool; var kitted: Bool }
    /// A traced face whole, for the debug dump: its columns in order and whether it runs on past either end.
    struct Chain { var level: Int; var points: [(x: CGFloat, c: Crossing)]; var continuesBefore: Bool; var continuesAfter: Bool; var laid: Bool }
    struct Plan { var faces: [Face] = []; var report: [String] = []; var ends: [End] = []; var chains: [Chain] = []
        var columns: [(x: CGFloat, crossings: [Crossing])] = [] }

    /// The kit's folder for `land`: in a debug launch the one at `TALES_OF_DORLUNE_GROUNDART` when it holds the kit
    /// (art in review), else the bundled `art/cartoon/ground/<land>/cliffkit`.
    static func folder(land: String) -> String? {
        if let review = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_GROUNDART"].map({ $0 + "/" + land + "/cliffkit" }),
           FileManager.default.fileExists(atPath: review + "/run_p00.png") { return review }
        return Bundle.main.resourcePath.map { $0 + "/art/cartoon/ground/" + land + "/cliffkit" }
    }
    static func isDrawn(land: String) -> Bool {
        DebugLaunch.cartoonWorld && !LandStage.isOffForDebug("cliffkit")
            && folder(land: land).map { FileManager.default.fileExists(atPath: $0 + "/run_p00.png") } == true
    }

    static let column: CGFloat = 44
    private static let c = CGFloat(0.5).squareRoot()

    static func plan(for hill: WorldMap.Hill, land: String) -> Plan {
        var plan = Plan()
        guard let stepSize = hill.terrace, stepSize > 0, hill.size.columns > 0 else { return plan }
        let tile = WorldMap.tileSize
        let step = CGFloat(stepSize)
        let ox = Double(hill.origin.col), oy = Double(hill.origin.row)
        let cols = Double(hill.size.columns), rows = Double(hill.size.rows)
        // u = gx - gy (cells) along a screen column; s = gx + gy runs up it.
        let uLow = ox - (oy + rows), uHigh = ox + cols - oy
        let half = column / 2
        let xLow = (CGFloat(uLow) * c * tile / half).rounded(.up), xHigh = (CGFloat(uHigh) * c * tile / half).rounded(.down)
        guard xLow < xHigh else { return plan }
        var columns: [(x: CGFloat, crossings: [Crossing])] = []
        for k in Int(xLow)...Int(xHigh) {
            let x = CGFloat(k) * half
            let u = Double(x / (c * tile))
            let sLow = max(2 * ox - u, 2 * oy + u), sHigh = min(2 * (ox + cols) - u, 2 * (oy + rows) + u)
            var found: [Crossing] = []
            guard sLow < sHigh else { columns.append((x, found)); continue }
            let ds = 0.05
            func h(_ s: Double) -> CGFloat { hill.height(atCells: (s + u) / 2 - 0.5, (s - u) / 2 - 0.5) }
            var s = sLow
            var start: Double?
            var last = h(s)
            var calm = 0
            while s < sHigh {
                let next = h(s + ds)
                if (next - last) / CGFloat(ds) > 30 {
                    if start == nil { start = s }
                    calm = 0
                } else if let a = start {
                    calm += 1
                    if calm > 2 {
                        let b = s - Double(calm - 1) * ds
                        let foot = h(a), top = max(h(b), h(min(sHigh, b + 0.25)))
                        // Centred on the face's middle, where it's half way up: the kit's 22 points either side.
                        var mid = a
                        while mid < b, h(mid) < foot + (top - foot) / 2 { mid += ds / 4 }
                        let middle = CGFloat(mid) * tile * c * 0.5 + h(mid)
                        found.append(Crossing(y: middle - 22, flat: CGFloat(a) * tile * c * 0.5, rise: top - foot,
                                              level: Int((foot / step).rounded()), sFoot: a, sTop: b,
                                              footZ: foot, topZ: top))
                        start = nil
                    }
                }
                last = next
                s += ds
            }
            columns.append((x, found))
        }
        // Link crossings column to column into faces: the same level, the foot within a 45° slope's reach, down
        // to where the face has all but dwindled (a fifth of a level), so a cap's end is where the face ends.
        let faint = step * 0.2, full = step * 0.6
        var used = Set<[Int]>()
        for (i, col) in columns.enumerated() {
            for (j, first) in col.crossings.enumerated() where !used.contains([i, j]) && first.rise >= faint {
                var chain: [(x: CGFloat, c: Crossing)] = [(col.x, first)]
                used.insert([i, j])
                var at = i, current = first
                var steepEnd: CGFloat?
                while at + 1 < columns.count {
                    let level = columns[at + 1].crossings.enumerated().filter {
                        !used.contains([at + 1, $0.offset]) && $0.element.level == current.level && $0.element.rise >= faint
                    }
                    let candidates = level.filter { abs($0.element.y - current.y) <= half * 1.1 }
                    guard let best = candidates.min(by: { abs($0.element.y - current.y) < abs($1.element.y - current.y) }) else {
                        // Its foot climbs on past 45°: the kit has no piece for that yet.
                        steepEnd = level.map { $0.element.y - current.y }.min(by: { abs($0) < abs($1) })
                        break
                    }
                    used.insert([at + 1, best.offset])
                    at += 1
                    current = best.element
                    chain.append((columns[at].x, current))
                }
                guard chain.contains(where: { $0.c.rise >= full }) else { continue }
                // A steep start, the same way, for the report.
                var steepStart: CGFloat?
                if i > 0 {
                    steepStart = columns[i - 1].crossings.filter { $0.level == first.level && $0.rise >= faint }
                        .map { first.y - $0.y }.min(by: { abs($0) < abs($1) })
                }
                let x0 = chain[0].x, x1 = chain[chain.count - 1].x
                func tangent(_ a: Int, _ b: Int) -> String {
                    guard chain.count > 1 else { return "-" }
                    let p = chain[max(0, min(chain.count - 1, a))], q = chain[max(0, min(chain.count - 1, b))]
                    return String(format: "%.0f°", atan2(Double(q.c.y - p.c.y), Double(q.x - p.x)) * 180 / .pi)
                }
                var line = String(format: "face level %d x %.0f..%.0f (%.0f pt) foot y %.0f..%.0f rise %.0f..%.0f pt, tangent start %@ end %@",
                                  first.level, x0, x1, x1 - x0, chain[0].c.y, chain[chain.count - 1].c.y,
                                  chain.map(\.c.rise).min() ?? 0, chain.map(\.c.rise).max() ?? 0,
                                  tangent(0, 2), tangent(chain.count - 3, chain.count - 1))
                do {
                    let mx = (x0 + x1) / 2, my = (chain[0].c.y + chain[chain.count - 1].c.y) / 2
                    let gx = (mx / c + 2 * my / c) / 2 / tile, gy = (2 * my / c - mx / c) / 2 / tile
                    line += String(format: " [cell %.0f_%.0f]", gx, gy)
                    // On screen the face shows its true rise plus how far its slope runs back up the screen.
                    let depth = chain.map { CGFloat($0.c.sTop - $0.c.sFoot) * tile * c * 0.5 }
                    line += String(format: ", run-back %.0f..%.0f pt, screen height %.0f..%.0f pt",
                                   depth.min() ?? 0, depth.max() ?? 0,
                                   zip(chain, depth).map { $0.0.c.rise + $0.1 }.min() ?? 0,
                                   zip(chain, depth).map { $0.0.c.rise + $0.1 }.max() ?? 0)
                }
                if let steepStart { line += String(format: ", continues before its start %+.0f pt over 22 (steeper than 45°)", steepStart) }
                if let steepEnd { line += String(format: ", continues past its end %+.0f pt over 22 (steeper than 45°)", steepEnd) }
                // A whole contour or none of it (the designer, via AD2, 2026-12-11): a face that runs on round the plateau
                // past either end keeps the shader's fallback whole until a connector is drawn; caps only at true ends.
                let runsOn = steepStart != nil || steepEnd != nil
                let face = runsOn ? nil : lay(chain)
                plan.ends.append(End(x: x0, y: chain[0].c.y, level: first.level, continues: steepStart != nil, kitted: face != nil))
                plan.ends.append(End(x: x1, y: chain[chain.count - 1].c.y, level: first.level, continues: steepEnd != nil, kitted: face != nil))
                plan.chains.append(Chain(level: first.level, points: chain, continuesBefore: steepStart != nil,
                                         continuesAfter: steepEnd != nil, laid: face != nil))
                if let face {
                    plan.faces.append(face)
                    plan.report.append("kit  " + line + ", \(face.laid.count) pieces")
                } else if runsOn, chain.count > 1, x1 - x0 >= capLeft.width + capRight.width {
                    plan.report.append("KEPT " + line + ": runs on past a scan break, whole fallback until its connector is drawn")
                } else {
                    plan.report.append("KEPT " + line + ": shorter than two caps (176 pt), the shader draws it")
                }
            }
        }
        joinTallContours(&plan, land: land)
        plan.columns = columns
        return plan
    }

    /// The designer's drawn join (review21, AD2, 2026-12-11), in review: a stepped connector (66 pt, its foot
    /// rising 51 pt) and the tall face's double-height run ending in its own cap (88 pt). Both come only from the
    /// debug kit folder; without them nothing here changes.
    static let connector = Piece(name: "connector_l0_462_528", canvas: CGSize(width: 211, height: 299), clip: 6...204, left: 292, right: 138)
    static let tallEnd = Piece(name: "tall_transition_and_end", canvas: CGSize(width: 277, height: 300), clip: 6...271, left: 271, right: 242)

    /// A whole contour of three traced faces the drawn join covers end to end: one from a true start running on
    /// past a scan break (A), a scrap between breaks (B, inside the connector), and a short tall face ending true
    /// 66 pt past A's end (C). A gets a left cap and runs ending exactly at its last column, then the connector,
    /// then the tall piece, each snapped onto the one before's foot. Anything else stays the shader's, whole.
    private static func joinTallContours(_ plan: inout Plan, land: String) {
        guard let folder = folder(land: land),
              [connector, tallEnd].allSatisfy({ FileManager.default.fileExists(atPath: folder + "/" + $0.name + ".png") })
        else { return }
        for ia in plan.chains.indices {
            let a = plan.chains[ia]
            guard !a.laid, !a.continuesBefore, a.continuesAfter, let aEnd = a.points.last?.x else { continue }
            guard let ib = plan.chains.firstIndex(where: { $0.level == a.level && !$0.laid && $0.points.first?.x == aEnd + 22
                                                             && $0.points.last?.x == aEnd + 44 && $0.continuesBefore }),
                  let ic = plan.chains.firstIndex(where: { $0.level == a.level && !$0.laid && $0.points.first?.x == aEnd + 66
                                                             && $0.points.last?.x == aEnd + 154 && $0.continuesBefore && !$0.continuesAfter })
            else { continue }
            let length = aEnd - a.points[0].x
            guard length >= capLeft.width else { continue }
            let count = Int(((length - capLeft.width) / column).rounded(.down))
            let start = aEnd - CGFloat(count) * column - capLeft.width
            let all = a.points + plan.chains[ib].points + plan.chains[ic].points
            func along(_ x: CGFloat) -> (y: CGFloat, flat: CGFloat) {
                guard let k = all.lastIndex(where: { $0.x <= x }) else { return (all[0].c.y, all[0].c.flat) }
                guard k + 1 < all.count else { return (all[k].c.y, all[k].c.flat) }
                let p = all[k], q = all[k + 1]
                let t = (x - p.x) / (q.x - p.x)
                return (p.c.y + (q.c.y - p.c.y) * t, p.c.flat + (q.c.flat - p.c.flat) * t)
            }
            var laid: [Laid] = []
            var x = start + capLeft.width
            var foot = along(x).y
            laid.append(Laid(piece: capLeft, leftFoot: CGPoint(x: start, y: foot), flat: along(start + capLeft.width / 2).flat))
            for _ in 0..<count {
                let target = along(x + column).y
                var piece = runs.min { abs(foot + $0.rise - target) < abs(foot + $1.rise - target) }!
                if piece.name == "run_p00" {
                    let mid = along(x + column / 2).y - (along(x).y + target) / 2
                    if mid < -2 { piece = concave } else if mid > 2 { piece = convex }
                }
                laid.append(Laid(piece: piece, leftFoot: CGPoint(x: x, y: foot), flat: along(x + column / 2).flat))
                foot += piece.rise
                x += column
            }
            let portMiss = foot - along(x).y
            laid.append(Laid(piece: connector, leftFoot: CGPoint(x: x, y: foot), flat: along(x + connector.width / 2).flat))
            foot += connector.rise
            x += connector.width
            let tallMiss = foot - along(x).y
            laid.append(Laid(piece: tallEnd, leftFoot: CGPoint(x: x, y: foot), flat: along(x + tallEnd.width / 2).flat))
            let end = x + tallEnd.width
            let covered = all.filter { $0.x >= start - 0.5 && $0.x <= end + 0.5 }.map { ($0.x, $0.c.sFoot, $0.c.sTop) }
            plan.faces.append(Face(laid: laid, covered: covered))
            for i in [ia, ib, ic] { plan.chains[i].laid = true }
            // A scrap of the level above standing on the connector or tall piece (shorter than two caps, within
            // them): the shader's rock showed there as a dark wedge over the connector's moss. Masked, no art.
            for i in plan.chains.indices where plan.chains[i].level == a.level + 1 && !plan.chains[i].laid {
                let pts = plan.chains[i].points
                guard let f = pts.first?.x, let l = pts.last?.x, f >= aEnd - 0.5, l <= end + 0.5,
                      l - f < capLeft.width + capRight.width else { continue }
                plan.faces.append(Face(laid: [], covered: pts.map { ($0.x, $0.c.sFoot, $0.c.sTop) }))
                plan.chains[i].laid = true
                plan.report.append(String(format: "MASK level %d x %.0f..%.0f: scrap over the join, left to the drawn pieces", a.level + 1, f, l))
            }
            for i in plan.ends.indices where plan.ends[i].level == a.level && plan.ends[i].x >= start - 0.5 && plan.ends[i].x <= end + 0.5 {
                plan.ends[i].kitted = true
            }
            plan.report.append(String(format: "JOIN level %d x %.0f..%.0f: cap_left + %d runs + connector at %.0f + tall end at %.0f..%.0f; %d pieces; foot vs traced at connector %+.1f pt, at tall %+.1f pt, end foot %.1f vs traced %.1f",
                                      a.level, start, end, count, aEnd, x, end, laid.count, portMiss, tallMiss,
                                      foot + tallEnd.rise, along(end).y))
        }
    }

    /// The kit along one traced face, or nil if both caps don't fit.
    private static func lay(_ chain: [(x: CGFloat, c: Crossing)]) -> Face? {
        let x0 = chain[0].x, x1 = chain[chain.count - 1].x
        let caps = capLeft.width + capRight.width
        let length = x1 - x0
        guard length >= caps else { return nil }
        let count = Int(((length - caps) / column).rounded(.down))
        let start = x0 + (length - caps - CGFloat(count) * column) / 2
        func along(_ x: CGFloat) -> (y: CGFloat, flat: CGFloat) {
            guard let k = chain.lastIndex(where: { $0.x <= x }) else { return (chain[0].c.y, chain[0].c.flat) }
            guard k + 1 < chain.count else { return (chain[k].c.y, chain[k].c.flat) }
            let a = chain[k], b = chain[k + 1]
            let t = (x - a.x) / (b.x - a.x)
            return (a.c.y + (b.c.y - a.c.y) * t, a.c.flat + (b.c.flat - a.c.flat) * t)
        }
        var laid: [Laid] = []
        var x = start + capLeft.width
        var foot = along(x).y
        laid.append(Laid(piece: capLeft, leftFoot: CGPoint(x: start, y: foot), flat: along(start + capLeft.width / 2).flat))
        for _ in 0..<count {
            let target = along(x + column).y
            var piece = runs.min { abs(foot + $0.rise - target) < abs(foot + $1.rise - target) }!
            if piece.name == "run_p00" {
                // Half way across: the foot bowing down (toward you) or up.
                let mid = along(x + column / 2).y - (along(x).y + target) / 2
                if mid < -2 { piece = concave } else if mid > 2 { piece = convex }
            }
            laid.append(Laid(piece: piece, leftFoot: CGPoint(x: x, y: foot), flat: along(x + column / 2).flat))
            foot += piece.rise
            x += column
        }
        laid.append(Laid(piece: capRight, leftFoot: CGPoint(x: x, y: foot), flat: along(x + capRight.width / 2).flat))
        // The whole face is the kit's, the columns past its caps too: they dwindle to its true ends, and the shader
        // drawing them left a block cut square beside a cap (the L1 seam, 2026-12-11).
        let covered = chain.map { ($0.x, $0.c.sFoot, $0.c.sTop) }
        return Face(laid: laid, covered: covered)
    }

    /// Where the shader leaves a range's faces to the kit, on its heights' lattice (`Hill.heights`, bottom row
    /// first): 255 on each covered face from a little under its foot (its shadow) to over its lip (its ink), the
    /// half columns between joined. Nil where the kit draws none of it.
    static var maskNotes: [String] = []
    static func mask(for hill: WorldMap.Hill, land: String) -> [UInt8]? {
        guard isDrawn(land: land) else { return nil }
        let planned = plan(for: hill, land: land)
        let faces = planned.faces
        guard !faces.isEmpty else { return nil }
        let samples = WorldMap.Hill.samples
        let width = hill.size.columns * samples + 1, depth = hill.size.rows * samples + 1
        // 2: on a covered face itself; 1: only its margins (its shadow under the foot, its ink over the lip, half a
        // column past either end), which give way to any face the shader still draws (`kept`).
        var mask = [UInt8](repeating: 0, count: width * depth)
        var kept = [Bool](repeating: false, count: width * depth)
        let tile = WorldMap.tileSize
        let half = column / 2
        func band(_ spans: [(x: CGFloat, sFoot: Double, sTop: Double)], margins: Bool, mark: (Int, Bool) -> Void) {
            guard let first = spans.first, let last = spans.last else { return }
            for j in 0..<depth {
                for i in 0..<width {
                    // Where this sample shows, in the tracing's terms (its heights half a cell off, as traced).
                    let px = Double(hill.origin.col) + Double(i) / Double(samples)
                    let py = Double(hill.origin.row) + Double(j) / Double(samples)
                    let u = px - py, s = px + py + 1
                    let x = CGFloat(u) * c * tile
                    // Half a column past either end: the face's last column draws that far.
                    guard x >= first.x - half, x <= last.x + half else { continue }
                    // The face's run up this column, between the half columns either side.
                    let k = spans.lastIndex(where: { $0.x <= x + 0.01 }) ?? 0
                    let a = spans[k], b = spans[min(spans.count - 1, k + 1)]
                    let t = b.x > a.x ? min(1, max(0, Double((x - a.x) / (b.x - a.x)))) : 0
                    let foot = a.sFoot + (b.sFoot - a.sFoot) * t, top = a.sTop + (b.sTop - a.sTop) * t
                    if abs(b.x - a.x) > half * 1.5 { continue }
                    let inside = x >= first.x && x <= last.x && s >= foot && s <= top
                    if inside || (margins && s >= foot - 1.0 && s <= top + 0.45) { mark(j * width + i, inside) }
                }
            }
        }
        for face in faces {
            band(face.covered, margins: true) { index, inside in mask[index] = max(mask[index], inside ? 2 : 1) }
        }
        // What the shader still draws keeps its rock: its band, its half columns past either end and its margins
        // (the 660.. chain's start past the tall end was cut square 20 pt late by the join's margins).
        for chain in planned.chains where !chain.laid {
            band(chain.points.map { ($0.x, $0.c.sFoot, $0.c.sTop) }, margins: true) { index, _ in kept[index] = true }
        }
        // A shader chain whose end stops over the drawn pieces of the level below, at their lip (the 572.. face of
        // level 2 over the tall piece): the stub of rock the shader leaves past its traced end stood alone on the
        // art as a dark dot. That stub is the kit's, whatever the chain keeps.
        func topOf(_ spans: [(x: CGFloat, sFoot: Double, sTop: Double)], _ x: CGFloat) -> Double {
            let k = spans.lastIndex(where: { $0.x <= x + 0.01 }) ?? 0
            let a = spans[k], b = spans[min(spans.count - 1, k + 1)]
            let t = b.x > a.x ? min(1, max(0, Double((x - a.x) / (b.x - a.x)))) : 0
            return a.sTop + (b.sTop - a.sTop) * t
        }
        var hard = [Bool](repeating: false, count: width * depth)
        for chain in planned.chains where !chain.laid && chain.points.count > 0 {
            guard let first = chain.points.first, let final = chain.points.last else { continue }
            for (x, c, stub) in [(first.x, first.c, (first.x - column - half, first.x - half)),
                                 (final.x, final.c, (final.x + half, final.x + column + half))] {
                for face in faces where !face.laid.isEmpty {
                    guard let a = face.covered.first?.x, let b = face.covered.last?.x,
                          a <= stub.0 - half + 0.5, stub.1 + half <= b + 0.5 else { continue }
                    let gap = c.sFoot - topOf(face.covered, x)
                    if ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_KITMASKDUMP"] != nil {
                        maskNotes.append(String(format: "stub level %d at %.0f over %.0f..%.0f gap %.2f", chain.level, x, a, b, gap))
                    }
                    guard gap > -0.5, gap < 1.5 else { continue }
                    // Only the wedge above the face's own band (the face itself, butting on the lip, stays).
                    let lip = 0.2
                    let xs = Array(stride(from: stub.0, through: stub.1, by: half))
                    var own = Set<Int>()
                    // The face's own first half column (between its traced end and the stub) stays its own.
                    let ownXs = stub.1 < x ? Array(stride(from: stub.1 - half, through: x, by: half)) : Array(stride(from: x, through: stub.0 + half, by: half))
                    band(ownXs.map { (x: $0, sFoot: c.sFoot - 1.0, sTop: c.sTop + lip) }, margins: false) { index, _ in own.insert(index) }
                    band(xs.map { (x: $0, sFoot: c.sFoot, sTop: c.sTop + 1.5) }, margins: true) { index, _ in
                        if !own.contains(index) { hard[index] = true }
                    }
                }
            }
        }
        if let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_KITMASKDUMP"] {
            try? maskNotes.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
        }
        for index in mask.indices {
            // 255: the kit's; 128: a stub, drawn as the ground there (no rock, no ink), lit as before.
            mask[index] = mask[index] == 2 || (mask[index] == 1 && !kept[index]) ? 255 : hard[index] ? 128 : 0
        }
        return mask
    }
}
