import SpriteKit
import SwiftUI
import Testing
import UIKit
@testable import TalesOfDorlune

@MainActor
struct BattleMonsterArtTests {
    @Test(arguments: [
        "monster_black_kong", "monster_snowman", "monster_phantom", "monster_dream_phantom",
        "monster_ore_golem", "monster_wood_monkey",
        // Drawn on its own since 0.9.303, no longer a recolour of the Snowman's.
        "monster_snowman_shadow",
    ])
    func sidePosesUseNativeFrames(_ id: String) throws {
        let library = ArtLibrary.shared
        let sheet = try #require(library.artImage("motion_" + id)?.cgImage)
        try checkProfiles(of: library.walkCycle(id), against: sheet)
    }

    @Test(arguments: ["monster_black_kong_mint", "monster_phantom_frosted"])
    func recoloredMonstersUseTheirBaseProfiles(_ id: String) throws {
        let library = ArtLibrary.shared
        let derive = try #require(library.asset(id)?.derive)
        let base = try #require(library.artImage("motion_" + derive.from)?.cgImage)
        let sheet = try #require(Recolor.apply(derive.recolor, to: base))
        try checkProfiles(of: library.walkCycle(id), against: sheet)
    }

    @Test(arguments: [
        "monster_golden_hamster_light", "monster_wisp", "monster_red_bull", "monster_red_bull_black",
    ])
    func reportedEnemiesHaveFrontFrames(_ id: String) throws {
        let cycle = ArtLibrary.shared.walkCycle(id)
        let front = try #require(cycle.idle?[.down]?.first)
        let side = try #require(cycle.idle?[.right]?.first)
        #expect(cycle.standing(.down) === front)
        let size = Int(front.size().width)
        #expect(PixelImage.pixels(of: front.cgImage(), width: size, height: size)
                != PixelImage.pixels(of: side.cgImage(), width: size, height: size))
        #expect(cycle.attack?[.down]?.count == 3)
    }

    @Test func companionNorthwestUsesTheAuthoredIdleAndStrikePixels() throws {
        let library = ArtLibrary.shared
        let id = "monster_poison_skeleton_crimson"
        let derive = try #require(library.asset(id)?.derive)
        let base = try #require(library.artImage("motion_" + derive.from)?.cgImage)
        let sheet = try #require(Recolor.apply(derive.recolor, to: base))
        let size = sheet.width / 9
        let northwest = try #require(library.walkCycle(id).northwest)
        for (column, texture) in zip([0, 1, 6, 7, 8], northwest.idle + northwest.attack) {
            let cell = try #require(sheet.cropping(to: CGRect(x: column * size, y: 7 * size, width: size, height: size)))
            #expect(PixelImage.pixels(of: texture.cgImage(), width: size, height: size)
                    == PixelImage.pixels(of: cell, width: size, height: size))
            #expect(texture.filteringMode == .nearest)
        }
    }

    private func checkProfiles(of cycle: WalkCycle, against sheet: CGImage) throws {
        let side = sheet.width / 9
        #expect(cycle.size.width == cycle.size.height)
        for (facing, row) in [(Direction.right, 1), (.left, 3)] {
            let idle = try #require(cycle.idle?[facing])
            let attack = try #require(cycle.attack?[facing])
            let walk = cycle.frames(facing)
            #expect(idle.count == 2)
            #expect(walk.count == 4)
            #expect(attack.count == 3)
            #expect(cycle.standing(facing) === idle.first)

            for (column, texture) in (idle + walk + attack).enumerated() {
                let cell = try #require(sheet.cropping(to: CGRect(x: column * side, y: row * side,
                                                               width: side, height: side)))
                #expect(PixelImage.pixels(of: texture.cgImage(), width: side, height: side)
                        == PixelImage.pixels(of: cell, width: side, height: side))
                #expect(texture.filteringMode == .nearest)
            }
        }
    }
}

