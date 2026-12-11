import SpriteKit

/// The continent as one place, with no borders (docs/continuous-world.md, step 2): every land on it
/// drawn a chunk at a time round the camera (`World.chunkSize` cells a side), from the lands' own
/// layouts and plans, each laid out as you come near it: its ground, sea, hills, shore and scenery,
/// its people and animals, its air, and you and your party walking about on it from one land into
/// the next with no border between them, each greeting you by name. Caves keep scenes of their own
/// (`WorldScene`), behind the loading card.
final class ContinentScene: SKScene {
    private let session: GameSession
    private let input: InputState
    private let art = ArtLibrary.shared
    /// The continent's cells: whose each is, and where you can walk (`World`).
    let store = World.continent()
    /// Everything standing on the ground (scenery, you), in the continent's points: a world cell's
    /// middle is `WorldMap.project` of it in grid points (cells × `WorldMap.tileSize`).
    private let layer = SKNode()
    /// The ground and the sea, chunk by chunk, in grid points, squashed and turned onto the screen as
    /// a land's ground is.
    private let groundGrid = SKNode()
    private let seaGrid = SKNode()
    /// The bank of earth down from the land's edge to the sea, a layer a step lower each, and the
    /// foam at its foot, the last (`bank`).
    private let bankGrids = (0...ContinentScene.bankSteps).map { _ in SKNode() }
    private static let bankSteps = 7
    private let cam = SKCameraNode()
    let player: Walker
    private var lastUpdate: TimeInterval = 0

    /// A land near you, laid out and planned: its own map, how its ground is tiled, its hills and
    /// shore ready to draw, what it sets down (`LandStage`), and where its own points lie in the
    /// continent's.
    private final class Land {
        let def: MapDef
        let place: World.Land
        let map: WorldMap
        let tiles: GroundTiles
        let shift: CGVector
        let stage: LandStage
        /// Its hills and its shore, each ready to draw a square at a time (`HillArt.Painter`), and the
        /// squares each chunk draws: those whose south-west corner is in it.
        let painters: [HillArt.Painter]
        let squares: [GridPoint: [(painter: Int, corner: GridPoint)]]
        /// Its shore's cells, drawn sunk with it rather than flat (`WorldMap.shore`).
        let sunk: Set<GridPoint>
        /// Whether it comes down to the sea anywhere, so has a bank along it (`drawBank`).
        let coastal: Bool
        /// Its minimap, `MapArt.scale` pixels a cell with its own trees and buildings (`MapArt`), made when it's
        /// first wanted; and remembered for the world map and the lands round it (`WorldOverview`).
        lazy var overview: CGImage = {
            let image = WorldScene.illustrated(of: self.map, plan: self.stage.plan, art: ArtLibrary.shared)
            // A land drawn as its box (`Continent.isBoxed`) isn't the world map's: that keeps its shape.
            if !Continent.isBoxed(self.def) {
                WorldOverview.shared.remember(self.def.id, image, spots: WorldOverview.spots(of: self.map))
            }
            return image
        }()

        init(def: MapDef, place: World.Land, map: WorldMap, tiles: GroundTiles, painters: [HillArt.Painter], stage: LandStage) {
            self.def = def
            self.place = place
            self.map = map
            self.tiles = tiles
            self.painters = painters
            self.stage = stage
            shift = ContinentScene.shift(of: place)
            var squares: [GridPoint: [(painter: Int, corner: GridPoint)]] = [:]
            for (number, painter) in painters.enumerated() {
                for corner in painter.corners {
                    let world = GridPoint(col: corner.col + place.origin.col, row: corner.row + place.origin.row)
                    squares[World.chunk(of: world), default: []].append((number, corner))
                }
            }
            self.squares = squares
            sunk = map.shore?.cells ?? []
            coastal = map.shore != nil || map.ground.contains { $0.contains(.sea) }
        }
    }
    private var lands: [String: Land] = [:]
    /// Footprints in the snow and the sand (`Footprints`), pressed in wherever anyone walks a snow or
    /// sand land's own ground.
    private let footprints = Footprints()
    /// The lands with a chunk drawn round you: the ones whose people and animals go about and that
    /// show (`update`). The rest wait, hidden, till you come near them again (`lookAround`).
    private var nearLands: Set<String> = []
    /// The lands wanted laid out, by how far off they are (in cells from you to the nearest of theirs
    /// in the chunks round you; the land you're put in or stand in first, at -1), laid out one at a
    /// time, nearest first (`buildWanted`); and the one being laid out now.
    private var wanted: [String: Int] = [:]
    private var building: String?
    /// Whether a land not laid out yet is under your feet or near enough to walk onto soon
    /// (`urgentReach`): the work takes longer slices till it's in (`breathe`).
    private var isUrgent = false
    private static let urgentReach = 20
    /// Whether the land under your feet isn't laid out yet (you walked onto its plain ground): its
    /// work takes the longest slices that still let you walk (`breathe`), and a note says how far
    /// it's come (`showLoading`).
    private var standsOnUnbuilt = false
    /// How far each land being built has come, 0 to 1 by its steps (`build`).
    private var progress: [String: Double] = [:]
    private var loadingNote: NameTag?
    /// A chunk drawn: its ground (a tile map for each land laid out, and one in its plain ground
    /// for each land not laid out yet, `placeholders`), its sea, and what stands on it.
    private final class Chunk {
        let ground = SKNode()
        var sea: SKNode
        let things = SKNode()
        var placeholders: [String: SKNode] = [:]
        /// The bank along the coast and the foam at its foot, a layer a step (`bankGrids`).
        var banks: [SKNode] = []
        /// The dark over its cells near another land (`LandEdge`), in one land at a time.
        var edge: SKNode?

        init(sea: SKNode) {
            self.sea = sea
        }
    }
    private var chunks: [GridPoint: Chunk] = [:]

    // MARK: One land at a time

    /// One land at a time, Fairyland Online's way (Jurgen, 2026-12-07; `LandEdge`): only the land
    /// you're in is laid out and drawn, everything past its borders black, and you cross into the
    /// next only where a road does, behind the loading card. Debug `openworld`: the one continuous
    /// world as before.
    static var singleLand: Bool { !DebugLaunch.opensWorld }
    /// The land drawn, in one land at a time (`singleLand`): the one you were put on (`place`).
    private(set) var only: String?
    /// The darkness over the land's edges, in grid points, projected as the ground is, over every
    /// land's scenery (`LandEdge.darknessZ`).
    private let edgeGrid = SKNode()
    /// Where you can cross into another land, by world cell (the road's cells over the border, and
    /// `Continent.gateReach` either side), with the land and the road (`gates`).
    private var crossings: [GridPoint: (land: MapDef, neighbour: Continent.Neighbour, exit: MapDef.Exit)] = [:]
    /// How far each world cell lies from another land (`LandEdge.distance`), worked out as walkers
    /// come near.
    private var edgeDistances: [GridPoint: CGFloat] = [:]
    /// Nodes lifted over the dark (`liftOutOfTheDark`), with the depth each had.
    private var liftedNodes: [ObjectIdentifier: (node: SKNode, z: CGFloat)] = [:]
    /// Black over the screen as you walk over a border, before the loading card (`cross`).
    private var crossingShade: SKSpriteNode?
    /// Crossing into another land: the land and the one you came from, for the loading card
    /// (`GameCoordinator.go`).
    var onCross: ((MapDef, String) -> Void)?
    /// Each chunk's lands (they never change), with the box round each one's cells in it, worked out
    /// once.
    private var owned: [GridPoint: [String: (low: GridPoint, high: GridPoint)]] = [:]
    /// Each land's plain ground as a tile, for its cells till it's laid out (`placehold`), and its
    /// road's tile and cells (`placeholderRoads`).
    private var placeholderTiles: [String: SKTileGroup] = [:]
    private var placeholderRoadTiles: [String: SKTileGroup] = [:]
    private var placeholderRoadCells: [String: Set<GridPoint>] = [:]
    /// How many chunks round yours are drawn, and how far off they're let go.
    /// One chunk round yours is 32 cells or more every way, past the 28 a phone shows
    /// (`screenReach`): 2 drew and kept 25 chunks for 9 seen (the phone's profile, 2026-12-07).
    static let reach = 1
    static let keep = 2
    private var lookedAround: TimeInterval = 0
    /// True once the land you're in is drawn round you, its hills and shore too (the loading card
    /// waits); the lands round it come in as they're laid out (`isSettled`).
    private(set) var isReady = false
    /// True once every land round you is laid out and drawn too (a debug launch's screenshot waits).
    var isSettled: Bool {
        isReady && building == nil && wanted.isEmpty && waiting.isEmpty && !painting
    }
    /// How much is left before it's settled: lands to lay out (and the one being laid out) and
    /// squares and banks to draw, for the loading bar's last stretch (`GameCoordinator.finishLoading`).
    var workLeft: Int {
        wanted.count + waiting.count + (building == nil ? 0 : 1) + (painting ? 1 : 0)
    }
    /// Debug launches waiting for the lands round you (`isSettled`): the work keeps its longer
    /// slices till they're in.
    var hurries = false
    /// Till when the work round you waits (`holdWork`).
    private var heldUntil: ContinuousClock.Instant?

    /// Holds the work round you (laying out and drawing the lands near) for `seconds`, every frame the
    /// loading clouds' while they part (playtesting 2026-10-31: "The loading animation from the cloud
    /// to the game is a bit choppy"). It lets go by itself.
    func holdWork(for seconds: Double) {
        heldUntil = ContinuousClock.now + .milliseconds(Int(seconds * 1000))
    }
    /// The sea's picture (`tools/water_art.py`): `seaCells` cells a side that tile as a whole, the
    /// same blue round every land ("raw:", graded for none).
    private let seaSheet = "raw:sea"
    /// The sea's tiles, the picture cut a cell at a time (by row from the south), and the tile set
    /// they make: each world cell takes the one at its place in it (`seaGroup`), so the sea repeats
    /// only every `seaCells` cells, not every tile.
    private lazy var seaGroups: [SKTileGroup] = {
        let sheet = art.tileTexture(seaSheet)
        let step = 1 / CGFloat(seaCells), size = CGSize(width: WorldMap.tileSize, height: WorldMap.tileSize)
        var groups: [SKTileGroup] = []
        for row in 0..<seaCells {
            for col in 0..<seaCells {
                let part = SKTexture(rect: CGRect(x: CGFloat(col) * step, y: CGFloat(row) * step, width: step, height: step), in: sheet)
                part.filteringMode = .nearest
                groups.append(SKTileGroup(tileDefinition: SKTileDefinition(texture: part, size: size)))
            }
        }
        return groups
    }()
    private lazy var seaCells = max(1, Int((art.tileTexture(seaSheet).size().width / CGFloat(WorldMap.tilePixels)).rounded()))
    private lazy var seaTiles = SKTileSet(tileGroups: seaGroups)
    /// Squares of hills and shore waiting to be drawn (nearest first), and whether they're being drawn;
    /// and a chunk's bank along the sea (`bankJob` for its painter).
    private var waiting: [(chunk: GridPoint, land: String, painter: Int, corner: GridPoint)] = []
    private static let bankJob = -1
    private var painting = false
    /// When the work under way last had the frame back (`breathe`).
    private var sliceStart = ContinuousClock.now
    /// Frame timing (`breathe`): when the land work on the main thread last went on, and which step of
    /// a land's build it's at.
    private var workMark: TimeInterval = 0
    private var buildPhase = "build"
    /// The land you're in (`arrive(in:)`): the one that owns where you stand, once you're a cell
    /// over its line.
    private(set) var here: MapDef?
    /// The world cell you last stood in.
    private var lastCell: GridPoint?
    private var leftFoot = false
    /// Who you're walking up to talk to (a tap on them), by land and id; near enough is `talkRange`.
    private var talkTarget: (land: String, npc: String)?
    private let talkRange: CGFloat = 50
    /// Walking up to someone opens their window; tapping a passer-by shows who they are.
    var onTalk: (@MainActor (NPCDef) -> Void)?
    /// A boss you've walked up to that won't let you go (`GameSession.corners`).
    var onCornered: (@MainActor (NPCDef) -> Void)?
    var onInspect: (@MainActor (Profile) -> Void)?
    /// A random battle with the land's monsters, and what was on screen for behind it.
    var onEncounter: (@MainActor (MapDef.Encounters, SKTexture?) -> Void)?
    /// Into a cave through its mouth (off the continent: behind the card, as ever).
    var onTravel: (@MainActor (MapDef.Exit) -> Void)?
    /// A duel with an adventurer who dared you (or you them), and what was on screen behind it.
    var onDuel: (@MainActor (Adventurer, SKTexture?) -> Void)?
    /// Whoever of the lands' people is near enough to talk to (the HUD's Talk button), by land.
    private var nearbyTalk: (land: String, npc: String)?
    /// The light a Homeward Feather lifted you into, till you've arrived (`awaitFeatherArrival`).
    private var departure: SKNode?
    /// Your party's friends: walking behind you, or waiting where you left them (on a land that's
    /// laid out) until you walk up to them (`Adventurer.waitingAt`), with their companions.
    private struct Ally {
        let id: UUID
        let node: Walker
        var pet: Walker?
        var waiting: Spot?
    }
    private var allies: [Ally] = []
    /// What you lost when you fell, lying where you fell (`refreshPiles`).
    private var pileNodes: [UUID: Walker] = [:]
    /// What each pile showed when it was drawn (`PileArt.look`).
    private var pileLooks: [UUID: [String]] = [:]
    /// How close you come to a friend waiting for you before they set off with you again.
    private let rejoinRange: CGFloat = 64
    /// The land whose crowd leads you about, in the party you've joined (`GameSession.joinedParty`).
    private var hostLand: String?
    /// Set while a window or a battle is up (`MapScene`).
    var isInputLocked = false
    /// Pinch to zoom (`PinchZoom`), kept all session in `WorldScene.zoom`.
    private lazy var pinch = PinchZoom(camera: cam, read: { WorldScene.zoom }, write: { WorldScene.zoom = $0 })
    /// Debug launches walking you about (`crossing`): no battles on the way.
    var holdsEncounters = false
    private var stepsSinceBattle = 0
    /// Your companion, walking behind you, and what you and it were last drawn as (`refreshHero`,
    /// `refreshFollower`).
    private var follower: Walker?
    private var followerKey: String?
    private var heroKey: String?
    /// The minimap of the land you're in, with what's round it, as last drawn (`minimapPicture`).
    private var surrounded: (land: String, overviews: Int, picture: WorldScene.MinimapPicture)?
    /// The air of each land you've been in (`Air`), by its id.
    private var airs: [String: Air] = [:]
    private var sunTimer: TimeInterval = 0

    /// The clock skipped ahead behind the loading card (`GameSession.skipTimeOnTravel`): every
    /// land's sky shows the new hour at once, and the shade and shadows follow it on the next frame.
    func retime() {
        for air in airs.values { air.sky?.retime(session.data.startedAt) }
        sunTimer = 0
    }
    /// Whether you've been put somewhere on it (`place`): till then it draws nothing.
    private var placed = false
    /// Lands laid out already (`adopt`: the one a save starts in, laid out off the main thread as
    /// the game opened), taken instead of laying them out again.
    private var laidOut: [String: WorldMap] = [:]
    /// The next land's layout under way off the main thread while this one's planned and drawn on
    /// it (`layOutNext`), so one land's layout needn't wait for the last land's drawing.
    private var layingOut: (id: String, task: Task<WorldMap, Never>)?
    /// Lands laid out while the continent was off screen (a battle, a cave), their ground still to
    /// show in the chunks drawn: a tile map made then never showed (`didMove`).
    private var unshown: Set<String> = []
    /// Chunks drawn before the last battle or cave and not made afresh since (`redraw`): those round
    /// you are as you come back (`didMove`), the rest as you come near them (`lookAround`).
    private var stale: Set<GridPoint> = []

