import Foundation

/// Trial (2026-12-10): cartoon buildings drawn bigger, one uniform factor each, so a door reads about
/// 1.3x the hero, in the lands art/cartoon/lands.json `buildingScale.lands` lists and only in the
/// cartoon world. The footprint grows with it (`WorldMap.placeOwnBuildings`), the picture in
/// `LandPlan.planBuildings`. Elsewhere every factor is 1, so nothing moves.
nonisolated enum BuildingScale {
    private struct Table {
        var lands: Set<String> = []
        var scale: [String: Double] = [:]
    }

    private static let table: Table = {
        guard cartoonWorld,
              let url = Bundle.main.url(forResource: "lands", withExtension: "json", subdirectory: "art/cartoon"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let trial = json["buildingScale"] as? [String: Any] else { return Table() }
        let lands = Set(trial["lands"] as? [String] ?? [])
        let scale = (trial["scale"] as? [String: NSNumber] ?? [:]).mapValues(\.doubleValue)
        return Table(lands: lands, scale: scale)
    }()

    /// `DebugLaunch.cartoonWorld`, read here as it does (that one is the main actor's, and lands are laid
    /// out off it): in a debug launch the flag `cartoonworld` (`nobscale`: the trial off, for before shots), else Settings' Cartoon world.
    private static var cartoonWorld: Bool {
        let raw = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_DEBUG"] ?? ""
        let flags = Set(raw.split(separator: ",").map { String($0.split(separator: "=").first ?? "") })
        #if DEBUG
        if flags.contains("newgame") { return flags.contains("cartoonworld") && !flags.contains("nobscale") }
        #endif
        return UserDefaults.standard.object(forKey: "cartoonWorld") as? Bool ?? true
    }

    /// How much bigger `art` is drawn in `land`: 1 unless the trial covers both.
    static func factor(_ art: String, in land: String) -> Double {
        guard table.lands.contains(land) else { return 1 }
        return table.scale[art] ?? 1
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