@MainActor
struct BattleLightTests {
    @Test func captureLabelAndBobbingArrowUseTheirOwnFootprints() {
        let preferred = CGPoint(x: 140, y: 70)
        let arrow = CGRect(x: -8, y: 0, width: 16, height: 18)
        let label = CGRect(x: -13, y: 22, width: 26, height: 13)
        let field = CGRect(x: 0, y: 0, width: 300, height: 180)
        let gapObstacle = CGRect(x: 138, y: 89, width: 4, height: 2)
        let labelObstacle = CGRect(x: 132, y: 96, width: 22, height: 16)
        #expect(BattleScene.targetMarkerPosition(near: preferred, footprints: [arrow, label],
                                                inside: field, plates: [gapObstacle], bodies: []) == preferred)
        let point = BattleScene.targetMarkerPosition(near: preferred, footprints: [arrow, label],
                                                     inside: field, plates: [labelObstacle], bodies: [])
        #expect(point != preferred)
        for element in [arrow, label] {
            let frame = element.offsetBy(dx: point.x, dy: point.y)
            #expect(field.contains(frame) && !frame.intersects(labelObstacle))
        }
    }

    @Test func targetMarkersClearNeighborPlatesAndTheWholeBob() {
        let field = CGRect(x: 0, y: 0, width: 240, height: 140)
        let preferred = CGPoint(x: 110, y: 90)
        let resting = CGRect(x: -9, y: 0, width: 18, height: 14)
        let envelope = resting.union(resting.offsetBy(dx: 0, dy: 5))
        let neighboringPlate = CGRect(x: 101, y: 105, width: 24, height: 12)
        let body = CGRect(x: 94, y: 55, width: 32, height: 32)
        #expect(!resting.offsetBy(dx: preferred.x, dy: preferred.y).intersects(neighboringPlate))
        let first = BattleScene.targetMarkerPosition(near: preferred, envelope: envelope, inside: field,
                                                     plates: [neighboringPlate], bodies: [body])
        let taken = envelope.offsetBy(dx: first.x, dy: first.y)
        let second = BattleScene.targetMarkerPosition(near: preferred, envelope: envelope, inside: field,
                                                      plates: [neighboringPlate, taken], bodies: [body])
        let other = envelope.offsetBy(dx: second.x, dy: second.y)
        #expect(field.contains(taken) && field.contains(other))
        #expect(!taken.intersects(neighboringPlate) && !other.intersects(neighboringPlate))
        #expect(!taken.intersects(body) && !other.intersects(body))
        #expect(!taken.intersects(other))
    }

    @Test func combatStripsKeepTheirFrameCountsAndClock() throws {
        let skills = Content.shared.skills.filter { $0.id != "bridge_of_light" }
        #expect(skills.count == 52)
        var flights = 0
        for skill in skills {
            let spell = try #require(PixelSpell.of(skill.id))
            #expect(spell.cast.count == 6)
            #expect(spell.impact.count == 8)
            if let flight = spell.fly {
                #expect(flight.count == 4 && spell.flyUp?.count == 4)
                flights += 1
            }
            #expect((spell.cast + spell.impact).allSatisfy { $0.filteringMode == .nearest })
        }
        #expect(flights == 14)
        #expect(PixelSpell.frameTime == 0.06)
    }

    @Test func staticLightKeepsTheThirdPoseAndDoesNotExtendTheEffect() throws {
        let key = "TALES_OF_DORLUNE_DEBUG"
        let previous = ProcessInfo.processInfo.environment[key]
        defer {
            if let previous { setenv(key, previous, 1) } else { unsetenv(key) }
        }
        let spell = try #require(PixelSpell.of("fire_bolt"))
        let from = CGPoint(x: 18, y: 24)
        let to = CGPoint(x: 190, y: 45)
        for reduced in [false, true] {
            setenv(key, reduced ? "stillfx" : "", 1)
            #expect(BattlePixels.reduceMotion == reduced)
            let stage = SKNode()
            let duration = PixelSpell.play(spell.cast, at: from, scale: 2, glow: .orange, in: stage)
            let core = try #require(stage.children.first as? SKSpriteNode)
            let halo = try #require(core.childNode(withName: "spellGlow") as? SKSpriteNode)
            #expect(duration == 0.36)
            #expect(core.texture === spell.cast[reduced ? 2 : 0])
            #expect(core.texture?.filteringMode == .nearest)
            #expect(halo.zPosition < 0 && halo.blendMode == .add && !halo.hasActions())
            #expect(halo.size.width <= 96 && halo.size.height <= 86)

            let travel = SKNode()
            #expect(spell.fly(from: from, to: to, scale: 2, duration: 0.3, glow: .orange, in: travel) == 0.3)
            #expect(travel.children.count == (reduced ? 0 : 1))
            if !reduced {
                #expect(travel.children.first?.childNode(withName: "spellGlow") != nil)
            }
            let plain = SKNode()
            #expect(BattlePixels.play(BattlePixels.spark, at: from, scale: 1, in: plain) == 0.24)
            #expect(plain.children.first?.childNode(withName: "spellGlow") == nil)
        }
    }

    @Test(arguments: ["fire_bolt", "stone_spike", "recovery"])
    func spellAccentsChangeOnlyTheImpactAtTheTwoSkillThresholds(skill: String) throws {
        let usual = try #require(PixelSpell.of(skill))
        let low = try #require(PixelSpell.of(skill, level: 2))
        let mid = try #require(PixelSpell.of(skill, level: 3))
        let beforeHigh = try #require(PixelSpell.of(skill, level: 4))
        let high = try #require(PixelSpell.of(skill, level: GameSession.maxSkillLevel))
        let capped = try #require(PixelSpell.of(skill, level: 10))
        #expect(low.impact[2] === usual.impact[2])
        #expect(mid.impact[2] !== usual.impact[2])
        #expect(mid.impact[2] === beforeHigh.impact[2])
        #expect(high.impact[2] !== mid.impact[2])
        #expect(high.impact[2] === capped.impact[2])
        for spell in [mid, high] {
            #expect(spell.cast[0] === usual.cast[0])
            #expect(spell.fly?.first === usual.fly?.first)
            #expect(spell.flyUp?.first === usual.flyUp?.first)
            #expect(spell.impact.count == usual.impact.count)
            #expect(spell.impact.allSatisfy { $0.filteringMode == .nearest && $0.size() == CGSize(width: 64, height: 64) })
            let stage = SKNode()
            #expect(PixelSpell.play(spell.impact, at: .zero, scale: 2, in: stage) == 0.48)
            #expect(stage.children.count == 1)
        }
    }

    @Test func approvedWorldAndBattleButtonArtResolvesFromTheBundle() {
        for icon in ["chat", "inventory", "menu"] {
            #expect(GameControlArt.approvedImage(icon, inBattle: false)?.cgImage?.width == 48)
        }
        for icon in ["attack", "auto", "bash", "capture", "close", "first_aid", "guard", "items", "more",
                     "pace", "power_strike", "run", "whirlwind"] {
            #expect(GameControlArt.approvedImage(icon, inBattle: true)?.cgImage != nil)
        }
        #expect(GameControlArt.approvedImage("holy_light", inBattle: true) == nil)
    }
}