    /// `point`: where you start, in the continent's points; none till you're put somewhere (`place`).
    init(session: GameSession, input: InputState, at start: CGPoint? = nil) {
        let point = start ?? .zero
        placed = start != nil
        self.session = session
        self.input = input
        player = Walker(cycle: ArtLibrary.shared.walkCycle(GameSession.heroArt), label: session.data.hero.name)
        player.walkSpeed = Walker.heroSpeed
        super.init(size: CGSize(width: 874, height: 402))
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        let seaLayer = Self.projected(seaGrid)
        seaLayer.position.y = -WorldMap.seaDrop
        seaLayer.zPosition = -100_001
        layer.addChild(seaLayer)
        let groundLayer = Self.projected(groundGrid)
        groundLayer.zPosition = -100_000
        layer.addChild(groundLayer)
        // Debug `off=ground` / `off=sea`: those layers left out (`LandStage.offForDebug`).
        groundLayer.isHidden = LandStage.isOffForDebug("ground")
        seaLayer.isHidden = LandStage.isOffForDebug("sea")
        // Each lower than the last, the foam just below the bottom one, all under the land
        // (`WorldScene.bank`).
        for (step, grid) in bankGrids.enumerated() {
            let bank = Self.projected(grid)
            let foam = step == Self.bankSteps
            bank.position.y = foam ? -WorldMap.seaDrop - 1.5 : -WorldMap.seaDrop * CGFloat(step + 1) / CGFloat(Self.bankSteps)
            bank.zPosition = -100_000.1 - 0.05 * CGFloat(step)
            layer.addChild(bank)
        }
        let edgeLayer = Self.projected(edgeGrid)
        edgeLayer.zPosition = LandEdge.darknessZ
        layer.addChild(edgeLayer)
        addChild(layer)
        layer.addChild(footprints.node)
        player.tagMode = .whenStill
        player.fidgets = true
        player.position = point
        player.zPosition = depth(at: point)
        layer.addChild(player)
        addChild(cam)
        camera = cam
        cam.position = point
        backgroundColor = Self.singleLand ? .black : UIColor(red: 0.36, green: 0.62, blue: 0.82, alpha: 1)
        NotificationCenter.default.addObserver(self, selector: #selector(freeMemory),
                                               name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(groundAfresh),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    /// Every chunk's tile maps made afresh as you come near (`stale`, `redraw`): after a memory warning
    /// or back from the background a chunk's ground map could stop showing, the sea's cartoon water under
    /// it filling the screen round the trees (Jurgen, 2026-12-08, Emerald Road, 0.9.323), as after a fight.
    @objc private func groundAfresh() {
        stale.formUnion(chunks.keys)
    }

    /// The system's short of memory: every land but the one you're in let go now, not when you're
    /// far from it, and the art kept for them (the phone's profile, 2026-12-07: past 2 GB walking
    /// three lands; nothing listened for the warning).
    @objc private func freeMemory() {
        for id in Array(lands.keys) where id != here?.id && id != hostLand && id != building {
            letGo(id)
        }
        art.letGoOfSources(force: true)
        edgeDistances = [:]
        groundAfresh()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A land's air as on its own map: drifting particles, butterflies and clouds' shadows, its
    /// colour mood and vignette (`Ambience`), its sunbeams, pools of light, haze and the sun's flare
    /// (`Lighting`), and its time of day and weather (`Sky`). Its parts on the screen hang in a layer
    /// of their own on the camera (an `SKCameraNode` the scene doesn't look through, as those take a
    /// camera); `mood` fades it in while you're in the land and out as you walk into the next, whose
    /// own comes in.
    private final class Air {
        let layer = SKCameraNode()
        let ambience: Ambience?
        let lighting: Lighting?
        let sky: Sky?
        var mood: CGFloat = 0

        init(stage: LandStage, camera: SKCameraNode, start: Date?, screen: CGSize) {
            let def = stage.def
            camera.addChild(layer)
            ambience = LandStage.isOffForDebug("ambience") ? nil : Ambience(def.ambience, world: stage.air, camera: layer, bounds: stage.map.bounds, seed: def.id,
                                inside: { [weak stage] in stage?.onLand($0) ?? $0 })
            lighting = LandStage.isOffForDebug("lighting") ? nil : Lighting(def.ambience, world: stage.air, camera: layer, bounds: stage.map.bounds, seed: def.id,
                                inside: { [weak stage] in stage?.onLand($0) ?? $0 })
            sky = LandStage.isOffForDebug("sky") ? nil : Sky(map: def, camera: layer, start: start)
            ambience?.resize(to: screen)
            lighting?.resize(to: screen)
            if let sky { lighting?.sunlight(sky.sunlight) }
            lighting?.follow(sky?.sun ?? .noon)
            set(mood: 0)
        }

        /// Each part fades itself, the layer only hidden once it's gone: faded as a whole, the
        /// sky's multiplied shade went dark rather than faint as you walked into the next land.
        func set(mood: CGFloat) {
            self.mood = mood
            layer.isHidden = mood <= 0.01
            ambience?.setMood(mood)
            lighting?.setMood(mood)
            sky?.setMood(mood)
        }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        for air in airs.values {
            air.ambience?.resize(to: size)
            air.lighting?.resize(to: size)
        }
    }

    // MARK: Night by a curve

    /// The night as a curve on every pixel (the user, 2026-11-18, after a post: "Never overlay
    /// (multiply)! Either tint with an exponential like this: pow(color.rgb, 1.5 - TINT_RGB)"; to
    /// try, Settings → Richer night colours, off unless switched on): the whole scene is drawn into a
    /// picture and each pixel raised to a power per channel, so the darks deepen and the brights keep
    /// their colour, where a multiply dims everything alike. Only while there's any shade to draw:
    /// by plain daylight the scene draws straight to the screen as ever.
    private lazy var nightCurve = SKUniform(name: "u_curve", vectorFloat3: SIMD3<Float>(1, 1, 1))
    private lazy var nightGain = SKUniform(name: "u_gain", float: 1)
    private lazy var nightShader: SKShader = {
        let shader = SKShader(source: """
        void main() {
            vec4 c = texture2D(u_texture, v_tex_coord);
            gl_FragColor = vec4(pow(max(c.rgb, vec3(0.0)), u_curve) * u_gain, c.a);
        }
        """)
        shader.uniforms = [nightCurve, nightGain]
        return shader
    }()

    /// How far in you can zoom with the night drawn by the curve (`curveNight`).
    static let curveZoomLimit: CGFloat = 1.0

    /// How big, in points at the camera's scale, everything the scene holds may be for its effect to
    /// draw. SpriteKit draws the whole scene, not only what's on screen, into the effect's picture
    /// (the bigger it held, the sooner it failed: zoomed in, or once a second land was near), and
    /// past what a picture can be it drew nothing, only the sky's blue (the user, 2026-11-19, on
    /// walking into Shiverdell). Over it, the sky's own shade stands in. A guess for a phone: the
    /// simulator drew 21,600 points across without fault (2026-11-19), so it can't find the edge.
    static let curveSizeLimit: CGFloat = 16_000

    /// Whether the scene fits `curveSizeLimit`, measured again when the lands near you change and
    /// every half second (`calculateAccumulatedFrame` goes through every node: not each frame).
    private func curveFits() -> Bool {
        #if DEBUG
        if DebugLaunch.unguardedCurve { return true }
        #endif
        if curveFitTimer <= 0 || curveMeasureNow {
            curveFitTimer = 0.5
            curveMeasureNow = false
            curveSpan = curveExtent()
        }
        return curveSpan <= Self.curveSizeLimit
    }

    /// The longer side of everything the scene holds, in points at the camera's scale.
    private func curveExtent() -> CGFloat {
        let frame = calculateAccumulatedFrame()
        return max(frame.width, frame.height) / max(cam.xScale, 0.01)
    }

    private var curveFitTimer: TimeInterval = 0
    private var curveMeasureNow = true
    private var curveSpan: CGFloat = 0

    /// Draws the skies' light by the curve, or leaves it to their own shades. Each sky's multiply
    /// colour `m` becomes the power 1 + 2 × (1 - m): none by day, about 1.96, 1.84, 1.32 at night
    /// (red and green deepen most, blue least), a warm dusk and a grey storm the same way; a
    /// little dimmer all over at night.
    private func curveNight() {
        // Not zoomed in past the usual view: there SpriteKit drew nothing at all through the scene's
        // effect, only the sky's blue behind it, till you zoomed back out (the user, 2026-11-19; at
        // 2.2× in the screenshots too). The sky's own shade stands in meanwhile.
        // Nor zoomed out: its picture is the screen's at the usual view, so past it the land stopped in a hard
        // edge with flat bands round it (Jurgen, 2026-12-08, Meadowbrook pinched out at 7 AM). Only at 1.
        let curved = GameSettings.curveNight && abs(cam.xScale - 1) < 0.01 && curveFits()
        var multiply = (r: 1.0, g: 1.0, b: 1.0)
        var night = 0.0
        for air in airs.values {
            guard let sky = air.sky else { continue }
            sky.curved = curved
            guard air.mood > 0 else { continue }
            multiply = (multiply.r * sky.shown.r, multiply.g * sky.shown.g, multiply.b * sky.shown.b)
            night = max(night, sky.hazed)
        }
        let shaded = abs(1 - multiply.r) + abs(1 - multiply.g) + abs(1 - multiply.b) > 0.01
        guard curved, shaded else {
            if shouldEnableEffects { shouldEnableEffects = false }
            return
        }
        nightCurve.vectorFloat3Value = SIMD3<Float>(Float(1 + 2 * (1 - multiply.r)), Float(1 + 2 * (1 - multiply.g)),
                                                    Float(1 + 2 * (1 - multiply.b)))
        nightGain.floatValue = Float(1 - 0.1 * night)
        if shader !== nightShader { shader = nightShader }
        if !shouldEnableEffects { shouldEnableEffects = true }
    }

    /// The airs ease toward the land you're in's (over a second or so), its time of day and weather
    /// going on, its sun moved every half second.
    private func updateAir(_ dt: TimeInterval) {
        defer { curveNight() }
        sunTimer -= dt
        curveFitTimer -= dt
        let follow = sunTimer <= 0
        if follow { sunTimer = 0.5 }
        for (id, air) in airs {
            let goal: CGFloat = id == here?.id ? 1 : 0
            if air.mood != goal {
                let eased = air.mood + (goal - air.mood) * CGFloat(min(1, dt / 0.6))
                air.set(mood: abs(goal - eased) < 0.01 ? goal : eased)
            }
            // The lamps' light round you (`LampLight`), as dark as it is in the land you're in.
            if id == here?.id { LampLight.shared.setNight(air.sky?.darkness ?? 0) }
            guard air.mood > 0 else { continue }
            if let sky = air.sky {
                sky.update(dt)
                air.lighting?.sunlight(sky.sunlight)
                if follow { air.lighting?.follow(sky.sun) }
            }
        }
        // The shade under the trees in every land near you, and everyone's shadow, cast away from
        // the sun over the land you're in (all lands share the clock): midday where it has no sky.
        if follow {
            // The minimap's light, the land you're in's.
            let tint = here.flatMap { airs[$0.id]?.sky?.tint } ?? .day
            if session.skyTint != tint { session.skyTint = tint }
            let sun = here.flatMap { airs[$0.id]?.sky?.sun } ?? .noon
            // Rain rings the lakes' water where you are (`PondMotion.raining`).
            let weather = here.flatMap { airs[$0.id]?.sky?.weather }
            PondMotion.raining = weather == .rain || weather == .storm
            for id in nearLands { lands[id]?.stage.follow(sun) }
            if Walker.sun != sun { Walker.shine(sun) }
            // Your friends about whose time online is over, or who've gone on elsewhere, log off.
            let friends = session.friends
            for id in nearLands {
                lands[id]?.stage.crowd?.logOff { [session] someone in
                    guard let friend = friends.first(where: { $0.id == someone }), !session.isInParty(friend) else { return false }
                    return session.status(of: friend) != .online(mapID: id)
                }
            }
        }
    }

    override func didMove(to view: SKView) {
        pinch.isEnabled = { [unowned self] in !isInputLocked && placed }
        pinch.onBegin = { [unowned self] in
            player.path = []
            talkTarget = nil
        }
        pinch.attach(to: view)
        lastUpdate = 0
        // Back from a battle or a cave: the chunks round you made afresh (`redraw`), and the rest as
        // you come near them (`stale`), meanwhile with the ground of lands laid out since; then the
        // squares and banks left to draw.
        let middle = World.chunk(of: Self.cell(at: cam.position))
        for (key, drawn) in chunks {
            if max(abs(key.col - middle.col), abs(key.row - middle.row)) <= 1 {
                redraw(drawn, at: key)
                stale.remove(key)
            } else {
                stale.insert(key)
                for id in owners(of: key).sorted() where unshown.contains(id) {
                    if let land = lands[id] { show(land, in: drawn, at: key) }
                }
            }
        }
        unshown = []
        if !painting, !waiting.isEmpty {
            painting = true
            Task { [weak self] in await self?.paintWaiting() }
        }
        // Back from a battle, its song again, the victory tune fading out first (it stayed silent
        // till the next land's).
        if let here { MusicPlayer.shared.play(here.music, fade: Self.musicFade) }
    }

    override func willMove(from view: SKView) {
        pinch.detach(from: view)
    }

    /// Where a land's own points lie in the continent's: its origin, projected.
    static func shift(of land: World.Land) -> CGVector {
        let origin = WorldMap.project(CGPoint(x: CGFloat(land.origin.col) * WorldMap.tileSize, y: CGFloat(land.origin.row) * WorldMap.tileSize))
        return CGVector(dx: origin.x, dy: origin.y)
    }

    /// A world cell's middle, in the continent's points.
    static func center(of cell: GridPoint) -> CGPoint {
        WorldMap.project(CGPoint(x: (CGFloat(cell.col) + 0.5) * WorldMap.tileSize, y: (CGFloat(cell.row) + 0.5) * WorldMap.tileSize))
    }

    /// The world cell under a point of the continent's.
    static func cell(at point: CGPoint) -> GridPoint {
        let grid = WorldMap.unproject(point)
        return GridPoint(col: Int((grid.x / WorldMap.tileSize).rounded(.down)), row: Int((grid.y / WorldMap.tileSize).rounded(.down)))
    }

    /// Grid points (cells × `WorldMap.tileSize`) squashed and turned onto the screen, as a land's
    /// ground is (`WorldScene.projected`).
    static func projected(_ node: SKNode) -> SKNode {
        let squash = SKNode()
        squash.yScale = 0.5
        let turn = SKNode()
        turn.zRotation = .pi / 4
        squash.addChild(turn)
        turn.addChild(node)
        return squash
    }

    /// How high the ground stands under a point (on a hill, a terrace, down the shore), from the
    /// land whose it is, or out on a harbor's pier its deck: walkers stand on it (`Walker.settle`).
    func groundHeight(at point: CGPoint) -> CGFloat {
        let cell = Self.cell(at: point)
        guard let owner = store.land(at: cell), let land = lands[owner.id] else {
            return store.pier(at: cell) == nil ? 0 : WorldMap.pierHeight
        }
        return land.map.height(at: CGPoint(x: point.x - land.shift.dx, y: point.y - land.shift.dy))
    }

    /// How the ground at `point` (in the continent's points, on the ground's plane) takes a print
    /// (`Footprints`), or nil where it takes none: only a snow or sand land's own plain ground, standing
    /// `lift` high (the flat, the gentle rise at a hill's foot, or a raised level's top; not a face, a mountain's stairs, a path,
    /// a patch, the shore or anything in the way).
    private func printLook(at point: CGPoint, lift: CGFloat) -> Footprints.Look? {
        let cell = Self.cell(at: point)
        guard let owner = store.land(at: cell), let land = lands[owner.id],
              Footprints.grounds[land.def.theme.ground] != nil else { return nil }
        let local = GridPoint(col: cell.col - land.place.origin.col, row: cell.row - land.place.origin.row)
        guard local.row >= 0, local.row < land.map.ground.count, local.col >= 0, local.col < land.map.ground[local.row].count,
              land.map.ground[local.row][local.col] == .ground, land.map.isWalkable(local), !land.map.trailCells.contains(local),
              abs(land.map.height(at: CGPoint(x: point.x - land.shift.dx, y: point.y - land.shift.dy)) - lift) < 1.5 else { return nil }
        // On the gentle rise at a hill's foot too (the user, 2026-12-04: "When walking close to this hill, the
        // snow steps are not showing"): `Footprints.update` asks round each print as well, so a steep face,
        // where the ground there isn't that high, still takes none.
        return Footprints.look(for: land.def)
    }

    /// How deep someone standing at `point` sorts: `-y`, or behind a terrace's top where they're on
    /// the ground just behind it (`WorldMap.depthBehindTerrace`), in the land's own depth less its shift.
    func depth(at point: CGPoint) -> CGFloat {
        guard let owner = store.land(at: Self.cell(at: point)), let land = lands[owner.id] else { return -point.y }
        return land.stage.walkerDepth(at: land.stage.local(point)) - land.shift.dy
    }

    // MARK: Walking

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 8)
        lastUpdate = currentTime
        // Settings → Developer's frame timing: each part of the frame laps it (`FrameTiming`).
        if FrameTiming.isOn {
            FrameTiming.shared.note = building.map { "building \($0) (\(buildPhase))" } ?? (painting ? "drawing hills" : "")
            if FrameTiming.shared.begin() { showTiming() }
        }
        if !FrameTiming.isOn, let back = timingBack, !back.isHidden { back.isHidden = true }
        // The trees and bushes in the wind (`WindField`), on its own clock: it stops while the scene does.
        WindField.shared.tick(dt)
        FrameTiming.shared.lap("wind")
        let stick = input.move
        // In a party you've joined you go where it goes: the stick and taps do nothing till you
        // leave it (the HUD's Leave party).
        let following = session.joinedParty != nil
        if following { player.path = [] }
        let pushed = stick.length > 0.15 && !following && !isInputLocked
        // Held two seconds, the stick breaks the hero into a run (`InputState.pace`).
        let pace = input.pace(dt: dt, pushed: pushed, canRun: session.data.hero.mp > 0)
        player.pace = pace
        let onIce = store.isIce(Self.cell(at: player.position))
        if isInputLocked {
            player.setWalking(false)
            slide = .zero
        } else if pushed {
            if input.spendRunning(pace: pace, dt: dt, session: session) { player.say(L("Out of MP: too tired to run.")) }
            player.path = []
            talkTarget = nil
            let wanted = stick * (player.pacedSpeed * pace)
            // On ice your feet only slowly take you where you push (the user, 2026-12-03: "slippery").
            if onIce {
                let grip = min(1, CGFloat(dt) * Self.iceGrip)
                slide = CGVector(dx: slide.dx + (wanted.dx - slide.dx) * grip, dy: slide.dy + (wanted.dy - slide.dy) * grip)
            } else {
                slide = wanted
            }
            let step = slide * CGFloat(dt)
            var next = player.position
            // Each axis on its own, so you slide along what you can't walk through.
            let alongX = CGPoint(x: next.x + step.dx, y: next.y)
            if canStand(at: alongX) { next = alongX }
            let alongY = CGPoint(x: next.x, y: next.y + step.dy)
            if canStand(at: alongY) { next = alongY }
            player.position = next
            player.zPosition = depth(at: next)
            player.face(toward: stick)
            player.setWalking(true)
            sliding = false
        } else if onIce, player.path.isEmpty, slide.dx * slide.dx + slide.dy * slide.dy > 36 {
            // Let go on ice, you slide on a moment (about 0.75 s, half that with Reduce Motion), along
            // what you can't go through, and stop at once against it.
            if !sliding {
                sliding = true
                SoundEffects.shared.play(.whoosh, volume: 0.25)
                Haptics.impact(.soft)
            }
            let fade = UIAccessibility.isReduceMotionEnabled ? Self.iceSlide / 2 : Self.iceSlide
            slide = slide * max(0, 1 - CGFloat(dt) / fade)
            let step = slide * CGFloat(dt)
            var next = player.position
            let alongX = CGPoint(x: next.x + step.dx, y: next.y)
            if canStand(at: alongX) { next = alongX } else { slide.dx = 0 }
            let alongY = CGPoint(x: next.x, y: next.y + step.dy)
            if canStand(at: alongY) { next = alongY } else { slide.dy = 0 }
            player.position = next
            player.zPosition = depth(at: next)
            player.setWalking(false)
        } else if player.path.isEmpty, let place = yourPlace() {
            // In a party you've joined: along at the back of its line, never off into a cave or aboard.
            player.walk(toward: place.spot, going: place.going, dt: dt) { [unowned self] in self.canStand(at: $0) && !self.leadsAway($0) }
            player.zPosition = depth(at: player.position)
        } else {
            let was = player.position
            player.setWalking(player.followPath(dt: dt) || !player.path.isEmpty)
            player.zPosition = depth(at: player.position)
            // Walking where you tapped on ice, you carry your way on and glide a little where it ends.
            if onIce, dt > 0 {
                let moved = CGVector(dx: (player.position.x - was.x) / CGFloat(dt), dy: (player.position.y - was.y) / CGFloat(dt))
                if moved.dx * moved.dx + moved.dy * moved.dy > 36 { slide = moved; sliding = false }
            }
        }
        // Off the ice, or slowed to a stop, your glide's over.
        if !pushed, !onIce || slide.dx * slide.dx + slide.dy * slide.dy <= 36 {
            slide = .zero
            sliding = false
        }
        if !isInputLocked {
            checkCell()
            checkTalkTarget()
        }
        // Your companion keeps to ground it can stand on, never into water or through a wall.
        player.markFootstep()
        let standable: (CGPoint) -> Bool = { [unowned self] in self.store.isWalkable(Self.cell(at: $0)) }
        // In a party (friends walking with you, or a party you've joined) your companion walks at your
        // side, as theirs do at theirs (playtesting 2026-10-24); on your own, behind you.
        let inParty = session.joinedParty != nil || allies.contains { $0.waiting == nil }
        if let follower {
            follower.follow(player, dt: dt, footstep: player.footstep(behind: inParty ? 18 : 36), canStand: standable, beside: inParty)
            follower.zPosition = depth(at: follower.position)
            follower.settle()
        }
        // Your friends line up behind you; those waiting for you turn to watch you come.
        var leader: Walker = inParty ? player : follower ?? player
        var place = inParty || follower == nil ? 1 : 2
        for ally in allies {
            if ally.waiting == nil {
                let behind = CGFloat(place) * 36
                ally.node.follow(leader, dt: dt, footstep: player.footstep(behind: behind), canStand: standable)
                ally.pet?.follow(ally.node, dt: dt, footstep: player.footstep(behind: behind + 18), canStand: standable, beside: true)
                leader = ally.node
                place += 1
            } else if ally.node.position.distance(to: player.position) < Walker.nameRange {
                ally.node.face(toward: player.position - ally.node.position)
            }
            ally.node.zPosition = depth(at: ally.node.position)
            ally.node.settle()
            if let pet = ally.pet {
                pet.zPosition = depth(at: pet.position)
                pet.settle()
            }
        }
        player.settle()
        cam.position = keptInBox(player.position + CGVector(dx: 0, dy: player.lift))
        FrameTiming.shared.lap("you")
        for id in nearLands {
            lands[id]?.stage.update(dt: dt, player: player.position, camera: cam.position, scale: cam.xScale, screen: size,
                                    isHere: id == here?.id)
        }
        FrameTiming.shared.lap("lands")
        // Your legs hidden in tall grass (`Walker.wade`).
        let wading = here.flatMap { lands[$0.id]?.stage.wading(at: player.position, width: player.frameWidth) }
        player.wade(wading)
        FrameTiming.shared.lap("wade")
        #if DEBUG
        wadeForDebug = wading.map { cut in "\(Int(cut.max() ?? 0))/\(cut.filter { $0 > 0 }.count)" } ?? "-"
        #endif
        if !LandStage.isOffForDebug("footprints") {
            footprints.update(dt: dt, footfalls: Walker.footfalls(in: layer)) { self.printLook(at: $0, lift: $1) }
        }
        FrameTiming.shared.lap("prints")
        updateAir(dt)
        Walker.declutterTags(in: self, dt: dt)
        FrameTiming.shared.lap("air")
        if currentTime - lookedAround > 0.25 {
            lookedAround = currentTime
            lookAround()
        }
        FrameTiming.shared.lap("look")
        liftOutOfTheDark()
        FrameTiming.shared.lap("edge")
    }

    /// The actions SpriteKit ran after `update` (every `run`, the walkers' animations), timed.
    override func didEvaluateActions() {
        FrameTiming.shared.lap("actions")
    }

    /// Settings → Developer's frame timing, over the joystick: renewed once a second (`FrameTiming`).
    private var timingLabel: SKLabelNode?
    private var timingBack: SKSpriteNode?

    private func showTiming() {
        if timingLabel == nil {
            let back = SKSpriteNode(color: UIColor(white: 0, alpha: 0.6), size: .zero)
            back.anchorPoint = CGPoint(x: 0.5, y: 0)
            back.zPosition = 1_000_000
            cam.addChild(back)
            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.fontSize = 10
            label.fontColor = .white
            label.numberOfLines = 0
            label.verticalAlignmentMode = .bottom
            label.horizontalAlignmentMode = .center
            label.zPosition = 1
            back.addChild(label)
            timingBack = back
            timingLabel = label
        }
        guard let label = timingLabel, let back = timingBack else { return }
        back.isHidden = false
        label.preferredMaxLayoutWidth = size.width - 24
        label.text = FrameTiming.shared.summary
        let frame = label.frame
        back.size = CGSize(width: frame.width + 12, height: frame.height + 8)
        label.position = CGPoint(x: 0, y: 4)
        back.position = CGPoint(x: 0, y: -size.height / 2 + 230)
    }

    /// Your way across the ice (`isIce`): how fast and which way you're going, in points a second.
    private var slide = CGVector.zero
    private var sliding = false
    /// How quickly your feet take you where you push on ice (a second's share), and how long you slide
    /// on after letting go.
    private static let iceGrip: CGFloat = 2.2
    private static let iceSlide: CGFloat = 0.75

    /// Whether you can step onto a point from where you stand: onto ground you can walk on (on a land
    /// not laid out yet, anywhere but its rivers and lakes, `World.isWalkable`), and over a border
    /// only where it's open.
    private func canStand(at point: CGPoint) -> Bool {
        let cell = Self.cell(at: point)
        guard store.isWalkable(cell) else { return false }
        guard !onDrawnWater(point, cell: cell) else { return false }
        guard !inTheMist(cell) else { return false }
        guard canCross(from: Self.cell(at: player.position), to: cell) else {
            if Self.singleLand, let crossing = crossings[cell] { sayClosed(crossing) }
            return false
        }
        return true
    }

    /// Whether a point on a walkable cell lies on water as the cartoon world draws it (the designer, 2026-12-10: the
    /// hero stood in the pond). Its corner-Wang banks (`GroundTiles.cartoonWang`) draw a corner as water when any of
    /// the four cells round it is, so the water reaches half a cell into the grass beside it: the quarter of the cell
    /// toward such a corner is water, but for a small square in the cell's middle, where the shore runs. Only in a
    /// land with moving cartoon water (`CartoonGround.waterField`); ice is walked on as before.
    private func onDrawnWater(_ point: CGPoint, cell: GridPoint) -> Bool {
        guard DebugLaunch.cartoonWorld, let land = store.land(at: cell) else { return false }
        let moving: Bool
        if let known = movingWaterLands[land.id] { moving = known } else {
            moving = CartoonGround.waterField(land: land.id) != nil
            movingWaterLands[land.id] = moving
        }
        guard moving, !store.isIce(cell) else { return false }
        let grid = WorldMap.unproject(point)
        let fx = grid.x / WorldMap.tileSize - CGFloat(cell.col), fy = grid.y / WorldMap.tileSize - CGFloat(cell.row)
        guard max(abs(fx - 0.5), abs(fy - 0.5)) > Self.shoreMiddle else { return false }
        let dc = fx < 0.5 ? -1 : 1, dr = fy < 0.5 ? -1 : 1
        return [GridPoint(col: cell.col + dc, row: cell.row), GridPoint(col: cell.col, row: cell.row + dr),
                GridPoint(col: cell.col + dc, row: cell.row + dr)].contains { store.ground(at: $0) == .water && !store.isWalkable($0) }
    }
    /// Which lands draw moving cartoon water (`onDrawnWater`), by id, found once each.
    private var movingWaterLands: [String: Bool] = [:]
    /// How far from a cell's middle, in cells, the drawn shore leaves you room (`onDrawnWater`).
    private static let shoreMiddle: CGFloat = 0.12

    /// Whether a cell lies in the darkest of a boxed land's edge (`mistKeepOut` cells from it), away
    /// from a road's crossing: you're kept out of it, so you never walk in a mostly dark view (the
    /// designer, 2026-12-07). The roads still take you to their crossings.
    private func inTheMist(_ cell: GridPoint) -> Bool {
        guard Self.singleLand, onlyBoxed, edgeDistance(of: cell) < Self.mistKeepOut else { return false }
        for dr in -3...3 {
            for dc in -3...3 where crossings[GridPoint(col: cell.col + dc, row: cell.row + dr)] != nil { return false }
        }
        return true
    }

    /// The camera kept so the view shows land, not mist, at a boxed land's edges and corners (the designer,
    /// 2026-12-07; then 2026-12-08: on a 16 Pro's tall screen still a fifth of it mist, at most about 15%):
    /// points `viewShare` of the way from the screen's middle to its edges and corners stay `cameraMargin`
    /// cells inside the box, so only the outer band of the screen reaches into the mist, at any zoom and on
    /// any screen. You walk on toward the edge under it. Where the box is too small for that across, the
    /// camera stays on its middle that way.
    private func keptInBox(_ point: CGPoint) -> CGPoint {
        guard Self.singleLand, onlyBoxed, let box = onlyBox else { return point }
        let tile = WorldMap.tileSize, margin = Self.cameraMargin * tile
        let half = CGSize(width: size.width * cam.xScale * Self.viewShare / 2, height: size.height * cam.yScale * Self.viewShare / 2)
        // The screen's reach in grid points from its middle (the projection is linear): its corners and edges' middles.
        let reach = [(-1, -1), (-1, 1), (1, -1), (1, 1), (0, -1), (0, 1), (-1, 0), (1, 0)].map {
            WorldMap.unproject(CGPoint(x: CGFloat($0.0) * half.width, y: CGFloat($0.1) * half.height))
        }
        let left = reach.map(\.x).min() ?? 0, right = reach.map(\.x).max() ?? 0
        let down = reach.map(\.y).min() ?? 0, up = reach.map(\.y).max() ?? 0
        var grid = WorldMap.unproject(point)
        let low = CGPoint(x: CGFloat(box.low.col) * tile + margin - left, y: CGFloat(box.low.row) * tile + margin - down)
        let high = CGPoint(x: CGFloat(box.high.col + 1) * tile - margin - right, y: CGFloat(box.high.row + 1) * tile - margin - up)
        grid.x = low.x < high.x ? min(max(grid.x, low.x), high.x) : (low.x + high.x) / 2
        grid.y = low.y < high.y ? min(max(grid.y, low.y), high.y) : (low.y + high.y) / 2
        // You stay near the middle, in reach of a tap and clear of the joystick and buttons along the screen's
        // foot: that wins over the mist (Jurgen, 2026-12-08: at an edge the hero stood 90% across, by the
        // buttons, a gate and its fence half in the dark; the designer: in the middle 70% at most, the camera
        // running on past the edge into the mist).
        let kept = WorldMap.project(grid)
        let room = CGSize(width: size.width * cam.xScale * Self.heroRoom, height: size.height * cam.yScale * Self.heroRoom)
        return CGPoint(x: min(max(kept.x, point.x - room.width), point.x + room.width),
                       y: min(max(kept.y, point.y - room.height), point.y + room.height))
    }

    /// How far from the screen's middle the camera lets you stand at a land's edge, a share of the screen
    /// (`keptInBox`): 0.2, the middle 40%, so a gate or fence at the edge shows whole with room past it.
    static let heroRoom: CGFloat = 0.2

    /// How much of the screen, across and down from its middle, stays out of the mist (`keptInBox`).
    static let viewShare: CGFloat = 0.85

    /// How far inside the box those points stay, in cells: past the mist's darkest (`mistKeepOut`).
    static let cameraMargin: CGFloat = 2

    /// How near a boxed land's edge you can walk, in cells (`inTheMist`; the mist there over 60% dark).
    static let mistKeepOut: CGFloat = 2

    /// When you last heard a road was closed (`sayClosed`), so it's said once every few seconds.
    private var lastClosedNotice = Date.distantPast

    /// A road out a quest keeps closed, one land at a time: which quest opens it, in the chat, and
    /// the hero's "It's closed…", as the lands had it before the continent (v0.4).
    private func sayClosed(_ crossing: (land: MapDef, neighbour: Continent.Neighbour, exit: MapDef.Exit)) {
        guard Date().timeIntervalSince(lastClosedNotice) > 3 else { return }
        lastClosedNotice = Date()
        let required = crossing.neighbour.quest ?? crossing.exit.requires
        let quest = required.flatMap { Content.shared.quest($0)?.title } ?? L("a quest")
        session.post(L("The road to {map} is closed. Finish “{quest}” first.", ["map": crossing.land.name, "quest": quest]), .quest)
        heroSay(L("It's closed…"), rude: false)
    }

    /// Whether the borders you can walk across, by the two lands' ids (in order), are open: worked
    /// out when they're wanted, and again after a window closes (a quest may have opened one).
    private var openBorders: [String: Bool] = [:]

    /// Whether a step from one world cell to the next is allowed: within a land always; from one
    /// land into another only where you can cross the border between them (`Continent.Neighbour`:
    /// a road joins them, its quest done), as on the lands' own maps.
    private func canCross(from: GridPoint, to: GridPoint) -> Bool {
        if Self.singleLand, let only {
            // Out of the land drawn only over a road's crossing, once it's open.
            guard let b = store.land(at: to)?.id, b != only else { return true }
            guard let crossing = crossings[to] else { return false }
            let joined = Continent.joined(only, b, done: session.hasCompleted)
            return crossing.neighbour.isCrossable(done: session.hasCompleted, joined: joined)
        }
        guard let a = store.land(at: from)?.id, let b = store.land(at: to)?.id, a != b else { return true }
        let key = a < b ? a + "|" + b : b + "|" + a
        if let known = openBorders[key] { return known }
        var open = false
        if let def = Content.shared.map(a), let neighbour = Continent.neighbours(of: def).first(where: { $0.def.id == b }) {
            open = neighbour.isCrossable(done: session.hasCompleted, joined: Continent.joined(a, b, done: session.hasCompleted))
        }
        openBorders[key] = open
        return open
    }

    /// Tapping someone of a land's walks you up to talk to them; a passer-by turns to you and shows
    /// who they are; the ground walks you there, the shortest way within reach (`World.path`), to the
    /// very spot if you can stand on it.
    /// Nothing while you follow a party you've joined: it leads you (`update`).
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isInputLocked, session.joinedParty == nil, let point = touches.first?.location(in: layer) else { return }
        for land in lands.values {
            guard let npc = land.stage.npc(tappedAt: point) else { continue }
            talkTarget = (land.def.id, npc.def.id)
            npc.node.revealTag()
            walk(to: npc.node.position + land.shift, marked: false)
            return
        }
        talkTarget = nil
        for land in lands.values {
            guard let crowd = land.stage.crowd else { continue }
            let spot = land.stage.local(point)
            if let adventurer = crowd.adventurer(at: spot) {
                crowd.greet(at: spot, from: land.stage.local(player.position))
                player.path = []
                onInspect?(.adventurer(adventurer))
                return
            }
            crowd.greet(at: spot, from: land.stage.local(player.position))
        }
        // A tap on a hilltop means the top, not the ground it hides: worked out by the land there.
        // One on a harbor's pier means its deck, drawn a little over the sea.
        var ground = point
        let deck = CGPoint(x: point.x, y: point.y - WorldMap.pierHeight)
        if let owner = store.land(at: Self.cell(at: point)), let land = lands[owner.id] {
            let local = CGPoint(x: point.x - land.shift.dx, y: point.y - land.shift.dy)
            ground = land.map.groundPoint(under: local) + land.shift
        } else if store.pier(at: Self.cell(at: deck)) != nil {
            ground = deck
        }
        walk(to: ground, marked: true)
    }

