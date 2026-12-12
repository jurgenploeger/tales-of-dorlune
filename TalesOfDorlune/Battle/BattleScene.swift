import CoreImage
import SpriteKit

/// The battle stage, Fairyland Online-style: the fight happens right where you were walking (a
/// snapshot of the map), fighters stand in two diagonal lines, and every
/// skill has its own effect that grows with the skill's level.
final class BattleScene: SKScene {
    private let controller: BattleController
    private let art = ArtLibrary.shared
    /// Everything that shakes on big hits.
    private let stage = SKNode()
    /// The map you were standing on, blurred. Only the blurred copy is kept: the snapshot is a whole
    /// screen at full resolution, taken while the map is still loaded underneath.
    private let backdrop: SKTexture?
    private var ground: SKNode?
    private var actors: [Int: BattleActor] = [:]
    private var markers: [SKNode] = []
    private var targetLabels: [Int: String] = [:]
    /// Fainted friends shown faintly while you choose who to revive.
    private var ghosts: Set<Int> = []
    /// The land's time of day and weather, as over the map you left (`Sky`, on the same clock, so the
    /// same hour and the same rain): the backdrop is pictured without them, as they hang on the
    /// map's camera, and fights at night were lit as at noon (the user, 2026-11-18). Its shade lies
    /// over the ground and the fighters, under their bars and the spells' light (`Sky.stack`).
    private let skyHolder: SKCameraNode
    private let sky: Sky?
    private var lastUpdate: TimeInterval = 0

