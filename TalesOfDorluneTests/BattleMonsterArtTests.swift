import SpriteKit
import Testing
import UIKit
@testable import TalesOfDorlune

@MainActor
struct BattleMonsterArtTests {
    @Test(arguments: [
        "monster_black_kong", "monster_snowman", "monster_phantom", "monster_dream_phantom",
        "monster_ore_golem", "monster_wood_monkey",
    ])
    func sidePosesUseNativeFrames(_ id: String) throws {
        let library = ArtLibrary.shared
        let sheet = try #require(library.artImage("motion_" + id)?.cgImage)
        try checkProfiles(of: library.walkCycle(id), against: sheet)
    }

    @Test(arguments: ["monster_black_kong_mint", "monster_snowman_shadow", "monster_phantom_frosted"])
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