    /// Walks you to `ground` (the continent's points) the shortest way within reach, to the very
    /// spot if you can stand on it; `marked`, with the tap's mark where you'll stop.
    /// Debug `tapwalk=dx_dy`: as if you tapped the cell that far from where you stand.
    /// Sets you down `dx`, `dy` cells on (on the nearest open ground there), as a fast walk would
    /// bring you: the benchmark (`DebugLaunch` `bench`) streams lands in as you'd walk them.
    func jumpForDebug(_ dx: Int, _ dy: Int) {
        let here = Self.cell(at: player.position)
        guard let landing = store.landing(for: GridPoint(col: here.col + dx, row: here.row + dy)) else { return }
        move(to: Self.center(of: landing))
    }

    /// Over the border into `id` as if you'd walked over its road (the benchmark, `bench`).
    func crossForDebug(_ id: String) {
        guard let def = Content.shared.map(id) else { return }
        cross(into: def)
    }

    /// Walks you to the nearest cell where the road to `id` crosses the border (`walkout`).
    func walkOutForDebug(_ id: String) {
        let here = player.position
        guard let cell = crossings.filter({ $0.value.land.id == id }).keys
            .min(by: { Self.center(of: $0).distance(to: here) < Self.center(of: $1).distance(to: here) }) else { return }
        walk(to: Self.center(of: cell), marked: true)
    }

    func tapWalkForDebug(_ dx: Int, _ dy: Int) {
        let here = Self.cell(at: player.position)
        walk(to: Self.center(of: GridPoint(col: here.col + dx, row: here.row + dy)), marked: true)
    }

    private func walk(to ground: CGPoint, marked: Bool) {
        let tapped = Self.cell(at: ground)
        guard let start = store.nearestWalkable(to: Self.cell(at: player.position), within: 2),
              let goal = store.nearestWalkable(to: tapped) else { return }
        var points = store.path(from: start, to: goal) { [unowned self] in self.canCross(from: $0, to: $1) }.map { Self.center(of: $0) }
        guard !points.isEmpty || start == goal else { return }
        if goal == tapped {
            if points.isEmpty { points = [ground] } else { points[points.count - 1] = ground }
        }
        player.path = points
        if marked, let end = points.last {
            Effects.tapMarker(at: end + CGVector(dx: 0, dy: groundHeight(at: end)), in: layer)
        }
    }

    /// Once you're near enough whoever you were walking up to, their window opens; if you stop short
    /// (the way was blocked), you've given up.
    private func checkTalkTarget() {
        guard let target = talkTarget, let stage = lands[target.land]?.stage,
              let npc = stage.npcs.first(where: { $0.def.id == target.npc }) else { return }
        let at = npc.node.position + stage.shift
        if player.position.distance(to: at) <= talkRange {
            talkTarget = nil
            player.path = []
            player.setWalking(false)
            player.face(toward: at - player.position, keepingBias: false)
            onTalk?(npc.def)
        } else if player.path.isEmpty {
            talkTarget = nil
        }
    }

    // MARK: The land you're in

    /// Each step onto a new cell: footsteps, the land you're in, and where you stand there for the
    /// game to keep (its own points and cell, as on a land of its own).
    private func checkCell() {
        let cell = Self.cell(at: player.position)
        if Self.singleLand, let only, here?.id == only, !isInputLocked, let crossing = crossings[cell],
           store.land(at: cell)?.id != only {
            cross(into: crossing.land)
            return
        }
        // Till the land you start in is laid out, you're in none, standing still or not.
        let starting = here == nil
        if starting { checkLand(at: cell) }
        guard cell != lastCell || (starting && here != nil) else { return }
        lastCell = cell
        if GameSettings.footsteps, !starting {
            // Alternate feet, a touch louder and softer.
            leftFoot.toggle()
            SoundEffects.shared.play(.step, volume: leftFoot ? 0.6 : 0.45)
        }
        if !starting { checkLand(at: cell) }
        guard let here, let land = lands[here.id] else { return }
        session.playerPosition = CGPoint(x: player.position.x - land.shift.dx, y: player.position.y - land.shift.dy)
        session.mapCell = store.local(cell, in: land.place)
        guard !starting else { return }
        // On a land not laid out yet, you're still in the last one (`checkLand`): none of its caves
        // or monsters there. Out on its harbor's pier, you're still in it.
        let ashore = store.land(at: cell)
        guard (ashore ?? store.pier(at: cell))?.id == here.id else { return }
        // Into a cave through its mouth, or aboard a ship at the end of a harbor's pier, over the
        // sea to the land it sails to: off where you are, behind the card.
        let cave = land.map.exit(at: session.mapCell).flatMap { Content.shared.world[$0.to] == nil ? $0 : nil }
        let ship = land.map.boarding(at: session.mapCell)
        // A ship a quest has to ready first (`MapDef.Exit.requires`) stays moored: said once as you
        // step up to it.
        if let ship, !session.canTravel(ship) {
            if !refusedBoarding { refuseBoarding(ship) }
            refusedBoarding = true
            return
        }
        refusedBoarding = false
        if let exit = cave ?? ship {
            isInputLocked = true
            player.path = []
            player.setWalking(false)
            onTravel?(exit)
            return
        }
        // Out in the wild, now and then, the land's monsters (`MapDef.Encounters`), as on its own map;
        // none out on a pier.
        guard ashore != nil, let encounters = here.encounters else { return }
        stepsSinceBattle += 1
        // A little less often on a main road (the user, 2026-11-25), still now and then.
        let onRoad = land.map.mainRoads.contains(session.mapCell)
        let rate = encounters.rate * (onRoad ? Self.roadEncounterShare : 1)
        if !holdsEncounters, stepsSinceBattle > encounters.graceSteps, Double.random(in: 0..<1) < rate {
            stepsSinceBattle = 0
            startEncounter(encounters)
        }
    }

    /// How often monsters turn up on a main road (`WorldMap.mainRoads`) next to off it: 30% less.
    static let roadEncounterShare = 0.7

    /// The screen flashes twice and the battle begins, where you stand (`WorldScene.startEncounter`).
    private func startEncounter(_ encounters: MapDef.Encounters) {
        isInputLocked = true
        player.path = []
        talkTarget = nil
        player.setWalking(false)
        let flash = SKSpriteNode(color: .white, size: size)
        flash.alpha = 0
        flash.zPosition = 50_000
        cam.addChild(flash)
        let peak = encounterFlashPeak
        Task {
            await flash.run(.sequence([
                .fadeAlpha(to: peak, duration: 0.08), .fadeAlpha(to: 0, duration: 0.08),
                .fadeAlpha(to: peak, duration: 0.08), .fadeAlpha(to: 0, duration: 0.08),
            ]))
            flash.removeFromParent()
            onEncounter?(encounters, battleBackdrop(hiding: nil))
        }
    }

    /// What's on screen right now, for behind a battle: you (and a boss, `npcID`) and the tap marks
    /// left out, as the battle draws the party itself.
    func battleBackdrop(hiding npcID: String?) -> SKTexture? {
        // Not while hills or shore on screen are still waiting to be drawn: SpriteKit has crashed
        // picturing a land half built (#334, on CI), and a party you've joined walks you into lands
        // faster than you'd go (playtesting 2026-10-31: a crash as a battle began in one). The
        // battle's own ground then, as when there's nothing to picture.
        let you = Self.cell(at: cam.position)
        guard isReady, !waiting.contains(where: { distance(of: $0, from: you) <= Self.screenReach }) else { return nil }
        let visible = CGRect(x: cam.position.x - size.width / 2, y: cam.position.y - size.height / 2, width: size.width, height: size.height)
        let boss: [SKNode] = lands.values.flatMap { land in land.stage.npcs.filter { $0.def.id == npcID }.map(\.node) }
        var hidden: [SKNode] = [player]
        if let follower { hidden.append(follower) }
        for ally in allies {
            hidden.append(ally.node)
            if let pet = ally.pet { hidden.append(pet) }
        }
        hidden += boss
        hidden += layer.children.filter { $0.name == Effects.tapMarkerName }
        // Nor the shadows whose shader takes a value of its own from each sprite (walkers' cast
        // shadows, scenery's on a slope): gathering those for the picture, SpriteKit read past
        // them and crashed on a phone as a battle began (2026-11-17,
        // `SKCNode::addBatchAttributeValues` under `textureFromNode`). The hills' and shore's
        // strips stay: leaving the picture out wherever one was on screen left most battles on
        // the bare ground.
        Walker.hideFigures(true)
        let stages = nearLands.compactMap { lands[$0]?.stage }
        stages.forEach { $0.hideSlopeShadows(true) }
        defer {
            Walker.hideFigures(false)
            stages.forEach { $0.hideSlopeShadows(false) }
        }
        hidden.forEach { $0.isHidden = true }
        defer { hidden.forEach { $0.isHidden = false } }
        guard let picture = view?.texture(from: layer, crop: visible) else { return nil }
        // One with nothing in it (as debug launches on CI get), none: the battle's own ground then
        // rather than its bare colour. The map's ground fills the screen, so a few points tell.
        let side = 16
        guard let pixels = PixelImage.pixels(of: picture.cgImage(), width: side, height: side),
              stride(from: 3, to: pixels.count, by: 4).contains(where: { pixels[$0] > 0 }) else { return nil }
        return picture
    }

    // MARK: Talk, duels and the Homeward Feather (`MapScene`)

    /// The HUD's Talk button: whoever's near enough, unless something else has the map.
    func talkToNearby() {
        guard !isInputLocked, let near = nearbyTalk, let stage = lands[near.land]?.stage,
              let npc = stage.npcs.first(where: { $0.def.id == near.npc }) else { return }
        talkTarget = nil
        player.path = []
        player.setWalking(false)
        player.face(toward: npc.node.position + stage.shift - player.position, keepingBias: false)
        onTalk?(npc.def)
    }

    /// You said something in the Chat window: a bubble over your head, and maybe an answer from
    /// someone about you.
    func heroSay(_ text: String, rude: Bool) {
        player.say(text)
        session.postChat(text, from: session.data.hero.name, kind: .you)
        if let here, let stage = lands[here.id]?.stage { stage.crowd?.reply(near: stage.local(player.position), scolding: rude) }
    }

    /// You picked an emote: over your head, and maybe one back from someone about you.
    func heroEmote(_ emote: Emote) {
        player.emote(emote)
        if let here, let stage = lands[here.id]?.stage { stage.crowd?.answer(emote, near: stage.local(player.position), seen: { ClearView.shows($0, in: self) }) }
    }

    /// An adventurer's answer (befriended, invited), in a bubble over them, wherever they are.
    func adventurerSays(_ line: String, _ id: UUID) {
        for land in lands.values { land.stage.crowd?.say(line, from: id) }
    }

    /// After a duel you won, the rival skulks off.
    func dismissAdventurer(_ id: UUID) {
        for land in lands.values { land.stage.crowd?.remove(id, poof: true) }
        if session.nearbyAdventurer?.id == id { session.nearbyAdventurer = nil }
    }

    /// A duel: the screen flashes red twice and it begins, where you stand.
    func startDuel(with rival: Adventurer) {
        guard !isInputLocked else { return }
        isInputLocked = true
        player.path = []
        talkTarget = nil
        player.setWalking(false)
        let flash = SKSpriteNode(color: UIColor(red: 1, green: 0.4, blue: 0.35, alpha: 1), size: size)
        flash.alpha = 0
        flash.zPosition = 50_000
        cam.addChild(flash)
        Task {
            await flash.run(.sequence([.fadeAlpha(to: 0.7, duration: 0.1), .fadeAlpha(to: 0, duration: 0.1), .fadeAlpha(to: 0.7, duration: 0.1), .fadeAlpha(to: 0, duration: 0.1)]))
            flash.removeFromParent()
            onDuel?(rival, battleBackdrop(hiding: nil))
        }
    }