    init(controller: BattleController, size: CGSize, backdrop: SKTexture?, land: MapDef? = nil) {
        self.controller = controller
        self.backdrop = backdrop.map { Self.blur($0, radius: 5) ?? $0 }
        let holder = SKCameraNode()
        skyHolder = holder
        sky = land.flatMap { Sky(map: $0, camera: holder, start: controller.session.data.startedAt, streaks: false) }
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = .zero
        backgroundColor = UIColor(red: 0.2, green: 0.35, blue: 0.3, alpha: 1)
        addChild(stage)
        if let sky {
            sky.stack(shade: 3_800, weather: 2_500)
            skyHolder.position = CGPoint(x: size.width / 2, y: size.height / 2)
            addChild(skyHolder)
        }
        for fighter in controller.combatants {
            let actor = BattleActor(fighter: fighter, art: art, showsPartyRings: false)
            if fighter.isHero {
                actor.setWeapon(controller.session.equipped(.weapon))
            } else if let person = controller.person(behind: fighter) {
                // Friends and rivals fight with a weapon of their own, as you do.
                actor.setWeapon(GameSession.weapon(for: person))
            }
            actors[fighter.id] = actor
            stage.addChild(actor)
        }
        controller.scene = self
        layout()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didMove(to view: SKView) {
        MusicPlayer.shared.play(controller.music)
        setPace(controller.speed)
        layout()
        enter()
    }

    /// Whose move you're choosing, its ring lit: your hero, then your companion.
    private var chooserID: Int?
    private lazy var choosingRing = {
        // The cartoon world's cyan ring and its light, turning (CartoonFX), in place of the pixel rune.
        if let rings = CartoonFX.rings {
            let ring = CartoonFX.ring(rings.party, glow: rings.partyGlow, size: CGSize(width: 64, height: 32))
            ring.name = "choosingRing"
            ring.zPosition = -2
            return ring
        }
        let texture = BattlePixels.choosingRune
        let ring = SKSpriteNode(texture: texture)
        ring.name = "choosingRing"
        ring.zPosition = -2
        // The light starts from the existing rune's own alpha. Keep the core,
        // its foot anchor and the empty center of the rune as drawn.
        let source = CIImage(cgImage: art.picture(of: texture))
        let extent = source.extent.insetBy(dx: -6, dy: -6)
        let blurred = source.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 2.3])
        if let image = Self.blurContext.createCGImage(blurred, from: extent) {
            let lightTexture = SKTexture(cgImage: image)
            lightTexture.filteringMode = .linear
            let light = BattlePixels.underlay(texture: lightTexture, size: extent.size,
                                             color: UIColor(red: 0.18, green: 0.83, blue: 1, alpha: 1), opacity: 0.38)
            light.name = "choosingGlow"
            ring.addChild(light)
        }
        return ring
    }()

    override func willMove(from view: SKView) {
        super.willMove(from: view)
        ReferenceSpells.release()
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(0.1, currentTime - lastUpdate)
        lastUpdate = currentTime
        sky?.update(dt)
        // Checked each frame: the controller decides whose choice it is, and when.
        let deciding: [BattleController.Phase] = [.command, .items, .stones, .target]
        let chooser = controller.choosingForCompanion ? controller.companion : controller.hero
        let choosing = controller.hasBegun && !controller.isAuto && deciding.contains(controller.phase) && chooser?.isAlive == true ? chooser?.id : nil
        guard choosing != chooserID else { return }
        choosingRing.removeFromParent()
        chooserID = choosing
        // The native ring follows the actor's field scale. A transparent 64 px character
        // canvas can be much wider than its painted feet, so keep the ring's native footprint.
        if let choosing { actors[choosing]?.addChild(choosingRing) }
    }

    /// How fast everything on the field plays (BattleController.speed: 1, or 2 with the 2× button).
    func setPace(_ value: Double) {
        speed = CGFloat(value)
    }

    /// Both sides march in from off-stage at the start, monsters hopping into place; your first
    /// turn (and its clock) starts once they're all in. The scene sits still through the fade in,
    /// so the wait starts after it.
    private func enter() {
        let duration = march(actors.values.sorted(by: { $0.fighterID < $1.fighterID }))
        run(.sequence([.wait(forDuration: duration), .run { [weak self] in self?.controller.begin() }]), withKey: "enter")
        announceBoss()
    }

    /// A boss on the field as its wave marches in: BOSS over its name in big gold letters across the
    /// field, in a burst of red rays, and the ground shakes.
    private func announceBoss() {
        guard let boss = controller.boss, boss.isAlive else { return }
        let red = UIColor(red: 1, green: 0.38, blue: 0.3, alpha: 1)
        let banner = SKNode()
        banner.position = CGPoint(x: size.width / 2, y: size.height * 0.56)
        banner.zPosition = 31_000
        let over = NameTag(L("Boss").uppercased(), color: red, size: 16, alignment: .center)
        over.position.y = 34
        let title = NameTag(boss.name, color: Nodes.gold, size: 36, alignment: .center)
        banner.addChild(over)
        banner.addChild(title)
        // A long name shrinks to fit the screen.
        let fit = min(1, (size.width - 40) / max(1, title.calculateAccumulatedFrame().width))
        banner.setScale(0.3 * fit)
        banner.alpha = 0
        addChild(banner)
        if BattlePixels.reduceMotion {
            banner.alpha = 1
            banner.setScale(fit)
            banner.run(.sequence([.wait(forDuration: 1.82), .removeFromParent()]))
            return
        }
        BattlePixels.bannerSparks(at: banner.position, color: red, spread: 105, in: self)
        shake(strength: 8)
        banner.run(.sequence([
            .group([.fadeIn(withDuration: 0.12), .scale(to: 1.2 * fit, duration: 0.2)]),
            .scale(to: fit, duration: 0.12),
            .wait(forDuration: 1.2),
            .group([.fadeOut(withDuration: 0.3), .moveBy(x: 0, y: 24, duration: 0.3)]),
            .removeFromParent(),
        ]))
    }

    /// Fighters walk in from off-stage to their places, one after another (a boss fight's next
    /// wave comes in the same way). Returns how long until the last one is in place.
    @discardableResult
    private func march(_ group: [BattleActor]) -> TimeInterval {
        for (index, actor) in group.enumerated() {
            let isEnemy = controller.enemies.contains { $0.id == actor.fighterID }
            let offset = isPortrait
                ? CGVector(dx: isEnemy ? -60 : 60, dy: isEnemy ? 160 : -160)
                : CGVector(dx: isEnemy ? -220 : 220, dy: 0)
            actor.position = actor.home + offset
            actor.alpha = 0
            // Track `home` every frame: the layout can still change while they walk in.
            let duration = 0.5
            let walkIn = SKAction.customAction(withDuration: duration) { node, elapsed in
                guard let actor = node as? BattleActor else { return }
                let t = min(1, elapsed / duration)
                let eased = 1 - (1 - t) * (1 - t)
                actor.position = actor.home + offset * (1 - eased)
                actor.alpha = min(1, t * 2)
            }
            actor.run(.sequence([.wait(forDuration: 0.08 * Double(index)), walkIn]), withKey: "enter")
        }
        return 0.08 * Double(max(0, group.count - 1)) + 0.5
    }

    override func didChangeSize(_ oldSize: CGSize) {
        skyHolder.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layout()
    }

    // MARK: - Layout

    private var isPortrait: Bool { size.height > size.width }
    /// How far a portrait line climbs for each point it runs right (26 up for 108 across).
    private static let portraitSlope: CGFloat = 26.0 / 108.0
    /// How far apart neighbours stand in a portrait line: the same in every line on both sides, so
    /// five of yours stand as far apart as five monsters (`layout` works it out).
    private var lineSpacing: CGFloat = 108
    /// On its side, how far down each fighter in a line stands from the one before: 76, closer in a
    /// long line so all of it fits under the HUD's top row (`layout` works it out).
    private var landscapeStep: CGFloat = 76
    /// On its side, the lowest and highest a fighter's spot may be: its nameplate clear of the
    /// bottom, its head clear of the HUD's top row.
    private var landscapeFloor: CGFloat = 0
    private var landscapeCeiling: CGFloat = 0
    /// A fighter's height above its spot, and its nameplate's depth below it.
    private static let headroom: CGFloat = 56
    private static let plateDepth: CGFloat = 30
    /// Upright, how big everyone stands: a crowded field (both sides with friends and companions)
    /// shrinks everybody a little, and its rows close up to match, so the two sides keep a gap
    /// between them (`layout` works it out).
    private var fieldScale: CGFloat = 1

    /// Upright, room at the top for the HUD: below the Dynamic Island (or the clock), the message
    /// line, and in a boss fight its waves under that, with the field kept well clear of them. No
    /// party plate, time pill or boss bar there since 2026-11-25 (the user: the monsters covered
    /// each other), so the field starts 54 points higher than it did (150 and 176 before).
    private var portraitTopInset: CGFloat {
        (view?.safeAreaInsets.top ?? 0) + (controller.waveCount > 1 ? 122 : 96)
    }

    /// On its side, room under the HUD's top row for a boss fight's waves (BattleView's
    /// `WaveTracker`).
    private var waveRoom: CGFloat { controller.waveCount > 1 ? 28 : 0 }

    private func layout() {
        guard size.width > 1, size.height > 1 else { return }
        buildGround()
        // Leave room for the HUD: your faces and the message line along the top, the command wheel
        // bottom-right.
        // On its side the commands' strip along the bottom (56-point buttons, no names since 0.9.310) is
        // ~92 points up with the safe area: the party's nameplates stay above it (the designer, 2026-12-05:
        // a companion's HP bar showed behind the skills).
        let insets: (top: CGFloat, bottom: CGFloat) = isPortrait ? (portraitTopInset, 240) : (70 + waveRoom, 92)
        let area = CGRect(x: 0, y: insets.bottom, width: size.width, height: max(120, size.height - insets.top - insets.bottom))
        lineSpacing = sharedSpacing()
        // Up to eight on the field at full size; past that everyone shrinks a little more with
        // each, down to 78% for a full field of fifteen or more.
        let crowd = controller.enemiesOnField.count + controller.party.count
        fieldScale = isPortrait ? min(1, max(0.78, 1 - CGFloat(crowd - 8) * 0.03)) : 1
        if isPortrait {
            // Monsters up on the left looking down-right at your party, which stands lower on the
            // right looking back up-left; both lines sit around the middle of the screen.
            // A wide gap between the sides, so it reads as two lines facing off. The monsters' line
            // is centred across the screen however many there are, not bunched up on the left.
            // Shrunk, the monsters also stand a little higher (there's room under the HUD once they're
            // smaller), opening up the gap between the sides.
            let lift = (1 - fieldScale) * 0.3
            arrange(controller.enemiesOnField, around: CGPoint(x: area.midX, y: area.minY + area.height * (0.64 + lift)), facing: .down)
            arrange(controller.party, around: CGPoint(x: area.midX + 50, y: area.minY + area.height * 0.06), facing: .up)
        } else {
            landscapeFloor = area.minY + Self.plateDepth
            landscapeCeiling = area.maxY - Self.headroom
            // Companions stand a little above whoever they came with.
            let climb = max(0, companionOffset(facing: .left).dy)
            let longest = (lines(of: controller.enemiesOnField, facing: .right) + lines(of: controller.party, facing: .left)).map(\.count).max() ?? 1
            landscapeStep = longest > 1 ? min(76, max(36, (landscapeCeiling - landscapeFloor - climb) / CGFloat(longest - 1))) : 76
            // The sides well apart, out toward the screen's edges (0.28 and 0.6 till 0.9.300: a boss and your
            // party met in the middle with room to spare either side, the user, 2026-12-03); `landscapeSides`
            // keeps the ends clear of the Dynamic Island and the corners.
            arrange(controller.enemiesOnField, around: CGPoint(x: area.minX + area.width * 0.2, y: area.midY + 4), facing: .right)
            arrange(controller.party, around: CGPoint(x: area.minX + area.width * 0.72, y: area.midY - 24), facing: .left)
        }
        // A boss stands in a row of its own in front of its wave (`arrange`), its head kept under the
        // HUD and, upright, its feet and nameplate clear of your party's heads.
        let partyTop = controller.party.compactMap { actors[$0.id] }.map { $0.home.y + $0.height * 0.85 }.max()
        for foe in controller.enemiesOnField {
            guard let actor = actors[foe.id], actor.isBoss else { continue }
            if isPortrait, let partyTop {
                let floor = partyTop + Self.plateDepth * fieldScale
                if actor.home.y < floor { actor.nudge(by: CGVector(dx: 0, dy: floor - actor.home.y)) }
            }
            let ceiling = area.maxY - actor.height * 0.92
            if actor.home.y > ceiling { actor.nudge(by: CGVector(dx: 0, dy: ceiling - actor.home.y)) }
        }
        separateBars(in: area)
        separateCrowdedOpponents(in: area)
        showTargets(controller.validTargets, labels: targetLabels)
    }

    /// A second row can leave one fighter's body behind another or behind a level plate.
    /// Move only a fighter with a visible contact, using the nearest slot with the fewest contacts.
    private func separateCrowdedOpponents(in area: CGRect) {
        let opponents = controller.enemiesOnField.compactMap { actors[$0.id] }
        guard opponents.count > 5 else { return }
        // A staggered formation already keeps everyone apart (`arrangeStaggered`).
        if isPortrait, !opponents.contains(where: \.isBoss) { return }
        let all = opponents + controller.party.compactMap { actors[$0.id] }
        let safe = view?.safeAreaInsets ?? .zero
        let left = safe.left + 4
        let right = size.width - safe.right - 4
        let offsets = isPortrait ? Self.portraitCrowdOffsets : Self.landscapeCrowdOffsets
        // Keep each Seal Stone arrow and its odds close enough to read with the fighter below.
        let reservesOdds = !opponents.contains(where: \.isBoss)
        func oddsRoom(above body: CGRect) -> CGRect {
            CGRect(x: body.midX - 19, y: body.maxY, width: 38, height: 58)
        }
        for actor in opponents where !actor.isBoss {
            clearCrowdContact(for: actor, cleanUp: false)
        }
        // In landscape a later fighter can expose a better slot for an earlier one.
        if !isPortrait {
            for actor in opponents.reversed() where !actor.isBoss {
                clearCrowdContact(for: actor, cleanUp: true)
            }
        }
        func clearCrowdContact(for actor: BattleActor, cleanUp: Bool) {
            let art = actor.artFrame.insetBy(dx: -2, dy: -2)
            let bar = actor.barFrame.insetBy(dx: -2, dy: -2)
            let extent = actor.horizontalExtent
            let neighbors = all.filter { $0 !== actor }.map { neighbor in
                (body: neighbor.artFrame, bar: neighbor.barFrame, rune: neighbor.runeFrame)
            }
            func overlap(_ frame: CGRect, _ obstacle: CGRect) -> CGFloat {
                let intersection = frame.intersection(obstacle)
                return intersection.isNull ? 0 : intersection.width * intersection.height
            }
            func conflicts(_ art: CGRect, _ bar: CGRect) -> (contact: CGFloat, odds: CGFloat) {
                let odds = oddsRoom(above: art)
                return neighbors.reduce(into: (contact: 0, odds: 0)) { result, neighbor in
                    result.contact += overlap(art, neighbor.body) + overlap(art, neighbor.bar)
                        + overlap(bar, neighbor.body) + overlap(bar, neighbor.bar)
                    guard reservesOdds else { return }
                    let nearbyOdds = oddsRoom(above: neighbor.body)
                    result.odds += overlap(odds, neighbor.body) + overlap(odds, neighbor.bar)
                        + overlap(odds, neighbor.rune ?? .null) + overlap(art, nearbyOdds) + overlap(bar, nearbyOdds)
                }
            }
            func priority(_ score: (contact: CGFloat, odds: CGFloat)) -> (CGFloat, CGFloat) {
                cleanUp ? (score.contact, score.odds) : (score.contact * 4 + score.odds, 0)
            }
            let current = conflicts(art, bar)
            guard cleanUp ? current.contact > 0 : current.contact + current.odds > 0 else { return }
            var best = priority(current)
            var step = CGVector.zero
            for offset in cleanUp ? Self.landscapeCleanupOffsets : offsets {
                let body = art.offsetBy(dx: offset.dx, dy: offset.dy)
                let plate = bar.offsetBy(dx: offset.dx, dy: offset.dy)
                guard extent.lowerBound + offset.dx >= left, extent.upperBound + offset.dx <= right,
                      body.maxY <= area.maxY, plate.minY >= area.minY else { continue }
                let score = priority(conflicts(body, plate))
                if score < best {
                    best = score
                    step = offset
                    if best == (0, 0) { break }
                }
            }
            if step != .zero { actor.nudge(by: step) }
        }
    }

    /// Everyone's bars (the level chip, HP and MP under the feet) clear of everyone else's art and
    /// bars (the user, 2026-11-18: "make sure the bars never overlap with other characters/monsters";
    /// the row in front stood over the bars of the one behind). Whoever's bars are covered steps
    /// the least way that clears them: up, away from the one in front, or to either side; again
    /// till nothing's covered, or no step helps. A boss keeps its spot; the others step round it.
    private func separateBars(in area: CGRect) {
        let fighters = (controller.enemiesOnField + controller.party).compactMap { actors[$0.id] }
        guard fighters.count > 1 else { return }
        let left = (isPortrait ? 0 : view?.safeAreaInsets.left ?? 0) + 30
        let right = size.width - (isPortrait ? 0 : view?.safeAreaInsets.right ?? 0) - 30
        let gap: CGFloat = 2
        let edge: CGFloat = 4
        if isPortrait {
            for actor in fighters {
                let extent = actor.horizontalExtent
                if extent.lowerBound < edge {
                    actor.nudge(by: CGVector(dx: edge - extent.lowerBound, dy: 0))
                } else if extent.upperBound > size.width - edge {
                    actor.nudge(by: CGVector(dx: size.width - edge - extent.upperBound, dy: 0))
                }
            }
        }
        for _ in 0..<30 {
            var moved = false
            for actor in fighters where !actor.isBoss {
                let bar = actor.barFrame
                guard let cover = fighters.lazy.filter({ $0 !== actor })
                    .flatMap({ [$0.artFrame, $0.barFrame] })
                    .first(where: { $0.intersects(bar) }) else { continue }
                let ceiling = area.maxY - actor.height * 0.92
                let extent = actor.horizontalExtent
                let options: [CGVector] = [
                    CGVector(dx: 0, dy: cover.maxY - bar.minY + gap),
                    CGVector(dx: cover.minX - bar.maxX - gap, dy: 0),
                    CGVector(dx: cover.maxX - bar.minX + gap, dy: 0),
                ].filter { step in
                    let spot = actor.home + step
                    let fitsSides = isPortrait
                        ? extent.lowerBound + step.dx >= edge && extent.upperBound + step.dx <= size.width - edge
                        : spot.x >= left && spot.x <= right
                    return fitsSides && spot.y <= ceiling && spot.y >= area.minY
                }
                guard let step = options.min(by: { abs($0.dx) + abs($0.dy) < abs($1.dx) + abs($1.dy) }) else { continue }
                actor.nudge(by: step)
                moved = true
            }
            if !moved { break }
        }
    }

    /// Fighters stand in diagonal lines of up to five, like Fairyland Online's battle formation; a bigger
    /// group forms a second row behind the first. A boss stands in a row of its own in front of its
    /// wave, toward you (`rows(of:)`). Someone alone with their companion (you without a friend, or a
    /// lone rival) stands side by side with it in one line. With friends, companions stand right
    /// behind whoever they came with: the people make the line, and their companions a row back.
    private func arrange(_ group: [Combatant], around center: CGPoint, facing: Direction) {
        let ids = Set(group.map(\.id))
        let followers = group.filter { fighter in fighter.ownerID.map { ids.contains($0) } == true }
        guard !followers.isEmpty else {
            let bosses = group.filter { actors[$0.id]?.isBoss == true }
            if isPortrait, bosses.isEmpty {
                arrangeStaggered(group, around: center, facing: facing)
            } else if isPortrait, bosses.count == 1, group.count >= 4 {
                // A boss with a crowd (the designer, 2026-12-08: in a line of five behind the cartoon oak,
                // the minions' nameplates ran into each other on an SE): the crowd staggered across the
                // screen behind, the boss alone in front, in the middle.
                let away: CGFloat = facing == .down ? 1 : -1
                arrangeStaggered(group.filter { actors[$0.id]?.isBoss != true },
                                 around: CGPoint(x: center.x, y: center.y + away * 34 * fieldScale), facing: facing)
                place(bosses[0], at: CGPoint(x: center.x, y: center.y - away * 52 * fieldScale), facing: facing)
            } else {
                arrange(rows: rows(of: group), around: center, facing: facing)
            }
            return
        }
        let leaders = group.filter { fighter in !followers.contains { $0.id == fighter.id } }
        if leaders.count == 1 {
            // Side by side: the person first, then their companion.
            arrange(rows: [leaders + followers], around: center, facing: facing)
            return
        }
        let front = rowShift(depth: 0.5, facing: facing)
        let behind = companionOffset(facing: facing)
        let escorted = Set(leaders.indices.filter { index in followers.contains { $0.ownerID == leaders[index].id } })
        let points = linePoints(count: leaders.count, around: center + front, facing: facing, trailing: behind, escorted: escorted)
        for (fighter, point) in zip(leaders, points) {
            place(fighter, at: point, facing: facing)
        }
        for follower in followers {
            guard let index = leaders.firstIndex(where: { $0.id == follower.ownerID }) else { continue }
            place(follower, at: points[index] + behind, facing: facing)
        }
    }

    /// The most fighters a side's staggered formation lays out (`arrangeStaggered`).
    static let formationLimit = 9

    /// How many stand in each row of a staggered formation, the back row first: one row up to three,
    /// two up to six, three up to nine, neighbouring rows of different lengths where they can be so
    /// each fighter stands in a gap of the row in front.
    static func formationRows(_ count: Int) -> [Int] {
        switch count {
        case ...0: []
        case 1...3: [count]
        case 4: [2, 2]
        case 5: [3, 2]
        case 6: [3, 3]
        case 7: [2, 3, 2]
        case 8: [3, 2, 3]
        case 9: [3, 3, 3]
        default: stride(from: 0, to: count, by: 3).map { min(3, count - $0) }
        }
    }

    /// Upright, a side with no companions and no boss in a staggered formation (the user,
    /// 2026-12-03: "one sitting a bit forward and the next a bit back, so the space is used
    /// better"): rows centred across the screen, one row behind the other, each fighter in a gap of
    /// the row in front (rows as long as their neighbours shift half a gap apart), neighbours in a
    /// row a little forward and back in turn (a gentle V for one row of three). The rows behind
    /// stand a little smaller. Everyone the same distance apart, nobody on anyone else.
    private func arrangeStaggered(_ group: [Combatant], around center: CGPoint, facing: Direction) {
        let counts = Self.formationRows(group.count)
        guard !counts.isEmpty else { return }
        let widest = CGFloat(counts.max() ?? 1)
        let even = counts.count > 1 && Set(counts).count == 1
        let safe = view?.safeAreaInsets ?? .zero
        let room = size.width - safe.left - safe.right - 2 * 58
        let gap = min(132 * fieldScale, room / max(1, widest - 1 + (even ? 0.5 : 0)))
        let depth = 86 * fieldScale
        // Monsters' back row up the screen; yours down it, away from the monsters.
        let away: CGFloat = facing == .down ? 1 : -1
        var next = group.makeIterator()
        for (row, count) in counts.enumerated() {
            let fromMiddle = CGFloat(counts.count - 1) / 2 - CGFloat(row)
            let shift = even ? (row % 2 == 0 ? -gap / 4 : gap / 4) : 0
            let behind = CGFloat(counts.count - 1 - row)
            let scale = fieldScale * (1 - 0.06 * behind)
            for index in 0..<count {
                guard let fighter = next.next() else { return }
                let across = CGFloat(index) - CGFloat(count - 1) / 2
                let zig: CGFloat = count == 3 && counts.count == 1
                    ? (index == 1 ? -10 : 0)
                    : (index % 2 == 0 ? -6 : 6)
                let point = CGPoint(x: center.x + across * gap + shift,
                                    y: center.y + away * (fromMiddle * depth + zig * fieldScale))
                actors[fighter.id]?.place(at: point, facing: facing == .up && isPortrait ? .left : facing,
                                          northwest: facing == .up && isPortrait, scale: scale)
            }
        }
    }

    /// A group with no companions in rows of up to five, the first at the back; a boss in a row of
    /// its own at the front (playtesting 2026-10-30: in the middle of a wave of ten it stood among
    /// them, over the ones behind and under the ones in front).
    private func rows(of group: [Combatant]) -> [[Combatant]] {
        let bosses = group.filter { actors[$0.id]?.isBoss == true }
        let rest = group.filter { actors[$0.id]?.isBoss != true }
        var rows = stride(from: 0, to: rest.count, by: 5).map { Array(rest[$0..<min($0 + 5, rest.count)]) }
        if !bosses.isEmpty { rows.append(bosses) }
        return rows
    }

    private func arrange(rows: [[Combatant]], around center: CGPoint, facing: Direction) {
        // The first row stands at the back, away from the other side.
        var centers = rows.indices.map { index in
            center + rowShift(depth: CGFloat(index) - CGFloat(rows.count - 1) / 2, facing: facing)
        }
        // On its side, the rows move over together where one would reach under the Dynamic Island
        // (linePoints would move just that one, onto the row in front).
        if !isPortrait, let sides = landscapeSides {
            let ends = zip(rows, centers).map { row, point in
                (left: point.x - landscapeSpacing * CGFloat(row.count - 1) / 2, right: point.x + landscapeSpacing * CGFloat(row.count - 1) / 2)
            }
            let left = ends.map { $0.left }.min() ?? sides.lowerBound
            let right = ends.map { $0.right }.max() ?? sides.upperBound
            let shift = left < sides.lowerBound ? sides.lowerBound - left : right > sides.upperBound ? sides.upperBound - right : 0
            centers = centers.map { CGPoint(x: $0.x + shift, y: $0.y) }
        }
        for (row, point) in zip(rows, centers) {
            arrangeLine(row, around: point, facing: facing)
        }
    }

    /// On its side, how far apart neighbours in a line stand: 56, a little more in a long line
    /// closed up to fit (`landscapeStep`).
    private var landscapeSpacing: CGFloat { 56 + (76 - landscapeStep) / 2 }

    /// On its side, how far left and right a fighter may stand: its nameplate clear of the Dynamic
    /// Island and the rounded corners, whichever side they're on.
    private var landscapeSides: ClosedRange<CGFloat>? {
        let left = (view?.safeAreaInsets.left ?? 0) + 44
        let right = size.width - (view?.safeAreaInsets.right ?? 0) - 44
        return left < right ? left...right : nil
    }

    /// From a fighter to the companion standing behind them, one row back.
    private func companionOffset(facing: Direction) -> CGVector {
        let front = rowShift(depth: 0.5, facing: facing)
        let back = rowShift(depth: -0.5, facing: facing)
        return CGVector(dx: back.dx - front.dx, dy: back.dy - front.dy)
    }

    /// The lines a side stands in, as `arrange` lays them out: its people in one (their companions
    /// a row back), someone alone side by side with their companion, or, with no companions, rows of
    /// up to five; and how far a companion behind the first or last one sticks out past the end.
    private func lines(of group: [Combatant], facing: Direction) -> [(count: Int, overhang: CGFloat)] {
        let ids = Set(group.map(\.id))
        let followers = group.filter { fighter in fighter.ownerID.map { ids.contains($0) } == true }
        guard !followers.isEmpty else {
            let bosses = group.filter { actors[$0.id]?.isBoss == true }.count
            if isPortrait, bosses == 0 {
                return Self.formationRows(group.count).map { (count: $0, overhang: 0) }
            }
            if isPortrait, bosses == 1, group.count >= 4 {
                return (Self.formationRows(group.count - 1) + [1]).map { (count: $0, overhang: 0) }
            }
            return rows(of: group).map { (count: $0.count, overhang: 0) }
        }
        let leaders = group.filter { fighter in !followers.contains { $0.id == fighter.id } }
        if leaders.count == 1 { return [(count: group.count, overhang: 0)] }
        let behind = companionOffset(facing: facing)
        let end = behind.dx < 0 ? leaders.first : leaders.last
        let escorted = end.map { leader in followers.contains { $0.ownerID == leader.id } } ?? false
        return [(count: leaders.count, overhang: escorted ? abs(behind.dx) : 0)]
    }

    /// One spacing for every portrait line in the fight, both sides: the widest (up to 108) that
    /// still fits the most crowded line on screen, with any companion at its end.
    private func sharedSpacing() -> CGFloat {
        let all = lines(of: controller.enemiesOnField, facing: .down) + lines(of: controller.party, facing: .up)
        return all.filter { $0.count > 1 }
            .map { (size.width - 100 - $0.overhang) / CGFloat($0.count - 1) }
            .reduce(108, min)
    }

    /// Where a row stands from the middle of the formation, `depth` rows toward the other side
    /// (negative: back, away from it): up-left for monsters, down-right for you.
    private func rowShift(depth: CGFloat, facing: Direction) -> CGVector {
        let toward: CGFloat = facing == .right || facing == .down ? 1 : -1
        return isPortrait
            ? CGVector(dx: depth * 36 * fieldScale * (facing == .down ? 1 : -1), dy: depth * 74 * fieldScale * (facing == .down ? -1 : 1))
            : CGVector(dx: depth * 70 * toward, dy: -depth * 20)
    }

    /// Formation and visible poses agree in portrait. Older party sheets use their left view
    /// when they have no up-left artwork. Landscape retains its two side views.
    private func place(_ fighter: Combatant, at point: CGPoint, facing: Direction) {
        let northwest = isPortrait && fighter.side == .party
        actors[fighter.id]?.place(at: point, facing: northwest ? .left : facing,
                                  northwest: northwest, scale: fieldScale)
    }

    private func arrangeLine(_ group: [Combatant], around center: CGPoint, facing: Direction) {
        for (fighter, point) in zip(group, linePoints(count: group.count, around: center, facing: facing)) {
            place(fighter, at: point, facing: facing)
        }
    }

    /// Spots for a line of `count` fighters around `center`, evenly spaced. `trailing`: from each one
    /// to the companion standing behind them; `escorted`: which of them have one, kept on screen too.
    private func linePoints(count: Int, around center: CGPoint, facing: Direction, trailing: CGVector = .zero,
                            escorted: Set<Int> = []) -> [CGPoint] {
        // Only a companion behind the first or last one sticks out past the end of the line, so
        // room is kept for it only then: a line without spreads across the screen, centred.
        let extraLeft = trailing.dx < 0 && escorted.contains(0) ? -trailing.dx : 0
        let extraRight = trailing.dx > 0 && escorted.contains(count - 1) ? trailing.dx : 0
        // Every line in the fight is spaced alike, closed up enough for the longest to fit; in
        // portrait a line then slides over so everyone stays on screen.
        // On its side, a line closed up to fit spreads out a little sideways instead.
        let spacing = isPortrait ? lineSpacing : landscapeSpacing
        var center = center
        if isPortrait, count > 1 {
            let half = spacing * CGFloat(count - 1) / 2
            center.x = min(max(center.x, 50 + half + extraLeft), size.width - 50 - half - extraRight)
        }
        if !isPortrait, count > 1 {
            // The whole line, companions behind included, between the bottom and the HUD's top row,
            // and its ends clear of the Dynamic Island's side (spread out, a long line reached under it).
            let half = landscapeStep * CGFloat(count - 1) / 2
            let climb = escorted.isEmpty ? 0 : max(0, trailing.dy)
            center.y = min(max(center.y, landscapeFloor + half), landscapeCeiling - climb - half)
            if let sides = landscapeSides {
                let across = spacing * CGFloat(count - 1) / 2
                let left = sides.lowerBound + across + extraLeft, right = sides.upperBound - across - extraRight
                if left <= right { center.x = min(max(center.x, left), right) }
            }
        }
        // Each fighter stands a step up from the last, at the same angle on both sides however
        // many stand in a line (a fixed step tilted a packed line of five more than a line of two).
        let rise = isPortrait ? spacing * Self.portraitSlope : -landscapeStep
        // Only your party needs lifting clear of the command wheel; monsters stay where they are
        // so a long line (and a second row behind it) doesn't climb off the top.
        if isPortrait, count > 1, facing == .up {
            // Its lowest fighter stands where one alone would.
            center.y += rise * CGFloat(count - 1) / 2
        }
        return (0..<count).map { index in
            let offset = CGFloat(index) - CGFloat(count - 1) / 2
            return CGPoint(x: center.x + offset * spacing, y: center.y + offset * rise)
        }
    }

    private func buildGround() {
        ground?.removeFromParent()
        let node = SKNode()
        node.zPosition = -10_000
        if let backdrop {
            // The map you were standing on, softly blurred so the fighters stand out.
            let sprite = SKSpriteNode(texture: backdrop)
            let scale = max(size.width / backdrop.size().width, size.height / backdrop.size().height)
            sprite.size = backdrop.size() * scale
            sprite.position = CGPoint(x: size.width / 2, y: size.height / 2)
            node.addChild(sprite)
        } else {
            let texture = art.tileTexture("tile_grass")
            let tile: CGFloat = 32
            for col in 0...Int(size.width / tile) {
                for row in 0...Int(size.height / tile) {
                    let sprite = SKSpriteNode(texture: texture, size: CGSize(width: tile, height: tile))
                    sprite.anchorPoint = .zero
                    sprite.position = CGPoint(x: CGFloat(col) * tile, y: CGFloat(row) * tile)
                    node.addChild(sprite)
                }
            }
        }
        let shade = SKSpriteNode(color: UIColor(red: 0.05, green: 0.08, blue: 0.2, alpha: backdrop == nil ? 0.3 : 0.38), size: size)
        shade.anchorPoint = .zero
        shade.zPosition = 2
        node.addChild(shade)
        stage.addChild(node)
        ground = node
    }

    /// One Core Image context for every blur: making one is slow and holds on to memory, and a
    /// battle starts while the map it left is still loaded.
    private static let blurContext = CIContext(options: [.cacheIntermediates: false])

    /// Gaussian-blurs a texture once, clamping the edges so the borders don't fade out. At half size,
    /// a quarter of the pixels to blur and keep: it comes out soft anyway. (The story's pictures blur
    /// their fights' backdrops with it too, StoryScene.)
    static func blur(_ texture: SKTexture, radius: Double) -> SKTexture? {
        let half = 0.5
        let source = CIImage(cgImage: texture.cgImage()).transformed(by: CGAffineTransform(scaleX: half, y: half))
        let extent = source.extent.integral
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(source.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(radius * half, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: extent),
              let image = blurContext.createCGImage(output, from: extent)
        else { return nil }
        let blurred = SKTexture(cgImage: image)
        blurred.filteringMode = .linear
        return blurred
    }

    // MARK: - Targeting

    private static let targetBob: CGFloat = 5
    private static let targetMarkerOffsets = markerOffsets(horizontal: 48, down: 32, up: 48)

    private static func markerOffsets(horizontal: Int, down: Int, up: Int, step: Int = 8) -> [CGVector] {
        stride(from: -horizontal, through: horizontal, by: step).flatMap { x in
            stride(from: -down, through: up, by: step).map { y in
                CGVector(dx: CGFloat(x), dy: CGFloat(y))
            }
        }.sorted {
            let first = $0.dx * $0.dx + $0.dy * $0.dy
            let second = $1.dx * $1.dx + $1.dy * $1.dy
            if first != second { return first < second }
            if $0.dy != $1.dy { return $0.dy > $1.dy }
            return $0.dx < $1.dx
        }
    }

    /// Keep the full arrow travel and any odds label clear while staying near the same fighter.
    static func targetMarkerPosition(near preferred: CGPoint, envelope: CGRect, inside field: CGRect,
                                     plates: [CGRect], bodies: [CGRect]) -> CGPoint {
        targetMarkerPosition(near: preferred, footprints: [envelope], inside: field, plates: plates, bodies: bodies)
    }

    static func targetMarkerPosition(near preferred: CGPoint, footprints: [CGRect], inside field: CGRect,
                                     plates: [CGRect], bodies: [CGRect]) -> CGPoint {
        let offsets = footprints.count > 1 ? captureMarkerOffsets : targetMarkerOffsets
        let points = offsets.map { preferred + $0 }
        func available(_ point: CGPoint, avoiding obstacles: [CGRect]) -> Bool {
            footprints.allSatisfy { footprint in
                let frame = footprint.offsetBy(dx: point.x, dy: point.y)
                return field.contains(frame) && !obstacles.contains { $0.intersects(frame) }
            }
        }
        let allObstacles = plates + bodies
        if let clear = points.first(where: { available($0, avoiding: allObstacles) }) {
            return clear
        }
        return points.first(where: { available($0, avoiding: plates) }) ?? preferred
    }

    /// A Seal Stone has a second line of text, so give it room to pass a neighboring plate.
    private static let captureMarkerOffsets = markerOffsets(horizontal: 72, down: 56, up: 64, step: 4)
    private static let portraitCrowdOffsets = markerOffsets(horizontal: 64, down: 120, up: 64, step: 4)
    private static let landscapeCrowdOffsets = markerOffsets(horizontal: 72, down: 48, up: 48, step: 4)
    private static let landscapeCleanupOffsets = markerOffsets(horizontal: 40, down: 64, up: 32, step: 2)

    /// `labels`: a word over some of them, above the arrow (a Seal Stone's odds on each monster).
    func showTargets(_ ids: [Int], labels: [Int: String] = [:]) {
        targetLabels = labels
        markers.forEach { $0.removeFromParent() }
        markers = []
        for id in ghosts where !ids.contains(id) { actors[id]?.alpha = 0 }
        ghosts = ghosts.filter { ids.contains($0) }
        let standing = controller.combatants.filter { $0.isAlive || ids.contains($0.id) }.compactMap { actors[$0.id] }
        var plates = standing.flatMap { actor in
            [actor.barFrame, actor.statusFrame].compactMap { $0?.insetBy(dx: -2, dy: -2) }
        }
        let bodies = standing.flatMap { actor in
            [actor.artFrame, actor.runeFrame].compactMap { $0?.insetBy(dx: -2, dy: -2) }
        }
        let safe = view?.safeAreaInsets ?? .zero
        let field = CGRect(x: safe.left + 4, y: safe.bottom + 4,
                           width: size.width - safe.left - safe.right - 8,
                           height: size.height - safe.top - safe.bottom - 52 - waveRoom)
        let bob = BattlePixels.reduceMotion ? 0 : Self.targetBob
        #if DEBUG
        var captureMarkers: [[String: Any]] = []
        #endif
        for id in ids {
            guard let actor = actors[id] else { continue }
            // A fainted friend (for Revive) has faded away: show it as a ghost to tap.
            if controller.combatants.first(where: { $0.id == id })?.isFallen == true {
                actor.alpha = 0.45
                ghosts.insert(id)
            }
            let arrow = SKLabelNode()
            arrow.attributedText = Nodes.outlined("▼", size: 20, color: UIColor(red: 1, green: 0.55, blue: 0.15, alpha: 1))
            let preferred = CGPoint(x: actor.home.x, y: actor.home.y + actor.nameHeight * actor.fieldScale + 8)
            let odds = labels[id].map { text in
                let node = SKLabelNode()
                node.attributedText = Nodes.outlined(text, size: 14, color: UIColor(red: 0.62, green: 1, blue: 0.9, alpha: 1))
                return node
            }
            var footprints = [arrow.frame.union(arrow.frame.offsetBy(dx: 0, dy: bob)).insetBy(dx: -2, dy: -2)]
            if let odds { footprints.append(odds.frame.offsetBy(dx: 0, dy: 22).insetBy(dx: -2, dy: -2)) }
            arrow.position = Self.targetMarkerPosition(near: preferred, footprints: footprints, inside: field,
                                                       plates: plates, bodies: bodies)
            let placed = footprints.map { $0.offsetBy(dx: arrow.position.x, dy: arrow.position.y) }
            plates += placed
            #if DEBUG
            if DebugLaunch.checksCaptureCrowd, let value = labels[id] {
                captureMarkers.append(["id": id, "odds": value, "footprints": placed.map(Self.captureRect)])
            }
            #endif
            arrow.zPosition = 20_000
            if bob > 0 {
                arrow.run(.repeatForever(.sequence([.moveBy(x: 0, y: bob, duration: 0.3), .moveBy(x: 0, y: -bob, duration: 0.3)])))
            }
            stage.addChild(arrow)
            markers.append(arrow)
            if let odds {
                odds.position = CGPoint(x: arrow.position.x, y: arrow.position.y + 22)
                odds.zPosition = 20_000
                stage.addChild(odds)
                markers.append(odds)
            }
            actor.setHighlighted(true)
        }
        for (id, actor) in actors where !ids.contains(id) {
            actor.setHighlighted(false)
        }
        #if DEBUG
        if DebugLaunch.checksCaptureCrowd, let view, !captureMarkers.isEmpty {
            let fighters: [[String: Any]] = standing.map { actor in
                let center = convertPoint(toView: actor.home + CGVector(dx: 0, dy: actor.height * 0.45))
                return [
                    "id": actor.fighterID, "name": controller.name(actor.fighterID),
                    "hit": [center.x / view.bounds.width, center.y / view.bounds.height],
                    "body": Self.captureRect(actor.artFrame), "plate": Self.captureRect(actor.barFrame),
                    "rune": actor.runeFrame.map(Self.captureRect) ?? [],
                    "status": actor.statusFrame.map(Self.captureRect) ?? [],
                ]
            }
            DebugLaunch.writeCaptureCheck("geometry", ["fighters": fighters, "markers": captureMarkers,
                                                       "size": [size.width, size.height], "bob": bob])
        }
        #endif
    }

    /// The fighter under your finger: its name shows while you hold it, and letting go over a target
    /// picks it, so you can slide over a crowd reading names before you choose.
    private var aimed: BattleActor?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        aim(at: touches.first?.location(in: self))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        aim(at: touches.first?.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let picked = aimed
        aim(at: nil)
        if let picked, controller.validTargets.contains(picked.fighterID) {
            #if DEBUG
            DebugLaunch.writeCaptureCheck("release", ["id": picked.fighterID, "name": controller.name(picked.fighterID)])
            #endif
            controller.select(picked.fighterID)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        aim(at: nil)
    }

    /// The fighter nearest `point`, within reach: a target when there are any there (fainted friends
    /// too: they're who Revive is for), else anyone standing, to read their name.
    private func aim(at point: CGPoint?) {
        var nearest: BattleActor?
        if let point {
            let near = actors.values.filter { $0.center.distance(to: point) < 80 }
            let targets = near.filter { controller.validTargets.contains($0.fighterID) }
            let pool = targets.isEmpty ? near.filter { $0.alpha > 0.5 } : targets
            nearest = pool.min { $0.center.distance(to: point) < $1.center.distance(to: point) }
        }
        guard nearest !== aimed else { return }
        aimed?.showName(false)
        aimed = nearest
        nearest?.showName(true)
    }

    // MARK: - Playback

    func play(_ events: [BattleEvent]) async {
        var index = 0
        while index < events.count {
            // Everyone one blow knocks out (a sweep, a spell and its splash) falls at once.
            var fallen: [Int] = []
            while index < events.count, case .defeated(let id) = events[index] {
                fallen.append(id)
                index += 1
            }
            if !fallen.isEmpty {
                await defeat(fallen)
                refreshBars()
                continue
            }
            // Likewise everyone one spell raises or lowers shows it at once (a ward over the party).
            var changed = 0
            while index < events.count, case .statsChanged(let id, let changes, _) = events[index] {
                controller.apply(events[index])
                if let actor = actors[id] { SkillEffects.statChanges(changes, on: actor, in: stage) }
                changed += 1
                index += 1
            }
            if changed > 0 {
                await pause(0.75)
                refreshBars()
                continue
            }
            // Everyone one spell poisons, curses or freezes takes it at once, a curse's drops with
            // it, not a beat each (playtesting 2026-11-01: "If a group of monsters get poisoned, the
            // animation shouldn't show one by one but for all of them at the same time").
            var afflictions: [BattleEvent] = []
            while index < events.count {
                if case .afflicted = events[index] {
                    afflictions.append(events[index])
                } else if !afflictions.isEmpty, case .statsChanged = events[index] {
                    afflictions.append(events[index])
                } else {
                    break
                }
                index += 1
            }
            if !afflictions.isEmpty {
                controller.applyAfflictions(afflictions)
                var lowered = false
                for event in afflictions {
                    switch event {
                    case .afflicted(let id, let effect, _):
                        if let actor = actors[id] { SkillEffects.afflicted(actor, effect: effect, in: stage) }
                    case .statsChanged(let id, let changes, _):
                        if let actor = actors[id] { SkillEffects.statChanges(changes, on: actor, in: stage) }
                        lowered = true
                    default:
                        break
                    }
                }
                await pause(lowered ? 0.75 : 0.55)
                refreshBars()
                continue
            }
            // Everyone the ice holds shivers at once, and poison bites the whole field at once, with
            // whoever it finishes off falling together after.
            var frozen: [Int] = []
            while index < events.count, case .frozen(let id) = events[index] {
                controller.apply(events[index])
                if let actor = actors[id] { SkillEffects.frozenShiver(on: actor, in: stage) }
                frozen.append(id)
                index += 1
            }
            if !frozen.isEmpty {
                await pause(0.6)
                refreshBars()
                continue
            }
            var bitten = 0
            var poisoned: [Int] = []
            while index < events.count {
                if case .ailmentDamage(let id, _, let amount) = events[index] {
                    controller.apply(events[index])
                    if let actor = actors[id] { poisonBite(on: actor, amount: amount) }
                    bitten += 1
                } else if bitten > 0, case .defeated(let id) = events[index] {
                    poisoned.append(id)
                } else {
                    break
                }
                index += 1
            }
            if bitten > 0 {
                await pause(0.55)
                refreshBars()
                if !poisoned.isEmpty {
                    await defeat(poisoned)
                    refreshBars()
                }
                continue
            } else {
                await animate(events[index])
                index += 1
            }
            refreshBars()
        }
    }

    /// Poison's bite on one fighter: it shudders, and the HP it loses floats up.
    private func poisonBite(on actor: BattleActor, amount: Int) {
        SkillEffects.poisonBite(on: actor, in: stage)
        Effects.hitNumber("-\(amount)", style: .poison, at: actor.top, in: stage)
        // Named, so it's clear the HP went to the poison and not to a blow.
        Effects.floatingText(L("Poison"), color: SkillEffects.color(of: .poison), at: actor.top + CGVector(dx: 0, dy: 24), in: stage, size: 12)
    }

    /// Fighters knocked out together fall together: a puff of black smoke each and one fade, so a
    /// sweep that wins the fight doesn't wait on every monster in turn.
    private func defeat(_ ids: [Int]) async {
        controller.applyDefeats(ids)
        let fallen = ids.compactMap { actors[$0] }
        for actor in fallen {
            BattlePixels.puff(at: actor.center, in: stage)
            if actor.hasClip(.defeat) {
                // Its keyed defeat has laid it down: the shadow and bars fade with it, no rise.
                actor.run(.fadeOut(withDuration: 0.4), withKey: "defeat")
                continue
            }
            actor.run(.group([.fadeOut(withDuration: 0.4), .moveBy(x: 0, y: 14, duration: 0.4),
                              BattleActor.groundContact(from: 0, to: -14, duration: 0.4)]), withKey: "defeat")
        }
        await pause(fallen.isEmpty ? 0.2 : 0.6)
    }

    private func animate(_ event: BattleEvent) async {
        switch event {
        case .attack(let actorID, let hit):
            await attack(by: actorID, hit: hit) { self.controller.apply(event) }
            await pause(0.3)

        case .skill(let actorID, let skill, let level, let hits):
            controller.apply(event)
            await castSkill(skill, level: level, from: actorID, hits: hits)
            await pause(0.35)

        case .item(_, _, let target, let hp, let mp):
            controller.apply(event)
            if let actor = actors[target] {
                BattlePixels.impact(hp > 0 ? "first_aid" : "recovery", at: actor.center, scale: spellScale(actor), in: stage)
                Effects.hitNumber(hp > 0 ? "+\(hp)" : L("+{amount} MP", ["amount": mp]), style: .heal, at: actor.top, in: stage)
            }
            await pause(0.5)

        case .defend(let actorID):
            controller.apply(event)
            if let actor = actors[actorID] {
                BattlePixels.impact("protection", at: actor.center, scale: spellScale(actor), in: stage)
                Effects.floatingText(L("Guard!"), color: UIColor(red: 0.6, green: 0.85, blue: 1, alpha: 1), at: actor.top, in: stage, size: 14)
            }
            await pause(0.45)

        case .capture(let actorID, let targetID, let success, let wobbles, let stoneID):
            #if DEBUG
            if controller.hero?.id == actorID {
                DebugLaunch.writeCaptureCheck("impact", ["id": targetID, "name": controller.name(targetID),
                                                        "stone": stoneID ?? "", "caught": success])
            }
            #endif
            let stone = stoneID.flatMap(controller.session.content.item)
            controller.announce(L("{name} throws a {stone}!", ["name": controller.name(actorID), "stone": stone?.name ?? L("Seal Stone")]))
            await captureAnimation(from: actorID, to: targetID, success: success, wobbles: wobbles, art: stone?.art)
            controller.apply(event)
            await pause(0.6)

        case .fled(let id):
            controller.apply(event)
            if let actor = actors[id] {
                // A panicked hop or two, then off it goes in a puff of dust.
                let away: CGFloat = actor.position.x > size.width / 2 ? 1 : -1
                let hop = SKAction.sequence([
                    .group([.moveBy(x: away * 14, y: 16, duration: 0.12), BattleActor.groundContact(from: 0, to: -16, duration: 0.12)]),
                    .group([.moveBy(x: away * 14, y: -16, duration: 0.12), BattleActor.groundContact(from: -16, to: 0, duration: 0.12)]),
                ])
                await actor.run(.repeat(hop, count: 2))
                BattlePixels.puff(at: actor.center, in: stage)
                await actor.run(.group([.moveBy(x: away * size.width * 0.6, y: 0, duration: 0.35), .fadeOut(withDuration: 0.35)]))
            }
            await pause(0.3)

        case .escape(_, let success):
            controller.apply(event)
            if success {
                let dx: CGFloat = isPortrait ? 0 : size.width
                let dy: CGFloat = isPortrait ? -size.height : 0
                for actor in actors.values where controller.party.contains(where: { $0.id == actor.fighterID }) {
                    actor.run(.moveBy(x: dx, y: dy, duration: 0.5), withKey: "escape")
                }
            }
            await pause(0.6)

        case .defeated(let id):
            await defeat([id])

        case .message:
            controller.apply(event)
            await pause(0.8)

        case .afflicted(let targetID, let effect, _):
            controller.apply(event)
            if let actor = actors[targetID] { SkillEffects.afflicted(actor, effect: effect, in: stage) }
            await pause(0.55)

        case .frozen(let targetID):
            controller.apply(event)
            if let actor = actors[targetID] { SkillEffects.frozenShiver(on: actor, in: stage) }
            await pause(0.6)
            refreshBars()

        case .ailmentDamage(let targetID, _, let amount):
            controller.apply(event)
            if let actor = actors[targetID] { poisonBite(on: actor, amount: amount) }
            await pause(0.55)

        case .statsChanged(let targetID, let changes, _):
            controller.apply(event)
            if let actor = actors[targetID] { SkillEffects.statChanges(changes, on: actor, in: stage) }
            await pause(0.75)

        case .wave(_, _, let arrivals):
            controller.apply(event)
            // The beaten wave has left the field; the next marches in to take its place.
            for foe in controller.enemies where foe.wave < controller.wave {
                actors.removeValue(forKey: foe.id)?.removeFromParent()
            }
            var arriving: [BattleActor] = []
            for fighter in arrivals {
                let actor = BattleActor(fighter: fighter, art: art, showsPartyRings: false)
                actors[fighter.id] = actor
                stage.addChild(actor)
                arriving.append(actor)
            }
            layout()
            march(arriving)
            if arriving.contains(where: \.isBoss) { announceBoss() }
            await pause(0.9 + 0.08 * Double(arriving.count))
        }
    }

    /// A plain attack in the fighter's own style. Fighters close in with a double slash; mages stay
    /// back and loose a bolt of magic from their staff; beast tamers pounce with claw marks; novices
    /// and monsters dash in with a single slash. Elves dart in quicker and leave a green shimmer,
    /// dwarves hit hard enough to shake the ground.
    private func attack(by actorID: Int, hit: Hit, apply: @escaping () -> Void) async {
        let fighter = controller.combatants.first { $0.id == actorID }
        let target = actors[hit.target]
        let landed: () -> Void = {
            apply()
            if fighter?.raceID == "dwarf" { self.shake(strength: 4) }
            if let target {
                BattlePixels.accent(raceID: fighter?.raceID, on: target, in: self.stage)
                BattlePixels.basicHit(classID: fighter?.classID, at: self.actors[actorID]?.contactPoint ?? target.center,
                                      critical: hit.critical, splash: hit.splash, in: self.stage)
            }
            self.impact(hit, heal: false, from: actorID)
        }
        if let shooter = actors[actorID], shooter.hasBow, let target {
            await fireArrow(from: shooter, to: target)
            apply()
            Archery.contact(at: target.center, critical: hit.critical, in: stage)
            impact(hit, heal: false, from: actorID)
            return
        }
        if fighter?.classID == "mage" {
            let caster = actors[actorID]
            if let caster {
                PixelSpell.play(BattlePixels.basicBolt.cast, at: caster.position, scale: 1, glow: BattlePixels.violet, in: stage)
                if !BattlePixels.reduceMotion { caster.thrust(reach: 0.15, hold: 0.3) }
            }
            await pause(0.15)
            if let caster, let target {
                await pause(BattlePixels.basicBolt.fly(from: caster.center, to: target.center, scale: 1.6,
                                                         duration: 0.3, glow: BattlePixels.violet, in: stage))
            }
            landed()
        } else {
            await lunge(actorID, toward: hit.target, speed: fighter?.raceID == "elf" ? 0.7 : 1, atContact: landed)
        }
    }

    private func fireArrow(from shooter: BattleActor, to target: BattleActor) async {
        let aim = target.center
        let bow = shooter.prepareBow(toward: aim)
        await pause(BattleActor.bowDrawTime)
        let origin = bow.map { stage.convert(CGPoint.zero, from: $0) } ?? shooter.center
        let duration = Archery.travelTime(from: origin, to: aim)
        if let bow {
            let pixel = bow.size.width / 32
            let tip = CGPoint(x: Archery.heldTip.x * pixel, y: Archery.heldTip.y * pixel)
            let shot = Archery.Shot(from: stage.convert(tip, from: bow), to: aim, way: bow.xScale,
                                    pitch: pixel * shooter.fieldScale)
            shooter.releaseBow()
            Archery.fly(shot, duration: duration, pitch: pixel * shooter.fieldScale, in: stage)
        }
        await pause(duration)
    }

    /// Picks the effect for a skill; bigger and flashier at higher skill levels, and a full show
    /// (dimmed field, magic circles, an elemental finale) once the skill is mastered, grander again at
    /// every milestone past it (`GameSession.skillRank`; none since skills stop at mastery, 0.9.305).
    private func castSkill(_ skill: SkillDef, level skillLevel: Int, from actorID: Int, hits: [Hit]) async {
        // Each fighter it reaches, once (several blows can land on the same one: Double Combo).
        var reached: Set<Int> = []
        let targets = hits.compactMap { hit in reached.insert(hit.target).inserted ? actors[hit.target] : nil }
        let heal = skill.kind == .heal || skill.kind == .revive
        let blessBlue = UIColor(red: 0.6, green: 0.85, blue: 1, alpha: 1)
        // Every skill has a look of its own (`animation` in content/skills.json; the checker keeps
        // them apart), and its colour where it has one (frost's ice, a rage's red), else its element's.
        let style = skill.animation ?? (heal ? "heal" : skill.kind == .magic ? "fire" : "slash")
        let color = SkillEffects.styleColor(style) ?? skill.element?.color
            ?? (heal ? SkillEffects.healGreen : skill.kind == .buff ? blessBlue : .white)
        // People gather themselves in their own way (class and race).
        let fighter = controller.combatants.first { $0.id == actorID }
        if let caster = actors[actorID], fighter?.classID != nil || fighter?.raceID != nil {
            BattlePixels.flourish(on: caster, classID: fighter?.classID, raceID: fighter?.raceID, color: color, in: stage)
        }
        // A named cast takes priority over damage type. Bounce uses the attack strip.
        if let caster = actors[actorID] {
            if caster.usesCast(skill) {
                caster.castFrames()
            } else if caster.hasClip(.attack) {
                _ = caster.attackFrames(windUp: 0.09, strike: 0.07)
            }
        }
        // A mastered skill gets a gold banner, a dimmed field and a pixel rune and pillar
        // at the caster. The finale plays after the skill lands.
        // Your hero's and bosses' only: monsters, companions and friends master their skills by
        // level 8, and a show on every one of their turns would drag every battle out.
        let isBoss = fighter?.speciesID.flatMap { Content.shared.monster($0)?.boss } == true
        let mastered = skillLevel >= GameSession.maxSkillLevel && (fighter?.isHero == true || isBoss)
        // Each milestone past mastery opens the show wider: bigger circles and more light, the
        // ground shaking from Epic, the finale twice from Mythic, in every colour at Legendary.
        let rank = mastered ? GameSession.skillRank(skillLevel) : 0
        let rankTitle = rank >= 2 ? GameSession.skillRankName(rank) : nil
        let notice = controller.showCast(skill, caster: fighter?.name, rank: rankTitle)
        defer {
            // Keep the art readable after a short cast. The HUD lifetime never delays the round.
            Task { [weak controller = self.controller] in
                try? await Task.sleep(for: .milliseconds(550))
                controller?.dismissCast(notice)
            }
        }
        var dimmer: SKNode?
        if mastered {
            SoundEffects.shared.play(.ultimate)
            dimmer = BattlePixels.masteryStart(caster: actors[actorID], color: color, field: size, rank: rank, in: stage)
            if rank >= 3 { shake(strength: 6 + 3 * CGFloat(rank - 3)) }
            await pause(0.75 + 0.1 * Double(rank - 1))
        }
        defer {
            if let dimmer { BattlePixels.masteryEnd(dimmer, color: color, field: size, rank: rank, in: stage) }
        }
        // The effects grow in five tiers, a step grander each skill level, to mastery (every two
        // levels when there were ten).
        let level = min(5, max(1, skillLevel))
        // From the third tier, your hero's and bosses' skills gather themselves with a swell of sound,
        // louder each tier (everyone else's would swell on every turn).
        if level >= 3, fighter?.isHero == true || isBoss {
            SoundEffects.shared.play(.surge, volume: 0.4 + 0.2 * Float(level - 2))
        }
        // Every shipped skill has a native strip. Old or incomplete content still gets a small
        // readable pixel effect while retaining the same contact/impact clocks.
        let fallbackID = heal ? "recovery" : skill.kind == .buff ? "protection" : skill.kind == .curse ? "curse" : "power_strike"
        let pixel = PixelSpell.of(skill.id, level: skillLevel) ?? PixelSpell.of(fallbackID)
            ?? PixelSpell(cast: BattlePixels.spark, fly: nil, flyUp: nil, impact: BattlePixels.spark)
        if skill.kind == .revive {
            await castRevive(pixel, level: level, from: actorID, targets: targets, hits: hits, color: color)
        } else if let reference = ReferenceSpells.spell(skill.id) {
            await castReference(reference, from: actorID, targets: targets, hits: hits, heal: heal)
        } else if CartoonFX.enabled, let family = CartoonFX.family(CartoonFX.familyName(for: skill)) {
            await castCartoon(family, skill: skill, style: style, from: actorID, targets: targets, hits: hits, heal: heal,
                              lands: skill.kind.isAttack || heal)
        } else {
            await castPixel(pixel, style: style, color: color, from: actorID, targets: targets, hits: hits, heal: heal,
                            lands: skill.kind.isAttack || heal)
        }
        if mastered {
            if skill.kind != .revive { await pause(0.2) }
            BattlePixels.masteryFinale(on: targets, style: skill.kind.isAttack ? SkillEffects.finale(for: style) : "holy",
                                       color: color, field: size, rank: rank, in: stage)
            await pause(skill.kind == .revive ? (rank >= 4 ? 1.1 : 0.7) : (rank >= 4 ? 0.75 : 0.35))
        }
    }

    private func castRevive(_ pixel: PixelSpell, level: Int, from actorID: Int, targets: [BattleActor],
                            hits: [Hit], color: UIColor) async {
        if let caster = actors[actorID] {
            PixelSpell.play(pixel.cast, at: caster.castPoint, scale: spellScale(caster), glow: color, in: stage)
            if level >= 2 { await pause(0.25 + 0.06 * Double(level)) }
        }
        if targets.count > 1 {
            let rune = BattlePixels.art("rune", 64, 32, 4)
            for target in targets {
                BattlePixels.play(rune, at: target.home, scale: 1.3, tint: color, in: stage)
            }
            await pause(0.18)
        }
        for target in targets {
            let move = BattlePixels.reduceMotion ? SKAction.move(to: target.home, duration: 0)
                : .move(to: target.home, duration: 0.5)
            let restoreContact = BattleActor.groundContact(from: -14, to: 0, duration: 0.5)
            if BattlePixels.reduceMotion { target.resetGroundContact() }
            target.run(.group([.fadeIn(withDuration: 0.5), move] + (BattlePixels.reduceMotion ? [] : [restoreContact])), withKey: "revive")
            let scale = spellScale(target)
            PixelSpell.play(pixel.impact, at: target.home + CGVector(dx: 0, dy: 20 * scale),
                            scale: scale, glow: color, in: stage)
        }
        await pause(0.4)
        impactAll(hits, heal: true)
    }

    /// The styles that meet the target in a dash or a leap play their impact on physical contact.
    private static let dashing: Set<String> = ["slash", "bite", "shadow_bite", "venom_bite", "smash", "charge", "impact",
                                                "rush", "combo", "beast_impact"]

    private func spellScale(_ actor: BattleActor) -> CGFloat { BattlePixels.actorScale(actor) }

    private func castPixel(_ pixel: PixelSpell, style: String, color: UIColor, from actorID: Int, targets: [BattleActor], hits: [Hit],
                           heal: Bool, lands: Bool) async {
        let caster = actors[actorID]
        if style == "slash", let caster, caster.hasBow, let target = targets.first {
            await fireArrow(from: caster, to: target)
            for foe in targets { PixelSpell.play(pixel.impact, at: foe.center, scale: spellScale(foe), glow: color, in: stage) }
            if lands { impactAll(hits, heal: heal) }
            await pause(PixelSpell.frameTime * Double(max(0, pixel.impact.count - 3)))
            return
        }
        if Self.dashing.contains(style) || style == "bounce" {
            let target = hits.first?.target ?? actorID
            func contact() {
                for foe in targets { PixelSpell.play(pixel.impact, at: foe.center, scale: spellScale(foe), glow: color, in: stage) }
                if lands { impactAll(hits, heal: heal) }
            }
            if style == "bounce" {
                await leap(actorID, onto: target, atContact: contact)
            } else {
                await lunge(actorID, toward: target, atContact: contact)
            }
            await pause(PixelSpell.frameTime * Double(max(0, pixel.impact.count - 3)))
            return
        }
        if let caster {
            await pause(PixelSpell.play(pixel.cast, at: caster.castPoint, scale: spellScale(caster), glow: color, in: stage) * 0.8)
        }
        if pixel.fly != nil || pixel.flyUp != nil, let caster {
            var longest: TimeInterval = 0
            for target in targets where target !== caster {
                longest = max(longest, pixel.fly(from: caster.castPoint, to: target.center,
                                                  scale: spellScale(caster), glow: color, in: stage))
            }
            await pause(longest)
        }
        for target in targets { PixelSpell.play(pixel.impact, at: target.center, scale: spellScale(target), glow: color, in: stage) }
        let hitFrame = min(3, pixel.impact.count)
        await pause(PixelSpell.frameTime * Double(hitFrame))
        if lands { impactAll(hits, heal: heal) }
        await pause(PixelSpell.frameTime * Double(pixel.impact.count - hitFrame))
    }

    /// A skill in the cartoon world (CartoonFX): its family's cast at the caster, its bolt to each
    /// target, the impact on them (the hit lands on its second drawing, the art's peak) and the ground
    /// ring and glow behind their feet. Swings, bites, charges and arrows keep their moves and burst
    /// at contact; buffs ring the ground under the ones they touch, with no impact.
    private func castCartoon(_ family: CartoonFX.Family, skill: SkillDef, style: String, from actorID: Int,
                             targets: [BattleActor], hits: [Hit], heal: Bool, lands: Bool) async {
        let caster = actors[actorID]
        let impacts = CartoonFX.impacts(skill)
        func ground(_ target: BattleActor) {
            let scale = spellScale(target)
            CartoonFX.play(family.ground, at: target.home, width: 64 * scale, perFrame: 0.12, z: target.zPosition - 0.5,
                           anchor: CGPoint(x: 0.5, y: 0.5), in: stage)
            CartoonFX.play(family.glow, at: target.home, width: 64 * scale, perFrame: 0.08, z: target.zPosition - 0.4,
                           additive: 0.23, in: stage)
        }
        func burst(_ target: BattleActor) {
            ground(target)
            if impacts {
                CartoonFX.play(family.impact, at: target.center, width: 64 * spellScale(target), perFrame: 0.06, in: stage)
            }
        }
        let peak: TimeInterval = 0.06 * 2
        if style == "slash", let caster, caster.hasBow, let target = targets.first {
            await fireArrow(from: caster, to: target)
            targets.forEach(burst)
            await pause(peak)
            if lands { impactAll(hits, heal: heal) }
            await pause(0.12)
            return
        }
        if Self.dashing.contains(style) || style == "bounce" {
            let target = hits.first?.target ?? actorID
            func contact() {
                targets.forEach(burst)
                if lands { impactAll(hits, heal: heal) }
            }
            if style == "bounce" {
                await leap(actorID, onto: target, atContact: contact)
            } else {
                await lunge(actorID, toward: target, atContact: contact)
            }
            await pause(0.12)
            return
        }
        if let caster {
            // Up from the hands and chest: anchored low, so it grows above the caster's middle.
            let length = CartoonFX.play(family.cast, at: caster.castPoint, width: 0.6 * 64 * spellScale(caster), perFrame: 0.08,
                                        anchor: CGPoint(x: 0.5, y: 0.35), in: stage)
            if !impacts { ground(caster) }
            await pause(length * 0.8)
        }
        if impacts, !family.projectile.isEmpty, let caster {
            var longest: TimeInterval = 0
            for target in targets where target !== caster {
                let width = 64 * spellScale(caster) * (family.projectile[0].size().width > family.projectile[0].size().height * 1.05 ? 1.125 : 1)
                longest = max(longest, CartoonFX.fly(family.projectile, from: caster.castPoint, to: target.center, width: width, in: stage))
            }
            await pause(longest)
        }
        for target in targets where !(target === caster && !impacts) { burst(target) }
        await pause(impacts ? peak : 0.3)
        if lands { impactAll(hits, heal: heal) }
        await pause(impacts ? 0.12 : 0.18)
    }

    /// Fire Bolt, First Aid, Power Strike and Water03 (the water spells) as the art team drew them (`ReferenceSpells`), on the
    /// motion designer's cue sheet: frames at 60 a second from the cast banner (F0). Every wait is the
    /// scene's own (`pause`), so a slowed scene (`fxstop`) slows it all. The HP bars stand over the
    /// effects and the target runes are hidden while it plays; the result lands once, at its cue.
    /// With Reduce Motion: the impact's second drawing held 150 ms at the target, no charge, flight,
    /// ground, dash or shake.
    private func castReference(_ spell: ReferenceSpells.Spell, from actorID: Int, targets: [BattleActor],
                               hits: [Hit], heal: Bool) async {
        guard let caster = actors[actorID], let impactLayer = spell.layer("impact") else {
            impactAll(hits, heal: heal)
            return
        }
        #if DEBUG
        if let stop = referenceStopForDebug {
            referenceStopForDebug = nil
            run(.sequence([.wait(forDuration: stop), .run { [weak self] in self?.isPaused = true }]), withKey: "fxstop")
        }
        #endif
        let still = BattlePixels.reduceMotion
        var clock = 0
        func at(_ frame: Int) async {
            guard frame > clock else { return }
            await pause(Double(frame - clock) / 60)
            clock = frame
        }
        func seconds(_ frames: Int) -> TimeInterval { Double(frames) / 60 }
        // The art's canvases are points at fieldScale 1 (actor scale 2).
        func canvas(_ points: CGFloat, _ actor: BattleActor) -> CGFloat { points * spellScale(actor) / 2 }
        let fx: CGFloat = 20_000
        let everyone = [caster] + targets.filter { $0 !== caster }
        everyone.forEach { $0.liftBar(true); $0.hideRune(true) }
        // The turn's cyan ring too (a debug cast comes while it still shows), so no ring is stacked.
        choosingRing.isHidden = true
        defer {
            everyone.forEach { $0.liftBar(false); $0.hideRune(false) }
            choosingRing.isHidden = false
        }

        func ground(_ actor: BattleActor, frames: Int) {
            guard let layer = spell.layer("ground") else { return }
            // Behind the feet: over the contact shadow (-3), under the fighter.
            // Water03's splash takes the hidden selection ring's place (`hideRune`), not stacked on it.
            ReferenceSpells.play(layer, canvas: canvas(spell.groundCanvas ?? spell.impactCanvas, actor), at: actor.home,
                                 duration: seconds(frames),
                                 z: actor.zPosition - 2.5, fadeLast: seconds(8), in: stage)
        }
        func burst(_ actor: BattleActor, frames: Int, points: CGFloat) {
            let size = canvas(points, actor)
            let node = ReferenceSpells.play(impactLayer, canvas: size, at: actor.center, duration: seconds(frames), z: fx,
                                            fadeLast: seconds(8), in: stage)
            ReferenceSpells.glow(spell, over: node, canvas: spell.glowCanvas.map { canvas($0, actor) } ?? size,
                                 duration: seconds(frames))
        }
        func charge(_ from: Int, _ to: Int) {
            guard let layer = spell.layer("charge") else { return }
            let size = canvas(spell.chargeCanvas, caster)
            let node = ReferenceSpells.play(layer, canvas: size, at: caster.castPoint, duration: seconds(to - from), z: fx, in: stage)
            ReferenceSpells.glow(spell, over: node, canvas: spell.glowCanvas.map { canvas($0, caster) } ?? size,
                                 duration: seconds(to - from))
        }
        /// Turns a sideways drawing (drawn heading right) toward `offset`, mirrored when it heads left.
        func aim(_ node: SKNode, along offset: CGVector, extra: CGFloat = 0) {
            let angle = atan2(offset.dy, offset.dx)
            if offset.dx < 0 {
                node.xScale = -1
                node.zRotation = angle - .pi + extra
            } else {
                node.zRotation = angle - extra
            }
        }
        /// The trail hung off the drawing's tail (`tail_socket`, in the bolt's cell), by its own attachment
        /// point (in the trail's cell, `trailSize` across: the bolt's unless the art gives its own).
        func addTrail(to node: SKSpriteNode, layer: ReferenceSpells.Layer, size: CGFloat, attach: CGPoint,
                      trailSize: CGFloat? = nil) {
            guard let trail = spell.layer("trail") else { return }
            let socket = spell.tailSocket ?? CGPoint(x: 0.5, y: 0.5)
            let pivot = CGPoint(x: 0.5, y: 0.5)
            let across = trailSize ?? size
            let child = ReferenceSpells.play(trail, canvas: across, at: .zero, duration: nil, z: -5, in: node)
            child.position = CGPoint(x: (socket.x - pivot.x) * size - (attach.x - pivot.x) * across,
                                     y: -((socket.y - pivot.y) * size - (attach.y - pivot.y) * across))
        }
        /// Reduce Motion: the impact's second drawing, held 150 ms with a flash, at each target.
        func stillImpact() {
            for target in targets {
                let size = canvas(spell.impactCanvas, target)
                let node = ReferenceSpells.play(impactLayer, canvas: size, at: target.center, duration: seconds(9), z: fx,
                                                fadeLast: seconds(4), held: 1, in: stage)
                ReferenceSpells.glow(spell, over: node, canvas: spell.glowCanvas.map { canvas($0, target) } ?? size,
                                     duration: seconds(9))
            }
        }

        switch spell.id {
        case "fire_bolt":
            if still {
                await at(42)
                stillImpact()
                impactAll(hits, heal: heal)
                await at(108)
                return
            }
            await at(13)
            charge(13, 42)
            await at(42)
            if let layer = spell.layer("projectile") {
                let size = canvas(spell.projectileCanvas, caster)
                for target in targets where target !== caster {
                    let start = caster.castPoint, end = target.center
                    let bolt = ReferenceSpells.play(layer, canvas: size, at: start, duration: nil, z: fx, in: stage)
                    aim(bolt, along: end - start)
                    addTrail(to: bolt, layer: layer, size: size, attach: CGPoint(x: 0.75, y: 0.5))
                    ReferenceSpells.glow(spell, over: bolt, canvas: size, duration: seconds(18))
                    // 0.45u + 0.55u^1.4 over 300 ms: quick off the palm, quicker into the target.
                    let flight = SKAction.customAction(withDuration: seconds(18)) { node, elapsed in
                        let u = min(1, elapsed / CGFloat(seconds(18)))
                        let p = 0.45 * u + 0.55 * pow(u, 1.4)
                        node.position = CGPoint(x: start.x + (end.x - start.x) * p, y: start.y + (end.y - start.y) * p)
                    }
                    bolt.run(.sequence([flight, .removeFromParent()]), withKey: "flight")
                }
            }
            await at(60)
            for target in targets {
                burst(target, frames: 24, points: spell.impactCanvas)
                ground(target, frames: 24)
            }
            impactAll(hits, heal: heal)
            if !UIAccessibility.isReduceMotionEnabled { shake(strength: 5) }
            await at(108)
        case "first_aid":
            if still {
                await at(36)
                stillImpact()
                impactAll(hits, heal: heal)
                await at(91)
                return
            }
            await at(15)
            if let layer = spell.layer("projectile") {
                for target in targets {
                    let size = canvas(spell.projectileCanvas, target)
                    let rise = ReferenceSpells.play(layer, canvas: size, at: target.home, duration: nil, z: fx, in: stage)
                    addTrail(to: rise, layer: layer, size: size, attach: CGPoint(x: 0.5, y: 0.72))
                    let up = SKAction.move(to: target.center, duration: seconds(21))
                    up.timingMode = .easeOut
                    rise.run(.sequence([up, .removeFromParent()]), withKey: "flight")
                }
            }
            await at(18)
            if !targets.contains(where: { $0 === caster }) { charge(18, 36) }
            await at(36)
            for target in targets {
                burst(target, frames: 24, points: spell.impactCanvas)
                ground(target, frames: 24)
            }
            impactAll(hits, heal: heal)
            await at(91)
        case "water":
            // Water03 (no cue sheet of its own): charge F6 to 30, a bowed flight to F54 (placement.json's
            // cubic arcs), the splash and the ground ring behind the feet at F54, no shake.
            if still {
                await at(54)
                stillImpact()
                impactAll(hits, heal: heal)
                await at(102)
                return
            }
            await at(6)
            charge(6, 30)
            await at(30)
            if let layer = spell.layer("projectile") {
                let size = canvas(spell.projectileCanvas, caster)
                let trailSize = canvas(spell.trailCanvas ?? spell.projectileCanvas, caster)
                for target in targets where target !== caster {
                    let start = caster.castPoint, end = target.center
                    let line = end - start
                    // Bowed up the screen (or right, on a steep path), a half the way's length out.
                    var bow = CGVector(dx: -line.dy, dy: line.dx).normalized
                    if bow.dy < 0 || (abs(bow.dy) < 0.3 && bow.dx < 0) { bow = bow * -1 }
                    let reach = line.length * 0.5
                    let c1 = start + line * 0.33 + bow * reach, c2 = start + line * 0.67 + bow * reach
                    let bolt = ReferenceSpells.play(layer, canvas: size, at: start, duration: nil, z: fx, in: stage)
                    addTrail(to: bolt, layer: layer, size: size, attach: spell.trailAttachment ?? CGPoint(x: 0.5, y: 0.5),
                             trailSize: trailSize)
                    ReferenceSpells.glow(spell, over: bolt, canvas: canvas(spell.travelGlowCanvas ?? spell.projectileCanvas, caster),
                                         duration: seconds(24))
                    let flight = SKAction.customAction(withDuration: seconds(24)) { node, elapsed in
                        let u = min(1, elapsed / CGFloat(seconds(24)))
                        let p = u * u * (3 - 2 * u) * 0.35 + u * 0.65
                        let q = 1 - p
                        let a = q * q * q, b = 3 * q * q * p, c = 3 * q * p * p, d = p * p * p
                        node.position = CGPoint(x: a * start.x + b * c1.x + c * c2.x + d * end.x,
                                                y: a * start.y + b * c1.y + c * c2.y + d * end.y)
                        let tangent = CGVector(dx: 3 * q * q * (c1.x - start.x) + 6 * q * p * (c2.x - c1.x) + 3 * p * p * (end.x - c2.x),
                                               dy: 3 * q * q * (c1.y - start.y) + 6 * q * p * (c2.y - c1.y) + 3 * p * p * (end.y - c2.y))
                        node.xScale = 1
                        node.zRotation = atan2(tangent.dy, tangent.dx)
                    }
                    bolt.run(.sequence([flight, .removeFromParent()]), withKey: "flight")
                }
            }
            await at(54)
            for target in targets {
                burst(target, frames: 24, points: spell.impactCanvas)
                ground(target, frames: 30)
            }
            impactAll(hits, heal: heal)
            await at(102)
        default: // power_strike
            if still {
                await at(24)
                stillImpact()
                impactAll(hits, heal: heal)
                await at(98)
                return
            }
            await at(6)
            charge(6, 24)
            await at(24)
            let target = targets.first { $0 !== caster }
            var offset = CGVector.zero
            if let target {
                offset = target.home - caster.home
                let step = offset.normalized * min(offset.length * 0.6, 150)
                caster.swing(windUp: seconds(5), strike: seconds(5))
                caster.attackFrames(windUp: seconds(5), strike: seconds(5), toward: offset)
                let dash = SKAction.move(to: caster.home + step, duration: seconds(10))
                dash.timingMode = .easeIn
                let back = SKAction.move(to: caster.home, duration: seconds(13))
                back.timingMode = .easeOut
                caster.run(.sequence([dash, .wait(forDuration: seconds(2)), back]), withKey: "dash")
            }
            await at(34)
            if let layer = spell.layer("projectile") {
                for hit in targets {
                    let size = canvas(spell.projectileCanvas, hit)
                    let slash = ReferenceSpells.play(layer, canvas: size, at: hit.center, duration: seconds(20), z: fx,
                                                     fadeLast: seconds(8), in: stage)
                    aim(slash, along: offset == .zero ? CGVector(dx: 1, dy: 0) : offset, extra: spell.slashRotation)
                    ReferenceSpells.glow(spell, over: slash, canvas: size, duration: seconds(20))
                }
            }
            impactAll(hits, heal: heal)
            if !UIAccessibility.isReduceMotionEnabled { shake(strength: 6) }
            await at(54)
            for hit in targets {
                burst(hit, frames: 24, points: spell.impactCanvas)
                ground(hit, frames: 24)
            }
            await at(98)
        }
    }

    // MARK: - Moves

    /// Dash toward the target, run `atContact`, dash back.
    private func lunge(_ actorID: Int, toward targetID: Int, speed: Double = 1, atContact: () -> Void) async {
        guard let actor = actors[actorID], let target = actors[targetID], actorID != targetID else {
            atContact()
            return
        }
        if BattlePixels.reduceMotion {
            // A keyed clip holds its frames in place at the same cues (no travel).
            let lead = actor.hasClip(.attack) ? actor.attackFrames(windUp: 0.09 * speed, strike: 0.07 * speed) : 0
            await pause(0.16 * speed + lead)
            atContact()
            await pause(0.22 * speed)
            return
        }
        let offset = target.home - actor.home
        let step = offset.normalized * min(offset.length * 0.6, 150)
        // The weapon drawn back as they set off, brought down as they arrive.
        actor.swing(windUp: 0.09 * speed, strike: 0.07 * speed)
        let lead = actor.attackFrames(windUp: 0.09 * speed, strike: 0.07 * speed, toward: offset)
        // A keyed clip's blow lands at its own `hitMs`: set off later so it lands on arrival.
        if lead > 0 { await pause(lead) }
        let out = SKAction.move(to: actor.home + step, duration: 0.16 * speed)
        out.timingMode = .easeIn
        await actor.run(out)
        atContact()
        let back = SKAction.move(to: actor.home, duration: 0.22 * speed)
        back.timingMode = .easeOut
        await actor.run(back)
    }

    /// Jump in an arc onto the target and slam down.
    private func leap(_ actorID: Int, onto targetID: Int, atContact: () -> Void) async {
        guard let actor = actors[actorID], let target = actors[targetID] else {
            atContact()
            return
        }
        if BattlePixels.reduceMotion {
            await pause(0.38)
            atContact()
            await pause(0.25)
            return
        }
        let landing = target.home + (actor.home - target.home).normalized * 40
        let ground = CGPoint(x: (actor.home.x + landing.x) / 2, y: (actor.home.y + landing.y) / 2)
        let summit = CGPoint(x: ground.x, y: max(actor.home.y, landing.y) + 90)
        let rise = SKAction.group([.move(to: summit, duration: 0.22),
                                   BattleActor.groundContact(from: 0, to: ground.y - summit.y, duration: 0.22)])
        rise.timingMode = .easeOut
        let fall = SKAction.group([.move(to: landing, duration: 0.16), BattleActor.groundContact(from: ground.y - summit.y, to: 0, duration: 0.16)])
        fall.timingMode = .easeIn
        await actor.run(.sequence([rise, fall]))
        atContact()
        shake(strength: 4)
        await actor.run(.move(to: actor.home, duration: 0.25))
    }

    /// The move's name over whoever made it, with the skill's icon tile in front when there is one,
    /// so every cast (yours, a companion's, a monster's) shows what it was.
    private func impactAll(_ hits: [Hit], heal: Bool) {
        var numbersShown: [Int: Int] = [:]
        for hit in hits {
            let index = numbersShown[hit.target, default: 0]
            numbersShown[hit.target] = index + 1
            impact(hit, heal: heal, numberIndex: index)
        }
    }

    /// A blow lands (after SpriteCook's hit feel article, docs/spritecook-notes.md): whoever struck it
    /// (`attacker`, a plain attack's) and whoever took it stand still a moment (`hitStop`), longer on a
    /// killing blow, while the target flashes white and the number and shake run on. The attack
    /// supplies its own impact art, and the target recoils after the hit stop.
    private func impact(_ hit: Hit, heal: Bool, from attacker: Int? = nil, numberIndex: Int = 0) {
        guard let target = actors[hit.target] else { return }
        // Two or three numbers on the same fighter need separate positions on contact.
        let numberOffset = numberIndex == 0 ? CGVector.zero
            : CGVector(dx: numberIndex.isMultiple(of: 2) ? -29 : 29, dy: -20)
        let numberPoint = target.top + numberOffset
        if heal {
            Effects.hitNumber("+\(hit.amount)", style: .heal, at: numberPoint, in: stage)
            return
        }
        // The blow has been applied (`controller.apply`) before it's shown, so a target out of HP fell to it.
        let kill = controller.combatants.first(where: { $0.id == hit.target })?.isAlive == false
        // A keyed clip's reaction from the blow (its first key held through the hit stop).
        target.playClip(kill ? .defeat : .hurt)
        hitStop([hit.target] + (attacker.map { [$0] } ?? []), frames: kill ? 9 : 5)
        if !BattlePixels.reduceMotion { flashWhite(target) }
        if kill {
            shake(strength: 4)
        } else if hit.critical {
            shake(strength: 3)
        }
        Effects.hitNumber("-\(hit.amount)", style: hit.critical ? .critical : hit.splash ? .splash : .normal, at: numberPoint, in: stage)
        if numberIndex == 0, hit.effectiveness > 1 {
            Effects.floatingText(L("Weak spot!"), color: Nodes.gold, at: target.top + CGVector(dx: 0, dy: 22), in: stage, size: 12)
        } else if numberIndex == 0, hit.effectiveness < 1 {
            Effects.floatingText(L("Resisted"), color: UIColor(white: 0.85, alpha: 1), at: target.top + CGVector(dx: 0, dy: 22), in: stage, size: 11)
        }
        // On the target, so both wait out the hit stop: the red tint, and the push away from the blow.
        if !BattlePixels.reduceMotion {
            target.sprite.flash(.red)
            target.run(Self.knockback(away(target, from: attacker), distance: 5 * (target.isBoss ? 3 : 2)))
        }
    }

    /// How many hit stops each fighter is held by (two blows can land inside one).
    private var stopped: [Int: Int] = [:]

    /// Hit stop: these fighters stand still for `frames` (at 60 a second, on the field's pace), their
    /// own actions paused (a lunge, the idle motion, the red tint), while everything on the stage
    /// plays on. Only they stop: a stop of everything reads as the game catching its breath.
    private func hitStop(_ ids: [Int], frames: Int) {
        let held = Array(Set(ids)).filter { actors[$0] != nil }
        guard !held.isEmpty else { return }
        for id in held {
            stopped[id, default: 0] += 1
            actors[id]?.isPaused = true
        }
        run(.sequence([.wait(forDuration: Double(frames) / 60), .run { [weak self] in self?.release(held) }]))
    }

    private func release(_ ids: [Int]) {
        for id in ids {
            let left = (stopped[id] ?? 1) - 1
            stopped[id] = left > 0 ? left : nil
            if left <= 0 { actors[id]?.isPaused = false }
        }
    }

    /// Every pixel of a sprite white, its shape kept (the texture is premultiplied, so white is its
    /// alpha): a tint multiplies, and the dark outline would stay dark.
    private static let whiteFlash = SKShader(source: """
    void main() {
        vec4 colour = texture2D(u_texture, v_tex_coord);
        gl_FragColor = vec4(colour.a, colour.a, colour.a, colour.a) * v_color_mix.a;
    }
    """)

    /// The target white for two frames as the blow lands, through the hit stop (the scene times it).
    private func flashWhite(_ target: BattleActor) {
        target.sprite.shader = Self.whiteFlash
        run(.sequence([.wait(forDuration: 2.0 / 60), .run { [weak target] in target?.sprite.shader = nil }]),
            withKey: "white\(target.fighterID)")
    }

    /// Which way a blow pushes its target: away from whoever struck it, else from the other side.
    private func away(_ target: BattleActor, from attacker: Int?) -> CGVector {
        var source: CGPoint
        if let attacker, attacker != target.fighterID, let striker = actors[attacker] {
            source = striker.home
        } else {
            let side = controller.combatants.first(where: { $0.id == target.fighterID })?.side
            let others = controller.combatants.filter { $0.side != side }.compactMap { actors[$0.id]?.home }
            guard !others.isEmpty else { return CGVector(dx: 1, dy: 0) }
            source = .zero
            for point in others {
                source.x += point.x / CGFloat(others.count)
                source.y += point.y / CGFloat(others.count)
            }
        }
        let direction = target.home - source
        return direction.length > 0 ? direction.normalized : CGVector(dx: 1, dy: 0)
    }

    /// Knocked back: `distance` points along `direction` over 8 frames, fast at first (a cubic
    /// ease-out), and home again over 10, a frame at a time in whole points so the pixels don't
    /// shimmer. It ends exactly where it began.
    private static func knockback(_ direction: CGVector, distance: CGFloat) -> SKAction {
        let out = CGVector(dx: (direction.dx * distance).rounded(), dy: (direction.dy * distance).rounded())
        func steps(_ count: Int, from: CGVector, to: CGVector, _ ease: (Double) -> Double) -> [SKAction] {
            var moves: [SKAction] = []
            var done = from
            for step in 1...count {
                let k = CGFloat(ease(Double(step) / Double(count)))
                let goal = CGVector(dx: (from.dx + (to.dx - from.dx) * k).rounded(), dy: (from.dy + (to.dy - from.dy) * k).rounded())
                moves.append(.moveBy(x: goal.dx - done.dx, y: goal.dy - done.dy, duration: 1.0 / 60))
                done = goal
            }
            return moves
        }
        let push = steps(8, from: .zero, to: out) { 1 - pow(1 - $0, 3) }
        let back = steps(10, from: out, to: .zero) { $0 * $0 * (3 - 2 * $0) }
        return .sequence(push + back)
    }

    /// The field shakes side to side in whole points, smaller each time, and ends where it was.
    /// Not with Reduce Motion on.
    private func shake(strength: CGFloat) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        stage.removeAction(forKey: "shake")
        stage.position = .zero
        var moves: [SKAction] = []
        for index in 0..<6 {
            let amount = (strength * CGFloat(6 - index) / 6).rounded()
            moves.append(.moveTo(x: index % 2 == 0 ? amount : -amount, duration: 0.035))
        }
        moves.append(.moveTo(x: 0, duration: 0.03))
        stage.run(.sequence(moves), withKey: "shake")
    }

    /// Fairyland Online-style sealing, a charm rather than a thrown ball: the Seal Stone (the teal crystal
    /// from your bag) rises from the thrower's hand and glides over the monster, a seal of teal light
    /// opens on the ground under it, and the monster turns to light and spirals up into the crystal.
    /// The crystal then pulses `wobbles` times, each pulse lighting one mark round the seal, until
    /// it sets in gold, or the crystal cracks apart and the monster pours back out.
    /// `art`: the thrown stone's sprite (a plain Seal Stone's if nil).
    private func captureAnimation(from actorID: Int, to targetID: Int, success: Bool, wobbles: Int, art: String? = nil) async {
        guard let actor = actors[actorID], let target = actors[targetID] else { return }
        await stage.run(PixelCapture.animation(from: actor, to: target, success: success, wobbles: wobbles,
                                                 art: art, field: size, in: stage))
    }

    /// The hero levelled up with the win: light pours down on them in a burst of gold, "LEVEL UP!"
    /// fills the field, and their bars fill up (a new level restores HP and MP, so a hero who
    /// fell gets back up for it).
    func celebrateLevelUp(to level: Int) {
        guard let id = controller.hero?.id, let hero = actors[id] else { return }
        let gold = Nodes.gold
        hero.run(.group([.fadeIn(withDuration: 0.4), .move(to: hero.home, duration: 0.4)]), withKey: "revive")
        hero.setHealth(1, mana: 1)
        BattlePixels.levelUp(on: hero, in: stage)

        let banner = SKNode()
        banner.position = CGPoint(x: size.width / 2, y: size.height * 0.58)
        banner.zPosition = 31_000
        let title = NameTag(L("LEVEL UP!"), color: gold, size: 36, alignment: .center)
        let subtitle = NameTag(L("Level {level}", ["level": level]), color: .white, size: 18, alignment: .center)
        subtitle.position.y = -36
        banner.addChild(title)
        banner.addChild(subtitle)
        banner.setScale(0.3)
        banner.alpha = 0
        addChild(banner)
        if BattlePixels.reduceMotion {
            banner.alpha = 1
            banner.setScale(1)
            banner.run(.sequence([.wait(forDuration: 1.62), .removeFromParent()]))
            return
        }
        BattlePixels.bannerSparks(at: banner.position, color: gold, spread: 96, in: self)
        banner.run(.sequence([
            .group([.fadeIn(withDuration: 0.12), .scale(to: 1.2, duration: 0.2)]),
            .scale(to: 1, duration: 0.12),
            .wait(forDuration: 1),
            .group([.fadeOut(withDuration: 0.3), .moveBy(x: 0, y: 24, duration: 0.3)]),
            .removeFromParent(),
        ]))
    }

    /// A friend or your companion went up a level with the win: light pours down on them in gold,
    /// they hop, and "LEVEL UP!" stands over their head with the new level (the hero's fills the
    /// field). A new level restores them, so their bars fill up.
    func celebrateLevelUp(of id: Int, to level: Int) {
        guard let actor = actors[id] else { return }
        let gold = Nodes.gold
        actor.setHealth(1, mana: 1)
        BattlePixels.levelUp(on: actor, in: stage)

        let tag = SKNode()
        tag.position = actor.top + CGVector(dx: 0, dy: 16)
        tag.zPosition = 30_500
        let title = NameTag(L("LEVEL UP!"), color: gold, size: 15, alignment: .center)
        let subtitle = NameTag(L("Lv {level}", ["level": level]), color: .white, size: 12, alignment: .center)
        subtitle.position.y = -16
        tag.addChild(title)
        tag.addChild(subtitle)
        tag.setScale(0.4)
        tag.alpha = 0
        stage.addChild(tag)
        if BattlePixels.reduceMotion {
            tag.alpha = 1
            tag.setScale(1)
            tag.run(.sequence([.wait(forDuration: 1.5), .removeFromParent()]))
            return
        }
        tag.run(.sequence([
            .group([.fadeIn(withDuration: 0.12), .scale(to: 1.15, duration: 0.18)]),
            .scale(to: 1, duration: 0.1),
            .wait(forDuration: 1.1),
            .group([.fadeOut(withDuration: 0.3), .moveBy(x: 0, y: 16, duration: 0.3)]),
            .removeFromParent(),
        ]))
    }

    /// Bars, and the marks of any poison, curse or blessing while it lasts.
    func refreshBars() {
        for fighter in controller.combatants {
            actors[fighter.id]?.setHealth(fighter.hpFraction, mana: fighter.mpFraction)
            // Raises and drops count the round they're in too; show the rounds still to come.
            actors[fighter.id]?.setMarks(poison: fighter.poisonRounds, lowered: max(0, fighter.loweredRounds - 1),
                                         raised: max(0, fighter.raisedRounds - 1))
            actors[fighter.id]?.setFrozen(fighter.frozenRounds > 0 && fighter.isAlive)
        }
    }

    private func pause(_ seconds: TimeInterval) async {
        await run(.wait(forDuration: seconds))
    }

    #if DEBUG
    /// `fxstop` for a reference spell: seconds from its first frame, set by `castForDebug`.
    private var referenceStopForDebug: TimeInterval?

    private static func captureRect(_ rect: CGRect) -> [CGFloat] {
        [rect.minX, rect.minY, rect.width, rect.height]
    }

    /// Debug launches (`cast=`): the hero casts a skill at the monsters (all of them, or one: the
    /// `target`th on the field counting from 0, else the first) without playing a round. With
    /// `stopAt` the battle slows right down and freezes that many seconds into the cast, so a
    /// screenshot catches the effect mid-flight.
    func castForDebug(_ skillID: String, level: Int, target: Int? = nil, stopAt: TimeInterval?) {
        guard let skill = Content.shared.skill(skillID), let hero = controller.combatants.first(where: { $0.isHero }) else { return }
        for actor in actors.values {
            actor.removeAction(forKey: "enter")
            actor.position = actor.home
            actor.alpha = 1
        }
        let foes = controller.enemiesOnField.map(\.id)
        let one = foes.isEmpty ? [] : [foes[min(max(target ?? 0, 0), foes.count - 1)]]
        // A heal or a buff goes to the hero (Full Heal, Super Boost), anything else at the foes.
        let targets = skill.target == .ally || skill.target == .allAllies ? [hero.id]
            : skill.target == .allEnemies ? foes : one
        let hits = controller.expectedHitsForDebug(skill, level: level, on: targets)
        if let stopAt {
            if ReferenceSpells.spell(skillID) != nil {
                // Counted from the reference cast's own first frame (`castReference`), at full speed:
                // its many awaits each hop a frame in real time, which at 3% came to seconds of drift.
                referenceStopForDebug = stopAt
            } else {
                speed = 0.03
                run(.sequence([.wait(forDuration: stopAt), .run { [weak self] in self?.isPaused = true }]))
            }
        }
        Task { await castSkill(skill, level: level, from: hero.id, hits: hits) }
    }

    /// Debug launches (`seal=ok|fail`): the hero seals the first monster, the animation only,
    /// frozen `stopAt` seconds into it (the battle runs at 20% speed till then; the whole seal
    /// takes about 5.5 s).
    /// `stone`: the kind thrown (an item id; a plain Seal Stone if nil).
    func sealForDebug(success: Bool, stopAt: TimeInterval?, stone: String? = nil) {
        guard let hero = controller.combatants.first(where: { $0.isHero }),
              let foe = controller.enemiesOnField.first else { return }
        // A real throw takes the target arrows away first (BattleController), so this one does too.
        showTargets([])
        for actor in actors.values {
            actor.removeAction(forKey: "enter")
            actor.position = actor.home
            actor.alpha = 1
        }
        if let stopAt {
            speed = 0.2
            run(.sequence([.wait(forDuration: stopAt), .run { [weak self] in self?.isPaused = true }]))
        }
        let art = stone.flatMap { controller.session.content.item($0)?.art }
        Task { await captureAnimation(from: hero.id, to: foe.id, success: success, wobbles: 3, art: art) }
    }
    #endif
}