@MainActor
struct BattlePresentationTests {
    @Test func opponentRuneKeepsNativeAlphaAndChangesOnlyTargetEmphasis() throws {
        let core = BattlePixels.choosingRune
        let warm = try #require(BattlePixels.targetRune)
        let cyanPixels = try #require(PixelImage.pixels(of: core.cgImage(), width: 64, height: 32))
        let warmPixels = try #require(PixelImage.pixels(of: warm.cgImage(), width: 64, height: 32))
        let alpha = stride(from: 3, to: warmPixels.count, by: 4)
        #expect(alpha.allSatisfy { cyanPixels[$0] == warmPixels[$0] })
        #expect(alpha.filter { warmPixels[$0] == 255 }.count == 526)
        #expect(warm.filteringMode == .nearest)
        let foe = Combatant(id: 8, side: .enemies, source: .wild("jelly"), name: "Jelly", art: "monster_jelly",
                            level: 1, element: .neutral, stats: Stats(hp: 40, attack: 10, defense: 8, speed: 10), hp: 40, mp: 0, skills: [], captureRate: 0)
        let actor = BattleActor(fighter: foe, art: .shared)
        let mark = try #require(actor.childNode(withName: "opposingTargetRune") as? SKSpriteNode)
        #expect(mark.position == .zero && abs(mark.alpha - 0.55) < 0.0001)
        actor.setHighlighted(true)
        #expect(mark.alpha == 1 && mark.colorBlendFactor == 0)
        actor.setHighlighted(false)
        #expect(abs(mark.alpha - 0.55) < 0.0001 && abs(mark.colorBlendFactor - 0.85) < 0.0001)
    }

