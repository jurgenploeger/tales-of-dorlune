import UIKit
import SwiftUI

/// The app icon: the character the player picks in Settings (the hero or the heroine, `characters`),
/// dressed for the festive time of year by the game itself, never picked as such (Jurgen via the iOS App
/// Designer, 2026-12-08: "The festive icons are never listed. They switch on by themselves only in that time
/// of year and switch back to the normal icon afterwards"; a switch turns the festive looks off):
///
///     Halloween   20 October to 1 November
///     Christmas   1 to 30 December
///     New Year    31 December to 2 January
///     Easter      Easter Sunday and three days either side (it moves every year)
///
/// the character's usual icon the rest of the year. Each is an alternate icon in the asset catalog
/// (AppIcon-<Season> with its own dark and tinted looks, AppIcon-<heroine>[-<Season>] light only; listed in
/// project.yml's ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES). Light, dark or tinted is the player's, set for
/// every app on the Home Screen (Edit, Customize): an app can't choose it, so Settings only says how. iOS tells the player whenever the icon
/// changes, so it's only asked when the icon is wrong, and never in tests or debug launches, where that
/// notice would sit over the screenshots.
enum SeasonalIcon {
    /// The icon for `date` in the local calendar; nil for the usual one.
    static func icon(on date: Date, calendar: Calendar = .current) -> String? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        switch (month, day) {
        case (10, 20...), (11, 1): return "AppIcon-Halloween"
        case (12, 31), (1, 1...2): return "AppIcon-NewYear"
        case (12, _): return "AppIcon-Christmas"
        default: break
        }
        let sunday = easterSunday(year)
        if let easter = gregorian.date(from: DateComponents(year: year, month: sunday.month, day: sunday.day)),
           let today = gregorian.date(from: DateComponents(year: year, month: month, day: day)),
           let apart = gregorian.dateComponents([.day], from: easter, to: today).day, abs(apart) <= 3 {
            return "AppIcon-Easter"
        }
        return nil
    }

    /// Easter Sunday in `year` (the Gregorian computus, Meeus/Jones/Butcher).
    static func easterSunday(_ year: Int) -> (month: Int, day: Int) {
        let a = year % 19, b = year / 100, c = year % 100, d = b / 4, e = b % 4
        let f = (b + 8) / 25, g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451
        return ((h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1)
    }

    /// 0.9.325's picker kept a player's pick and stopped the seasons switching it; it's gone, so is that.
    private static let chosenKey = "appIconChosen"

    // MARK: Characters (Settings > General > App icon; Jurgen, via the iOS App Designer, 2026-12-09)

    /// A face the player can pick for the icon. The seasons still dress it: with `festiveKey` on, during a
    /// season the icon is the character's own festive one (`festive`), and its normal one when it has none.
    /// Alternate icons are named AppIcon-<id> and AppIcon-<id>-<Season>; the default is the primary icon
    /// (nil to iOS) and keeps the existing AppIcon-<Season> sets.
    struct Character: Identifiable {
        let id: String
        /// The alternate icon's name; nil for the primary icon.
        let icon: String?
        /// The season's name ("Christmas") to its alternate icon.
        let festive: [String: String]

        var title: String {
            switch id {
            case "heroine": L("Heroine")
            case "hero-overhead": L("Hero, sword up")
            case "heroine-overhead": L("Heroine, sword up")
            default: L("Hero")
            }
        }

        /// IconTile-<name> in the asset catalog (60 points at 3x) for its icon, or its festive one in `season`.
        func tile(in season: String? = nil) -> String {
            let base = id == "default" ? "" : id
            guard let season, festive[season] != nil else { return id == "default" ? "IconTile-Classic" : "IconTile-\(id)" }
            return base.isEmpty ? "IconTile-\(season)" : "IconTile-\(base)-\(season)"
        }
    }

    static let seasons = ["Halloween", "Christmas", "NewYear", "Easter"]

    /// The default first, then Art Designer 2's heroine (app-icons-female review 01 and 02, approved
    /// 2026-12-09; her second look dropped the same day, Jurgen: "only the hero and heroine"; her hair the hero's ginger
    /// since 0.9.334, review-03-ginger; her tunic the hero's green since 0.9.335, review-04-tunic-overhead), and both again
    /// in the hero's other pose, the sword raised overhead (cartoon-app-icon revision-1 alternative-overhead, drawn
    /// for every season and for the heroine in review-04; Jurgen, 2026-12-09): light only, each with a look of her own for all four seasons. Their dark and tinted looks
    /// aren't drawn, so the Home Screen shows the light one in those too.
    static let characters: [Character] = [
        Character(id: "default", icon: nil,
                  festive: Dictionary(uniqueKeysWithValues: seasons.map { ($0, "AppIcon-\($0)") })),
        Character(id: "heroine", icon: "AppIcon-heroine",
                  festive: Dictionary(uniqueKeysWithValues: seasons.map { ($0, "AppIcon-heroine-\($0)") })),
        Character(id: "hero-overhead", icon: "AppIcon-hero-overhead",
                  festive: Dictionary(uniqueKeysWithValues: seasons.map { ($0, "AppIcon-hero-overhead-\($0)") })),
        Character(id: "heroine-overhead", icon: "AppIcon-heroine-overhead",
                  festive: Dictionary(uniqueKeysWithValues: seasons.map { ($0, "AppIcon-heroine-overhead-\($0)") })),
    ]

    /// Debug override only: a review folder of new icon art (`TALES_OF_DORLUNE_ICONART`, then
    /// `TALES_OF_DORLUNE_ICONART_SEASONS`), whose 180-pixel `previews/AppIcon-<name>-180px.png` the picker
    /// shows in place of the bundled tiles in a Debug launch, so new drawings can be seen before they're
    /// bundled. iOS still switches only to the icons in the app (`isBundled`).
    private static let previewFolders: [String] = {
        guard DebugLaunch.isActive else { return [] }
        let environment = ProcessInfo.processInfo.environment
        return ["TALES_OF_DORLUNE_ICONART", "TALES_OF_DORLUNE_ICONART_SEASONS"].compactMap { key in
            guard let path = environment[key], FileManager.default.fileExists(atPath: path + "/previews") else { return nil }
            return path
        }
    }()

    /// A preview tile for AppIcon-<name> from the debug override, 60 points at 3x, or nil.
    static func previewTile(_ name: String) -> UIImage? {
        for root in previewFolders {
            if let picture = UIImage(contentsOfFile: "\(root)/previews/AppIcon-\(name)-180px.png")?.cgImage,
               picture.width == 180, picture.height == 180 {
                return UIImage(cgImage: picture, scale: 3, orientation: .up)
            }
        }
        return nil
    }

    /// The tile the picker shows: with the seasons on, on a festive day (debug `date=`), the character's
    /// festive look; else its own. A debug override's preview wins over the bundled tile.
    static func tileImage(_ character: Character, festive: Bool = Self.festive) -> Image {
        let season = festive ? season(on: GameSession.today).flatMap { character.festive[$0] == nil ? nil : $0 } : nil
        let name = character.id == "default" ? season : (season.map { "\(character.id)-\($0)" } ?? character.id)
        if let name, let preview = previewTile(name) { return Image(uiImage: preview) }
        return Image(character.tile(in: season))
    }

    /// Whether iOS has this icon to switch to (nil, the primary, always).
    static func isBundled(_ icon: String?) -> Bool {
        guard let icon else { return true }
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any]
        return alternates?[icon] != nil
    }

    static let characterKey = "appIconCharacter"
    static let festiveKey = "appIconFestive"

    static var character: Character {
        let id = UserDefaults.standard.string(forKey: characterKey)
        return characters.first { $0.id == id } ?? characters[0]
    }

    static var festive: Bool { UserDefaults.standard.object(forKey: festiveKey) as? Bool ?? true }

    /// The season's name for `date` ("Christmas"), nil outside one.
    static func season(on date: Date, calendar: Calendar = .current) -> String? {
        icon(on: date, calendar: calendar).map { String($0.dropFirst("AppIcon-".count)) }
    }

    /// The icon that belongs on the home screen on `date` for this character and festive switch.
    static func wanted(on date: Date, character: Character, festive: Bool, calendar: Calendar = .current) -> String? {
        if festive, let season = season(on: date, calendar: calendar), let dressed = character.festive[season] {
            return dressed
        }
        return character.icon
    }

    /// Keeps the player's pick and puts the icon on the home screen now (iOS says so in its own alert).
    static func choose(_ character: Character? = nil, festive: Bool? = nil) {
        if let character { UserDefaults.standard.set(character.id, forKey: characterKey) }
        if let festive { UserDefaults.standard.set(festive, forKey: festiveKey) }
        let app = UIApplication.shared
        let icon = wanted(on: GameSession.today, character: Self.character, festive: Self.festive)
        guard app.supportsAlternateIcons, isBundled(icon), app.alternateIconName != icon else { return }
        app.setAlternateIconName(icon) { error in
            NSLog("SeasonalIcon: set %@ %@", icon ?? "primary", error.map { "failed: \($0.localizedDescription)" } ?? "ok")
        }
    }

    static func update(on date: Date = GameSession.today) {
        UserDefaults.standard.removeObject(forKey: chosenKey)
        if DebugLaunch.isActive, let id = DebugLaunch.setIcon, let picked = characters.first(where: { $0.id == id }),
           UIApplication.shared.applicationState == .active {
            choose(picked)
            return
        }
        let environment = ProcessInfo.processInfo.environment
        guard environment["XCTestConfigurationFilePath"] == nil, (environment["TALES_OF_DORLUNE_DEBUG"] ?? "").isEmpty else { return }
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.applicationState == .active else { return }
        let wanted = wanted(on: date, character: character, festive: festive)
        guard isBundled(wanted), app.alternateIconName != wanted else { return }
        app.setAlternateIconName(wanted) { _ in }
    }
}