/// One fighter on the battle stage, drawn at 2× on a Fairyland Online-style ground circle.
final class BattleActor: SKNode {
    let fighterID: Int
    let sprite: SKSpriteNode
    private(set) var home: CGPoint = .zero
    private let cycle: WalkCycle
    private let bar: HealthBar
    private let ring: SKShapeNode?
    private let opposingTargetRune: SKSpriteNode?
    private static let contactName = "groundContact"

    /// Counter the vertical lift while leaving horizontal travel and fighter opacity intact.
    static func groundContact(from: CGFloat, to: CGFloat, duration: TimeInterval) -> SKAction {
        .customAction(withDuration: duration) { node, elapsed in
            guard let actor = node as? BattleActor else { return }
            let progress = min(1, elapsed / CGFloat(duration))
            actor.setContactOffset((from + (to - from) * progress) / max(abs(actor.yScale), 0.001))
        }
    }

    private func setContactOffset(_ y: CGFloat) {
        childNode(withName: Self.contactName)?.position.y = y
    }

    func resetGroundContact() { setContactOffset(0) }

    init(fighter: Combatant, art: ArtLibrary, showsPartyRings: Bool = true) {
        fighterID = fighter.id
        cycle = art.walkCycle(fighter.art)
        // A boss towers over its wave at 3× (a whole number, so its pixels stay square).
        isBoss = BattleController.isBoss(fighter)
        let size = cycle.size * (isBoss ? 3 : 2)
        sprite = SKSpriteNode(texture: cycle.standing(.down), size: size)
        sprite.anchorPoint = cycle.anchor ?? (cycle.chibi == nil ? CGPoint(x: 0.5, y: 0.05) : ChibiMotion.anchor)
        // Everyone with MP shows it in a blue bar under their HP.
        bar = HealthBar(width: 44, level: fighter.level, mana: fighter.stats.mp > 0)
        // Every ground circle is seen from the same angle: its height keeps to its width, so a
        // wide hero's circle isn't flatter than a monster's.
        let ringReferenceWidth = cycle.chibi == nil ? size.width : ChibiMotion.size.width * (isBoss ? 3 : 2)
        let ringWidth = max(64, ringReferenceWidth * 0.85)
        opposingTargetRune = fighter.side == .enemies ? BattlePixels.targetRune.map {
            // Keep the old footprint for large monsters. There are clear margins in the 64 px cell.
            let width = (ringWidth * 64 / 58).rounded()
            if let rings = CartoonFX.rings {
                // The cartoon world's orange-red ring and its light, turning, the same size.
                return CartoonFX.ring(rings.opponent, glow: rings.opponentGlow, size: CGSize(width: width, height: width / 2))
            }
            return SKSpriteNode(texture: $0, size: CGSize(width: width, height: width / 2))
        } : nil
        let showsEllipse = opposingTargetRune == nil && (fighter.side != .party || showsPartyRings)
        ring = showsEllipse ? SKShapeNode(ellipseOf: CGSize(width: ringWidth, height: ringWidth * Self.ringAspect)) : nil
        // Your side stands on blue, so it reads apart from the monsters in a crowd.
        restStroke = fighter.side == .party ? UIColor(red: 0.45, green: 0.75, blue: 1, alpha: 0.85) : UIColor(white: 1, alpha: 0.55)
        nameTag = NameTag(fighter.name, size: 9)
        super.init()
        let contact = SKSpriteNode(texture: PixelShadow.contact,
                                   size: CGSize(width: ringWidth * 0.7, height: ringWidth * 0.25))
        contact.name = Self.contactName
        contact.color = .black
        contact.colorBlendFactor = 1
        contact.alpha = 0.4
        contact.zPosition = -3
        addChild(contact)
        if let ring {
            ring.strokeColor = restStroke
            ring.lineWidth = 2
            ring.fillColor = fighter.side == .party ? UIColor(red: 0.15, green: 0.4, blue: 0.9, alpha: 0.22) : UIColor(white: 0, alpha: 0.18)
            ring.zPosition = -2
            addChild(ring)
        }
        if let opposingTargetRune {
            opposingTargetRune.name = "opposingTargetRune"
            opposingTargetRune.zPosition = -2
            if CartoonFX.rings == nil { opposingTargetRune.color = .lightGray }
            addChild(opposingTargetRune)
            setHighlighted(false)
        }
        addChild(sprite)
        // Name, level and HP on one compact plate under the feet: the name in small letters
        // right on top of the bar, so nothing floats over the fighters' heads.
        bar.position = CGPoint(x: 0, y: -25)
        bar.fraction = CGFloat(fighter.hpFraction)
        bar.manaFraction = CGFloat(fighter.mpFraction)
        addChild(bar)
        // The same small gap over every head, wherever the art's top edge sits in its frame.
        nameHeight = size.height * (1 - sprite.anchorPoint.y - Self.emptyTop(of: sprite.texture)) + Self.nameGap
        // The name stays hidden till you touch the fighter (`showName`): a crowd's names piled up
        // over each other. The level and bars say enough at a glance.
        nameTag.position = CGPoint(x: 0, y: bar.position.y + 2)
        nameTag.alpha = 0
        addChild(nameTag)
        idleMotion = IdleMotion.of(art: fighter.art)
        startIdle()
        // It blinks now and then, if it has eyes to shut: on the sprite, so the actor's own
        // actions (`hasActions`) still say whether it's moving.
        if cycle.chibi != nil || cycle.poses.values.contains(where: { $0.shut != nil }) {
            sprite.run(EyeBlink.blinking(shut: .run { [weak self] in self?.setEyes(shut: true) },
                                         open: .run { [weak self] in self?.setEyes(shut: false) }), withKey: "blink")
        }
    }

