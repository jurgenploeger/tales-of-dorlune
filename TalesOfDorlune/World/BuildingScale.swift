import Foundation

/// Cartoon buildings at the hero's size (Jurgen, 2026-12-10): drawn bigger, one factor each, so a door reads
/// about 1.1x the hero, in the lands art/cartoon/building-scale.json `lands` lists and only in the cartoon
/// world. The footprint grows with it (`WorldMap.placeOwnBuildings`), the picture in `LandPlan.planBuildings`,
/// drawn sharp from its re-cut (tools/cartoon_building_scale.py: `density`, read by `ArtLibrary.sprite`
/// everywhere). Elsewhere every factor is 1, so nothing moves.
nonisolated enum BuildingScale {
    private struct Table {
        var lands: Set<String> = []
        var scale: [String: Double] = [:]
        var density: [String: Double] = [:]
        var rows: [String: Int] = [:]
    }

    private nonisolated(unsafe) static let file: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "building-scale", withExtension: "json", subdirectory: "art/cartoon"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return json
    }()

    private static let table: Table = {
        let density = (file["density"] as? [String: NSNumber] ?? [:]).mapValues(\.doubleValue)
        let rows = (file["rows"] as? [String: NSNumber] ?? [:]).mapValues(\.intValue)
        guard cartoonWorld else { return Table(density: density, rows: rows) }
        let lands = Set(file["lands"] as? [String] ?? [])
        let scale = (file["scale"] as? [String: NSNumber] ?? [:]).mapValues(\.doubleValue)
        return Table(lands: lands, scale: scale, density: density, rows: rows)
    }()

    /// `DebugLaunch.cartoonWorld`, read here as it does (that one is the main actor's, and lands are laid
    /// out off it): in a debug launch the flag `cartoonworld` (`nobscale`: the trial off, for before shots), else Settings' Cartoon world.
    private static var cartoonWorld: Bool {
        let raw = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_DEBUG"] ?? ""
        let flags = Set(raw.split(separator: ",").map { String($0.split(separator: "=").first ?? "") })
        #if DEBUG
        if flags.contains("newgame") { return flags.contains("cartoonworld") && !flags.contains("nobscale") }
        #endif
        return true
    }

    /// Open arches drawn face on that the hero walks through (Art Designer 1's review-03 `town_gate`, Emerald
    /// Road, 2026-12-12): its cartoon picture stands square to the screen, its pillars about 62 points either side
    /// of its foot, one cell each along the screen's row (`(+1, -1)` and `(-1, +1)` from its anchor), and its
    /// 80-point opening over the anchor cell. Only the pillars block; the anchor cell stays walkable, so whoever
    /// stands in it is drawn behind the arch's foot but clear of both pillars, and the lintel is over their head.
    /// In the cartoon world only (debug `off=openarch` keeps the old 3 × 2 block).
    static func isOpenArch(_ art: String) -> Bool {
        guard cartoonWorld, openArches.contains(art) else { return false }
        let raw = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_DEBUG"] ?? ""
        if raw.split(separator: ",").contains(where: { $0.hasPrefix("off=") && $0.dropFirst(4).split(separator: "+").contains("openarch") }) {
            return false
        }
        return Bundle.main.url(forResource: art, withExtension: "png", subdirectory: "art/cartoon/props") != nil
    }
    private static let openArches: Set<String> = ["town_gate"]
    /// The cells an open arch's pillars stand on, from its anchor.
    static let archPillars: [(dc: Int, dr: Int)] = [(1, -1), (-1, 1)]

    /// How much bigger `art` is drawn in `land`: 1 unless the trial covers both.
    static func factor(_ art: String, in land: String) -> Double {
        guard table.lands.contains(land) else { return 1 }
        return table.scale[art] ?? 1
    }

    /// Pixels a point in `art`'s cartoon picture (art/cartoon/props): 3, or its re-cut's finer grain.
    static func density(_ art: String) -> Double { table.density[art] ?? 3 }

    /// How many cells `art`'s picture stands at `factor` (from its foot), or nil if not measured.
    static func pictureRows(_ art: String, by factor: Double) -> Int? {
        guard let rows = table.rows[art], let scale = table.scale[art], scale > 0 else { return nil }
        return Int((Double(rows) * factor / scale).rounded(.up))
    }

    /// `footprint` grown by `factor`: as many more cells across and back, centred as before.
    static func grown(_ footprint: (columns: ClosedRange<Int>, rows: ClosedRange<Int>), by factor: Double)
        -> (columns: ClosedRange<Int>, rows: ClosedRange<Int>) {
        guard factor > 1 else { return footprint }
        let across = max(1, Int((Double(footprint.columns.count) * factor).rounded()))
        let back = max(1, Int((Double(footprint.rows.count) * factor).rounded()))
        return (-(across / 2)...((across - 1) / 2), 0...(back - 1))
    }
}