    /// A waystone carrying you off (`WaystoneMagic.away`), its light from the stone you touched; then `done`.
    func waystoneAway(then done: @escaping () -> Void) {
        isInputLocked = true
        player.path = []
        player.setWalking(false)
        player.idles = false
        // The stone you're touching: the one near enough to talk to, in this layer's points.
        let stone = nearbyTalk.flatMap { near in
            lands[near.land]?.stage.npcs.first { $0.def.id == near.npc && $0.def.role == .waystone }?.node
        }.flatMap { node in node.parent.map { layer.convert(node.position, from: $0) } }
        // In its colours as the stone's land draws it (`WaystoneMagic.Glow`).
        let glow = WaystoneMagic.Glow.of(nearbyTalk?.land ?? here?.id)
        WaystoneMagic.away(player, from: stone, glow: glow, in: layer, then: done)
    }

    /// Before you're shown: you aren't there yet (`waystoneArrive` brings you out of the light).
    func awaitWaystoneArrival() {
        player.idles = false
        WaystoneMagic.hold(player)
    }

    /// Arriving by waystone: out of the light in a ring of runes.
    func waystoneArrive() {
        WaystoneMagic.arrive(player, glow: WaystoneMagic.Glow.of(here?.id ?? session.data.mapID), in: layer) { [weak self] in
            self?.player.idles = true
        }
    }

    func featherAway(then done: @escaping () -> Void) {
        isInputLocked = true
        player.path = []
        player.setWalking(false)
        player.idles = false
        departure = FeatherMagic.away(player, in: layer, then: done)
    }

    func awaitFeatherArrival() {
        departure?.removeFromParent()
        departure = nil
        player.idles = false
        FeatherMagic.hold(player)
    }

    func featherArrive() {
        FeatherMagic.arrive(player, in: layer) { [weak self] in self?.player.idles = true }
    }

    func bridgeArrive() {
        TravelPixels.bridge(at: player.position, in: layer)
    }



    /// Back from a battle or a window (`MapScene`): you can walk again, as whoever you've become.
    func resume() {
        openBorders = [:]
        for land in lands.values { land.stage.openGates() }
        isInputLocked = false
        lastUpdate = 0
        input.move = .zero
        refreshHero()
        refreshFollower()
        refreshAllies()
    }

    // MARK: Your party

    /// Keeps your party on the continent in step with who's in it (`WorldScene.refreshAllies`):
    /// friends at your side walk behind you, friends waiting for you stand at their spot (once their
    /// land's laid out), one who left stays about as an adventurer you can invite back.
    private func refreshAllies() {
        let members = session.partyMembers.filter { friend in friend.waitingAt.map { lands[$0.mapID] != nil } ?? true }
        guard members.map(\.id) != allies.map(\.id) || members.map(\.waitingAt) != allies.map(\.waiting)
                || members.map({ $0.petSpecies != nil }) != allies.map({ $0.pet != nil }) else { return }
        for ally in allies where !members.contains(where: { $0.id == ally.id }) {
            if let friend = session.friends.first(where: { $0.id == ally.id }) ?? session.partedGuests.removeValue(forKey: ally.id),
               !session.isInParty(friend),
               let here, let stage = lands[here.id]?.stage, let crowd = stage.crowd {
                // Left the party (a friend, or a guest): they stay here, so you can invite them back.
                crowd.rejoin(friend, at: stage.local(ally.node.position), world: stage.world)
            } else {
                // Gone: unfriended, or off to wait for you somewhere else.
                SkillEffects.smoke(at: ally.node.position, in: layer)
            }
            ally.node.removeFromParent()
            ally.pet?.removeFromParent()
        }
        allies = members.enumerated().map { index, friend in
            if var existing = allies.first(where: { $0.id == friend.id }) {
                // Fainted beside you: off to their checkpoint, to wait for you there.
                if let spot = friend.waitingAt, spot != existing.waiting, let there = point(for: spot, index: index) {
                    SkillEffects.smoke(at: existing.node.position, in: layer)
                    move(existing, to: there)
                }
                existing.waiting = friend.waitingAt
                if existing.pet == nil, let pet = companionWalker(of: friend, beside: existing.node) {
                    SkillEffects.smoke(at: pet.position, in: layer)
                    existing.pet = pet
                }
                return existing
            }
            let node = Walker(cycle: art.walkCycle(session.artID(for: friend)), label: friend.name, labelColor: HUDStyle.partyGreen, badge: .bot)
            node.setWeapon(GameSession.weapon(for: friend))
            node.walkSpeed = 105
            node.tagMode = .whenStill
            if let spot = friend.waitingAt, let there = point(for: spot, index: index) {
                node.position = there
            } else {
                // Recruited here: they start where they stood.
                let beside = player.position + CGVector(dx: -40, dy: -10)
                var start = store.isWalkable(Self.cell(at: beside)) ? beside : player.position
                for land in lands.values {
                    guard let crowd = land.stage.crowd, let spot = crowd.position(of: friend.id) else { continue }
                    start = spot + land.shift
                    crowd.remove(friend.id, poof: false)
                    break
                }
                node.position = start
            }
            layer.addChild(node)
            return Ally(id: friend.id, node: node, pet: companionWalker(of: friend, beside: node), waiting: friend.waitingAt)
        }
    }

    /// A friend's companion, if they have one, set down at their side.
    private func companionWalker(of friend: Adventurer, beside node: Walker) -> Walker? {
        guard let species = friend.petSpecies.flatMap(session.content.monster) else { return nil }
        let walker = Walker(cycle: art.walkCycle(species.art), label: nil)
        walker.walkSpeed = 110
        walker.motion = IdleMotion.of(art: species.art)
        let side = node.position + CGVector(dx: 24, dy: 0)
        walker.position = store.isWalkable(Self.cell(at: side)) ? side : node.position
        layer.addChild(walker)
        walker.settle()
        return walker
    }

    /// Puts a friend, and their companion, somewhere else at once.
    private func move(_ ally: Ally, to point: CGPoint) {
        ally.node.position = point
        ally.node.setWalking(false)
        guard let pet = ally.pet else { return }
        let side = point + CGVector(dx: 24, dy: 0)
        pet.position = store.isWalkable(Self.cell(at: side)) ? side : point
        pet.setWalking(false)
    }

    /// Where a friend waiting for you stands on the continent (`WorldScene.point(for:index:)`): where
    /// they were left on their land (a step apart from the others there), or its checkpoint's spot,
    /// on ground they can stand on. None till that land's laid out.
    private func point(for spot: Spot, index: Int) -> CGPoint? {
        guard let land = lands[spot.mapID] else { return nil }
        let map = land.map
        var anchor = map.center(of: map.center)
        if let entry = spot.entry { anchor = map.center(of: map.entryCell(from: entry)) }
        if let position = spot.position, position.count == 2 { anchor = CGPoint(x: position[0], y: position[1]) }
        let apart = [CGVector(dx: -36, dy: 10), CGVector(dx: 36, dy: 10), CGVector(dx: -18, dy: -22), CGVector(dx: 18, dy: -22)]
        let wanted = anchor + apart[index % apart.count]
        var local = anchor
        if map.isWalkable(map.rawCell(at: wanted)) {
            local = wanted
        } else if let open = map.nearestWalkable(to: map.cell(at: wanted)) {
            local = map.center(of: open)
        }
        return local + land.shift
    }

    // MARK: What you lost

    /// What you lost when you fell (`LostPile`), lying where you fell once its land's laid out, and
    /// the HUD's Pick up button while you stand by it (`GameSession.nearbyPile`). Picked up, or taken
    /// by someone else, it goes in a puff of smoke.
    private func refreshPiles() {
        session.watchPiles()
        let piles = session.lostPiles
        for (id, node) in pileNodes where !piles.contains(where: { $0.id == id && lands[$0.mapID] != nil }) {
            if !piles.contains(where: { $0.id == id }) { SkillEffects.smoke(at: node.position, in: layer) }
            node.removeFromParent()
            pileNodes[id] = nil
            pileLooks[id] = nil
        }
        // One that's changed (more dropped on it, some picked up) is drawn anew.
        for pile in piles where pileNodes[pile.id] != nil && pileLooks[pile.id] != PileArt.look(of: pile) {
            pileNodes.removeValue(forKey: pile.id)?.removeFromParent()
        }
        for pile in piles where pileNodes[pile.id] == nil {
            guard let at = point(of: pile) else { continue }
            let node = PileArt.node(for: pile)
            pileLooks[pile.id] = PileArt.look(of: pile)
            node.position = at
            node.zPosition = -at.y
            layer.addChild(node)
            node.settle()
            pileNodes[pile.id] = node
        }
        let near = pileNodes.map { (id: $0.key, distance: $0.value.position.distance(to: player.position)) }
            .filter { $0.distance <= GameSession.pickUpReach }
            .min { $0.distance < $1.distance }?.id
        if session.nearbyPile != near { session.nearbyPile = near }
    }

    /// Where a pile lies on the continent: where you fell on its land, on ground you can stand on.
    /// None till that land's laid out.
    private func point(of pile: LostPile) -> CGPoint? {
        guard let land = lands[pile.mapID] else { return nil }
        let map = land.map
        var local = map.center(of: map.center)
        if let position = pile.position, position.count == 2 { local = CGPoint(x: position[0], y: position[1]) }
        if !map.isWalkable(map.rawCell(at: local)), let open = map.nearestWalkable(to: map.cell(at: local)) {
            local = map.center(of: open)
        }
        return local + land.shift
    }

    /// Who's heading off on their own after a while in a party with you (`GameSession.passPartyTime`),
    /// to say goodbye once they're back among the crowd.
    private var goodbyes: [UUID] = []

    /// Keeps the party you've joined in step (`GameSession.joinedParty`): the crowd its leader's in
    /// leads you, and who walks with them is who's in it. You've left it once you're far from whoever
    /// leads it, or they're nowhere about. Whoever's time with you is up heads off and says goodbye
    /// (`sayGoodbyes`).
    private func keepUpWithParties() {
        if !isInputLocked {
            let gone = session.passPartyTime()
            goodbyes += gone.left.map(\.id)
            if let leader = gone.headedOff { goodbyes.append(leader.id) }
        }
        if let leader = session.joinedParty?.leader {
            if hostLand == nil {
                for (id, land) in lands where land.stage.crowd?.lead(you: leader.id) == true {
                    hostLand = id
                    break
                }
            }
            if let id = hostLand, let land = lands[id], let crowd = land.stage.crowd, crowd.yourLeader == leader.id,
               let place = crowd.yourPlace {
                if (place.leader + land.shift).distance(to: player.position) > GameSession.joinedReach {
                    session.leaveJoinedParty(.wandered)
                } else {
                    let group = crowd.group(of: leader.id)
                    if group.map(\.id) != session.joinedParty?.members.map(\.id) { session.joinedParty?.members = group }
                }
            } else {
                session.leaveJoinedParty(.gone)
            }
        }
        if session.joinedParty == nil, let id = hostLand {
            lands[id]?.stage.crowd?.letYouGo()
            hostLand = nil
        }
    }

    /// Those heading off say goodbye, from among the crowd (a friend who left your party has just
    /// rejoined it, `refreshAllies`).
    private func sayGoodbyes() {
        for id in goodbyes {
            adventurerSays(GameSession.goodbyes.randomElement() ?? L("See you around!"), id)
        }
        goodbyes = []
    }

    /// Where you walk in the party you've joined, in the scene's points, while its land's crowd
    /// leads you.
    private func yourPlace() -> (spot: CGPoint, going: Bool)? {
        guard let id = hostLand, let land = lands[id], let place = land.stage.crowd?.yourPlace else { return nil }
        return (place.spot + land.shift, place.going)
    }

    /// Whether a point is a way off the continent: into a cave's mouth, or aboard a ship.
    private func leadsAway(_ point: CGPoint) -> Bool {
        let cell = Self.cell(at: point)
        guard let owner = store.land(at: cell) ?? store.pier(at: cell), let land = lands[owner.id] else { return false }
        let local = store.local(cell, in: land.place)
        let cave = land.map.exit(at: local).map { Content.shared.world[$0.to] == nil } ?? false
        return cave || land.map.boarding(at: local) != nil
    }

    /// Friends waiting for you set off with you again once you reach them.
    private func rejoinWaitingFriends() {
        guard !isInputLocked else { return }
        for ally in allies where ally.waiting != nil && ally.node.position.distance(to: player.position) < rejoinRange {
            session.rejoin(ally.id)
            ally.node.say([L("There you are!"), L("Let's go!"), L("Back together!")].randomElement() ?? L("Let's go!"))
        }
    }

    /// Picks up a new look or name from the Character screen, the title you wear, the gold name at
    /// the top level and what's in your hands (`WorldScene.refreshHero`).
    private func refreshHero() {
        let key = "\(session.data.hero.name)|\(session.heroLookKey)|\(session.data.title ?? "")|\(session.data.hero.level)"
        guard key != heroKey else { return }
        if heroKey != nil {
            player.setCycle(art.walkCycle(GameSession.heroArt))
            player.setLabel(session.data.hero.name)
        }
        player.setTitle(session.wornTitle)
        player.setLabelColor(WorldScene.nameColor(level: session.data.hero.level))
        player.setWeapon(session.equipped(.weapon))
        heroKey = key
    }

    /// Keeps your companion in step: switched, renamed or recoloured; a fainted one out of sight
    /// till it's healed (`WorldScene.refreshFollower`).
    private func refreshFollower() {
        let pet = session.activePet.flatMap { $0.hp > 0 ? $0 : nil }
        let key = pet.map { "\($0.id)|\($0.name)" }
        guard key != followerKey else { return }
        followerKey = key
        let previous = follower?.position
        follower?.removeFromParent()
        follower = nil
        guard let pet else { return }
        let node = Walker(cycle: art.walkCycle(session.artID(for: pet)), label: pet.name)
        node.motion = IdleMotion.of(art: session.artID(for: pet))
        // Its name gives way to yours where the two would print over each other.
        node.tagMode = .whenClear
        let beside = player.position + CGVector(dx: -30, dy: 0)
        node.position = previous ?? (store.isWalkable(Self.cell(at: beside)) ? beside : player.position)
        node.walkSpeed = 110
        layer.addChild(node)
        follower = node
    }

    /// Into the land that owns `cell`, once it's laid out, if you aren't in it already: a cell in from
    /// its line, so walking along the line doesn't flick from one to the other.
    private func checkLand(at cell: GridPoint) {
        guard let owner = store.land(at: cell), owner.id != here?.id, lands[owner.id] != nil,
              !Self.singleLand || owner.id == only,
              let def = Content.shared.map(owner.id) else { return }
        if here != nil {
            for dr in -1...1 {
                for dc in -1...1 {
                    if let other = store.land(at: GridPoint(col: cell.col + dc, row: cell.row + dr)), other.id != owner.id { return }
                }
            }
        }
        arrive(in: def)
    }

    /// Whether you've stepped up to a ship that won't sail yet (`checkCell`), so it's said once.
    private var refusedBoarding = false

    /// Why a ship won't sail yet: the quest that readies it, and who asks it.
    private func refuseBoarding(_ exit: MapDef.Exit) {
        let content = Content.shared
        guard let quest = exit.requires.flatMap(content.quest) else { return }
        let giver = content.npc(quest.giver)?.name ?? quest.giver
        let line = L("The ship won't sail yet. Finish “{quest}” for {giver} first.", ["quest": quest.title, "giver": giver])
        heroSay(line, rude: false)
        session.post(line, .quest)
    }

    /// Over how many seconds a land's song fades out as you walk into the next, and the next one's
    /// fades in (playtesting 2026-10-16: it cut straight over at the border).
    static let musicFade = 1.5

    /// You've walked into a land: its light on everyone, its music, and the game knows you're there
    /// (its checkpoint, the map you're on); and, new to you since you were last in it, its name at
    /// the top of the screen (under the HUD's panels) and in the chat (as `WorldScene.didMove` greets you).
    private func arrive(in def: MapDef) {
        let walkedIn = here != nil
        let before = here.flatMap { airs[$0.id] }
        here = def
        for land in lands.values { land.stage.isHere = land.def.id == def.id }
        // Its air: made the first time you're in it, and in full at once where you start.
        if airs[def.id] == nil, let stage = lands[def.id]?.stage {
            let air = Air(stage: stage, camera: cam, start: session.data.startedAt, screen: size)
            // The light and the weather's shade go on from where they were, toward this land's own.
            if let sky = air.sky, let previous = before?.sky { sky.carryOn(from: previous) }
            airs[def.id] = air
        }
        if !walkedIn { airs[def.id]?.set(mood: 1) }
        Walker.light = WorldScene.light(of: def)
        player.relight()
        // Walking in, the last land's song fades out and this one's in (`musicFade`).
        MusicPlayer.shared.play(def.music, fade: walkedIn ? Self.musicFade : 0)
        session.data.mapID = def.id
        // Its players' chat (`OnlineChat`): joined however you came in, by road or by a save.
        OnlineChat.shared.enter(land: def.id, named: def.name)
        session.markVisited(def.id)
        session.reachCheckpoint(def)
        if walkedIn { session.bossesBeatenHere = []; session.bossesFacedHere = [] }
        guard session.mapName != def.name else { return }
        session.post(L("You arrive at {map}.", ["map": def.name]))
        if def.danger == true {
            session.post(L("⚔ Danger zone! Adventurers here may pick a fight."), .battle)
        }
        session.startChat(on: def.name)
        session.mapName = def.name
    }

    #if DEBUG
    /// Debug launches (`demo`): a monster jumps out right here, as one does while you walk the wild.
    func encounterForDebug() {
        guard !isInputLocked, let encounters = here?.encounters else { return }
        stepsSinceBattle = 0
        startEncounter(encounters)
    }

    /// Debug launches (`invite=n`): the nearest friendly adventurers, brought over to stand by you.
    func summonAdventurersForDebug(_ count: Int) -> [Adventurer] {
        guard let here, let stage = lands[here.id]?.stage else { return [] }
        return stage.crowd?.summonForDebug(count, to: stage.local(player.position)) ?? []
    }

    /// Debug launches (`waystone=<t>`): a waystone's light taking you without going anywhere, the map
    /// held still `held` seconds in so a screenshot catches it.
    func waystoneAwayForDebug(held: Double) {
        waystoneAway {}
        run(.sequence([.wait(forDuration: held), .run { [weak self] in self?.isPaused = true }]))
    }

    /// Debug launches (`feather`): a Homeward Feather's lift without going anywhere, held part-way.
    func featherAwayForDebug() {
        featherAway {}
        run(.sequence([.wait(forDuration: 1.2), .run { [weak self] in self?.isPaused = true }]))
    }

    /// Debug launches (`say=<text>`): a speech bubble over you that stays.
    func sayForDebug(_ text: String) {
        player.say(text, for: 600)
    }

    /// Debug launches (`facing=<way>`): you turn that way.
    func turnForDebug(_ direction: Direction) {
        player.face(direction)
    }

    /// Debug launches (`local=n`): the local you start beside tells you the first line of their story.
    func localTellsForDebug() {
        guard let here, let stage = lands[here.id]?.stage else { return }
        stage.crowd?.tellForDebug(near: stage.local(player.position))
    }

    /// Debug launches (`near=<land>,crossing`): walks you over the line into that land, to
    /// the nearest cell of it you can walk to with its own land all round it, and returns once
    /// you're in it (or after half a minute). `early` (`crossing,early`): onto it at once, in its
    /// plain ground before it's laid out (`World.walkable`), and waits there while it is.
    func walkIntoForDebug(_ id: String, early: Bool = false) async {
        // Once that land's laid out (it's near, so it's wanted), or a couple of minutes.
        let hurried = hurries
        hurries = true
        for _ in 0..<480 where lands[id] == nil && !early {
            try? await Task.sleep(for: .milliseconds(250))
        }
        hurries = hurried
        let from = Self.cell(at: player.position)
        func inside(_ cell: GridPoint) -> Bool {
            guard store.isWalkable(cell) else { return false }
            for dr in -2...2 {
                for dc in -2...2 where store.land(at: GridPoint(col: cell.col + dc, row: cell.row + dr))?.id != id { return false }
            }
            return true
        }
        var goal: GridPoint?
        search: for radius in 1...48 {
            for dr in -radius...radius {
                for dc in -radius...radius where max(abs(dr), abs(dc)) == radius {
                    let cell = GridPoint(col: from.col + dc, row: from.row + dr)
                    if inside(cell) {
                        goal = cell
                        break search
                    }
                }
            }
        }
        guard let goal, let start = store.nearestWalkable(to: from, within: 2) else { return }
        holdsEncounters = true
        player.path = store.path(from: start, to: goal) { [unowned self] in self.canCross(from: $0, to: $1) }.map { Self.center(of: $0) }
        for _ in 0..<120 where here?.id != id {
            try? await Task.sleep(for: .milliseconds(250))
        }
        guard early else { return }
        hurries = true
        for _ in 0..<720 where here?.id != id {
            try? await Task.sleep(for: .milliseconds(250))
        }
        hurries = hurried
    }