    /// Shuts or opens its eyes while it stands facing the way it was placed (not mid-turn).
    private func setEyes(shut: Bool) {
        if cycle.chibi != nil {
            chibiEyesShut = shut
            showChibiIdle()
            return
        }
        guard let open = cycle.frames(facing).first, let closed = cycle.poses[facing]?.shut else { return }
        if shut, sprite.texture === open {
            sprite.texture = closed
        } else if !shut, sprite.texture === closed {
            sprite.texture = open
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) is not supported") }

    let isBoss: Bool
    /// The ground circle's colour at rest: blue for your side, white for the monsters.
    private let restStroke: UIColor
    private let nameTag: NameTag

    /// The name over the bar while you touch the fighter (`shown`), fading a moment after.
    func showName(_ shown: Bool) {
        nameTag.removeAction(forKey: "name")
        if shown {
            nameTag.run(.fadeIn(withDuration: 0.1), withKey: "name")
        } else {
            nameTag.run(.sequence([.wait(forDuration: 1.2), .fadeOut(withDuration: 0.3)]), withKey: "name")
        }
    }

    /// Moves the fighter's spot by `offset` (a boss kept under the HUD and clear of your party).
    func nudge(by offset: CGVector) {
        home = home + offset
        if !hasActions() { position = home }
        zPosition = -home.y
    }

    /// How big it stands on a crowded field (BattleScene's `fieldScale`), name plate and all.
    private(set) var fieldScale: CGFloat = 1

    /// Where its bars stand on the field (the level chip, HP and MP), at its spot (`home`).
    var barFrame: CGRect {
        let frame = bar.calculateAccumulatedFrame()
        return CGRect(x: home.x + frame.minX * fieldScale, y: home.y + frame.minY * fieldScale,
                      width: frame.width * fieldScale, height: frame.height * fieldScale)
    }

    var statusFrame: CGRect? {
        guard !marks.children.isEmpty else { return nil }
        let frame = marks.calculateAccumulatedFrame()
        return CGRect(x: home.x + frame.minX * fieldScale, y: home.y + frame.minY * fieldScale,
                      width: frame.width * fieldScale, height: frame.height * fieldScale)
    }

    var runeFrame: CGRect? {
        guard let frame = (opposingTargetRune as SKNode? ?? ring)?.frame else { return nil }
        return CGRect(x: home.x + frame.minX * fieldScale, y: home.y + frame.minY * fieldScale,
                      width: frame.width * fieldScale, height: frame.height * fieldScale)
    }

    /// Where its art stands on the field, its picture's clear edges left out, at its spot (`home`).
    var artFrame: CGRect {
        let art = Self.artBounds(of: sprite.texture)
        let width = sprite.size.width * fieldScale, height = sprite.size.height * fieldScale
        let origin = CGPoint(x: home.x - width * sprite.anchorPoint.x, y: home.y - height * sprite.anchorPoint.y)
        return CGRect(x: origin.x + art.minX * width, y: origin.y + art.minY * height,
                      width: art.width * width, height: art.height * height)
    }

    /// The bar, painted fighter and optional opponent rune occupy different widths.
    var horizontalExtent: ClosedRange<CGFloat> {
        let body = artFrame.union(barFrame)
        let ringHalf = (opposingTargetRune?.size.width ?? 0) * fieldScale * 0.5
        return min(body.minX, home.x - ringHalf)...max(body.maxX, home.x + ringHalf)
    }

    /// The share of `texture`'s picture its art fills, from the bottom left (0...1 each way).
    private static var artBoundsCache: [ObjectIdentifier: CGRect] = [:]
    private static func artBounds(of texture: SKTexture?) -> CGRect {
        guard let texture else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        if let known = artBoundsCache[ObjectIdentifier(texture)] { return known }
        var found = CGRect(x: 0, y: 0, width: 1, height: 1)
        let image = ArtLibrary.shared.picture(of: texture)
        let w = image.width, h = image.height
        if w > 0, h > 0, let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
           let data = context.data {
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            let pixels = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
            var minX = w, maxX = -1, minY = h, maxY = -1
            // Rows run top to bottom in memory.
            for row in 0..<h {
                for x in 0..<w where pixels[(row * w + x) * 4 + 3] > 24 {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, row); maxY = max(maxY, row)
                }
            }
            if maxX >= minX, maxY >= minY {
                found = CGRect(x: CGFloat(minX) / CGFloat(w), y: CGFloat(h - 1 - maxY) / CGFloat(h),
                               width: CGFloat(maxX - minX + 1) / CGFloat(w), height: CGFloat(maxY - minY + 1) / CGFloat(h))
            }
        }
        artBoundsCache[ObjectIdentifier(texture)] = found
        return found
    }
    /// How tall it stands on the field, shrunk with it.
    var height: CGFloat { sprite.size.height * fieldScale }
    var center: CGPoint { position + CGVector(dx: 0, dy: height * 0.45) }
    var top: CGPoint { position + CGVector(dx: 0, dy: height * 0.85) }
    /// Just over the head (the turn arrow points down at it).
    private(set) var nameHeight: CGFloat = 0
    private static let nameGap: CGFloat = 4
    /// A ground circle's height for its width (a monster's 68-wide circle stays 26 tall).
    private static let ringAspect: CGFloat = 26.0 / 68.0

