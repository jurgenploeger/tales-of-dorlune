import Observation
import SpriteKit
import UIKit

enum MenuTab: String, CaseIterable, Identifiable {
    case character = "Character"
    case companions = "Companions"
    case friends = "Friends"
    case bag = "Bag"
    case quests = "Quests"
    case settings = "Settings"

    var id: String { rawValue }

    /// The tab's name as shown (the raw value stays English: it's the id).
    var title: String {
        switch self {
        case .character: L("Character")
        case .companions: L("Companions")
        case .friends: L("Friends")
        case .bag: L("Bag")
        case .quests: L("Quests")
        case .settings: L("Settings")
        }
    }

    /// Its name in the menu and on its window when it has no pages of its own.
    var menuTitle: String {
        switch self {
        case .character: L("Hero")
        case .companions: L("Companion")
        case .bag: L("Inventory")
        case .quests, .settings, .friends: title
        }
    }

    var icon: GameIcon {
        switch self {
        case .character: .user
        case .companions: .paw
        case .friends: .users
        case .settings: .settings
        case .bag: .backpack
        case .quests: .star
        }
    }
}

/// Owns what's on screen: the current map, a battle, or a menu/dialog on top.
@Observable
final class GameCoordinator {
    enum Overlay: Equatable {
        case menu(MenuTab)
        case npc(String)
        /// A banker's bank, in its own window after a word with them (`BankView`).
        case bank(String)
        case worldMap
        /// The minimap's tap in the cartoon HUD: only the land you're in, with its pins, in a square window.
        case landMap
        /// The HUD's world map button: the whole world, no pins.
        case fullMap
        case chat
        /// Swapping goods with an adventurer you're standing next to.
        case trade(Adventurer)
        /// Someone's stats: tapped on the map, or their face in the top-left corner.
        case profile(Profile)
        /// Which town or waystone to travel to (`TravelPicker`), when there's more than one.
        case destinations(Travel)
        /// What a treasure chest held, laid out as a battle's pay (`TreasureCard`): its name, its
        /// picture, the item's id and the gold.
        case treasure(chest: String, art: String, item: String, gold: Int)
        /// The weather now and what's coming (`WeatherWindow`), from the time chip.
        case weather
    }

    /// A way to a town you've been to or a waystone you've woken: Bridge of Light (the skill's id) or
    /// a Homeward Feather (the item's id) to a town, its MP or its feather spent once you pick where; a
    /// Waystone Shard (the item's id) to a waystone, used up; or touching a waystone you've woken, free,
    /// to either.
    enum Travel: Equatable {
        case bridge(String)
        case feather(String)
        case shard(String)
        case waystone

        /// Where it can take you (`GameSession`): towns by Bridge of Light or a feather, waystones by a
        /// shard or from a waystone (playtesting 2026-11-01: "You shouldn't be able to use the feather
        /// item to go to a waystone"; "You should only be going between waystones").
        func places(in session: GameSession) -> [String] {
            switch self {
            case .bridge, .feather: session.townDestinations
            case .shard, .waystone: session.waystoneDestinations
            }
        }
    }

    let session: GameSession
    let input: InputState
    /// The game's own notices in the chat (content/announcements.json).
    let announcer: Announcer
    private(set) var world: WorldScene
    private(set) var battle: BattleController?
    private(set) var overlay: Overlay?
    /// The boss whose window is open with no way out but the fight (`corner`).
    private(set) var cornered: String?
    /// False until the first map frame has rendered (the loading curtain stays up until then).
    private(set) var isReady = false
    /// The map being travelled to, while its loading card is showing.
    private(set) var loadingMapName: String?
    /// How far the map build has got, 0...1, for the loading bar.
    private(set) var loadProgress: Double = 0
    @ObservationIgnored private var loadingStarted = Date()
    /// Where the bar is heading on the continent (`aim`): it glides there, never jumps.
    @ObservationIgnored private var loadGoal: Double = 0
    @ObservationIgnored private var glider: Task<Void, Never>?
    @ObservationIgnored private(set) var battleScene: BattleScene?
    /// Set by the app: saves are done, go back to the title screen.
    @ObservationIgnored var onQuitToTitle: (() -> Void)?
    /// The day's gift, given and waiting to be shown (GameView's DailyGiftCard).
    var dailyGift: GameSession.DailyGift?