    /// Debug launches: each land laid out and how long it took, by the frame counter
    /// (`showProgressForDebug`).
    private var builtForDebug: [String] = []
    private var progressForDebug: SKLabelNode?
    /// The wading cut under you (`Walker.wade`): its highest, in points, and how many columns it hides.
    private var wadeForDebug = "-"

    /// Debug launches: the lands laid out (and how long each took), the one being laid out, how many
    /// more are wanted and how many squares of hills and shore wait, at the foot of the screen.
    private func showProgressForDebug() {
        guard DebugLaunch.isActive, !DebugLaunch.hidesFrameCounter else { return }
        if progressForDebug == nil {
            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.fontSize = 10
            label.fontColor = .white
            label.verticalAlignmentMode = .bottom
            label.zPosition = 1_000_000
            cam.addChild(label)
            progressForDebug = label
        }
        progressForDebug?.position = CGPoint(x: 0, y: -size.height / 2 + 6)
        let built = builtForDebug.suffix(4).joined(separator: ", ")
        // The wading cut first, where the line isn't cut off by the screen's edge.
        progressForDebug?.text = "wade \(wadeForDebug) | built \(built) | building \(building ?? "-") | wanted \(wanted.count)"
            + " | squares \(waiting.count)" + (isReady ? " | ready" : "") + (isSettled ? " | settled" : "")
        // The curve's picture (`curveFits`): the scene's size in points at the camera's scale, and
        // whether the effect's on.
        if GameSettings.curveNight {
            let frame = calculateAccumulatedFrame()
            progressForDebug?.text = (progressForDebug?.text ?? "")
                + String(format: " | fx %.0fx%.0f /%.2f = %.0f ", frame.width, frame.height, cam.xScale, curveExtent())
                + (shouldEnableEffects ? "on" : "off")
        }
    }
    #endif

    // MARK: Being put somewhere

    /// A land laid out already, to take instead of laying it out again.
    func adopt(_ map: WorldMap) {
        laidOut[map.def.id] = map
    }

    /// Puts you somewhere on the continent at once (a new game, out of a cave, a Homeward Feather,
    /// waking at your checkpoint): on `def`'s land at `arrival` (its own points), in front of its
    /// `waystone`, or just inside where its road from `entry` comes in, or in its middle, on ground you can stand on, as a land's
    /// own scene starts you (`WorldScene.init`). The chunks round there are drawn afresh; `isReady`
    /// once they are, and you're in that land.
    func place(on def: MapDef, entry: Edge?, arrival: CGPoint?, waystone: String? = nil, from: String? = nil) async {
        guard store.land(def.id) != nil else { return }
        isReady = false
        if Self.singleLand { confine(to: def) }
        // Nothing round where you were is wanted now (`lookAround` waits): this land comes first,
        // and the world map's layouts wait for it (`buildWanted`).
        placed = false
        WorldOverview.shared.isHeld = true
        here = nil
        lastCell = nil
        wanted = [def.id: -1]
        buildWanted()
        while lands[def.id] == nil {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard let land = lands[def.id] else { return }
        let map = land.map
        var local = map.center(of: map.center)
        if let arrival {
            local = arrival
        } else if let waystone, let cell = map.waystoneArrival(waystone) {
            local = map.center(of: cell)
        } else if let from, let cell = arrivalCell(in: land, from: from) {
            local = map.center(of: cell)
        } else if let entry {
            local = map.center(of: map.entryCell(from: entry))
        }
        if !map.isWalkable(map.rawCell(at: local)), let open = map.nearestWalkable(to: map.cell(at: local), within: 48) {
            local = map.center(of: open)
        }
        // One land at a time: never set down in the dark at its edge (an old save by a border).
        if Self.singleLand {
            let cell = Self.cell(at: local + land.shift)
            if let safe = store.landing(for: cell, in: def.id, margin: Self.safeFromTheEdge), safe != cell {
                local = Self.center(of: safe) + CGVector(dx: -land.shift.dx, dy: -land.shift.dy)
            }
        }
        move(to: local + land.shift)
        crossingShade?.removeFromParent()
        crossingShade = nil
        placed = true
        lookAround()
    }

    /// Only `def` from now on (`singleLand`): every other land let go, the chunks drawn again with
    /// its cells alone, and where its roads cross out of it.
    private func confine(to def: MapDef) {
        guard only != def.id else { return }
        only = def.id
        fog = def.theme.mist.flatMap { UIColor(hex: $0) }
            ?? WorldScene.edgeFogColor(from: art.tileTexture(def.theme.border ?? def.theme.ground), cave: def.theme.cave != nil)
        onlyBoxed = Continent.isBoxed(def)
        onlyBox = Continent.origin(of: def).map { ($0, GridPoint(col: $0.col + def.width - 1, row: $0.row + def.height - 1)) }
        backgroundColor = fog
        for id in Array(lands.keys) where id != def.id && id != building { letGo(id) }
        // Its cells as it's drawn (`Continent.shape`: a boxed land's whole box), the rest as painted.
        store.focus(on: def.id, shape: Continent.shape(of: def))
        if let land = lands[def.id] { store.add(land.map) }
        placeholderRoadCells = [:]
        for key in Array(chunks.keys) { dropChunk(key) }
        edgeDistances = [:]
        for (_, entry) in liftedNodes { entry.node.zPosition = entry.z }
        liftedNodes = [:]
        crossings = [:]
        guard let origin = Continent.origin(of: def) else { return }
        for neighbour in Continent.neighbours(of: def) {
            guard let exit = neighbour.exit, let gate = neighbour.gate(of: exit) else { continue }
            // The road's cell over the border, and those beside it along the border.
            let reach = Continent.gateReach
            for pair in neighbour.border {
                let outside = pair.outside
                guard abs(outside.col - gate.col) <= reach, abs(outside.row - gate.row) <= reach else { continue }
                let world = GridPoint(col: outside.col + origin.col, row: outside.row + origin.row)
                crossings[world] = (neighbour.def, neighbour, exit)
            }
        }
    }

    /// Where you come into a land over the road from `from`: on its road, far enough in that the
    /// land's edge isn't dark round you (`LandEdge.fade`), the road's way in from the border.
    private func arrivalCell(in land: Land, from: String) -> GridPoint? {
        Self.arrivalCell(in: land.map, from: from)
    }

    /// Where you come into `map`'s land over the road from `from` (its own cells): on its road, the
    /// road's way in from the border, far enough in that the edge isn't dark round you.
    static func arrivalCell(in map: WorldMap, from: String) -> GridPoint? {
        guard let road = map.region?.roads[from],
              let edge = map.def.exits.first(where: { $0.to == from })?.edge else { return nil }
        let inward = Int(LandEdge.fade.rounded(.up)) + 2
        let roads = map.mainRoads
        // The road's cells along the line straight in, the farthest in that's on it.
        for step in stride(from: inward + 2, through: inward, by: -1) {
            let cell = road.at.stepped(edge.opposite, by: step)
            if roads.contains(cell), map.isWalkable(cell) { return cell }
        }
        return map.nearestWalkable(to: road.at.stepped(edge.opposite, by: inward + 1), within: 8)
    }

    /// Over a border at a road (`crossings`): the screen fades into the fog, the song stops, and the loading
    /// card takes you into `land` (`onCross`), your companion and friends with you.
    private func cross(into land: MapDef) {
        guard let from = only else { return }
        isInputLocked = true
        player.path = []
        player.setWalking(false)
        input.move = .zero
        MusicPlayer.shared.play(nil, fade: Self.crossFade)
        // The road's whoosh, as a way out always had it (v0.4's `travel`).
        SoundEffects.shared.play(.whoosh)
        let shade = SKSpriteNode(color: fog, size: CGSize(width: size.width * 3, height: size.height * 3))
        shade.alpha = 0
        shade.zPosition = 1_000_000
        cam.addChild(shade)
        crossingShade = shade
        shade.run(.fadeIn(withDuration: Self.crossFade)) { [weak self] in
            self?.onCross?(land, from)
        }
    }

    /// The fog round the land drawn (`singleLand`): its edge fades into it, and the screen into it as
    /// you cross (`confine`).
    private var fog: UIColor = .black

    /// The fog's colour as bytes, for the edge's picture.
    private var fogBytes: (r: UInt8, g: UInt8, b: UInt8) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        fog.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (UInt8((r * 255).rounded()), UInt8((g * 255).rounded()), UInt8((b * 255).rounded()))
    }

    /// How far from another land anyone's set down (`place`): out of the darkest of the edge.
    static let safeFromTheEdge: CGFloat = 2

    /// How long the screen takes to fade into the fog as you cross a border (Jurgen's 0.5 to 1 s).
    static let crossFade: TimeInterval = 0.7

    /// Lets go of a land: what it set down, its people, its ground's tiles, its hills' pictures and
    /// its layout (`letGoFarLands`, `confine`). Where you can walk on it stays in the store.
    private func letGo(_ id: String) {
        guard let land = lands[id] else { return }
        waiting.removeAll { $0.land == id }
        unshown.remove(id)
        WindField.shared.hide(land.stage.world, false)
        land.stage.world.removeAllActions()
        land.stage.world.removeFromParent()
        if let air = airs.removeValue(forKey: id) { air.layer.removeFromParent() }
        lands[id] = nil
        laidOut[id] = nil
        art.release(map: id)
        art.letGoOfSources()
    }

    /// A chunk taken off the screen.
    private func dropChunk(_ chunk: GridPoint) {
        guard let gone = chunks.removeValue(forKey: chunk) else { return }
        gone.ground.removeFromParent()
        gone.sea.removeFromParent()
        gone.things.removeFromParent()
        gone.banks.forEach { $0.removeFromParent() }
        gone.edge?.removeFromParent()
        waiting.removeAll { $0.chunk == chunk }
        stale.remove(chunk)
    }

    /// Whether a world cell is another land's than the one drawn (not the sea).
    /// A boxed land's (`onlyBoxed`) every cell outside its box counts, the sea and no land's too: its
    /// whole edge goes dark, not only where another land is (the designer, 2026-12-07: a corner with no
    /// land past it showed the bare fog).
    private func isForeign(_ cell: GridPoint) -> Bool {
        guard let only else { return false }
        guard let owner = store.land(at: cell) else {
            // The sea in its box is its coast's (kept as drawn); only past its box is the mist.
            guard onlyBoxed, let box = onlyBox else { return false }
            return cell.col < box.low.col || cell.row < box.low.row || cell.col > box.high.col || cell.row > box.high.row
        }
        return owner.id != only
    }

    /// Whether the land drawn on its own is a boxed one (`Continent.isBoxed`, `confine`).
    private var onlyBoxed = false
    /// A boxed land's box, in world cells (`confine`).
    private var onlyBox: (low: GridPoint, high: GridPoint)?

    /// The dark over a chunk's cells near another land (`LandEdge`), worked out off the main thread.
    private func drawEdge(of drawn: Chunk, at chunk: GridPoint) {
        guard Self.singleLand, only != nil else { return }
        let side = World.chunkSize, margin = LandEdge.margin, span = side + 2 * margin
        let low = GridPoint(col: chunk.col * side - margin, row: chunk.row * side - margin)
        var foreign = [Bool](repeating: false, count: span * span)
        var any = false
        for row in 0..<span {
            for col in 0..<span where isForeign(GridPoint(col: low.col + col, row: low.row + row)) {
                foreign[row * span + col] = true
                any = true
            }
        }
        guard any else { return }
        let tile = WorldMap.tileSize
        let flags = foreign, tint = fogBytes
        let work = Task.detached(priority: .userInitiated) { [flags, side] in LandEdge.picture(side: side, foreign: flags, tint: tint, origin: GridPoint(col: chunk.col * side, row: chunk.row * side)) }
        Task { [weak self, weak drawn] in
            let pixels = await work.value
            guard let self, let drawn, let pixels, self.chunks[chunk] === drawn,
                  let image = PixelImage.make(pixels, width: side * LandEdge.pixelsPerCell, height: side * LandEdge.pixelsPerCell)
            else { return }
            let texture = SKTexture(cgImage: image)
            texture.filteringMode = .linear
            let sprite = SKSpriteNode(texture: texture, size: CGSize(width: CGFloat(side) * tile, height: CGFloat(side) * tile))
            sprite.anchorPoint = .zero
            sprite.position = CGPoint(x: CGFloat(chunk.col * side) * tile, y: CGFloat(chunk.row * side) * tile)
            drawn.edge?.removeFromParent()
            drawn.edge = sprite
            self.edgeGrid.addChild(sprite)
        }
    }

    /// Walkers near a land's edge, and the walls a quest keeps closed there, drawn over the dark
    /// (Jurgen: it mustn't hide the people or their names), each back at its own depth once out
    /// of it.
    private func liftOutOfTheDark() {
        guard Self.singleLand, let only, let land = lands[only] else { return }
        var nodes: [SKNode] = [player]
        if let follower { nodes.append(follower) }
        for ally in allies {
            nodes.append(ally.node)
            if let pet = ally.pet { nodes.append(pet) }
        }
        nodes += land.stage.npcs.map(\.node)
        nodes += land.stage.crowd?.walkers ?? []
        nodes += land.stage.closedWalls
        var seen = Set<ObjectIdentifier>()
        // A land's own nodes (its people, walls, scenery) sort in its points: their depth less its shift
        // (`LandStage.world`'s zPosition), so they're lifted by the continent's depth, as you are.
        let below = land.shift.dy
        for node in nodes where node.parent != nil {
            let key = ObjectIdentifier(node)
            seen.insert(key)
            let ours = node === player || node === follower || allies.contains(where: { $0.node === node || $0.pet === node })
            let offset = ours ? 0 : below
            let world = ours ? node.position : node.position + land.shift
            let cell = Self.cell(at: world)
            let distance = edgeDistance(of: cell)
            let own = liftedNodes[key].map { node.zPosition - offset >= LandEdge.darknessZ ? $0.z : node.zPosition } ?? node.zPosition
            if distance < LandEdge.fade {
                liftedNodes[key] = (node, own)
                node.zPosition = LandEdge.lifted(own - offset) + offset
                // What stands in front of them (a signpost, a tree, a house) is lifted too, in the same
                // order, so they stay behind it (IMG_8339: lifted alone, the hero drew over the post he
                // stood behind, near the land's edge).
                let feet = ours ? land.stage.local(node.position) : node.position
                for prop in land.stage.scenery(inFrontOf: feet, depth: own - offset + below) {
                    let propKey = ObjectIdentifier(prop)
                    guard seen.insert(propKey).inserted else { continue }
                    let propOwn = liftedNodes[propKey]?.z ?? prop.zPosition
                    liftedNodes[propKey] = (prop, propOwn)
                    prop.zPosition = LandEdge.lifted(propOwn - below) + below
                }
            } else if liftedNodes.removeValue(forKey: key) != nil {
                node.zPosition = own
            }
        }
        for (key, entry) in liftedNodes where !seen.contains(key) {
            entry.node.zPosition = entry.z
            liftedNodes[key] = nil
        }
    }

    private func edgeDistance(of cell: GridPoint) -> CGFloat {
        if let known = edgeDistances[cell] { return known }
        let distance = LandEdge.distance(of: cell) { [unowned self] in self.isForeign($0) }
        if edgeDistances.count > 20_000 { edgeDistances = [:] }
        edgeDistances[cell] = distance
        return distance
    }

    /// You, your companion and the friends walking with you, somewhere else at once, the camera with
    /// you.
    private func move(to point: CGPoint) {
        player.path = []
        talkTarget = nil
        player.position = point
        player.zPosition = depth(at: point)
        follower?.position = beside(point, by: CGVector(dx: -30, dy: 0))
        for ally in allies where ally.waiting == nil { move(ally, to: beside(point, by: CGVector(dx: -40, dy: -10))) }
        cam.position = point
        lastUpdate = 0
    }

    /// `point` moved `by`, if you can walk there, else `point` itself: your pet and companions set down
    /// beside you never stand in a wall (an old save moved out of a building, `World.landing`).
    private func beside(_ point: CGPoint, by offset: CGVector) -> CGPoint {
        let side = point + offset
        return store.isWalkable(Self.cell(at: side)) ? side : point
    }

    /// The HUD's minimap of the land you're in, with what's round it, as its own scene draws it
    /// (`WorldScene.minimapPicture`): the lands nearby as their own minimaps show them
    /// (`WorldOverview`; till one's drawn, its shape in its ground's colour) and the sea between.
    /// None till you're in a land. `overviews`: how many lands `WorldOverview` has drawn, so it's
    /// drawn again as more come in.
    func minimapPicture(overviews: Int) -> WorldScene.MinimapPicture? {
        guard let def = here, let land = lands[def.id] else { return nil }
        if let surrounded, surrounded.land == def.id, surrounded.overviews == overviews { return surrounded.picture }
        let margin = 40
        let columns = def.width + margin * 2, rows = def.height + margin * 2
        let own = land.overview
        // `MapArt.scale` pixels a cell, as the lands' pictures are (a smaller one, a cave's, stretched to fit).
        let k = CGFloat(MapArt.scale)
        guard let context = CGContext(data: nil, width: columns * MapArt.scale, height: rows * MapArt.scale, bitsPerComponent: 8,
                                      bytesPerRow: columns * MapArt.scale * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .none
        let sea = WorldMap.seaColor
        context.setFillColor(red: CGFloat(sea.r) / 255, green: CGFloat(sea.g) / 255, blue: CGFloat(sea.b) / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(columns) * k, height: CGFloat(rows) * k))
        let drawn = WorldOverview.shared.images
        // Lands not drawn yet in their ground's colour, till the continent lays them out and hands
        // their pictures over (`Land.overview`), and the minimap's drawn again. Not laid out for the
        // world map meanwhile: one layout at a time (`MapLayouts`), and the land you walk into
        // waited behind them.
        if Self.singleLand {
            // The mist's own tone, lifted halfway to the land's ground: flat, the world's dark mist read as a
            // black wedge on the minimap (the designer, 2026-12-08).
            var (r, g, b, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
            fog.getRed(&r, green: &g, blue: &b, alpha: &alpha)
            let ground = WorldScene.groundColor(of: def, art: art)
            context.setFillColor(red: r * 0.55 + ground.0 * 0.45, green: g * 0.55 + ground.1 * 0.45,
                                 blue: b * 0.55 + ground.2 * 0.45, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: CGFloat(columns) * k, height: CGFloat(rows) * k))
        }
        for (other, offset) in Self.singleLand ? [] : Continent.lands(near: def, within: margin) {
            let frame = CGRect(x: CGFloat(offset.col + margin) * k, y: CGFloat(offset.row + margin) * k,
                               width: CGFloat(other.width) * k, height: CGFloat(other.height) * k)
            if let image = drawn[other.id] {
                context.draw(image, in: frame)
                continue
            }
            let (red, green, blue) = WorldScene.groundColor(of: other, art: art)
            let color = PixelColor(r: UInt8(red * 255), g: UInt8(green * 255), b: UInt8(blue * 255))
            if let shape = WorldScene.silhouette(of: other, color: color) { context.draw(shape, in: frame) }
        }
        context.draw(own, in: CGRect(x: CGFloat(margin) * k, y: CGFloat(margin) * k, width: CGFloat(def.width) * k, height: CGFloat(def.height) * k))
        guard let made = context.makeImage() else { return nil }
        let picture = WorldScene.MinimapPicture(image: UIImage(cgImage: made), origin: GridPoint(col: -margin, row: -margin),
                                                columns: columns, rows: rows)
        surrounded = (def.id, overviews, picture)
        return picture
    }

    /// While the land you stand on isn't laid out yet (`id`), a note above you with its name and how
    /// far its build has come, so its plain ground reads as on its way; gone once it's in.
    /// One land at a time, never: the loading card shows how far the next land has come, and the
    /// note only showed grey under the crossing's black (design review, 2026-12-07).
    private func showLoading(_ id: String?) {
        guard !Self.singleLand, let id, let def = Content.shared.map(id) else {
            loadingNote?.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
            loadingNote = nil
            return
        }
        // Waiting its turn, 0; laying out (off the main thread), 5; laid out, 40; then by its steps.
        let done = progress[id] ?? (laidOut[id] != nil ? 0.4 : layingOut?.id == id ? 0.05 : 0)
        let percent = Int((done * 100).rounded())
        let text = L("Loading {land}… {percent}%", ["land": def.name, "percent": percent])
        if let note = loadingNote {
            note.setText(text)
        } else {
            let note = NameTag(text, color: .white, size: 14)
            note.zPosition = 45_000
            note.alpha = 0
            cam.addChild(note)
            note.run(.fadeIn(withDuration: 0.4))
            loadingNote = note
        }
        loadingNote?.position = CGPoint(x: 0, y: min(120, size.height / 2 - 70))
    }

    // MARK: Chunks