    /// The share of `texture`'s height that's empty above the art.
    private static func emptyTop(of texture: SKTexture?) -> CGFloat {
        guard let image = texture?.cgImage(), image.width > 0, image.height > 0 else { return 0 }
        let width = image.width, height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data
        else { return 0 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        // The bitmap's rows run top to bottom, like the image's.
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 8 {
                return CGFloat(y) / CGFloat(height)
            }
        }
        return 0
    }

    func place(at point: CGPoint, facing direction: Direction, northwest: Bool = false, scale: CGFloat = 1) {
        home = point
        fieldScale = scale
        setScale(scale)
        if !hasActions() { position = point }
        zPosition = -point.y
        let turned = facing != direction || facesNorthwest != northwest
        facing = direction
        facesNorthwest = northwest
        if turned, sprite.action(forKey: "attack") == nil { restoreFacing() }
        if let weapon = sprite.childNode(withName: "weapon") as? SKSpriteNode {
            GearArt.pose(weapon, facing: direction, height: sprite.size.height)
        }
    }

    private var facing: Direction = .down
    private var facesNorthwest = false
    private var chibiHeading: ChibiHeading { facesNorthwest ? .northwest : ChibiHeading(facing) }
    private var standingIdle: [SKTexture]? { (facesNorthwest ? cycle.northwest?.idle : nil) ?? cycle.idle?[facing] }