    /// `grid`: the land the save starts in, laid out already off the main thread (`layOut`), which
    /// began at `began`.
    init(session: GameSession, grid: WorldMap? = nil, began: Date? = nil) {
        let input = InputState()
        let map = Self.startingMap(of: session)
        self.session = session
        self.input = input
        announcer = Announcer(session: session)
        // Titles an older save already deserves, in one line (before this map's visit counts).
        session.checkTitles(quietly: true)
        session.markVisited(map.id)
        session.rescaleLevelsIfNeeded()
        session.capFriendLevels()
        session.rescaleSkillLevelsIfNeeded()
        session.refundSkillsIfNeeded()
        session.announceSkillPointRewardsIfNeeded()
        session.announceCompanionSkillPointsIfNeeded()
        session.retireRebirthsIfNeeded()
        session.halveLevelsIfNeeded()
        session.capLevelsIfNeeded()
        // Real players' chat, as this hero (`OnlineChat`; off without a key in the build).
        OnlineChat.shared.start(session)
        session.handOutArmourHatsIfNeeded()
        session.handOutMissingStarterGifts()
        session.claimBookMilestones()
        session.refreshBounties()
        dailyGift = session.collectDailyGift()
        let began = began ?? Date()
        world = WorldScene(map: map, session: session, input: input, entry: nil, grid: grid?.def.id == map.id ? grid : nil)
        if Continent.origin(of: map) != nil {
            // A land on the continent: the continent, with you where the save left you there (the
            // land's scene above only says where that is).
            startOnContinent(map, grid: grid?.def.id == map.id ? grid : nil, began: began)
        } else {
            wire(world)
            build(world, mapID: map.id, began: began)
        }
        startAutosave()
        announcer.start()
        session.onCastField = { [weak self] skill in self?.castField(skill) }
        session.onTravel = { [weak self] item in self?.travel(with: item) }
        session.onShowMap = { [weak self] in self?.open(.worldMap) }
        SoundEffects.shared.preload()
    }

    /// The land a save starts in.
    static func startingMap(of session: GameSession) -> MapDef {
        Content.shared.map(session.data.mapID) ?? Content.shared.maps[0]
    }

    /// Lays a land out off the main thread: the one piece of a load that can't be cut finer, so the
    /// screen still turns with the phone (and the loading card with it) meanwhile.
    static func layOut(_ def: MapDef) async -> WorldMap {
        let caves = WorldMap.caves
        let around = Continent.neighbourhood(of: def)
        return await Task.detached(priority: .userInitiated) { await MapLayouts.shared.lay(def, caves: caves, around: around) }.value
    }