    /// Draws the chunks round the camera that aren't yet (the lands in them not laid out yet in
    /// their plain ground, till they are), lays out those lands, nearest first, and lets go of
    /// the chunks far off.
    private func lookAround() {
        guard placed else { return }
        let you = Self.cell(at: cam.position)
        let middle = World.chunk(of: you)
        var near: [String: Int] = [:]
        // Of the chunks out at the edge of what's drawn, well off the screen, one a look (four a
        // second): crossing into a new chunk drew a row of five at once, a stutter every 32 cells
        // (the speed audit, 2026-11-17). Those next to yours, and all of them till the land's
        // first shown, at once.
        var drewFar = false
        for dr in -Self.reach...Self.reach {
            for dc in -Self.reach...Self.reach {
                let chunk = GridPoint(col: middle.col + dc, row: middle.row + dr)
                if chunks[chunk] == nil {
                    let far = isReady && max(abs(dc), abs(dr)) > 1
                    if !far || !drewFar {
                        draw(chunk)
                        drewFar = drewFar || far
                    }
                } else if max(abs(dc), abs(dr)) <= 1, stale.contains(chunk), let drawn = chunks[chunk] {
                    stale.remove(chunk)
                    redraw(drawn, at: chunk)
                }
                // How far off each land not laid out yet is: to the box round its cells here.
                for (id, box) in boxes(in: chunk) where lands[id] == nil && (!Self.singleLand || id == only) {
                    let gap = max(box.low.col - you.col, you.col - box.high.col, box.low.row - you.row, you.row - box.high.row, 0)
                    near[id] = min(near[id] ?? .max, gap)
                }
            }
        }
        // The land you stand in before any, its layout begun at once, even while another's built.
        let standing = store.land(at: you)?.id
        if let standing, lands[standing] == nil {
            near[standing] = -1
            layOutAhead(standing)
        }
        wanted = near
        isUrgent = (near.values.min() ?? .max) <= Self.urgentReach
        standsOnUnbuilt = standing.map { lands[$0] == nil } ?? false
        buildWanted()
        showLoading(standsOnUnbuilt ? standing : nil)
        // Ready once the land you're in is drawn round you, with its hills and shore on screen.
        if !isReady, standing.map({ lands[$0] != nil }) ?? true,
           !waiting.contains(where: { distance(of: $0, from: you) <= Self.screenReach }) {
            isReady = true
        }
        #if DEBUG
        showProgressForDebug()
        #endif
        refreshHero()
        refreshFollower()
        rejoinWaitingFriends()
        keepUpWithParties()
        refreshAllies()
        sayGoodbyes()
        refreshPiles()
        // The minimap's people and their jobs, in the land you're in.
        if let here, let stage = lands[here.id]?.stage {
            let party = allies.map { GameSession.MinimapDot(cell: stage.map.cell(at: stage.local($0.node.position)), kind: .party) }
            let joined = Set(session.joinedParty?.members.map(\.id) ?? [])
            let dots = stage.minimapDots(friends: Set(session.friends.map(\.id)), party: joined) + party
            if session.minimapDots != dots { session.minimapDots = dots }
            let lost = pileNodes.sorted { $0.key.uuidString < $1.key.uuidString }
                .filter { pile in session.lostPiles.contains { $0.id == pile.key && $0.mapID == here.id } }
                .map { GameSession.MinimapMark(cell: stage.map.cell(at: stage.local($0.value.position)), kind: .lost) }
            let marks = stage.minimapMarks() + lost
            if session.minimapMarks != marks { session.minimapMarks = marks }
        }
        // The lands' people: their quest marks, townsfolk watching you pass, and who's near enough to
        // talk to (the HUD's Talk button); and the adventurers about you in the land you're in.
        var nearest: (land: String, npc: NPCDef, distance: CGFloat)?
        for land in nearLands.compactMap({ lands[$0] }) {
            guard let near = land.stage.updateNotices(player: player.position, reach: talkRange + 12),
                  near.distance < (nearest?.distance ?? .infinity) else { continue }
            nearest = (land.def.id, near.npc, near.distance)
        }
        nearbyTalk = nearest.map { ($0.land, $0.npc.id) }
        if session.nearbyNPC != nearest?.npc.id { session.nearbyNPC = nearest?.npc.id }
        if !isInputLocked, let boss = nearest?.npc, session.corners(boss) {
            session.bossesFacedHere.insert(boss.id)
            onCornered?(boss)
        }
        if let here, let stage = lands[here.id]?.stage, let crowd = stage.crowd {
            let you = stage.local(player.position)
            let nearby = crowd.adventurer(near: you, within: 80)
            if session.nearbyAdventurer?.id != nearby?.id { session.nearbyAdventurer = nearby }
            let group = nearby.map { crowd.group(of: $0.id) } ?? []
            if session.nearbyGroup != group { session.nearbyGroup = group }
            let around = crowd.adventurers(near: you, within: 320)
            if session.adventurersAround != around { session.adventurersAround = around }
        }
        for chunk in Array(chunks.keys) where max(abs(chunk.col - middle.col), abs(chunk.row - middle.row)) > Self.keep {
            dropChunk(chunk)
        }
        // Only the lands round you go about their lives; those far off wait, out of sight.
        let landsNear = Set(chunks.keys.flatMap { owners(of: $0) })
        if landsNear != nearLands { curveMeasureNow = true }
        nearLands = landsNear
        for (id, land) in lands where land.stage.world.isHidden == nearLands.contains(id) {
            land.stage.world.isHidden = !nearLands.contains(id)
            land.stage.world.isPaused = !nearLands.contains(id)
            WindField.shared.hide(land.stage.world, !nearLands.contains(id))
        }
        letGoFarLands(from: you)
    }

    /// How many cells off a land's box must be before it's let go (`letGoFarLands`): well past
    /// where its chunks are (`keep`, 96 cells and a chunk's own 32), so one let go isn't built
    /// again a few steps on.
    private static let letGoReach = 176

    /// Lets go of the lands far behind you: what each set down, its people, its ground's tiles, its
    /// hills' pictures and its layout. They were kept for good, and the game's memory grew with
    /// every land you walked through, past a gigabyte on a phone (the user's gauges, 2026-11-17).
    /// It's built again, as it was (a layout's the same every time), when you come back near it;
    /// where you can walk on it stays in the store meanwhile. Never the land you're in, one being
    /// built, one a party you've joined is in, or one with a chunk still drawn.
    private func letGoFarLands(from you: GridPoint) {
        guard placed, isReady else { return }
        var letGo = false
        for (id, land) in lands where !nearLands.contains(id) && id != here?.id && id != hostLand && id != building {
            let low = land.place.origin
            let gap = max(low.col - you.col, you.col - (low.col + land.place.columns - 1),
                          low.row - you.row, you.row - (low.row + land.place.rows - 1), 0)
            guard gap > Self.letGoReach else { continue }
            self.letGo(id)
            letGo = true
        }
        _ = letGo
    }

    /// The lands owning any cell of a chunk.
    private func owners(of chunk: GridPoint) -> Set<String> {
        Set(boxes(in: chunk).keys)
    }

    /// The lands owning any cell of a chunk, each with the box round its cells there (south-west
    /// and north-east cells).
    private func boxes(in chunk: GridPoint) -> [String: (low: GridPoint, high: GridPoint)] {
        if let known = owned[chunk] { return known }
        var found: [String: (low: GridPoint, high: GridPoint)] = [:]
        for cell in World.cells(in: chunk) {
            guard let id = store.land(at: cell)?.id else { continue }
            if let box = found[id] {
                found[id] = (low: GridPoint(col: min(box.low.col, cell.col), row: min(box.low.row, cell.row)),
                             high: GridPoint(col: max(box.high.col, cell.col), row: max(box.high.row, cell.row)))
            } else {
                found[id] = (low: cell, high: cell)
            }
        }
        owned[chunk] = found
        return found
    }

    /// Lays out the lands wanted one at a time, nearest first, so the land you're in comes in before
    /// those round it rather than with them all; the world map's own work waits meanwhile
    /// (`WorldOverview.isHeld`), as it lays out lands the same way.
    private func buildWanted() {
        guard building == nil else { return }
        let next = wanted.filter { lands[$0.key] == nil }.min { ($0.value, $0.key) < ($1.value, $1.key) }?.key
        // Held while there's one to lay out; let go once there's none, unless you're being put
        // somewhere (`place`), where those round you come next.
        if next != nil {
            WorldOverview.shared.isHeld = true
        } else if placed {
            WorldOverview.shared.isHeld = false
        }
        guard let next else { return }
        wanted[next] = nil
        building = next
        Task { [weak self] in
            guard let self else {
                WorldOverview.shared.isHeld = false
                return
            }
            await build(next)
            building = nil
            buildWanted()
        }
    }

    /// Lays a land out off the main thread, then plans its scenery, takes it into the store and makes
    /// its hills and shore ready to draw; then shows its ground and draws its squares in the chunks
    /// already drawn, and hands its picture to the world map.
    private func build(_ id: String) async {
        guard lands[id] == nil, let def = Content.shared.map(id), let place = store.land(id) else { return }
        #if DEBUG
        let began = Date()
        #endif
        progress[id] = 0.05
        let map: WorldMap
        if let ready = laidOut.removeValue(forKey: id) {
            map = ready
        } else if let ahead = layingOut, ahead.id == id {
            layingOut = nil
            map = await ahead.task.value
        } else {
            // One laid out ahead that isn't wanted first after all is kept for when it is.
            if let ahead = layingOut {
                layingOut = nil
                setAside(ahead)
            }
            map = await GameCoordinator.layOut(def)
        }
        progress[id] = 0.45
        layOutNext(after: id)
        workMark = ProcessInfo.processInfo.systemUptime
        buildPhase = "build plan"
        let rest = pause(for: def)
        art.use(palette: def.theme.palette, for: def.id)
        let planner = LandPlanner(def: def, map: map, art: art)
        await planner.planUpToLocals(pause: rest)
        progress[id] = 0.55
        await planner.planTheRest(pause: rest)
        progress[id] = 0.65
        buildPhase = "build hills"
        let tiles = GroundTiles(map: map, art: art)
        let painters = await ranges(of: map, tiles: tiles, place: place, pause: rest)
        buildPhase = "build stage"
        progress[id] = 0.8
        let stage = LandStage(def: def, map: map, plan: planner.plan, tiles: tiles, art: art, session: session, shift: Self.shift(of: place))
        await stage.build(pause: rest) { [weak self] step in self?.buildPhase = "stage " + step }
        progress[id] = nil
        // Its adventurers spoiling for a fight dare you only in the land you're in.
        stage.crowd?.onChallenge = { [weak self, weak stage] rival in
            guard let self, stage?.isHere == true, !self.isInputLocked, !self.holdsEncounters else { return }
            self.startDuel(with: rival)
        }
        // What you've put up for trade: now and then someone in the land you're in walks over with
        // an offer.
        stage.crowd?.hasWares = { [weak self, weak stage] in
            guard let self, stage?.isHere == true else { return false }
            return !self.isInputLocked && self.session.awaitsBuyer
        }
        stage.crowd?.onOffer = { [weak self, weak stage] buyer in
            guard let self, stage?.isHere == true, !self.isInputLocked else { return }
            self.session.receiveBid(from: buyer)
        }
        layer.addChild(stage.world)
        let land = Land(def: def, place: place, map: map, tiles: tiles, painters: painters, stage: stage)
        // Walked on as it's laid out from now, not as its shape has it (`World.walkable`): as its
        // scenery shows, not before, or you'd walk into trees you can't see yet.
        store.add(map)
        lands[id] = land
        #if DEBUG
        builtForDebug.append("\(id) \(Int(Date().timeIntervalSince(began)))s")
        #endif
        // Its ground in the chunks drawn already; while a battle or a cave is up, once you're back
        // (`didMove`): playtesting saw a chunk's ground made during a fight never show.
        // A chunk at a time, the frame given back between (all at once, the frame waited for every
        // tile of them: the user's gauges, 2026-11-25).
        if view != nil {
            buildPhase = "build ground"
            for (key, chunk) in chunks where owners(of: key).contains(id) {
                // A battle or a cave come up meanwhile: back, the chunks round you are drawn afresh and
                // the rest as you come near them (`didMove`, `stale`), its ground in them.
                guard view != nil else { break }
                if chunks[key] === chunk { show(land, in: chunk, at: key) }
                await rest()
            }
            buildPhase = "build"
        } else {
            unshown.insert(id)
        }
        // Don't stand on top of scenery, or out at sea (an old save): onto the nearest ground. A way
        // you were walking over it before it was laid out goes round what's there now.
        let standing = Self.cell(at: player.position)
        // Shut in where you stand (scenery laid out anew round an old save): out to open ground (`World.landing`).
        if store.land(at: standing)?.id == id, let open = store.landing(for: standing), open != standing {
            move(to: Self.center(of: open))
        } else if let end = player.path.last, player.path.contains(where: { !store.isWalkable(Self.cell(at: $0)) }) {
            walk(to: end, marked: false)
        }
        // Standing on it already (walked onto it in its plain ground), you're in it now, not only once
        // you take a step (`checkCell`).
        if here != nil, !isInputLocked { checkLand(at: Self.cell(at: player.position)) }
        for chunk in chunks.keys { paintSquares(of: land, in: chunk) }
        // Its minimap for the world map (`WorldOverview`), so that needn't lay it out again.
        await rest()
        _ = land.overview
    }