    private var standingTexture: SKTexture? {
        clipSide?.clips[.idle]?.frames.first
            ?? cycle.chibi?.idle[chibiHeading.rawValue].first ?? standingIdle?.first ?? cycle.standing(facing)
    }

    private func restoreFacing() {
        if cycle.battle != nil { setClipPose(nil) }
        sprite.texture = standingTexture
        startIdle()
    }

    // MARK: Keyed battle clips (Art Designer 3, `BattleClips`)

    /// Its side's clips: `NW` the party in portrait, `W` in landscape; `S` an enemy in portrait, `E` in landscape.
    private var clipSide: BattleClips.Side? {
        guard let battle = cycle.battle else { return nil }
        let name = facesNorthwest ? "NW" : [Direction.left: "W", .right: "E", .down: "S", .up: "NW"][facing] ?? "S"
        return battle.sides[name]
    }

    func usesCast(_ skill: SkillDef) -> Bool {
        guard hasClip(.cast) else { return false }
        return clipSide?.castSkills?.contains(skill.id) ?? (skill.kind == .magic)
    }

    func hasClip(_ action: BattleClips.Action) -> Bool { clipSide?.clips[action] != nil }

    /// A point in its cell's pixels (x right, y down) on the field, where the clip has the sprite now.
    private func clipPoint(_ px: CGPoint) -> CGPoint {
        let points = sprite.size.width / CGFloat(max(1, cycle.battle?.cell ?? 120))
        let foot = BattleClips.foot
        let local = CGPoint(x: sprite.position.x + (px.x - foot.x) * points * sprite.xScale,
                            y: sprite.position.y - (px.y - foot.y) * points * sprite.yScale)
        return position + CGVector(dx: local.x * fieldScale, dy: local.y * fieldScale)
    }

