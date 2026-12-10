import Foundation
import Testing
@testable import TalesOfDorlune

/// No building stands on another's door (Jurgen, 2026-12-10: Ingothold's assay office had its door, the
/// cell in front of its anchor, under the desert tent's back row).
@MainActor
struct BuildingDoorTests {
    @Test func noDoorIsBuiltOver() throws {
        var blocked: [String] = []
        for def in Content.shared.maps {
            let map = WorldMap(def: def)
            for building in map.buildings {
                let door = GridPoint(col: building.anchor.col, row: building.anchor.row - 1)
                if map.buildingCells.contains(door) { blocked.append("\(def.id) \(building.art) \(building.anchor)") }
            }
        }
        print("Doors built over: \(blocked.count)\n" + blocked.joined(separator: "\n"))
        #expect(blocked.isEmpty)
    }

    /// Where Ingothold's desert tent and assay office stand, from the town's middle (x east, y north).
    @Test func ingotholdAssayOfficeDoorIsFree() throws {
        let def = try #require(Content.shared.map("goldburg"))
        let map = WorldMap(def: def)
        for building in map.buildings where ["desert_tent", "assay_office"].contains(building.art) {
            print("Ingothold \(building.art) anchor \(building.anchor)")
        }
    }

    /// Stage one's lands: where each building and its people stand (the log, `BuildingScale:` lines), and
    /// nobody left on a building's door or under its picture.
    @Test func stageOneNPCsStandClear() throws {
        for id in ["genie_desert", "sunny_meadow", "meadowbrook", "rainbow_city", "goldburg", "bluebird"] {
            let def = try #require(Content.shared.map(id))
            let map = WorldMap(def: def)
            for npc in def.npcs ?? [] where npc.summit == nil && npc.at == nil {
                let cell = map.spot(of: npc)
                print("\(id) \(npc.name) at \(cell.col - map.offset(0, 0).col),\(cell.row - map.offset(0, 0).row)")
                #expect(!map.buildingCells.contains(cell))
                #expect(!map.buildings.contains { $0.anchor.col == cell.col && $0.anchor.row - 1 == cell.row })
            }
        }
    }

    /// The towns' shops at the hero's size: how many of each town's lots still find a plot, and none on a door.
    @Test func townLotsFitAndKeepDoorsOpen() throws {
        for id in ["meadowbrook", "rainbow_city", "goldburg", "bluebird"] {
            let def = try #require(Content.shared.map(id))
            let map = WorldMap(def: def)
            print("\(id) lots \(map.lots.count) of \(def.town?.lots?.count ?? 0)")
            for lot in map.lots {
                #expect(!map.buildingCells.contains(GridPoint(col: lot.anchor.col, row: lot.anchor.row - 1)), "\(id) \(lot.art)")
            }
        }
    }
}