    /// Starts laying out the nearest land wanted after `id` (`wanted`), off the main thread, while
    /// `id`'s is planned and drawn on it.
    private func layOutNext(after id: String) {
        guard layingOut == nil,
              let next = wanted.filter({ $0.key != id && lands[$0.key] == nil && laidOut[$0.key] == nil })
                  .min(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key,
              let def = Content.shared.map(next) else { return }
        layingOut = (next, Task { await GameCoordinator.layOut(def) })
    }

    /// Starts laying out `id` off the main thread now, unless it's built, being built, or laid out
    /// or under way already: the land under your feet, without waiting for the one being built.
    /// One laid out ahead for another land is kept for when that's wanted.
    private func layOutAhead(_ id: String) {
        guard lands[id] == nil, building != id, laidOut[id] == nil, layingOut?.id != id,
              let def = Content.shared.map(id) else { return }
        if let ahead = layingOut { setAside(ahead) }
        layingOut = (id, Task { await GameCoordinator.layOut(def) })
    }

    /// Keeps a land's layout under way for when it's wanted (`laidOut`), unless it's been built or
    /// is being built by then.
    private func setAside(_ ahead: (id: String, task: Task<WorldMap, Never>)) {
        Task { [weak self] in
            let map = await ahead.task.value
            guard let self, lands[ahead.id] == nil, building != ahead.id else { return }
            laidOut[ahead.id] = map
        }
    }

    /// A pause in work on `def`'s land: gives the frame back once the work's had it a while, then
    /// grades with that land's palette again, as other work may have changed it meanwhile.
    private func pause(for def: MapDef, _ label: String? = nil) -> () async -> Void {
        { [weak self] in
            guard let self else { return }
            await breathe(label ?? buildPhase)
            art.use(palette: def.theme.palette, for: def.id)
        }
    }

    /// Gives the frame back once work's had it for a few milliseconds. Behind the loading card,
    /// before the land you start in is drawn round you, only every 120 (as a land's own scene did,
    /// `WorldScene.sliceLength`): the card still turns with the phone, and the work isn't held up
    /// by a pause every few milliseconds (each a good deal longer than asked on a busy phone). And
    /// so too while a debug launch `hurries`. While a land not laid out yet is near you (`isUrgent`),
    /// every 10: a frame dropped now and then while it comes in faster; and while you stand on one,
    /// every 22, about 30 frames a second while it comes in. They were 16 and 40, and walking
    /// toward a new land the game ran at 15 to 22 frames a second on a phone for as long as it
    /// took (the user's gauges, 2026-11-17): smoother now, the land a little later.
    private func breathe(_ label: String = "build") async {
        // Settings → Developer's frame timing: the work since this task last went on, on the main
        // thread between frames, is the frame's `label` (`FrameTiming.charge`).
        if FrameTiming.isOn {
            let now = ProcessInfo.processInfo.systemUptime
            FrameTiming.shared.charge(label, now - workMark)
            workMark = now
        }
        defer { workMark = ProcessInfo.processInfo.systemUptime }
        // The loading clouds parting: wait till they're gone (`holdWork`).
        if let until = heldUntil {
            while ContinuousClock.now < until {
                try? await Task.sleep(for: .milliseconds(50))
            }
            heldUntil = nil
            sliceStart = ContinuousClock.now
        }
        // Nor while a battle or a cave is up over a continent already shown: the work went on
        // through every fight, on the thread the fight draws on, and the fight ran at a few
        // frames a second (the user's gauges, 2026-11-17). It goes on once you're back.
        if isReady, view == nil {
            while isReady, view == nil {
                try? await Task.sleep(for: .milliseconds(100))
            }
            sliceStart = ContinuousClock.now
        }
        let slice: Duration = !isReady || hurries ? .milliseconds(120)
            : standsOnUnbuilt ? .milliseconds(22) : isUrgent ? .milliseconds(10) : .milliseconds(6)
        guard ContinuousClock.now - sliceStart > slice else { return }
        try? await Task.sleep(for: .milliseconds(10))
        sliceStart = ContinuousClock.now
    }

    /// A land's hills and its shore, made ready to draw a square at a time as its own scene draws them
    /// (`HillLooks`), over its colour patches and with its bridges' decks out over a sunk lake. And,
    /// for the whole land at once (they're light), its colour patches and bridges' decks on the
    /// ground (their rails stand with the rest of what it sets down, `LandStage`).
    private func ranges(of map: WorldMap, tiles: GroundTiles, place: World.Land, pause: @escaping () async -> Void) async -> [HillArt.Painter] {
        let def = map.def, theme = def.theme, tile = WorldMap.tileSize
        // On the ground, in the land's own grid points: its soft colour patches over its own cells
        // (`Lighting.groundVariation`), and its bridges' decks lying on the water.
        let flat = SKNode()
        flat.position = CGPoint(x: CGFloat(place.origin.col) * tile, y: CGFloat(place.origin.row) * tile)
        let variation = Lighting.groundVariation(columns: map.columns, rows: map.rows, tile: tile, palette: theme.palette,
                                                 seed: def.id) { col, row in map.owns(GridPoint(col: col, row: row)) }
        if let variation, !LandStage.isOffForDebug("variation") {
            variation.zPosition = 1
            flat.addChild(variation)
        }
        groundGrid.addChild(flat)
        await pause()
        // Its picture, for the hills and the shore, made once (`SKTexture.cgImage()` is slow).
        let variationPicture = map.hills.isEmpty && map.shore == nil ? nil : variation?.texture?.cgImage()
        // Over a sunk lake, the bridges' decks are drawn with the shore.
        let sunk = map.shore?.cells ?? []
        var sunkDecks: [(image: CGImage, frame: CGRect)] = []
        if !map.bridges.isEmpty {
            let pixels = art.picture(of: art.tileTexture(theme.ground)).width
            for bridge in map.bridges {
                if bridge.cells.contains(where: { sunk.contains($0) }) {
                    if let deck = BridgeArt.deckPicture(for: bridge, pixels: pixels, palette: theme.palette) { sunkDecks.append(deck) }
                } else if !bridge.bowed, let deck = BridgeArt.deck(for: bridge, pixels: pixels, palette: theme.palette) {
                    // (A bow bridge's deck stands with its rails: `BridgeArt.rails`.)
                    deck.zPosition = 2
                    flat.addChild(deck)
                }
            }
            await pause()
        }
        // Each cell's own tile picture, as the land's ground shows it.
        var images: [ObjectIdentifier: CGImage] = [:]
        let tilePicture: (GridPoint) -> CGImage? = { [weak self] cell in
            guard let self, map.contains(cell), let group = tiles.pick(cell).group else { return nil }
            if let known = images[ObjectIdentifier(group)] { return known }
            let made = tiles.pictures[ObjectIdentifier(group)].map { self.art.picture(of: $0) }
            images[ObjectIdentifier(group)] = made
            return made
        }
        var painters: [HillArt.Painter] = []
        if !map.hills.isEmpty {
            let looks = HillLooks(map: map, art: art, ground: tilePicture, variation: variationPicture)
            for hill in map.hills {
                await pause()
                if let painter = await HillArt.painter(for: hill, look: looks.look(for: hill), pause: pause) { painters.append(painter) }
            }
        }
        if let shore = map.shore {
            await pause()
            let look = HillLooks.shore(of: map, ground: tilePicture, variation: variationPicture, overlays: sunkDecks)
            if let painter = await HillArt.painter(for: shore, look: look, pause: pause) { painters.append(painter) }
        }
        return painters
    }

    /// Draws a land's squares of hills and shore in a chunk, nearest the camera first, in the
    /// background: each lifts itself and is sorted among what stands there (`HillArt`). Then its
    /// bank along the sea there (`drawBank`), its tiles made by then for the shore's squares.
    private func paintSquares(of land: Land, in chunk: GridPoint) {
        for square in land.squares[chunk] ?? [] { waiting.append((chunk, land.def.id, square.painter, square.corner)) }
        if land.coastal, owners(of: chunk).contains(land.def.id) { waiting.append((chunk, land.def.id, Self.bankJob, chunk)) }
        guard !painting, !waiting.isEmpty else { return }
        painting = true
        Task { [weak self] in await self?.paintWaiting() }
    }

    private func paintWaiting() async {
        // Not while a battle or a cave is up: their tile maps wouldn't show (`didMove` goes on).
        while !waiting.isEmpty, view != nil {
            let you = Self.cell(at: cam.position)
            guard let next = waiting.indices.min(by: { distance(of: waiting[$0], from: you) < distance(of: waiting[$1], from: you) })
            else { break }
            let job = waiting.remove(at: next)
            guard let drawn = chunks[job.chunk], let land = lands[job.land] else { continue }
            workMark = ProcessInfo.processInfo.systemUptime
            if job.painter == Self.bankJob {
                drawBank(of: land, in: drawn, at: job.chunk)
                await breathe("banks")
                continue
            }
            let things = drawn.things
            art.use(palette: land.def.theme.palette, for: land.def.id)
            let square = await land.painters[job.painter].draw(job.corner, self.pause(for: land.def, "hills"))
            // Made sprites here, on the scene's thread (`Painter.sprites(of:)`).
            let sprites = land.painters[job.painter].sprites(of: square)
            #if DEBUG
            // `hills=off`: none drawn, to see what lies under them; `hills=tint`: each hill's
            // squares in a colour of its own, every other square paler, to see which draws what.
            if Self.hillsForDebug == "off" { await breathe("hills"); continue }
            if Self.hillsForDebug == "tint" {
                let odd = (job.corner.col / HillArt.square + job.corner.row / HillArt.square) % 2 == 0
                let color = UIColor(hue: CGFloat(job.painter % 6) / 6, saturation: 1, brightness: odd ? 1 : 0.6, alpha: 1)
                for sprite in sprites {
                    let mark = SKSpriteNode(color: color, size: sprite.size)
                    mark.anchorPoint = sprite.anchorPoint
                    mark.alpha = 0.45
                    mark.zPosition = 1
                    sprite.addChild(mark)
                }
            }
            #endif
            // Unless the chunk's been let go meanwhile (and maybe drawn again, with its own).
            guard chunks[job.chunk]?.things === things else { continue }
            for sprite in sprites {
                sprite.position = sprite.position + land.shift
                sprite.zPosition -= land.shift.dy
                things.addChild(sprite)
            }
            await breathe("hills")
        }
        painting = false
    }

    /// How many cells out from you the screen shows (about 17 on a phone, either way up), with room
    /// for a mountain rising into it from further down: the loading card waits for the hills and
    /// shore within it (`lookAround`).
    private static let screenReach = 28

    #if DEBUG
    /// Debug flag `hills=off` or `hills=tint` (`paintWaiting`).
    static var hillsForDebug: String?
    #endif

    /// How far a square waiting to be drawn (`HillArt.square` cells a side), or a chunk's bank,
    /// lies from `cell`, in cells: none if it covers it.
    private func distance(of job: (chunk: GridPoint, land: String, painter: Int, corner: GridPoint), from cell: GridPoint) -> Int {
        let low: GridPoint, side: Int
        if job.painter == Self.bankJob {
            low = GridPoint(col: job.chunk.col * World.chunkSize, row: job.chunk.row * World.chunkSize)
            side = World.chunkSize
        } else if let origin = lands[job.land]?.place.origin {
            low = GridPoint(col: origin.col + job.corner.col, row: origin.row + job.corner.row)
            side = HillArt.square
        } else {
            return .max
        }
        let across = max(low.col - cell.col, 0, cell.col - (low.col + side - 1))
        let up = max(low.row - cell.row, 0, cell.row - (low.row + side - 1))
        return max(across, up)
    }

    /// Draws a chunk: each land's cells in it with that land's tiles (in its plain ground till
    /// it's laid out); the sea where no land is; and (in the background) its squares of hills and
    /// shore. What the lands set down on it is theirs to show (`LandStage.show`).
    private func draw(_ chunk: GridPoint) {
        let waters = sea(of: chunk)
        seaGrid.addChild(waters)
        let drawn = Chunk(sea: waters)
        groundGrid.addChild(drawn.ground)
        layer.addChild(drawn.things)
        chunks[chunk] = drawn
        drawGround(of: drawn, at: chunk)
        drawEdge(of: drawn, at: chunk)
        for land in lands.values { paintSquares(of: land, in: chunk) }
    }

    /// A chunk's sea: the sea's tiles under every cell of it (under the land's cut edge along the
    /// coast too, so the sea shows through it), with its shallows along the coast.
    private func sea(of chunk: GridPoint) -> SKTileMapNode {
        let size = World.chunkSize, tile = WorldMap.tileSize
        let origin = GridPoint(col: chunk.col * size, row: chunk.row * size)
        let waters = SKTileMapNode(tileSet: seaTiles, columns: size, rows: size, tileSize: CGSize(width: tile, height: tile))
        waters.anchorPoint = .zero
        for cell in World.cells(in: chunk) where !(Self.singleLand && isForeign(cell)) {
            waters.setTileGroup(seaGroup(at: cell), forColumn: cell.col - origin.col, row: cell.row - origin.row)
        }
        waters.position = CGPoint(x: CGFloat(origin.col) * tile, y: CGFloat(origin.row) * tile)
        if let shallows = shallows(in: chunk) { waters.addChild(shallows) }
        return waters
    }

    /// A chunk's tile maps made afresh, its ground, sea and banks along the coast, as the continent's
    /// back on screen after a battle or a cave (`didMove`, and `stale` as you come near): playtesting
    /// saw a chunk's tile maps stop showing after a fight, its ground (0.7.2) and then its sea (0.7.4,
    /// the scene's background showing through, to the chunk's edge). New ones always show.
    private func redraw(_ drawn: Chunk, at chunk: GridPoint) {
        drawGround(of: drawn, at: chunk)
        drawn.sea.removeFromParent()
        drawn.sea = sea(of: chunk)
        seaGrid.addChild(drawn.sea)
        drawn.banks.forEach { $0.removeFromParent() }
        drawn.banks = []
        for id in owners(of: chunk).sorted() {
            // Those still waiting to be drawn are drawn in their turn (`paintWaiting`).
            guard let land = lands[id], land.coastal,
                  !waiting.contains(where: { $0.chunk == chunk && $0.land == id && $0.painter == Self.bankJob }) else { continue }
            drawBank(of: land, in: drawn, at: chunk)
        }
    }

    /// The sea's tile for a world cell: the one at its place in the sea's picture (`seaGroups`).
    private func seaGroup(at cell: GridPoint) -> SKTileGroup {
        let col = ((cell.col % seaCells) + seaCells) % seaCells, row = ((cell.row % seaCells) + seaCells) % seaCells
        return seaGroups[row * seaCells + col]
    }

    /// The sea along the coast, drawn from how far each spot of it lies from the land (a distance
    /// field, after SpriteCook's "2D water shorelines with a distance field"): paler toward the land
    /// in bands that follow every bay and round every point, palest at the waterline and under the
    /// cut edge of the land's cells along it, and waves rolling in toward the shore, broken into
    /// crests, that die away before they reach it. The distances are worked out here,
    /// `shallowSamples` a cell (`shallowField`); the shader (`shallowShader`) draws them on the sea's
    /// own pixels. None in a chunk all land or all sea.
    private func shallows(in chunk: GridPoint) -> SKSpriteNode? {
        let field: SKTexture?
        if let known = shallowFields[chunk] {
            field = known
        } else {
            field = shallowField(of: chunk)
            // A long walk round the coast: let those far behind go (each is worked out again if need be).
            if shallowFields.count >= 96 { shallowFields.removeAll(keepingCapacity: true) }
            shallowFields[chunk] = .some(field)
        }
        guard let field else { return nil }
        let side = CGFloat(World.chunkSize) * WorldMap.tileSize
        let node = SKSpriteNode(texture: field, size: CGSize(width: side, height: side))
        node.anchorPoint = .zero
        // Over the sea's tiles and still under the land: at 1 it came to the ground's own depth
        // (the sea's layer is a point under the ground's), and where SpriteKit drew it after the
        // ground, its palest tone, under the land, lay over a whole chunk of it, cut off straight
        // at the chunk's edge (the user, 2026-11-18, the Valley of Fear: "the land looks broken").
        node.zPosition = 0.5
        node.shader = Self.shallowShader
        return node
    }

    /// Each chunk's distances from the land (`shallowField`), worked out once: nil where it has no coast.
    private var shallowFields: [GridPoint: SKTexture?] = [:]
    /// Spots a cell along each side the distances are worked out at; the shader eases between them.
    private static let shallowSamples = 4
    /// Cells out from the land the distances reach (and under it, `shallowUnder`): past them, open sea.
    private static let shallowReach = 5
    private static let shallowUnder = 0.75
    /// How far up a river's mouth the sea's shallows reach, in cells (`shallowField`), as far as its
    /// water dissolves into the sea's (`ArtLibrary.opensToSea`).
    private static let mouthReach = 3

    /// How far each spot of a chunk lies from the land, in cells (under the land, how far in, as less
    /// than none): at `shallowSamples` spots a cell, from the chunk's south-west corner to its far
    /// edge, so two chunks share the spots along their seam and the bands run on across it. Each spot
    /// as near as it is to the coastline as drawn (under the land, how far in from it). Its red, from
    /// `shallowUnder` in to `shallowReach` out.
    private func shallowField(of chunk: GridPoint) -> SKTexture? {
        shallowBytes(of: chunk).flatMap { Self.fieldTexture($0, spots: World.chunkSize * Self.shallowSamples + 1) }
    }

    /// `shallowField`'s spots as bytes, RGBA, rows north to south: each its distance in red, green and
    /// blue. Nil in a chunk all land or all sea.
    private func shallowBytes(of chunk: GridPoint) -> [UInt8]? {
        let size = World.chunkSize, reach = Self.shallowReach, per = Self.shallowSamples
        // Which cells are land, over the chunk and `reach` round it.
        let low = GridPoint(col: chunk.col * size - reach, row: chunk.row * size - reach), side = size + 2 * reach
        var land = [Bool](repeating: false, count: side * side)
        for row in 0..<side {
            for col in 0..<side { land[row * side + col] = store.land(at: GridPoint(col: low.col + col, row: low.row + row)) != nil }
        }
        // A river's mouth counts as sea, up to `mouthReach` cells in from the sea, so the shallows and
        // their waves reach up into it: as land, they ran along it in a straight line where its water
        // met the sea's (the user, 2026-11-25: "The sea and river should meet more naturally here").
        let open = land
        let mouth = Self.mouthReach
        for row in 0..<side {
            for col in 0..<side where open[row * side + col] && store.isRiver(GridPoint(col: low.col + col, row: low.row + row)) {
                let near = (max(0, row - mouth)...min(side - 1, row + mouth)).contains { r in
                    (max(0, col - mouth)...min(side - 1, col + mouth)).contains { c in !open[r * side + c] }
                }
                if near { land[row * side + col] = false }
            }
        }
        guard land.contains(true), land.contains(false) else { return nil }
        let spots = size * per + 1
        let span = Double(reach) + Self.shallowUnder
        // The coastline as it's drawn, not round the land's square cells: a land cell beside the sea is cut
        // where the sea cells' soft rounds add up to its threshold (`ArtLibrary.waterDepth`, `GroundTiles`'
        // shore), so each spot of the window, `per` a cell, is water or land by that rule. Measured from the
        // cells' squares the foam ran in steps out at sea, open water between it and the shore (the user,
        // 2026-11-27: "the foam doesn't correctly align with the edge of the shore").
        let fine = side * per + 1
        var wet = [Bool](repeating: false, count: fine * fine)
        for j in 0..<fine {
            for i in 0..<fine {
                let x = Double(i) / Double(per), y = Double(j) / Double(per)
                let col = min(side - 1, Int(x)), row = min(side - 1, Int(y))
                guard land[row * side + col] else {
                    wet[j * fine + i] = true
                    continue
                }
                var rounds = 0.0
                for r in max(0, row - 2)...min(side - 1, row + 2) {
                    for c in max(0, col - 2)...min(side - 1, col + 2) where !land[r * side + c] {
                        let dx = x - (Double(c) + 0.5), dy = y - (Double(r) + 0.5)
                        rounds += exp(-(dx * dx + dy * dy) / 0.49)
                    }
                }
                wet[j * fine + i] = rounds >= Self.coastThreshold
            }
        }
        // How far each spot is from the nearest of the other kind, the line between them half a spot off.
        let toLand = Self.squaredDistances(side: fine) { !wet[$0] }
        let toWater = Self.squaredDistances(side: fine) { wet[$0] }
        let half = 0.5 / Double(per)
        var bytes = [UInt8](repeating: 255, count: spots * spots * 4)
        for j in 0..<spots {
            for i in 0..<spots {
                let k = (j + reach * per) * fine + (i + reach * per)
                let out = wet[k] ? toLand[k].squareRoot() / Double(per) - half : half - toWater[k].squareRoot() / Double(per)
                let clamped = max(-Self.shallowUnder, min(Double(reach), out))
                let value = UInt8(max(0, min(255, ((clamped + Self.shallowUnder) / span * 255).rounded())))
                // Image rows run north to south; the spots count up from the south.
                let index = ((spots - 1 - j) * spots + i) * 4
                bytes[index] = value
                bytes[index + 1] = value
                bytes[index + 2] = value
            }
        }
        return bytes
    }

    /// A field's bytes (`shallowBytes`) as a texture, eased between its spots.
    private static func fieldTexture(_ bytes: [UInt8], spots: Int) -> SKTexture? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: spots, height: spots, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: spots * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        return texture
    }

    /// Where the sea cells' soft rounds add up to the shore (`ArtLibrary.waterDepth`: its field less 0.55).
    private static let coastThreshold = 0.55

    /// The squared distance (in grid steps) from every point of a `side` by `side` grid to the nearest
    /// point that's `feature`, exactly (Felzenszwalb and Huttenlocher's transform, down the columns and
    /// then along the rows).
    private static func squaredDistances(side n: Int, feature: (Int) -> Bool) -> [Double] {
        let far = 1e10
        var grid = [Double](repeating: far, count: n * n)
        for k in 0..<(n * n) where feature(k) { grid[k] = 0 }
        var f = [Double](repeating: 0, count: n), d = [Double](repeating: 0, count: n)
        var v = [Int](repeating: 0, count: n), z = [Double](repeating: 0, count: n + 1)
        func line() {
            var k = 0
            v[0] = 0
            z[0] = -far
            z[1] = far
            if n > 1 {
                for q in 1..<n {
                    var s = ((f[q] + Double(q * q)) - (f[v[k]] + Double(v[k] * v[k]))) / Double(2 * q - 2 * v[k])
                    while s <= z[k], k > 0 {
                        k -= 1
                        s = ((f[q] + Double(q * q)) - (f[v[k]] + Double(v[k] * v[k]))) / Double(2 * q - 2 * v[k])
                    }
                    k += 1
                    v[k] = q
                    z[k] = s
                    z[k + 1] = far
                }
            }
            k = 0
            for q in 0..<n {
                while z[k + 1] < Double(q) { k += 1 }
                let step = Double(q - v[k])
                d[q] = step * step + f[v[k]]
            }
        }
        for x in 0..<n {
            for y in 0..<n { f[y] = grid[y * n + x] }
            line()
            for y in 0..<n { grid[y * n + x] = d[y] }
        }
        for y in 0..<n {
            for x in 0..<n { f[x] = grid[y * n + x] }
            line()
            for x in 0..<n { grid[y * n + x] = d[x] }
        }
        return grid
    }

    /// The coast's water from its distances (`shallowField`), on the sea's own pixels (44 a cell,
    /// `tools/water_art.py`), so its bands step as the sea's art does: a pale sea green, less of it in
    /// six steps out to 3.4 cells; and crests a pixel or two wide every 0.95 cells, rolling in at a
    /// fifth of a cell a second, broken up a different way for each wave, fading in 2.8 cells out and
    /// gone before 0.3 (the bank's foam is at the waterline). Mirrored in `tools/shore_art.py`.
    private static let shallowShader: SKShader = {
        let size = Float(World.chunkSize)
        let shader = SKShader(source: """
        void main() {
            vec2 pixel = floor(v_tex_coord * u_pixels) + 0.5;
            vec2 at = (pixel / u_pixels * u_samples + 0.5) / (u_samples + 1.0);
            float d = texture2D(u_texture, at).r * u_span - u_under;
            float pale = floor(clamp(1.0 - d / 3.4, 0.0, 1.0) * 6.0) / 6.0 * 0.44;
            float phase = d / 0.95 + u_time * 0.22;
            float swell = mod(floor(phase), 61.0);
            float crest = 1.0 - step(0.085, fract(phase));
            float gap = fract(sin(dot(floor(pixel / 10.0) + swell * 3.17, vec2(12.9898, 78.233))) * 43758.5453);
            float reach = clamp((2.8 - d) / 0.9, 0.0, 1.0) * clamp((d - 0.3) / 0.45, 0.0, 1.0);
            float wave = crest * step(0.35, gap) * reach * 0.5;
            float lap = 0.08 + 0.05 * sin(u_time * 0.9 + (pixel.x + pixel.y) * 0.045);
            float speck = fract(sin(dot(floor(pixel / 3.0), vec2(12.9898, 78.233))) * 43758.5453);
            float edge = step(-0.25, d) * (1.0 - step(lap + 0.1, d)) * step(0.2, speck) * 0.75;
            float fringe = step(lap + 0.17, d) * (1.0 - step(lap + 0.23, d)) * step(0.55, speck) * 0.4;
            wave = max(wave, max(edge, fringe));
            vec4 water = vec4(vec3(0.8, 0.96, 0.95) * pale, pale);
            gl_FragColor = vec4(wave) + water * (1.0 - wave);
        }
        """)
        shader.uniforms = [
            SKUniform(name: "u_pixels", float: size * Float(WorldMap.tilePixels)),
            SKUniform(name: "u_samples", float: size * Float(ContinentScene.shallowSamples)),
            SKUniform(name: "u_span", float: Float(Double(ContinentScene.shallowReach) + ContinentScene.shallowUnder)),
            SKUniform(name: "u_under", float: Float(ContinentScene.shallowUnder)),
        ]
        return shader
    }()

    /// A chunk's ground, made afresh: each land's cells in it with that land's tiles, or in its plain
    /// ground till it's laid out. Each time the continent's back on screen after a battle or a cave,
    /// round you (`didMove`): playtesting saw a chunk's ground gone after a fight, the sea showing
    /// through under its scenery while the sea's own tile maps still showed; new ones always do.
    private func drawGround(of drawn: Chunk, at chunk: GridPoint) {
        drawn.ground.removeAllChildren()
        drawn.placeholders = [:]
        for id in owners(of: chunk).sorted() {
            if let land = lands[id] {
                show(land, in: drawn, at: chunk)
            } else if !Self.singleLand || id == only {
                placehold(id, in: drawn, at: chunk)
            }
        }
    }

    /// A land's cells in a chunk drawn, with its tiles graded with its palette, in place of its plain
    /// ground. Its shore's drawn sunk, with its hills, and its bank along the sea after
    /// them (`paintSquares`).
    private func show(_ land: Land, in drawn: Chunk, at chunk: GridPoint) {
        drawn.placeholders.removeValue(forKey: land.def.id)?.removeFromParent()
        let size = World.chunkSize, tile = WorldMap.tileSize
        let origin = GridPoint(col: chunk.col * size, row: chunk.row * size)
        art.use(palette: land.def.theme.palette, for: land.def.id)
        var picks: [(col: Int, row: Int, group: SKTileGroup)] = []
        var groups: [ObjectIdentifier: SKTileGroup] = [:]
        var water: [GridPoint] = []
        for cell in World.cells(in: chunk) where store.land(at: cell)?.id == land.def.id {
            let local = store.local(cell, in: land.place)
            guard !land.sunk.contains(local), let group = land.tiles.pick(local).group else { continue }
            picks.append((cell.col - origin.col, cell.row - origin.row, group))
            groups[ObjectIdentifier(group)] = group
            if land.tiles.waterGroups.contains(ObjectIdentifier(group)) { water.append(cell) }
        }
        guard !picks.isEmpty else { return }
        // The cartoon water moving under its banks' tiles (`CartoonWater`).
        if let moving = CartoonWater.node(land: land.def.id, cells: water) { drawn.ground.addChild(moving) }
        let ground = SKTileMapNode(tileSet: SKTileSet(tileGroups: Array(groups.values)), columns: size, rows: size,
                                   tileSize: CGSize(width: tile, height: tile))
        ground.anchorPoint = .zero
        // At the chunk's corner itself, as the sea's are.
        ground.position = CGPoint(x: CGFloat(origin.col) * tile, y: CGFloat(origin.row) * tile)
        for pick in picks { ground.setTileGroup(pick.group, forColumn: pick.col, row: pick.row) }
        drawn.ground.addChild(ground)
    }