    /// Where its spells leave: its side's `castOriginPx`, else its middle.
    var castPoint: CGPoint { clipSide?.castOrigin.map(clipPoint) ?? center }
    /// Where its blow lands: its side's `contactPx` as the clip has it now, or nil.
    var contactPoint: CGPoint? { clipSide?.contact.map(clipPoint) }

    /// The clip's pose on the sprite (scaled about its foot, the anchor; source pixels right and down), or at rest.
    private func setClipPose(_ pose: (texture: SKTexture, dx: CGFloat, dy: CGFloat, sx: CGFloat, sy: CGFloat, alpha: CGFloat)?) {
        guard let pose else {
            sprite.position = .zero
            sprite.xScale = 1
            sprite.yScale = 1
            sprite.alpha = 1
            return
        }
        let points = sprite.size.width / CGFloat(max(1, cycle.battle?.cell ?? 120))
        if sprite.texture !== pose.texture { sprite.texture = pose.texture }
        sprite.position = CGPoint(x: pose.dx * points, y: -pose.dy * points)
        sprite.xScale = pose.sx
        sprite.yScale = pose.sy
        sprite.alpha = pose.alpha
    }

    /// The clip played once, its first key shown at once (so a hit stop holds it), then `after`.
    private func clipAction(_ clip: BattleClips.Clip) -> SKAction {
        let still = BattlePixels.reduceMotion
        setClipPose(clip.pose(at: 0, still: still))
        return .customAction(withDuration: clip.duration) { [weak self] _, elapsed in
            self?.setClipPose(clip.pose(at: TimeInterval(elapsed), still: still))
        }
    }

    /// Plays its `action` clip from now (`key` "attack", so a turn or another blow cancels it and it
    /// stands ready again); false without one. A defeat stays where it ends (faded out).
    @discardableResult
    func playClip(_ action: BattleClips.Action) -> Bool {
        guard let clip = clipSide?.clips[action], clip.duration > 0 else { return false }
        sprite.removeAction(forKey: "idle")
        sprite.removeAction(forKey: "attack")
        let play = clipAction(clip)
        let end: [SKAction] = action == .defeat ? [] : [.run { [weak self] in self?.restoreFacing() }]
        sprite.run(.sequence([play] + end), withKey: "attack")
        return true
    }

    /// A cast's clip: when the spell leaves from its start, or nil without one.
    @discardableResult
    func castFrames() -> TimeInterval? {
        guard playClip(.cast) else { return nil }
        return clipSide?.release ?? 0
    }
    private var chibiIdleFrame = 0
    private var chibiEyesShut = false

