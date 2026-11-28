import SpriteKit
import Testing
import UIKit
@testable import TalesOfDorlune

@MainActor
struct BattleMonsterArtTests {
    @Test func shadowApeUsesTheDrawnThreeQuarterFramesInBothBattleDirections() throws {
        let id = "monster_black_kong"
        let library = ArtLibrary.shared
        let sheet = try #require(library.artImage("motion_" + id)?.cgImage)
        let side = sheet.width / 9
        let battle = library.battleCycle(id)
        let world = library.walkCycle(id)
        #expect(battle.size == world.size)

        for (facing, battleRow, worldRow) in [(Direction.right, 4, 1), (.left, 5, 3)] {
            let idle = try #require(battle.idle?[facing])
            let attack = try #require(battle.attack?[facing])
            let walk = battle.frames(facing)
            #expect(idle.count == 2)
            #expect(walk.count == 4)
            #expect(attack.count == 3)
            #expect(battle.standing(facing) === idle.first)

            for (column, texture) in (idle + walk + attack).enumerated() {
                let cell = try #require(sheet.cropping(to: CGRect(x: column * side, y: battleRow * side,
                                                               width: side, height: side)))
                #expect(PixelImage.pixels(of: texture.cgImage(), width: side, height: side)
                        == PixelImage.pixels(of: cell, width: side, height: side))
                #expect(texture.filteringMode == .nearest)
            }
            let worldIdle = try #require(world.standing(facing))
            let worldCell = try #require(sheet.cropping(to: CGRect(x: 0, y: worldRow * side,
                                                                width: side, height: side)))
            #expect(PixelImage.pixels(of: worldIdle.cgImage(), width: side, height: side)
                    == PixelImage.pixels(of: worldCell, width: side, height: side))
        }
    }
}
