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