    private func showChibiIdle() {
        guard let chibi = cycle.chibi, sprite.action(forKey: "attack") == nil else { return }
        let frames = chibiEyesShut ? chibi.blink : chibi.idle
        let row = frames[chibiHeading.rawValue]
        if !row.isEmpty { sprite.texture = row[min(chibiIdleFrame, row.count - 1)] }
    }

    private var idleMotion: IdleMotion?
    private var idleDelay = TimeInterval.random(in: 0..<0.8)

    /// Stands idle facing the way it was placed: a monster's drawn idle (`WalkCycle.idle`), else its `motion`.
    private func startIdle() {
        sprite.removeAction(forKey: "idle")
        if let clip = clipSide?.clips[.idle], clip.duration > 0 {
            // The keyed idle (its squash and breath in the keys), looping.
            let loop = clipAction(clip)
            sprite.run(.sequence([.wait(forDuration: idleDelay), .repeatForever(loop)]), withKey: "idle")
        } else if cycle.chibi != nil {
            chibiIdleFrame = 0
            showChibiIdle()
            let step = SKAction.sequence([.wait(forDuration: cycle.chibi?.idleStep ?? ChibiMotion.idleTime), .run { [weak self] in
                guard let self else { return }
                chibiIdleFrame = (chibiIdleFrame + 1) % max(1, cycle.chibi?.idle.first?.count ?? 4)
                showChibiIdle()
            }])
            sprite.run(.sequence([.wait(forDuration: idleDelay), .repeatForever(step)]), withKey: "idle")
        } else if let idle = standingIdle, idle.count > 1 {
            sprite.run(.sequence([.wait(forDuration: idleDelay), .repeatForever(.animate(with: idle, timePerFrame: 0.45))]), withKey: "idle")
        } else if let idleMotion {
            sprite.run(idleMotion.action(height: sprite.size.height, delay: idleDelay), withKey: "idle")
        }
    }

    /// A monster's drawn attack (wind-up, strike, recover: `WalkCycle.attack`) over `windUp` and
    /// `strike`, the blow landing as the strike frame shows; then its idle again. Nothing without one.
    /// A keyed clip (`BattleClips`) plays at its own times: what it returns is how much longer than
    /// `windUp + strike` its blow takes to land (`hitMs`), for the move to wait first.
    @discardableResult
    func attackFrames(windUp: TimeInterval, strike: TimeInterval, toward: CGVector? = nil) -> TimeInterval {
        if hasClip(.attack) {
            let hit = clipSide?.hit ?? (windUp + strike)
            playClip(.attack)
            return max(0, hit - (windUp + strike))
        }
        if let art = cycle.chibi?.attack {
            let atRest = chibiHeading
            let heading = toward.map { ChibiHeading($0, keeping: atRest) } ?? atRest
            let frames = art[heading.rawValue]
            // Anticipation and strike fit the existing combat clock. The drawn recovery
            // follows the hit while the actor returns to its original position.
            let durations = [windUp / 2, windUp / 2, strike, 0.073, 0.073, 0.074]
            let poses = zip(frames, durations).flatMap { texture, duration -> [SKAction] in
                [.setTexture(texture), .wait(forDuration: duration)]
            }
            sprite.removeAction(forKey: "idle")
            sprite.run(.sequence(poses + [
                .run { [weak self] in self?.restoreFacing() },
            ]), withKey: "attack")
            return 0
        }
        guard let frames = (facesNorthwest ? cycle.northwest?.attack : nil) ?? cycle.attack?[facing],
              frames.count == 3 else { return 0 }
        sprite.removeAction(forKey: "idle")
        sprite.run(.sequence([
            .setTexture(frames[0]), .wait(forDuration: windUp),
            .setTexture(frames[1]), .wait(forDuration: strike + 0.12),
            .setTexture(frames[2]), .wait(forDuration: 0.14),
            .run { [weak self] in self?.restoreFacing() },
        ]), withKey: "attack")
        return 0
    }

    /// Whirlwind's pirouette: the fighter turns on the spot through each way its sheet faces (front,
    /// side, back, other side), `turns` times round, quickest halfway, and ends facing as it started.
    func pirouette(turns: Int, duration: TimeInterval) -> SKAction {
        let order: [Direction] = [.down, .left, .up, .right]
        let start = order.firstIndex(of: facing) ?? 0
        let quarters = CGFloat(turns * order.count)
        return .sequence([
            .customAction(withDuration: duration) { [weak self] _, elapsed in
                let t = min(1, elapsed / CGFloat(duration))
                let quarter = Int((t * t * (3 - 2 * t) * quarters).rounded())
                self?.show(facing: order[(start + quarter) % order.count])
            },
            .run { [weak self] in
                guard let self else { return }
                self.restoreFacing()
                if let weapon = self.sprite.childNode(withName: "weapon") as? SKSpriteNode {
                    GearArt.pose(weapon, facing: self.facing, height: self.sprite.size.height)
                }
            },
        ])
    }

    /// The fighter, and the weapon in hand, turned to `direction` for a moment (`facing` stays).
    private func show(facing direction: Direction) {
        let texture = cycle.standing(direction)
        guard sprite.texture !== texture else { return }
        sprite.texture = texture
        if let weapon = sprite.childNode(withName: "weapon") as? SKSpriteNode {
            GearArt.pose(weapon, facing: direction, height: sprite.size.height)
        }
    }

    /// The weapon in hand (drawn at the sprite's own scale).
    func setWeapon(_ weapon: ItemDef?) {
        if cycle.chibi == nil, let weapon, let node = GearArt.weapon(weapon, height: sprite.size.height) {
            sprite.addChild(node)
            GearArt.pose(node, facing: facing, height: sprite.size.height)
        }
    }

    var hasBow: Bool {
        guard let weapon = sprite.childNode(withName: "weapon") as? SKSpriteNode else { return false }
        return GearArt.isBow(weapon)
    }

    static let bowDrawTime: TimeInterval = 0.23

    func prepareBow(toward aim: CGPoint) -> SKSpriteNode? {
        guard let (weapon, _, _, unit) = weaponAtRest(), GearArt.isBow(weapon) else { return nil }
        let direction: Direction = aim.x >= position.x ? .right : .left
        show(facing: direction)
        GearArt.pose(weapon, facing: direction, height: sprite.size.height)
        let way = weapon.xScale
        let rest = weapon.position
        weapon.zPosition = 2
        let fullDraw = rest + CGVector(dx: 2 * unit * way, dy: 3 * unit)
        if UIAccessibility.isReduceMotionEnabled {
            weapon.position = fullDraw
            GearArt.bowPose(.full, on: weapon, height: sprite.size.height)
        } else {
            weapon.position = rest + CGVector(dx: unit * way, dy: 2 * unit)
            GearArt.bowPose(.half, on: weapon, height: sprite.size.height)
            weapon.run(.sequence([.wait(forDuration: 0.10), .run { [weak self, weak weapon] in
                guard let self, let weapon else { return }
                weapon.position = fullDraw
                GearArt.bowPose(.full, on: weapon, height: self.sprite.size.height)
            }]), withKey: "blow")
        }
        return weapon
    }

    func releaseBow() {
        guard let weapon = sprite.childNode(withName: "weapon") as? SKSpriteNode, GearArt.isBow(weapon) else { return }
        weapon.removeAction(forKey: "blow")
        GearArt.bowPose(.release, on: weapon, height: sprite.size.height)
        let snap: SKAction
        if UIAccessibility.isReduceMotionEnabled {
            snap = .wait(forDuration: 0.12)
        } else {
            let pixel = sprite.size.height / 48
            let lower = weapon.position + CGVector(dx: -pixel * weapon.xScale, dy: -pixel)
            snap = .sequence([.wait(forDuration: 0.06), .move(to: lower, duration: 0), .wait(forDuration: 0.06)])
        }
        weapon.run(.sequence([snap, .run { [weak self, weak weapon] in
            guard let self, let weapon else { return }
            self.restoreFacing()
            GearArt.pose(weapon, facing: self.facing, height: self.sprite.size.height)
        }]), withKey: "blow")
    }

    /// A blow with the weapon in hand (playtesting 2026-11-01: "their arm with weapon should move so
    /// it's more realistic they attack"): drawn back and up over `windUp`, brought down through the
    /// blow over `strike` (so it lands when the hit does), then back to rest, the body leaning into
    /// it. The arm is drawn into the body's sprite, so it's the weapon that moves, turning about the
    /// hand (its anchor is the grip, `GearArt.weapon`) as the hand rises and reaches forward. Nothing
    /// for one without a weapon (a monster, a companion).
    func swing(windUp: TimeInterval, strike: TimeInterval) {
        guard !hasBow, let held = weaponAtRest() else { return }
        let (weapon, way, rest, unit) = held
        let back = SKAction.group([.rotate(toAngle: 0.75 * way, duration: windUp),
                                   .move(to: rest + CGVector(dx: -1.5 * unit * way, dy: 2.5 * unit), duration: windUp)])
        back.timingMode = .easeOut
        let blow = SKAction.group([.rotate(toAngle: -1.25 * way, duration: strike),
                                   .move(to: rest + CGVector(dx: 3 * unit * way, dy: -unit), duration: strike)])
        blow.timingMode = .easeIn
        weapon.run(.sequence([back, blow, .wait(forDuration: 0.08), settle(to: rest)]), withKey: "blow")
        lean(back: 0.04 * way, into: -0.09 * way, windUp: windUp, strike: strike)
    }

    /// A staff (or any weapon) pointed at the foe as a bolt flies (a mage's plain attack): raised a
    /// little, thrust forward over `reach`, held for `hold`, then lowered.
    func thrust(reach: TimeInterval, hold: TimeInterval) {
        if cycle.chibi != nil {
            attackFrames(windUp: reach * 0.4, strike: reach * 0.6)
            return
        }
        guard let held = weaponAtRest() else { return }
        let (weapon, way, rest, unit) = held
        let raise = SKAction.group([.rotate(toAngle: 0.3 * way, duration: reach * 0.4),
                                    .move(to: rest + CGVector(dx: 0, dy: 2 * unit), duration: reach * 0.4)])
        raise.timingMode = .easeOut
        let point = SKAction.group([.rotate(toAngle: -0.8 * way, duration: reach * 0.6),
                                    .move(to: rest + CGVector(dx: 3 * unit * way, dy: 2 * unit), duration: reach * 0.6)])
        point.timingMode = .easeIn
        weapon.run(.sequence([raise, point, .wait(forDuration: hold), settle(to: rest)]), withKey: "blow")
        lean(back: 0.02 * way, into: -0.05 * way, windUp: reach * 0.4, strike: reach * 0.6, hold: hold)
    }

    /// The weapon in hand at rest (a blow cut short put back first), which way is forward for it
    /// (mirrored facing left or away: `GearArt.pose`), where it rests, and a pixel of the walk sheet.
    private func weaponAtRest() -> (SKSpriteNode, CGFloat, CGPoint, CGFloat)? {
        guard let weapon = sprite.childNode(withName: "weapon") as? SKSpriteNode else { return nil }
        weapon.removeAction(forKey: "blow")
        sprite.removeAction(forKey: "lean")
        GearArt.pose(weapon, facing: facing, height: sprite.size.height)
        weapon.zRotation = 0
        sprite.zRotation = 0
        // A turn's sense flips with the mirror (SpriteKit scales before it turns).
        return (weapon, weapon.xScale < 0 ? -1 : 1, weapon.position, sprite.size.height / 48)
    }

    private func settle(to rest: CGPoint) -> SKAction {
        let settle = SKAction.group([.rotate(toAngle: 0, duration: 0.2), .move(to: rest, duration: 0.2)])
        settle.timingMode = .easeInEaseOut
        return settle
    }

    /// The body leaning back as the weapon's drawn back, into the blow, then upright, turning about
    /// its feet (the sprite's anchor).
    private func lean(back: CGFloat, into: CGFloat, windUp: TimeInterval, strike: TimeInterval, hold: TimeInterval = 0.08) {
        let leanBack = SKAction.rotate(toAngle: back, duration: windUp)
        leanBack.timingMode = .easeOut
        let leanIn = SKAction.rotate(toAngle: into, duration: strike)
        leanIn.timingMode = .easeIn
        let upright = SKAction.rotate(toAngle: 0, duration: 0.22)
        upright.timingMode = .easeInEaseOut
        sprite.run(.sequence([leanBack, leanIn, .wait(forDuration: hold), upright]), withKey: "lean")
    }

    func setHealth(_ fraction: Double, mana: Double) {
        bar.fraction = CGFloat(fraction)
        bar.manaFraction = CGFloat(mana)
    }

    /// Beside the HP bar while they last: poison's purple drop, a crimson arrow down for lowered
    /// stats (a curse) and a blue arrow up for raised ones (Bless, Protection...).
    private let marks = SKNode()
    private var shownMarks = [0, 0, 0]

    /// Ice crystals frame the fighter's feet and edges, leaving the face visible.
    func setFrozen(_ frozen: Bool) {
        let existing = childNode(withName: "ice")
        guard frozen else {
            existing?.removeFromParent()
            return
        }
        guard existing == nil else { return }
        let sourceWidth = sprite.texture?.size().width ?? 48
        let side = sourceWidth <= 40 ? 40 : sourceWidth <= 48 ? 48 : 64
        let frames = BattlePixels.art("ice_\(side)", side, side, 4)
        let still = BattlePixels.reduceMotion
        let ice = BattlePixels.sprite(frames[still ? 3 : 0], scale: sprite.size.height / CGFloat(side), in: self)
        ice.anchorPoint = CGPoint(x: 0.5, y: 0)
        ice.name = "ice"
        ice.zPosition = 5
        BattlePixels.position(ice, at: .zero, in: self)
        addChild(ice)
        if !still { ice.run(.animate(with: frames, timePerFrame: PixelSpell.frameTime)) }
    }

    func setMarks(poison: Int, lowered: Int, raised: Int) {
        guard [poison, lowered, raised] != shownMarks else { return }
        shownMarks = [poison, lowered, raised]
        if marks.parent == nil {
            // Just past the bar plate's right end (its real drawn edge, not its nominal width), and
            // drawn over the bar and name plates (zPosition 5 000).
            marks.position = CGPoint(x: bar.calculateAccumulatedFrame().maxX + 9, y: bar.position.y)
            marks.zPosition = 5_100
            addChild(marks)
        }
        marks.removeAllChildren()
        var x: CGFloat = 0
        let kinds = [(poison, "poison"), (lowered, "lowered"), (raised, "raised")]
        for (rounds, art) in kinds where rounds > 0 {
            let texture = BattlePixels.art(art, 11, 13, 1)[0]
            let icon = BattlePixels.sprite(texture, scale: 1, in: marks)
            BattlePixels.position(icon, at: CGPoint(x: x, y: 0), in: marks)
            marks.addChild(icon)
            // The marks speak for themselves: no count of rounds left beside them.
            x += 15
        }
    }

    /// Eligible opponents show the warm rune; the rest of the time it's hidden (the user, 2026-12-02: "When it's not my
    /// turn to pick, the orange circles around the opponents can be hidden"), their contact shadow still under them.
    /// While a reference spell plays: the HP bar over its effects (they stand at 20 000), the target
    /// rune and ring hidden so the spell's ground replaces them rather than stacking on them.
    func liftBar(_ on: Bool) { bar.zPosition = on ? 29_000 : 0 }
    func hideRune(_ hidden: Bool) {
        opposingTargetRune?.isHidden = hidden
        ring?.isHidden = hidden
    }

    func setHighlighted(_ highlighted: Bool) {
        if let opposingTargetRune {
            opposingTargetRune.colorBlendFactor = 0
            opposingTargetRune.alpha = highlighted ? 1 : 0
            return
        }
        guard let ring else { return }
        ring.isAntialiased = !highlighted
        ring.strokeColor = highlighted ? UIColor(red: 1, green: 0.6, blue: 0.2, alpha: 0.95) : restStroke
        ring.lineWidth = highlighted ? 3 : 2
    }
}

extension Element {
    var color: UIColor {
        switch self {
        case .fire: UIColor(red: 1, green: 0.5, blue: 0.2, alpha: 1)
        case .water: UIColor(red: 0.35, green: 0.65, blue: 1, alpha: 1)
        case .wood: UIColor(red: 0.45, green: 0.85, blue: 0.35, alpha: 1)
        case .earth: UIColor(red: 0.75, green: 0.55, blue: 0.3, alpha: 1)
        case .metal: UIColor(red: 0.85, green: 0.85, blue: 0.9, alpha: 1)
        case .light: UIColor(red: 1, green: 0.95, blue: 0.55, alpha: 1)
        case .dark: UIColor(red: 0.6, green: 0.4, blue: 0.85, alpha: 1)
        case .neutral: .white
        }
    }
}