    /// The bank of earth along a land's edge over the sea in a chunk, as its own scene draws it
    /// (`WorldScene.bank`): its cells within two of the sea, with the tiles they show (cut along
    /// it), drawn again a little lower each time, in layers of soil darkening toward the water, and
    /// a line of foam at its foot. Under the land, so it shows only where its edge faces you. Where
    /// the land slopes down to the sea (`WorldMap.shore`), only the foam, at the water's edge.
    private func drawBank(of land: Land, in drawn: Chunk, at chunk: GridPoint) {
        addSwash(of: land, in: drawn, at: chunk)
        let size = World.chunkSize, tile = WorldMap.tileSize, steps = Self.bankSteps
        let origin = GridPoint(col: chunk.col * size, row: chunk.row * size)
        art.use(palette: land.def.theme.palette, for: land.def.id)
        var cells: [(col: Int, row: Int, group: SKTileGroup)] = []
        var groups: [ObjectIdentifier: SKTileGroup] = [:]
        for cell in World.cells(in: chunk) where store.land(at: cell)?.id == land.def.id {
            let local = store.local(cell, in: land.place)
            // None under a river's mouth: its water dissolves into the sea's there (`ArtLibrary.opensToSea`),
            // and the bank showed through it.
            guard land.map.contains(local), land.map.ground[local.row][local.col] != .water else { continue }
            let pick = land.tiles.pick(local)
            guard pick.nearSea, let group = pick.group else { continue }
            cells.append((cell.col - origin.col, cell.row - origin.row, group))
            groups[ObjectIdentifier(group)] = group
        }
        guard !cells.isEmpty else { return }
        let tiles = SKTileSet(tileGroups: Array(groups.values))
        let soil = (r: CGFloat(0.43), g: CGFloat(0.32), b: CGFloat(0.22))
        // The land's own ground colour leans the soil its way (sandy under sand, grey under scree).
        let ground = WorldScene.groundColor(of: land.def, art: art)
        let top = (r: soil.r * 0.6 + ground.0 * 0.3, g: soil.g * 0.6 + ground.1 * 0.3, b: soil.b * 0.6 + ground.2 * 0.3)
        for step in (land.map.shore != nil ? steps : 0)...steps {
            let foam = step == steps
            let shade = 1 - 0.45 * CGFloat(step) / CGFloat(steps - 1)
            let outline = SKTileMapNode(tileSet: tiles, columns: size, rows: size, tileSize: CGSize(width: tile, height: tile))
            outline.anchorPoint = .zero
            outline.position = CGPoint(x: CGFloat(origin.col) * tile, y: CGFloat(origin.row) * tile)
            for cell in cells { outline.setTileGroup(cell.group, forColumn: cell.col, row: cell.row) }
            outline.color = foam ? .white : UIColor(red: top.r * shade, green: top.g * shade, blue: top.b * shade, alpha: 1)
            outline.colorBlendFactor = 1
            outline.alpha = foam ? 0.5 : 1
            bankGrids[step].addChild(outline)
            drawn.banks.append(outline)
        }
    }

    /// The waves washing up a land's beach in a chunk (the user, 2026-11-27: "The sea should have
    /// animations that it washes ashore"): over its sunk shore by the sea (`WorldMap.shore`, which lies at
    /// the water's level there), from the chunk's distances to the coastline (`shallowBytes`, its green
    /// the land's shore), drawn by `swashShader`. Sorted as anything lying flat on the shore is
    /// (`LandStage.flatZ`): over the sunk ground's strip it lies on, under whoever stands there, a sprite a
    /// strip (`HillArt.sunkenDepth`), each just round the beach in it. Kept with the banks, so it's made
    /// again with them (`redraw`). None where the land meets the sea in a bank, not a slope.
    private func addSwash(of land: Land, in drawn: Chunk, at chunk: GridPoint) {
        guard land.map.shore != nil, !LandStage.isOffForDebug("water"), var bytes = shallowBytes(of: chunk) else { return }
        let size = World.chunkSize, per = Self.shallowSamples, spots = size * per + 1, tile = WorldMap.tileSize
        let span = Double(Self.shallowReach) + Self.shallowUnder, drop = WorldMap.seaDrop
        let origin = GridPoint(col: chunk.col * size, row: chunk.row * size)
        let bandHeight = HillArt.stripHeight / CGFloat(HillArt.stripDepth) * CGFloat(HillArt.sunkenDepth)
        // By strip and by a stretch across the screen, so a long diagonal beach isn't one big box of nothing.
        var boxes: [GridPoint: CGRect] = [:]
        for j in 0..<spots {
            for i in 0..<spots {
                let index = ((spots - 1 - j) * spots + i) * 4
                let d = Double(bytes[index]) / 255 * span - Self.shallowUnder
                var mine = false
                if d < 0.1, d > 0.03 - Self.shallowUnder {
                    let cell = GridPoint(col: origin.col + min(size - 1, i / per), row: origin.row + min(size - 1, j / per))
                    if store.land(at: cell)?.id == land.def.id {
                        let local = store.local(cell, in: land.place)
                        mine = land.map.contains(local) && land.map.isSunken(local)
                    }
                }
                bytes[index + 1] = mine ? 255 : 0
                guard mine else { continue }
                let point = WorldMap.project(CGPoint(x: (CGFloat(origin.col) + CGFloat(i) / CGFloat(per)) * tile,
                                                     y: (CGFloat(origin.row) + CGFloat(j) / CGFloat(per)) * tile))
                let key = GridPoint(col: Int((point.x / Self.swashStretch).rounded(.down)),
                                    row: Int(((point.y - land.shift.dy) / bandHeight).rounded(.down)))
                let spot = CGRect(x: point.x - tile, y: point.y - drop - tile / 2, width: 2 * tile, height: tile)
                boxes[key] = boxes[key].map { $0.union(spot) } ?? spot
            }
        }
        guard !boxes.isEmpty, let field = Self.fieldTexture(bytes, spots: spots) else { return }
        for (key, box) in boxes {
            // The strip's own stretch of the screen, its ground lying `drop` lower.
            let band = key.row
            let low = CGFloat(band) * bandHeight + land.shift.dy
            // Cut to its own stretch across (whole points, so two never overlap and draw the wave twice).
            let frame = box.intersection(CGRect(x: CGFloat(key.col) * Self.swashStretch, y: low - drop - 2,
                                                width: Self.swashStretch, height: bandHeight + 4)).integral
                .intersection(CGRect(x: CGFloat(key.col) * Self.swashStretch, y: -.greatestFiniteMagnitude / 4,
                                     width: Self.swashStretch, height: .greatestFiniteMagnitude / 2))
            guard !frame.isEmpty else { continue }
            let node = SKSpriteNode(texture: field, size: frame.size)
            node.anchorPoint = .zero
            node.position = frame.origin
            node.zPosition = HillArt.strip(at: CGFloat(band) * bandHeight + bandHeight / 2, depth: HillArt.sunkenDepth).z + 0.1 - land.shift.dy
            node.shader = Self.swashShader
            // Its corner in cells from the chunk's (where the sunk ground under it lies), worked out here in
            // full precision, so the shader only handles small numbers (`HillArt.lifting`).
            let corner = WorldMap.unproject(CGPoint(x: frame.minX, y: frame.minY + drop))
            // Its size and its corner in cells; the strip's stretch up it and where the chunk lies (for the
            // waves' timing along the coast, wrapped to stay small).
            node.setValue(SKAttributeValue(vectorFloat4: [Float(frame.width), Float(frame.height),
                                                          Float(corner.x / tile - CGFloat(origin.col)), Float(corner.y / tile - CGFloat(origin.row))]),
                          forAttribute: "a_frame")
            node.setValue(SKAttributeValue(vectorFloat4: [Float(low - drop - frame.minY), Float(low + bandHeight - drop - frame.minY),
                                                          Float(((origin.col % 256) + 256) % 256), Float(((origin.row % 256) + 256) % 256)]),
                          forAttribute: "a_place")
            drawn.things.addChild(node)
            drawn.banks.append(node)
        }
    }

    /// Every `swashPeriod` seconds a wave runs up the beach as a thin sheet of water with a broken line of
    /// foam at its front, a little further here and less there (`swashReach` at most), in its own time
    /// along the coast, and slides back, the sand dark and wet where it reached, drying as the next comes.
    /// On the land's own pixels (44 a cell), so its edges step as the ground's do. Mirrored in
    /// `tools/shore_art.py` (`swash`, `--swash`).
    private static let swashShader: SKShader = {
        let shader = SKShader(source: """
        void main() {
            vec2 p = v_tex_coord * a_frame.xy;
            // No early return: SpriteKit's shaders end on gl_FragColor, so what's left out is multiplied away.
            float keep = step(a_place.x, p.y) * (1.0 - step(a_place.y, p.y));
            vec2 grid = vec2(p.x * 1.41421356 + p.y * 2.82842712, p.y * 2.82842712 - p.x * 1.41421356) * 0.5;
            vec2 pixel = floor((a_frame.zw + grid / u_points) * u_tile);
            vec2 cell = (pixel + 0.5) / u_tile;
            keep *= step(0.0, cell.x) * step(0.0, cell.y) * step(cell.x, u_chunk) * step(cell.y, u_chunk);
            vec2 at = clamp((cell * u_per + 0.5) / (u_chunk * u_per + 1.0), 0.0, 1.0);
            vec4 f = texture2D(u_texture, at);
            float run = u_under - f.r * u_span;
            keep *= step(0.5, f.g) * step(0.0001, run) * step(run, u_under - 0.03);
            vec2 world = cell + a_place.zw;
            float along = sin(world.x * 0.21 + world.y * 0.17) + sin(world.x * 0.07 - world.y * 0.13 + 1.7);
            float phase = u_time / u_period + along * 0.16;
            float cyc = fract(phase);
            float k = floor(phase);
            float peak = u_reach * (0.78 + 0.22 * sin(world.x * 0.43 + k * 2.1) * sin(world.y * 0.37 - k * 1.3));
            float rising = step(cyc, u_up);
            float upward = clamp(cyc / u_up, 0.0, 1.0);
            float back = clamp((cyc - u_up) / (1.0 - u_up), 0.0, 1.0);
            float r = mix(peak * (1.0 - back * back * (3.0 - 2.0 * back)), peak * (1.0 - (1.0 - upward) * (1.0 - upward)), rising);
            float speck = fract(sin(dot(floor(pixel / 3.0), vec2(12.9898, 78.233))) * 43758.5453);
            float fine = fract(sin(dot(floor(pixel / 2.0), vec2(39.346, 11.135)) + k * 7.1) * 43758.5453);
            float wet = step(run, r - 0.0001);
            float sheet = wet * 0.34;
            float fade = floor(mix(clamp(1.0 - back / 0.55, 0.0, 1.0), 1.0, rising) * 4.0) / 4.0;
            float foam = wet * step(r - 0.07, run) * step(0.12, speck) * fade * 0.85;
            foam = max(foam, wet * step(0.86, fine) * step(run, r - 0.1) * 0.45 * fade);
            float dark = (1.0 - wet) * step(run, peak) * (1.0 - rising) * floor((1.0 - back) * 3.0) / 3.0 * 0.12;
            vec3 rgb = vec3(0.52, 0.8, 0.96) * sheet * (1.0 - foam) + foam;
            float a = sheet * (1.0 - foam) + foam;
            a = a + dark * (1.0 - a);
            gl_FragColor = vec4(rgb, a) * keep;
        }
        """)
        shader.uniforms = [
            SKUniform(name: "u_tile", float: Float(WorldMap.tilePixels)),
            SKUniform(name: "u_points", float: Float(WorldMap.tileSize)),
            SKUniform(name: "u_chunk", float: Float(World.chunkSize)),
            SKUniform(name: "u_per", float: Float(ContinentScene.shallowSamples)),
            SKUniform(name: "u_span", float: Float(Double(ContinentScene.shallowReach) + ContinentScene.shallowUnder)),
            SKUniform(name: "u_under", float: Float(ContinentScene.shallowUnder)),
            SKUniform(name: "u_period", float: Float(ContinentScene.swashPeriod)),
            SKUniform(name: "u_reach", float: Float(ContinentScene.swashReach)),
            SKUniform(name: "u_up", float: Float(ContinentScene.swashUp)),
        ]
        shader.attributes = [
            SKAttribute(name: "a_frame", type: .vectorFloat4),
            SKAttribute(name: "a_place", type: .vectorFloat4),
        ]
        return shader
    }()
    /// Seconds a wave takes to wash up the beach and back, how far up it runs at most (cells), and the
    /// share of its time it runs up (`swashShader`; `tools/shore_art.py` `SWASH_*`).
    private static let swashPeriod = 6.0
    private static let swashReach = 0.5
    private static let swashUp = 0.3
    /// How wide a stretch of beach one of its sprites covers at most, in points (`addSwash`).
    private static let swashStretch: CGFloat = 256

    /// A land's cells in a chunk in its own plain ground, graded as it is there, till it's laid out
    /// (`show`) with its roads, patches and all: no sea where it'll be. Its rivers and lakes are left
    /// out, the sea's water showing there, as you can't walk on them (`World.isWalkable`).
    private func placehold(_ id: String, in drawn: Chunk, at chunk: GridPoint) {
        guard let def = Content.shared.map(id) else { return }
        let size = World.chunkSize, tile = WorldMap.tileSize
        let origin = GridPoint(col: chunk.col * size, row: chunk.row * size)
        let tileSize = CGSize(width: tile, height: tile)
        let group: SKTileGroup
        if let known = placeholderTiles[id] {
            group = known
        } else {
            let texture: SKTexture
            if let image = art.gradedTile(def.theme.ground, palette: def.theme.palette) {
                texture = SKTexture(cgImage: image)
                texture.filteringMode = .nearest
            } else {
                // Or its ground's colour.
                let (red, green, blue) = WorldScene.groundColor(of: def, art: art)
                let color = UIColor(red: red, green: green, blue: blue, alpha: 1)
                texture = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
                    color.setFill()
                    context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
                })
            }
            group = SKTileGroup(tileDefinition: SKTileDefinition(texture: texture, size: tileSize))
            placeholderTiles[id] = group
        }
        // Its roads too, so one coming over the border runs on rather than stopping at the line.
        let road = placeholderRoadTile(def)
        let roads: Set<GridPoint> = road == nil ? [] : placeholderRoads(def)
        let flat = SKTileMapNode(tileSet: SKTileSet(tileGroups: [group] + (road.map { [$0] } ?? [])), columns: size, rows: size, tileSize: tileSize)
        flat.anchorPoint = .zero
        flat.position = CGPoint(x: CGFloat(origin.col) * tile, y: CGFloat(origin.row) * tile)
        var any = false
        for cell in World.cells(in: chunk) where store.land(at: cell)?.id == id && store.isWalkable(cell) {
            let pick = roads.contains(cell) ? (road ?? group) : group
            flat.setTileGroup(pick, forColumn: cell.col - origin.col, row: cell.row - origin.row)
            any = true
        }
        guard any else { return }
        drawn.ground.addChild(flat)
        drawn.placeholders[id] = flat
    }

    /// A land's road tile, graded with its palette, for its placeholder (`placehold`).
    private func placeholderRoadTile(_ def: MapDef) -> SKTileGroup? {
        if let known = placeholderRoadTiles[def.id] { return known }
        guard let image = art.gradedTile(def.theme.path, palette: def.theme.palette) else { return nil }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .nearest
        let group = SKTileGroup(tileDefinition: SKTileDefinition(texture: texture, size: CGSize(width: WorldMap.tileSize, height: WorldMap.tileSize)))
        placeholderRoadTiles[def.id] = group
        return group
    }

    /// A land's roads before it's laid out (`placehold`), in world cells: straight from its hub
    /// through the turns the painting found (`Region.Road`) to where each crosses its border (into
    /// a cave, up to its mouth), two cells wide. A road ran on over the border and stopped at the
    /// line while the land past it was still being laid out (playtesting 2026-10-16); its last
    /// stretch runs straight at the border as its own layout's does (`WorldMap.carveRoad`), so the
    /// two meet, and its layout, winding the rest a little, takes its place.
    private func placeholderRoads(_ def: MapDef) -> Set<GridPoint> {
        if let known = placeholderRoadCells[def.id] { return known }
        let cells: Set<GridPoint> = store.land(def.id).map { Self.placeholderRoads(of: def, origin: $0.origin) } ?? []
        placeholderRoadCells[def.id] = cells
        return cells
    }

    /// `placeholderRoads` worked out, its box starting at the world cell `origin`.
    static func placeholderRoads(of def: MapDef, origin: GridPoint) -> Set<GridPoint> {
        var cells: Set<GridPoint> = []
        if let region = Continent.shape(of: def) {
            func point(_ pair: [Int]) -> CGPoint {
                CGPoint(x: CGFloat(region.middle.col + (pair.first ?? 0)) + 0.5, y: CGFloat(region.middle.row + (pair.count > 1 ? pair[1] : 0)) + 0.5)
            }
            for exit in def.exits {
                guard let road = region.roads[exit.to] else { continue }
                let way = road.into ?? exit.edge
                let out: CGVector = switch way {
                case .east: CGVector(dx: 1, dy: 0)
                case .west: CGVector(dx: -1, dy: 0)
                case .north: CGVector(dx: 0, dy: 1)
                case .south: CGVector(dx: 0, dy: -1)
                }
                let end = CGPoint(x: CGFloat(road.at.col) + 0.5, y: CGFloat(road.at.row) + 0.5)
                let straight = CGFloat(road.into == nil ? 5 : WorldMap.gateApproach)
                let stops = [point(def.hub ?? [0, 0])] + road.via.map(point)
                    + [CGPoint(x: end.x - out.dx * straight, y: end.y - out.dy * straight), CGPoint(x: end.x + out.dx * 0.5, y: end.y + out.dy * 0.5)]
                for (a, b) in zip(stops, stops.dropFirst()) {
                    let steps = max(1, Int(hypot(b.x - a.x, b.y - a.y) * 3))
                    for step in 0...steps {
                        let t = CGFloat(step) / CGFloat(steps)
                        let x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t
                        for dr in -2...2 {
                            for dc in -2...2 {
                                let col = Int(x.rounded(.down)) + dc, row = Int(y.rounded(.down)) + dr
                                let dx = CGFloat(col) + 0.5 - x, dy = CGFloat(row) + 0.5 - y
                                if dx * dx + dy * dy <= 1.1 * 1.1 { cells.insert(GridPoint(col: col + origin.col, row: row + origin.row)) }
                            }
                        }
                    }
                }
            }
        }
        return cells
    }
}

/// Settings → Developer → Frame timing (the user, 2026-11-25: 3 frames a second in a busy town, with
/// nothing to say why): how long each part of the continent's frame takes on the phone, in
/// milliseconds a frame, averaged over a second. Each part laps it as it finishes (`lap`), from the
/// scene's `update` round to the actions SpriteKit runs after it; "other" is the rest of the frame,
/// outside them: SpriteKit drawing, SwiftUI's HUD, the system.
final class FrameTiming {
    static let shared = FrameTiming()
    /// Read every lap, so kept here, not in UserDefaults (Settings sets it, `GameSettings.devTimingKey`).
    nonisolated(unsafe) static var isOn = UserDefaults.standard.bool(forKey: GameSettings.devTimingKey)

    private var spent: [String: Double] = [:]
    private var last: TimeInterval = 0
    private var frameStart: TimeInterval = 0
    private var since: TimeInterval = 0
    private var frames = 0
    private var worst: Double = 0
    /// What the worst frame's time went to most, of the work charged to it (`charge`).
    private var worstWhat = ""
    /// Work done on the main thread between frames (a land's build, its hills), by name, since the
    /// frame began: told apart from the rest of "other" (`charge`).
    private var charged: [String: Double] = [:]
    /// What the land work is doing now, shown under the numbers.
    var note = ""
    /// The last second's numbers, one line each.
    private(set) var summary = ""

    private static func now() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// The frame starts (the scene's `update`): counts it, and once a second sums up the last and says
    /// so (true), for the label to show it.
    func begin() -> Bool {
        let now = Self.now()
        if frameStart > 0 {
            let frame = now - frameStart
            let outside = charged.values.reduce(0, +)
            if frame > worst {
                worst = frame
                worstWhat = charged.max { $0.value < $1.value }.map { String(format: "%@ %.0f ms", $0.key, $0.value * 1000) } ?? ""
            }
            for (name, seconds) in charged { spent[name, default: 0] += seconds }
            charged = [:]
            // What's left: SpriteKit drawing the frame, SwiftUI, and anything else on the main thread.
            spent["other", default: 0] += max(0, frame - (last - frameStart) - outside)
        }
        frameStart = now
        last = now
        if since == 0 { since = now }
        frames += 1
        guard now - since >= 1, frames > 1 else { return false }
        let seconds = now - since, counted = Double(frames - 1)
        let parts = spent.map { (name: $0.key, ms: $0.value / counted * 1000) }.sorted { $0.ms > $1.ms }
        let head = String(format: "%.1f fps, frame %.1f ms, worst %.0f ms", Double(frames - 1) / seconds,
                          seconds / counted * 1000, worst * 1000)
        let worstLine = worstWhat.isEmpty ? [] : ["worst: " + worstWhat]
        let noteLine = note.isEmpty ? [] : [note]
        summary = ([head] + worstLine + parts.prefix(8).map { String(format: "%@ %.1f", $0.name, $0.ms) } + noteLine).joined(separator: "\n")
        spent = [:]
        since = now
        frames = 1
        worst = 0
        worstWhat = ""
        return true
    }

    /// Work done between frames (`ContinentScene.breathe`): `seconds` of it, `name`'s.
    func charge(_ name: String, _ seconds: Double) {
        guard Self.isOn, seconds > 0, seconds < 30 else { return }
        charged[name, default: 0] += seconds
    }

    /// The part `name` has just finished: the time since the last lap is its.
    func lap(_ name: String) {
        guard Self.isOn, frameStart > 0 else { return }
        let now = Self.now()
        spent[name, default: 0] += now - last
        last = now
    }
}