    @Test func newCastWinsOverAnOlderDismissal() throws {
        let content = Content.shared
        let session = GameSession.newGame(name: "Cast fixture", raceID: "human")
        let hero = Combatant(id: 0, side: .party, source: .hero, name: "Hero", art: "player_walk",
                             level: 1, element: .neutral, stats: Stats(hp: 40, attack: 10, defense: 8, speed: 10), hp: 40, mp: 0, skills: [], captureRate: 0)
        let controller = BattleController(engine: BattleEngine(party: [hero], enemies: [], content: content), session: session)
        let localizer = Localizer.shared
        let original = localizer.language
        defer { localizer.choose(original, remember: false) }
        localizer.choose("it", remember: false)
        let spell = try #require(content.skill("beast_impact"))
        #expect(spell.name == "Dio dell'Impatto Bestiale")
        let first = controller.showCast(spell, caster: "Hero", rank: nil)
        let second = controller.showCast(spell, caster: "Companion", rank: nil)
        let third = controller.showCast(spell, caster: "Enemy", rank: "Epic")
        controller.dismissCast(first)
        controller.dismissCast(second)
        #expect(controller.castNotice?.id == third)
        #expect(controller.castNotice?.caster == "Enemy")
        #expect(controller.castNotice?.skill.name == spell.name)
        #expect(controller.castNotice?.rank == "Epic")
        controller.dismissCast(third)
        #expect(controller.castNotice == nil)
    }

    @Test func tabsFollowTheirVisibleOrderAndReduceMotionIsImmediate() {
        let order = ["Hero", "Skills", "Titles"]
        #expect(PageSlide.isForward(from: "Hero", to: "Titles", in: order) == true)
        #expect(PageSlide.isForward(from: "Titles", to: "Skills", in: order) == false)
        #expect(PageSlide.isForward(from: "Titles", to: "Missing", in: order) == nil)
        var selected = "Titles"
        let binding = Binding(get: { selected }, set: { selected = $0 })
        PageSlide().select("Hero", in: order, selection: binding, reduceMotion: true)
        #expect(selected == "Hero")
    }
}

@MainActor
struct PixelShadowTests {
    @Test func contactAndCloudHaveThreeNearestSampledTones() throws {
        for texture in [PixelShadow.contact, PixelShadow.cloud] {
            let image = texture.cgImage()
            let rgba = try #require(PixelImage.pixels(of: image, width: image.width, height: image.height))
            let alpha = stride(from: 3, to: rgba.count, by: 4).map { rgba[$0] }
            #expect(Set(alpha) == [0, 69, 143, 224])
            #expect(texture.filteringMode == .nearest)
            #expect(alpha[0] == 0)
            #expect(alpha[(image.height / 2) * image.width + image.width / 2] == 224)
        }
    }

    @Test func sceneryKeepsSunDirectionAndNightStrengthWithThreeTones() throws {
        let caster = CanopyPainter.Caster(foot: CGPoint(x: 32, y: 32),
                                        slices: [.init(dx: 0, up: 4, half: 10), .init(dx: 0, up: 16, half: 6)])
        func shade(_ dx: CGFloat, strength: Double) throws -> [UInt8] {
            let job = CanopyPainter.Job(left: 0, bottom: 0, side: 64, fall: CGVector(dx: dx, dy: 0),
                                       strength: strength, casters: [caster], walls: [], map: nil)
            return try #require(CanopyPainter.render(job))
        }
        let day = try shade(1, strength: 1)
        let night = try shade(1, strength: 0.3)
        let west = try shade(-1, strength: 1)
        func red(at x: Int, in bytes: [UInt8]) -> UInt8 { bytes[(31 * 64 + x) * 4] }
        #expect(red(at: 48, in: day) < red(at: 48, in: night))
        #expect(red(at: 48, in: day) < red(at: 48, in: west))
        #expect(red(at: 16, in: west) < red(at: 16, in: day))
        #expect(Set(stride(from: 0, to: day.count, by: 4).map { day[$0] }).count <= 4)
    }
}