    /// Saves quietly every 20 seconds while exploring (and after every important moment elsewhere).
    private func startAutosave() {
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                guard let self else { return }
                if self.battle == nil { self.session.save() }
            }
        }
    }

    /// Back in front after a while: a new day brings new bounties and its gift.
    func welcomeBack() {
        session.refreshBounties()
        if dailyGift == nil, let gift = session.collectDailyGift() { dailyGift = gift }
    }

    /// The scene SpriteKit should show right now.
    var scene: SKScene { battle != nil ? (battleScene ?? mapScene) : mapScene }
    /// The scene you walk about in: the continent, unless you're in a cave (its own scene, `world`).
    var mapScene: any MapScene {
        if showsContinent, let continent { return continent }
        return world
    }

    /// The land you're in: on the continent the one your feet are in, in a cave the cave.
    var currentLand: MapDef {
        showsContinent ? continent?.here ?? world.def : world.def
    }

    /// The HUD's minimap of the land you're in, with what's round it, and that land's size in cells.
    func minimap(explored version: Int, overviews: Int) -> (picture: WorldScene.MinimapPicture, columns: Int, rows: Int) {
        if showsContinent, let continent, let here = continent.here, let picture = continent.minimapPicture(overviews: overviews) {
            return (picture, here.width, here.height)
        }
        return (world.minimapPicture(explored: version, overviews: overviews), world.def.width, world.def.height)
    }

    /// How many rows the land you're in has: your coordinates count them from its north edge, as
    /// the minimap's plate did (the map window shows them now, `MapOverlay`).
    var mapRows: Int {
        if showsContinent, let here = continent?.here { return here.height }
        return world.def.height
    }

    /// In a cave, its own map for the map window (playtesting 2026-10-17: the world map showed the
    /// sea round the island instead): the minimap's picture of it, only as far as you've explored on
    /// a dark one. Nil out on the continent, where the window shows the world.
    var caveMap: CaveMap.Picture? {
        guard !showsContinent, world.def.theme.cave != nil else { return nil }
        return CaveMap.Picture(image: world.minimapImage(explored: session.exploredVersion),
                               columns: world.def.width, rows: world.def.height)
    }

    /// The levels of the cave you're in that its map window can show, the top first (playtesting
    /// 2026-10-20: "there should be navigation to see all three levels"): every one once you have
    /// its map, else those you've been down to. Empty out on the continent.
    var caveLevels: [MapDef] {
        guard caveMap != nil else { return [] }
        return Content.shared.caveLevels(of: world.def).filter { $0.id == world.def.id || session.isCharted($0) || session.hasVisited($0.id) }
    }

    /// Another level of the cave's map, for the map window: laid out the first time it's asked for,
    /// dark where you haven't been unless you have its map.
    func caveMap(of level: MapDef) async -> CaveMap.Picture? {
        if level.id == world.def.id { return caveMap }
        let whole: UIImage
        if let drawn = levelPictures[level.id] {
            whole = drawn
        } else {
            let grid = await Self.layOut(level)
            whole = UIImage(cgImage: WorldScene.overview(of: grid, art: ArtLibrary.shared))
            levelPictures[level.id] = whole
        }
        let image = session.isFogged(level)
            ? WorldScene.fog(whole, seen: session.explored(level.id), columns: level.width, rows: level.height) : whole
        return CaveMap.Picture(image: image, columns: level.width, rows: level.height)
    }

    /// The other cave levels' minimaps, whole, once laid out (`caveMap(of:)`).
    @ObservationIgnored private var levelPictures: [String: UIImage] = [:]

    /// The continent as one place (`ContinentScene`, docs/continuous-world.md): every land on it, with
    /// no border between them. Made once, the first time you're on it, and kept while you're in a
    /// cave.
    private(set) var continent: ContinentScene?
    /// Whether you're on the continent (not in a cave): what's shown and what the HUD asks.
    private var showsContinent = false

    /// The continent, made and wired the first time it's wanted.
    private func makeContinent() -> ContinentScene {
        if let continent { return continent }
        let scene = ContinentScene(session: session, input: input)
        scene.onTalk = { [weak self] npc in self?.open(.npc(npc.id)) }
        scene.onCornered = { [weak self] npc in self?.corner(npc) }
        scene.onInspect = { [weak self] profile in self?.open(.profile(profile)) }
        scene.onEncounter = { [weak self] encounters, backdrop in self?.startBattle(encounters, backdrop: backdrop) }
        scene.onDuel = { [weak self] rival, backdrop in self?.startDuel(with: rival, backdrop: backdrop) }
        scene.onTravel = { [weak self] exit in self?.travel(through: exit) }
        scene.onCross = { [weak self] land, from in self?.go(to: land, entry: nil, from: from) }
        continent = scene
        return scene
    }

    /// The game starts on the continent: behind the loading card till the chunks round you are drawn.
    private func startOnContinent(_ map: MapDef, grid: WorldMap?, began: Date) {
        loadingStarted = began
        resetLoad(to: 0.15)
        let scene = makeContinent()
        // Laid out already, as the game opened.
        if let grid { scene.adopt(grid) }
        showsContinent = true
        let saved = session.playerPosition
        Task { [weak self] in
            await self?.followContinent(kind: "start", from: 0.15) {
                await scene.place(on: map, entry: nil, arrival: saved)
            }
            self?.finishLoading()
        }
    }

    /// Places you on the continent (`placing`) and waits till the land you're in is drawn round you
    /// (or a couple of minutes, should it never be), the bar filling from `from` meanwhile by how
    /// long that took the last time (`kind`: opening the game or travelling; remembered on this
    /// phone). It had crept a point at a time from 15% and then leapt to 90% when the land was in
    /// (playtesting 2026-11-01: "it often jumps from 15% to 90%"); now it fills toward three
    /// quarters by the time it took before, slower past that, and the last stretch
    /// (`finishLoading`) glides on from wherever it is.
    private func followContinent(kind: String, from start: Double, placing: () async -> Void) async {
        let key = "continentReady." + kind
        let stored = UserDefaults.standard.double(forKey: key)
        let expected = stored > 0 ? min(30, max(0.5, stored)) : (kind == "start" ? 2 : 3)
        let began = Date()
        let creep = Task { [weak self] in
            while !Task.isCancelled {
                let t = Date().timeIntervalSince(began) / expected
                // Steady to 80% of the way by the expected time, then ever slower toward the end.
                let share = t < 1 ? 0.8 * t : 0.8 + 0.2 * (1 - exp(-(t - 1) * 1.5))
                self?.aim(start + (0.88 - start) * share)
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        await placing()
        if let continent {
            for _ in 0..<1200 where !continent.isReady {
                try? await Task.sleep(for: .milliseconds(100))
            }
            if continent.isReady {
                UserDefaults.standard.set(Date().timeIntervalSince(began), forKey: key)
            }
        }
        creep.cancel()
    }

    /// Starts the bar over at `progress`.
    private func resetLoad(to progress: Double) {
        glider?.cancel()
        glider = nil
        loadGoal = progress
        loadProgress = progress
    }

    /// Sends the bar on toward `goal` (never back): it glides there a little at a time, quicker the
    /// farther it has to go, so no step leaps.
    private func aim(_ goal: Double) {
        loadGoal = min(1, max(loadGoal, goal))
        guard glider == nil else { return }
        glider = Task { [weak self] in
            while let self, !Task.isCancelled, self.loadProgress < self.loadGoal {
                let gap = self.loadGoal - self.loadProgress
                self.loadProgress = min(self.loadGoal, self.loadProgress + min(0.03, max(0.004, gap * 0.25)))
                try? await Task.sleep(for: .milliseconds(16))
            }
            // A glider cancelled by `resetLoad` has already been let go (another may be running).
            if !Task.isCancelled { self?.glider = nil }
        }
    }

    /// Builds the scenery a piece at a time. The bar follows how long each piece took the last time
    /// this map loaded (on this phone); the first time, the scene's own rough guesses.
    private func build(_ scene: WorldScene, mapID: String, began: Date) {
        let learned = Self.learnedSteps(mapID)
        let gridDone = Date()
        loadProgress = learned?.first ?? 0.15
        Task { [weak self] in
            var marks = [gridDone]
            await scene.build { guess in
                marks.append(Date())
                let step = marks.count - 1
                if let learned, step < learned.count {
                    self?.loadProgress = learned[step]
                } else {
                    self?.loadProgress = 0.15 + guess * 0.8
                }
            }
            self?.loadTiming = (mapID, began, marks)
        }
    }

    /// When the current load began and when each of its steps finished, until the first frame.
    @ObservationIgnored private var loadTiming: (mapID: String, began: Date, marks: [Date])?

    private static func learnedSteps(_ mapID: String) -> [Double]? {
        UserDefaults.standard.array(forKey: "loadSteps." + mapID) as? [Double]
    }

    /// Remembers what share of the whole load each step took, for the next time.
    private func rememberLoadTiming() {
        guard let timing = loadTiming else { return }
        loadTiming = nil
        let total = Date().timeIntervalSince(timing.began)
        guard total > 0 else { return }
        let steps = timing.marks.map { min(0.99, $0.timeIntervalSince(timing.began) / total) }
        UserDefaults.standard.set(steps, forKey: "loadSteps." + timing.mapID)
    }

    private func wire(_ scene: WorldScene) {
        scene.onFirstFrame = { [weak self] in self?.finishLoading() }
        scene.onEncounter = { [weak self] encounters, backdrop in self?.startBattle(encounters, backdrop: backdrop) }
        scene.onTalk = { [weak self] npc in self?.open(.npc(npc.id)) }
        scene.onCornered = { [weak self] npc in self?.corner(npc) }
        scene.onTravel = { [weak self] exit in self?.travel(through: exit) }
        scene.onDuel = { [weak self] rival, backdrop in self?.startDuel(with: rival, backdrop: backdrop) }
        scene.onInspect = { [weak self] profile in self?.open(.profile(profile)) }
    }

    // MARK: Maps

    private func travel(through exit: MapDef.Exit) {
        guard let destination = Content.shared.map(exit.to) else {
            mapScene.resume()
            return
        }
        SoundEffects.shared.play(.whoosh)
        // In by its own road back to where you were: a cave's comes in on the side you walked into
        // its mouth from, not across from the side the land's road names (playtesting 2026-10-16).
        let back = destination.exits.first { $0.to == session.data.mapID }?.edge
        go(to: destination, entry: back ?? exit.edge.opposite)
    }

    /// Stairs in a cave (`NPCRole.stairs`): down to the level under it, or back up, coming out in
    /// front of the stairs there that lead back (RuneScape's ladders; playtesting 2026-10-18).
    private func climb(_ stairs: NPCDef) {
        guard let to = stairs.to, let destination = Content.shared.map(to) else { return }
        SoundEffects.shared.play(.whoosh)
        go(to: destination, entry: nil, byStairsFrom: session.data.mapID)
    }

    /// Shows the loading card first, then builds the (big) map behind it. `arrival`: where to stand
    /// there instead of where its road from `entry` comes in. `byStairsFrom`: climbing from that
    /// cave level, in front of the stairs leading back to it (`WorldMap.stairsArrival`). `waystone`:
    /// in front of that waystone there (`WorldMap.waystoneArrival`).
    private func go(to map: MapDef, entry: Edge?, arrival: CGPoint? = nil, byStairsFrom stairs: String? = nil,
                    waystone: String? = nil, from: String? = nil) {
        // The map you're leaving stays on screen under the card for a moment: nothing more happens on it.
        mapScene.isInputLocked = true
        // Time skips ahead behind the card (not in a debug launch: its screenshots are at the hour asked),
        // but not walking over a border into the next land (`from`): the day goes on as you walk.
        if !DebugLaunch.isActive, from == nil {
            session.skipTimeOnTravel()
            continent?.retime()
        }
        loadingMapName = map.name
        loadingStarted = Date()
        resetLoad(to: 0)
        isReady = false
        if Continent.origin(of: map) != nil {
            // A land on the continent (out of a cave, carried to a town, waking at your checkpoint):
            // you're put there on it, its chunks drawn behind the card.
            Task {
                try? await Task.sleep(for: .milliseconds(280))
                session.markVisited(map.id)
                session.bossesBeatenHere = []; session.bossesFacedHere = []
                session.reachCheckpoint(map)
                let scene = makeContinent()
                showsContinent = true
                input.move = .zero
                await followContinent(kind: "travel", from: 0.05) {
                    await scene.place(on: map, entry: entry, arrival: arrival, waystone: waystone, from: from)
                }
                scene.resume()
                finishLoading()
                session.save()
            }
            return
        }
        Task {
            try? await Task.sleep(for: .milliseconds(280))
            let began = Date()
            let grid = await GameCoordinator.layOut(map)
            let landing = arrival ?? (stairs.flatMap { grid.stairsArrival(from: $0) } ?? waystone.flatMap { grid.waystoneArrival($0) })
                .map { grid.center(of: $0) }
            loadMap(map, grid: grid, began: began, entry: entry, arrival: landing)
        }
    }

    /// Keeps the loading card up long enough to read, then fades it out.
    private func finishLoading() {
        rememberLoadTiming()
        // The map's chat has started over by now (WorldScene.didMove), so the notice stays in it.
        announcer.arrived(at: currentLand)
        let remaining = 0.8 - Date().timeIntervalSince(loadingStarted)
        Task {
            // Not 100% till the card really lifts (playtesting 2026-11-01: "it already says 100% but
            // then waits a couple of seconds"): the waits below fill the bar's last stretch, and it
            // reaches the end just as the clouds part.
            // On from wherever the bar has got to: a floor of 90% here made it leap.
            let lastStretch = max(loadProgress, loadGoal)
            if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
            // Carried by a Homeward Feather or a waystone: you're not standing there yet when the card lifts.
            let arriving = arrivesBy
            arrivesBy = nil
            let byFeather = arriving == .feather
            switch arriving {
            case .feather: mapScene.awaitFeatherArrival()
            case .waystone: mapScene.awaitWaystoneArrival()
            case .bridge, nil: break
            }
            // A player's game waits a little longer under the card, for the lands round you to come in
            // too (`isSettled`, 3 seconds at most), and then holds that work while the clouds part, so
            // they part smoothly and onto a world that's all there (playtesting 2026-10-31: "it feels
            // like everything is not loaded yet or very slow").
            if !DebugLaunch.isActive, showsContinent, !byFeather, let continent {
                let hurried = continent.hurries
                continent.hurries = true
                // The bar follows what's been drawn of what was left (it never goes back).
                let left = max(1, continent.workLeft)
                for _ in 0..<12 where !continent.isSettled {
                    let done = 1 - Double(min(continent.workLeft, left)) / Double(left)
                    // Creeping on a little too, should the work stand still for a moment.
                    aim(max(lastStretch + (0.99 - lastStretch) * done, loadGoal + 0.01))
                    try? await Task.sleep(for: .milliseconds(250))
                }
                continent.hurries = hurried
                continent.holdWork(for: LoadingCurtain.landingTime + LoadingCurtain.clearingTime + 0.3)
            }
            // All there: the bar runs to the end (under half a second), and the clouds part the
            // moment it's full.
            if showsContinent, loadProgress < 1 {
                aim(1)
                for _ in 0..<25 where loadProgress < 1 {
                    try? await Task.sleep(for: .milliseconds(16))
                }
            }
            resetLoad(to: 1)
            isReady = true
            // A debug launch's screenshot of the continent waits, the card gone as a player's would
            // be, for the lands round you to come in too (`isSettled`), a few minutes at most.
            if DebugLaunch.isActive, showsContinent, !byFeather, let continent {
                loadingMapName = nil
                continent.hurries = true
                for _ in 0..<960 where !continent.isSettled {
                    try? await Task.sleep(for: .milliseconds(250))
                }
                continent.hurries = false
            }
            DebugLaunch.markReady()
            loadingMapName = nil
            switch arriving {
            case .feather:
                try? await Task.sleep(for: .milliseconds(250))
                mapScene.featherArrive()
            case .waystone:
                // Once the clouds are thinning (`LoadingCurtain`), so you see yourself come out of the light.
                try? await Task.sleep(for: .seconds(LoadingCurtain.landingTime + LoadingCurtain.clearingTime * 0.4))
                mapScene.waystoneArrive()
            case .bridge:
                let destination = mapScene
                try? await Task.sleep(for: .seconds(LoadingCurtain.landingTime + LoadingCurtain.clearingTime * 0.4))
                // The destination is already playable; this arrival cue doesn't lock controls.
                if destination === mapScene { destination.bridgeArrive() }
            case nil: break
            }
        }
    }

    private func loadMap(_ map: MapDef, grid: WorldMap, began: Date, entry: Edge?, arrival: CGPoint? = nil) {
        session.data.mapID = map.id
        session.markVisited(map.id)
        session.bossesBeatenHere = []; session.bossesFacedHere = []
        if entry == nil { session.playerPosition = nil }
        session.reachCheckpoint(map)
        let scene = WorldScene(map: map, session: session, input: input, entry: entry, arrival: arrival, grid: grid)
        wire(scene)
        build(scene, mapID: map.id, began: began)
        input.move = .zero
        world = scene
        showsContinent = false
        session.save()
    }

    // MARK: Battles

    func startBattle(_ encounters: MapDef.Encounters, backdrop: SKTexture? = nil) {
        // One battle at a time: a second starting on top of the first would take its place mid-fade.
        guard battle == nil else { return }
        let controller = BattleController.encounter(encounters, session: session)
        SoundEffects.shared.play(.encounter)
        controller.onFinish = { [weak self] outcome in self?.endBattle(outcome) }
        battleScene = BattleScene(controller: controller, size: mapScene.size, backdrop: backdrop, land: currentLand)
        input.move = .zero
        battle = controller
        isReady = true
        DebugLaunch.markReady()
    }

    /// The adventurers you're duelling, so they can leave the map if you win.
    private var rivals: [Adventurer] = []

    /// A duel with `rival` and whoever travels with them (`GameSession.nearbyGroup`, when it's
    /// theirs): the whole party, as yours fights beside you.
    private func startDuel(with rival: Adventurer, backdrop: SKTexture?) {
        guard battle == nil else { return }
        let group = session.nearbyGroup.contains { $0.id == rival.id } ? session.nearbyGroup : [rival]
        let controller = BattleController.duel(with: rival, group: group, session: session)
        controller.onFinish = { [weak self] outcome in self?.endBattle(outcome) }
        battleScene = BattleScene(controller: controller, size: mapScene.size, backdrop: backdrop, land: currentLand)
        input.move = .zero
        rivals = [rival] + group.filter { $0.id != rival.id }.prefix(GameSession.maxAllies)
        battle = controller
        isReady = true
        DebugLaunch.markReady()
    }

    /// The boss you're fighting, so it disappears from the map once beaten.
    private var boss: NPCDef?

    /// A boss you walked up to (`GameSession.corners`): its window opens by itself, its story and
    /// what it says to you, and closes only into the fight: no close button, no tap outside.
    func corner(_ npc: NPCDef) {
        guard battle == nil, overlay == nil else { return }
        show(.npc(npc.id))
        cornered = npc.id
    }

    func fightBoss(_ npc: NPCDef) {
        guard battle == nil, let controller = BattleController.boss(npc, encounters: currentLand.encounters, session: session) else { return }
        overlay = nil
        cornered = nil
        controller.onFinish = { [weak self] outcome in self?.endBattle(outcome) }
        // The map you're standing on, like any fight (without the boss: it's in the battle now).
        battleScene = BattleScene(controller: controller, size: mapScene.size, backdrop: mapScene.battleBackdrop(hiding: npc.id), land: currentLand)
        input.move = .zero
        boss = npc
        battle = controller
        isReady = true
        DebugLaunch.markReady()
    }

    /// From the adventurer card: befriend, invite along, or challenge.
    func befriend(_ adventurer: Adventurer) {
        if session.befriend(adventurer) {
            mapScene.adventurerSays([L("Yay, friends! ^_^"), L("Sure! Let's adventure sometime!"), L("Friends! :D")].randomElement()!, adventurer.id)
        }
    }

    func trade(with adventurer: Adventurer) {
        open(.trade(adventurer))
    }

    /// Asks an adventurer along, friend or not: they join you, or say why not (`GameSession.askAlong`).
    /// One travelling with others is less keen.
    func invite(_ adventurer: Adventurer) {
        let busy = session.nearbyGroup.count > 1 && session.nearbyGroup.contains { $0.id == adventurer.id }
        if let reply = session.askAlong(adventurer.id, met: adventurer, busy: busy) { mapScene.adventurerSays(reply.line, adventurer.id) }
        session.nearbyAdventurer = nil
    }

    /// Asks the group the adventurer travels with to let you join them: whoever leads answers
    /// (`GameSession.askToJoin`), and with a yes you follow them about.
    func askToJoin(_ adventurer: Adventurer) {
        let group = session.nearbyGroup
        guard group.contains(where: { $0.id == adventurer.id }), let reply = session.askToJoin(group) else { return }
        mapScene.adventurerSays(reply.line, group.first?.id ?? adventurer.id)
        session.nearbyAdventurer = nil
    }

    /// Answers an adventurer's offer for what you've put up for trade (`GameSession.pendingBid`):
    /// sold, or not; either way they say so.
    func answerBid(_ accept: Bool) {
        guard let bid = session.pendingBid else { return }
        session.bidOpen = false
        let line: String
        if accept {
            line = session.acceptBid() ? L("Just what I needed, thanks!") : L("Looks like you don't have that any more.")
        } else {
            session.declineBid()
            line = [L("Fair enough. Maybe next time!"), L("No worries, I'll look elsewhere.")].randomElement() ?? L("Fair enough. Maybe next time!")
        }
        mapScene.adventurerSays(line, bid.buyer.id)
        session.save()
    }

    /// Picks up what you lost when you fell, lying where you stand (`GameSession.pickUp`).
    func pickUpPile() {
        guard let id = session.nearbyPile else { return }
        session.pickUp(id)
        session.save()
    }

    /// Leaves the party you've joined, of your own accord.
    func leaveJoinedParty() {
        guard let leader = session.leaveJoinedParty(.wandered) else { return }
        mapScene.adventurerSays([L("See you around!"), L("Take care out there!"), L("Bye for now!")].randomElement() ?? L("See you around!"), leader.id)
    }

    /// A duel with an adventurer on their own, or with a party through whoever leads it (`GameSession.canChallenge`).
    func challenge(_ adventurer: Adventurer) {
        guard session.canChallenge(adventurer) else { return }
        mapScene.startDuel(with: adventurer)
    }

    #if DEBUG
    /// Debug launches (`duel`): a duel starts at once, without walking up to anyone.
    func duelForDebug(_ rival: Adventurer) {
        startDuel(with: rival, backdrop: nil)
    }
    #endif

    private func endBattle(_ outcome: BattleOutcome) {
        let fainted = battle?.heroIsDown == true
        battle = nil
        battleScene = nil
        if outcome == .victory { for rival in rivals { mapScene.dismissAdventurer(rival.id) } }
        rivals = []
        if let boss, outcome == .victory { session.defeatBoss(boss) }
        boss = nil
        if fainted, let map = Content.shared.map(session.checkpoint.mapID) {
            // Fainted (even if your friends won): wake up at the checkpoint.
            go(to: map, entry: session.checkpoint.entry)
        } else {
            mapScene.resume()
        }
        session.save()
    }

    // MARK: Menus & dialogs

    func open(_ overlay: Overlay) {
        // Gift boxes, stairs and waystones aren't people: walking up and tapping opens them, takes
        // you down (or up), or away, no conversation.
        if case .npc(let id) = overlay, let npc = Content.shared.npc(id), npc.role.isObject {
            switch npc.role {
            case .stairs: climb(npc)
            case .waystone: touch(npc)
            default: openChest(npc)
            }
            return
        }
        // Your face or your companion's (top left, or tapped on the map) opens the same big window as
        // the menu's Hero or Companions (playtesting 2026-10-26: "Tapping the hero or companion from
        // the top left corner should open this same bigger modal"). The Companions window leads with
        // the companion you have out. Another adventurer's opens a window of theirs as big (`ProfileWindow`).
        switch overlay {
        case .profile(.hero):
            return show(.menu(.character))
        case .profile(.pet(_)):
            return show(.menu(.companions))
        default:
            break
        }
        show(overlay)
    }

    private func show(_ overlay: Overlay) {
        // Only `corner` keeps a window from closing, and only the one it opens.
        cornered = nil
        self.overlay = overlay
        if case .npc = overlay { SoundEffects.shared.play(.talk) }
        if case .npc(let id) = overlay, let npc = Content.shared.npc(id), !npc.role.isObject {
            session.postChat(npc.greeting, from: npc.name, kind: .npc, art: npc.art)
            session.unreadChat = max(0, session.unreadChat - 1)
        }
        mapScene.isInputLocked = true
        input.move = .zero
    }

    private func openChest(_ chest: NPCDef) {
        if session.isOpened(chest.id) {
            // Opened a moment ago: what it held has just been shown, so a second open on its heels
            // (a tap on the chest and the HUD's Open both) says nothing (playtesting 2026-11-02:
            // the items' toast, then at once "empty").
            if let opened = session.data.chestsOpenedAt?[chest.id], Date().timeIntervalSince(opened) < 3 { return }
            // Something new turns up in it after a while (`GameSession.refillsAt`); just when isn't
            // said (playtesting 2026-10-16: "come back later" instead of the exact hours).
            session.post(L("The {chest} is empty. Come back later.", ["chest": chest.name.midSentence]))
        } else if session.canOpen(chest) {
            let before = session.data.gold
            if let found = session.openChest(chest) {
                session.save()
                // What it held, in a window as a battle's pay (the user, 2026-11-18).
                show(.treasure(chest: chest.name, art: chest.art, item: found.id, gold: max(0, session.data.gold - before)))
            }
            // (Else the bag was full: `openChest` said so, and it stays shut till there's room.)
        } else {
            session.post(L("The ribbon is tied tight. Maybe someone in town knows who it's for."))
        }
    }

    /// A waystone (`NPCRole.waystone`): once its quest has woken it, anywhere you can travel to,
    /// free; till then, cold.
    private func touch(_ waystone: NPCDef) {
        guard session.isAwake(waystone) else {
            session.post(L("The waystone is cold and still. Someone nearby might know how to wake it."))
            return
        }
        choose(.waystone)
    }

    /// A field spell cast from the Character screen. Bridge of Light carries you to a town you've
    /// been to.
    private func castField(_ skill: SkillDef) {
        guard battle == nil, skill.id == "bridge_of_light" else { return }
        guard session.data.hero.mp >= cost(of: skill) else {
            session.post(L("Not enough MP for {skill}.", ["skill": skill.name]))
            return
        }
        choose(.bridge(skill.id))
    }

    private func cost(of skill: SkillDef) -> Int {
        GameSession.mpCost(of: skill, level: session.skillLevel(skill.id))
    }

    /// A travel item used from the bag (the Homeward Feather): to a town you've been to, like
    /// Bridge of Light, for any class. One is used up.
    private func travel(with item: ItemDef) {
        guard battle == nil, item.travel == true, session.count(of: item.id) > 0 else { return }
        choose(item.toWaystones == true ? .shard(item.id) : .feather(item.id))
    }

    /// Where to: with one town or waystone to go to, straight there; with more, the choice
    /// (`TravelPicker`), nothing spent until you pick one.
    private func choose(_ travel: Travel) {
        let places = travel.places(in: session)
        guard let only = places.first else {
            if case .shard = travel {
                session.post(L("You haven't woken a waystone yet. Someone near one might know how."))
            } else if case .waystone = travel {
                session.post(L("It's the only waystone you've woken. Wake another, and this one can take you there."))
            } else {
                session.post(L("There's no other town you've been to yet."))
            }
            return
        }
        if places.count == 1 {
            depart(travel, to: only)
            return
        }
        overlay = .destinations(travel)
        mapScene.isInputLocked = true
        input.move = .zero
    }

    /// Off to a town or a waystone (`Travel.places`: a town's map id or a waystone's id):
    /// Bridge of Light spends its MP; a Homeward Feather is used up and whisks you away first, the
    /// window and the bag closed so you see it; a waystone you're touching takes you free.
    func depart(_ travel: Travel, to destination: String) {
        let waystone = Content.shared.npc(destination).flatMap { $0.role == .waystone ? $0.id : nil }
        guard battle == nil, travel.places(in: session).contains(destination),
              let map = waystone.flatMap({ Content.shared.home(ofNPC: $0) }) ?? Content.shared.map(destination) else { return }
        switch travel {
        case .bridge(let id):
            guard let skill = Content.shared.skill(id), session.data.hero.mp >= cost(of: skill) else { return }
            session.data.hero.mp -= cost(of: skill)
            arrivesBy = .bridge
            carry(to: map, waystone: waystone, saying: L("A bridge of light carries you to {place}.", ["place": map.name]))
        case .waystone:
            // Its light gathers round you and takes you (`WaystoneMagic`); you come out of it at the other
            // stone (finishLoading). Playtesting 2026-10-31: "The waystone teleports need a different
            // animation, more magical".
            let line = L("The waystone hums, and the world folds round you. You step out in {place}.", ["place": map.name])
            overlay = nil
            SoundEffects.shared.play(.spellLight)
            mapScene.waystoneAway { [weak self] in
                guard let self else { return }
                arrivesBy = .waystone
                SoundEffects.shared.play(.whoosh, volume: 0.6)
                carry(to: map, waystone: waystone, saying: line, sound: false)
            }
        case .shard(let id):
            // The shard's rune wakes the same light as its waystone's (`WaystoneMagic`), and it's used up.
            guard session.removeItem(id) else { return }
            let line = L("The shard's rune flares, and the world folds round you. You step out by the waystone in {place}.", ["place": map.name])
            overlay = nil
            SoundEffects.shared.play(.spellLight)
            mapScene.waystoneAway { [weak self] in
                guard let self else { return }
                arrivesBy = .waystone
                SoundEffects.shared.play(.whoosh, volume: 0.6)
                carry(to: map, waystone: waystone, saying: line, sound: false)
            }
        case .feather(let id):
            guard session.removeItem(id) else { return }
            let line = L("The wind carries you to {place}.", ["place": map.name])
            // The feathers whisk you up before the map changes; you come down in the same light at
            // the other end (finishLoading).
            overlay = nil
            SoundEffects.shared.play(.whoosh)
            mapScene.featherAway { [weak self] in
                guard let self else { return }
                arrivesBy = .feather
                carry(to: map, waystone: waystone, saying: line, sound: false)
            }
        }
    }

    /// Set while a Homeward Feather is carrying you: the next map brings you down in its light.
    /// How you're arriving where you're going, when it isn't on foot: a Homeward Feather sets you down in
    /// its light, a waystone brings you out of its own (`finishLoading`).
    private enum Arrival { case feather, waystone, bridge }
    @ObservationIgnored private var arrivesBy: Arrival?

    /// Off to a town's square, or to the `waystone` on `map`, wherever you are: the window closes
    /// and the map changes.
    private func carry(to map: MapDef, waystone: String? = nil, saying line: String, sound: Bool = true) {
        overlay = nil
        session.post(line, .quest)
        if sound { SoundEffects.shared.play(.whoosh) }
        go(to: map, entry: nil, waystone: waystone)
    }

    /// From a word with a banker to their bank's window.
    func openBank(_ banker: NPCDef) {
        open(.bank(banker.id))
    }

    func closeOverlay() {
        // A boss that's cornered you lets you go only into the fight.
        if let cornered, overlay == .npc(cornered) { return }
        SoundEffects.shared.play(.close, volume: 0.8)
        overlay = nil
        mapScene.resume()
        session.save()
    }

    func talkToNearby() {
        mapScene.talkToNearby()
    }

    /// An emote picked by the chat's box (`Emote`).
    func emote(_ emote: Emote) {
        mapScene.heroEmote(emote)
    }

    /// What you type goes through the chat's filter first (`ChatFilter`): a rude word is starred out
    /// in your bubble and the chat, a note says so, and someone nearby tells you off.
    func say(_ text: String) {
        let checked = ChatFilter.shared.clean(text)
        mapScene.heroSay(checked.text, rude: checked.rude)
        if checked.rude { session.post(L("Some words were starred out. Keep the chat friendly!"), .system) }
        // Out to the real players in this land too, checked again by Stream's moderation.
        OnlineChat.shared.say(checked.text)
    }

    /// A whisper to another real player, through the same filter first.
    func whisper(_ text: String, to id: String, named name: String) {
        let checked = ChatFilter.shared.clean(text)
        if checked.rude { session.post(L("Some words were starred out. Keep the chat friendly!"), .system) }
        OnlineChat.shared.whisper(checked.text, to: id, named: name)
    }
}
