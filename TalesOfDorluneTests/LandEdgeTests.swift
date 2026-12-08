import Foundation
import Testing
import SpriteKit
@testable import TalesOfDorlune

/// One land at a time (Jurgen, 2026-12-07; `LandEdge`, `ContinentScene.singleLand`): the dark at a
/// land's edge, where you come in over a road, and that no save is set down in the dark or over the
/// border.
@MainActor
struct LandEdgeTests {
    /// Black on the border, clear `fade` cells in, darker the nearer.
    @Test func theDarkDeepensTowardTheBorder() {
        #expect(LandEdge.darkness(distance: 0) == 1)
        #expect(LandEdge.darkness(distance: LandEdge.fade) == 0)
        #expect(LandEdge.darkness(distance: LandEdge.fade + 3) == 0)
        var last: CGFloat = 1
        for step in 1...10 {
            let dark = LandEdge.darkness(distance: LandEdge.fade * CGFloat(step) / 10)
            #expect(dark <= last)
            last = dark
        }
        #expect(LandEdge.darkness(distance: 1) > 0.5)
    }

    /// A chunk with another land along its west side: dark there, fading east, clear past `fade`; and
    /// none at all with no other land near.
    @Test func aChunksDarkFadesAwayFromTheBorder() throws {
        let side = 8, margin = LandEdge.margin, span = side + 2 * margin
        var foreign = [Bool](repeating: false, count: span * span)
        for row in 0..<span {
            for col in 0..<margin { foreign[row * span + col] = true }
        }
        let pixels = try #require(LandEdge.picture(side: side, foreign: foreign))
        let size = side * LandEdge.pixelsPerCell
        let row = size / 2
        func alpha(_ x: Int) -> UInt8 { pixels[(row * size + x) * 4 + 3] }
        #expect(alpha(0) > 200)
        #expect(alpha(0) >= alpha(size / 4))
        #expect(alpha(size / 4) >= alpha(size / 2))
        #expect(alpha(size - 1) == 0)
        #expect(LandEdge.picture(side: side, foreign: [Bool](repeating: false, count: span * span)) == nil)
    }

    /// The fog is the land's colour, not black: each pixel its tint scaled by its depth (premultiplied).
    @Test func theFogWearsTheLandsColour() throws {
        let side = 8, margin = LandEdge.margin, span = side + 2 * margin
        var foreign = [Bool](repeating: false, count: span * span)
        for row in 0..<span { for col in 0..<margin { foreign[row * span + col] = true } }
        let tint: (r: UInt8, g: UInt8, b: UInt8) = (200, 220, 180)
        let pixels = try #require(LandEdge.picture(side: side, foreign: foreign, tint: tint))
        let size = side * LandEdge.pixelsPerCell, index = (size / 2 * size) * 4
        let alpha = Double(pixels[index + 3]) / 255
        #expect(alpha > 0.8)
        #expect(abs(Double(pixels[index]) - 200 * alpha) <= 1)
        #expect(abs(Double(pixels[index + 1]) - 220 * alpha) <= 1)
        #expect(abs(Double(pixels[index + 2]) - 180 * alpha) <= 1)
    }

    /// Wherever a hero was saved by a border, of any land, they're set down on that land's own ground,
    /// out of the dark at its edge (`World.landing(for:in:margin:)`).
    @Test func noSaveIsSetDownInTheDarkOrOverTheBorder() throws {
        let world = World.continent()
        let content = Content.shared
        var checked = 0
        for def in content.maps {
            guard let land = world.land(def.id) else { continue }
            var index = 0
            for row in 0..<def.height {
                for col in 0..<def.width {
                    let cell = world.world(GridPoint(col: col, row: row), of: land)
                    guard world.land(at: cell)?.id == def.id else { continue }
                    let byBorder = [Edge.east, .west, .north, .south].contains { edge in
                        world.land(at: cell.stepped(edge)).map { $0.id != def.id } ?? false
                    }
                    guard byBorder else { continue }
                    index += 1
                    guard index % 7 == 0 else { continue }
                    let at = try #require(world.landing(for: cell, in: def.id, margin: ContinentScene.safeFromTheEdge),
                                          "\(def.id): nowhere to stand from \(cell)")
                    #expect(world.land(at: at)?.id == def.id, "\(def.id): \(cell) set down in \(world.land(at: at)?.id ?? "the sea")")
                    #expect(world.isWalkable(at))
                    let distance = LandEdge.distance(of: at) { other in world.land(at: other).map { $0.id != def.id } ?? false }
                    #expect(distance >= ContinentScene.safeFromTheEdge, "\(def.id): \(cell) set down \(distance) from the border")
                    checked += 1
                }
            }
        }
        print("🌑 EDGE rescue: \(checked) spots by borders checked")
        #expect(checked > 100)
    }

    /// Over every road out of Meadowbrook and its neighbours you come in on the road, on your own
    /// land's ground, out of the dark at its edge.
    @Test func overARoadYouArriveOnItOutOfTheDark() throws {
        let content = Content.shared
        let world = World.continent()
        var arrivals = 0
        for id in ["meadowbrook", "sunny_meadow", "northern_grassland", "pineapple_shore"] {
            let def = try #require(content.map(id))
            let map = WorldMap(def: def)
            let land = try #require(world.land(id))
            // One land at a time, as it's drawn (`ContinentScene.confine`).
            world.focus(on: id, shape: Continent.shape(of: def))
            for exit in def.exits where content.world[exit.to] != nil && exit.ship != true {
                let cell = try #require(ContinentScene.arrivalCell(in: map, from: exit.to), "\(id): no way in from \(exit.to)")
                #expect(map.isWalkable(cell), "\(id) from \(exit.to): \(cell) not walkable")
                let at = world.world(cell, of: land)
                #expect(world.land(at: at)?.id == id)
                let distance = LandEdge.distance(of: at) { other in world.land(at: other).map { $0.id != id } ?? false }
                #expect(distance >= LandEdge.fade - 1, "\(id) from \(exit.to): arrives \(distance) cells from the border")
                arrivals += 1
            }
        }
        #expect(arrivals >= 6)
    }
}