@MainActor
struct BattleEnamelGaugeTests {
    @Test func enamelResourcesAndFillRanges() throws {
        let art = ArtLibrary.shared
        let chip = try #require(art.artImage("battle_level_enamel")?.cgImage)
        let meter = try #require(art.artImage("battle_meter_enamel")?.cgImage)
        #expect(chip.width == 32 && chip.height == 12)
        #expect(meter.width == 48 && meter.height == 14)

        for hasMana in [false, true] {
            let bar = HealthBar(width: 44, level: 100, mana: hasMana)
            let sprites = bar.children.compactMap { $0 as? SKSpriteNode }
            let backing = try #require(sprites.first { $0.zPosition == -1 })
            #expect(backing.texture?.filteringMode == .nearest)
            #expect(backing.size == CGSize(width: 48, height: hasMana ? 14 : 8))
            let fills = sprites.filter { $0.zPosition == 1 }
            #expect(fills.count == (hasMana ? 2 : 1))
            for fraction: CGFloat in [-0.25, 0, 0.4, 1, 1.5] {
                bar.fraction = fraction
                bar.manaFraction = fraction
                let expected = min(1, max(0, fraction)) * 44
                #expect(fills.allSatisfy { abs($0.size.width - expected) < 0.001 })
            }
        }
    }

    @Test func statusIconsClearTheLevelAndResourceGauge() throws {
        let content = Content.shared
        let monster = try #require(content.monster("jelly"))
        let fighter = Combatant(id: 20, side: .enemies, source: .wild(monster.id), name: monster.name,
                                art: monster.art, level: 100, element: .neutral, stats: Stats(hp: 100, mp: 80),
                                hp: 80, mp: 0, skills: [], captureRate: 0)
        let actor = BattleActor(fighter: fighter, art: .shared)
        actor.setMarks(poison: 3, lowered: 1, raised: 2)
        let status = try #require(actor.statusFrame)
        #expect(status.minX > actor.barFrame.maxX)
        actor.setMarks(poison: 0, lowered: 0, raised: 0)
        #expect(actor.statusFrame == nil)
    }
}

extension BattleEnamelGaugeTests {
    @Test(arguments: [CGSize(width: 390, height: 844), CGSize(width: 844, height: 390)])
    func ordinaryTargetArrowsClearCrowdedGaugesAndStatuses(_ size: CGSize) throws {
        let session = GameSession.newGame(name: "Gauge fixture", raceID: "human")
        GameSession.registerHero(session.data.hero, as: GameSession.heroArt)
        let content = session.content
        let jelly = try #require(content.monster("jelly"))
        let roster = ["dark_beetle", "fire_rat", "fire_rat", "dark_beetle", "mud_slime", "dark_beetle"]
        let foes = try roster.enumerated().map { index, id in
            let species = try #require(content.monster(id))
            return Combatant(id: index + 10, side: .enemies, source: .wild(id), name: species.name,
                             art: species.art, level: 48 + index, element: .neutral, stats: Stats(hp: 200, mp: 30),
                             hp: 200, mp: 30, skills: [], captureRate: 0)
        }
        let party = (0..<4).map { id in
            Combatant(id: id, side: .party, source: id == 0 ? .hero : .pet(UUID()),
                      name: "Ally \(id)", art: id == 0 ? GameSession.heroArt : jelly.art,
                      level: 100, element: .neutral, stats: Stats(hp: 200, mp: 30), hp: 84, mp: 0,
                      skills: [], captureRate: 0)
        }
        let engine = BattleEngine(party: party, enemies: foes, content: content, seed: 12)
        let controller = BattleController(engine: engine, session: session)
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        let scene = BattleScene(controller: controller, size: size, backdrop: nil)
        view.presentScene(scene)
        let stage = try #require(scene.children.first { $0.children.contains { $0 is BattleActor } })
        let actors = stage.children.compactMap { $0 as? BattleActor }
        #expect(actors.count == 10)
        let hero = try #require(actors.first { $0.fighterID == 0 })
        hero.setMarks(poison: 3, lowered: 2, raised: 1)
        scene.showTargets(foes.map(\.id))
        let arrows = stage.children.compactMap { $0 as? SKLabelNode }.filter { $0.attributedText?.string == "▼" }
        #expect(arrows.count == 6)
        let gaugesAndStatuses = actors.flatMap { [$0.barFrame, $0.statusFrame].compactMap { $0 } }
        for arrow in arrows {
            let travel = arrow.frame.union(arrow.frame.offsetBy(dx: 0, dy: 5))
            #expect(!gaugesAndStatuses.contains { travel.intersects($0) })
        }
    }
}
