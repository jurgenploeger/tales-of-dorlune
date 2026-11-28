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
