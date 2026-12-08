import Foundation

/// The weather on a map: picked from the map's `ambience.weather` weights in content/maps.json,
/// and changing every `spell` in-game hours (fifteen real minutes by day, four at night). Rain and
/// storms blow over in about a real minute and leave the rest of their spell grey. The same save on
/// the same map at the same hour always gets the same weather, so walking off and back doesn't
/// reroll it. `Sky` draws it, with the light of the time of day.
enum Weather: String, CaseIterable {
    case clear, cloudy, rain, storm, fog, snow

    /// In-game hours each spell of weather lasts.
    static let spell = 6
    /// Where a map doesn't say: mostly clear, sometimes cloudy, rainy or foggy.
    static let usual: [String: Double] = ["clear": 6, "cloudy": 2, "rain": 2, "fog": 1]

    /// Debug launches (`weather=rain`) set this to have it everywhere there's a sky.
    static var forced: Weather?

    /// The weather on `map` at `date`, or nil on a map with no sky (a cave, or `weather: {}`).
    /// With the weather switched off in Settings (`changing` false), it's always clear.
    static func on(_ map: MapDef, at date: Date = Date(), since start: Date?, changing: Bool = GameSettings.weather) -> Weather? {
        guard hasSky(map) else { return nil }
        if let forced { return forced }
        guard changing else { return .clear }
        let hours = GameClock.hours(at: date, since: start)
        let slot = Int(hours) / spell
        guard let weather = rolled(map, slot: slot) else { return nil }
        // A shower passes in a real minute: `dayPace` in-game hours by day, `nightPace` at night (a
        // spell starts at 0, 6, 12 or 18hr, so it's all day or all night). Then it stays grey.
        if weather == .rain || weather == .storm {
            let begun = Double(slot * spell)
            let shower = (6..<18).contains(Int(begun) % 24) ? GameClock.dayPace : GameClock.nightPace
            if hours - begun >= shower { return .cloudy }
        }
        return weather
    }

    /// Whether `map` has a sky to have weather under (not a cave, nor `weather: {}`).
    static func hasSky(_ map: MapDef) -> Bool {
        map.ambience?.darkness == nil && map.ambience?.weather?.isEmpty != true
    }

    /// The weather `map`'s spell number `slot` starts with: the one seeded roll `on` and the forecast
    /// both use, so what the forecast says is what comes (the user, 2026-12-08).
    static func rolled(_ map: MapDef, slot: Int) -> Weather? {
        let weights = (map.ambience?.weather ?? usual)
            .compactMap { entry in Weather(rawValue: entry.key).map { ($0, entry.value) } }
            .filter { $0.1 > 0 }
            .sorted { $0.0.rawValue < $1.0.rawValue }
        let total = weights.reduce(0) { $0 + $1.1 }
        guard total > 0 else { return nil }
        var rng = SeededRandom(text: "\(map.id)/weather/\(slot)")
        var roll = Double.random(in: 0..<total, using: &rng)
        for (kind, weight) in weights {
            roll -= weight
            if roll < 0 { return kind }
        }
        return weights.last?.0
    }

    /// The next `count` spells after the one going on at `date`: each one's starting hour on the
    /// clock (0, 6, 12 or 18) and its weather as it starts, exactly what `on` will say then. Empty on a
    /// map with no sky.
    static func forecast(_ map: MapDef, at date: Date = Date(), since start: Date?, count: Int = 4,
                         changing: Bool = GameSettings.weather) -> [(hour: Int, weather: Weather)] {
        guard hasSky(map) else { return [] }
        let slot = Int(GameClock.hours(at: date, since: start)) / spell
        return (1...max(1, count)).compactMap { step in
            let next = slot + step
            let weather: Weather? = forced ?? (changing ? rolled(map, slot: next) : .clear)
            return weather.map { ((next * spell) % 24, $0) }
        }
    }

    /// Its name, as the weather window shows it.
    var name: String {
        switch self {
        case .clear: L("Clear skies")
        case .cloudy: L("Cloudy")
        case .rain: L("Rain")
        case .storm: L("Thunderstorm")
        case .fog: L("Fog")
        case .snow: L("Snow")
        }
    }

    /// How much the clouds dim the light (multiplied into the time of day's colour).
    var shade: (r: Double, g: Double, b: Double) {
        switch self {
        case .clear: (1, 1, 1)
        case .cloudy: (0.88, 0.89, 0.92)
        case .rain: (0.76, 0.79, 0.86)
        case .storm: (0.6, 0.63, 0.72)
        case .fog: (0.93, 0.94, 0.96)
        case .snow: (0.9, 0.92, 0.97)
        }
    }

    /// How much of the wet weather's grey veil lies over the map (`Sky`): a flat slate sheet that
    /// mixes every colour toward it, so the land goes darker, cooler and less saturated as a whole and
    /// its light flatter (the user, 2026-12-03: a clear and a stormy afternoon side by side). Lit windows,
    /// flames and the HUD stand above it.
    var veil: Double {
        switch self {
        case .rain: 0.17
        case .storm: 0.27
        case .cloudy: 0.05
        case .clear, .fog, .snow: 0
        }
    }

    /// Whether the sun's flare and sunbeams still shine through.
    var sunny: Bool { self == .clear }
}
