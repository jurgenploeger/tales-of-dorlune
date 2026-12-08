import UIKit
import SwiftUI

/// The app icon for the festive time of year, switched by the game itself and never picked by the player
/// (Jurgen via the iOS App Designer, 2026-12-08: "The festive icons are never listed. They switch on by
/// themselves only in that time of year and switch back to the normal icon afterwards"):
///
///     Halloween   20 October to 1 November
///     Christmas   1 to 30 December
///     New Year    31 December to 2 January
///     Easter      Easter Sunday and three days either side (it moves every year)
///
/// the usual icon the rest of the year. Each is an alternate icon in the asset catalog (AppIcon-<Season>,
/// with its own dark and tinted looks; listed in project.yml's ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES).
/// Light, dark or tinted is the player's, set for every app on the Home Screen (Edit, Customize): an app
/// can't choose it, so Settings only says how (`AppIconNote`). iOS tells the player whenever the icon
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

    /// The tile Settings shows for the icon on the home screen now (IconTile-<name> in the asset catalog).
    static var currentTile: String {
        switch UIApplication.shared.alternateIconName {
        case "AppIcon-Christmas": "IconTile-Christmas"
        case "AppIcon-NewYear": "IconTile-NewYear"
        case "AppIcon-Halloween": "IconTile-Halloween"
        case "AppIcon-Easter": "IconTile-Easter"
        default: "IconTile-Classic"
        }
    }

    /// 0.9.325's picker kept a player's pick and stopped the seasons switching it; it's gone, so is that.
    private static let chosenKey = "appIconChosen"

    // MARK: Characters (debug flag `iconpicker`, the iOS App Designer for Jurgen, 2026-12-08)

    /// A face the player can pick for the icon. The seasons still dress it: with `festiveKey` on, during a
    /// season the icon is the character's own festive one (`festive`), and its normal one when it has none.
    /// Alternate icons are named AppIcon-<id> and AppIcon-<id>-<Season>; the default is the primary icon
    /// (nil to iOS) and keeps the existing AppIcon-<Season> sets.
    struct Character: Identifiable {
        let id: String
        /// IconTile-<tile> in the asset catalog, 60 points at 3x.
        let tile: String
        /// The alternate icon's name; nil for the primary icon.
        let icon: String?
        /// The season's name ("Christmas") to its alternate icon.
        let festive: [String: String]
        /// False while its art isn't in: shown only in a debug launch, greyed and not pickable.
        let ready: Bool

        var title: String {
            switch id {
            case "default": L("Hero")
            case "heroine": L("Heroine")
            case "heroine2": L("Heroine 2")
            default: L("Hero 2")
            }
        }
    }

    static let seasons = ["Halloween", "Christmas", "NewYear", "Easter"]

    /// The default first, then the characters. Placeholders stand in for Art Designer 2's two heroines and
    /// the third character until their icons are drawn; they never ship (`ready` false, debug only).
    static let characters: [Character] = [
        Character(id: "default", tile: "Classic", icon: nil,
                  festive: Dictionary(uniqueKeysWithValues: seasons.map { ($0, "AppIcon-\($0)") }), ready: true),
        Character(id: "heroine", tile: "Classic", icon: "AppIcon-heroine",
                  festive: previewFestive("heroine"),
                  ready: previewTile("heroine") != nil),
        Character(id: "heroine2", tile: "Classic", icon: "AppIcon-heroine2",
                  festive: previewFestive("heroine2"),
                  ready: previewTile("heroine2") != nil),
        Character(id: "hero2", tile: "Classic", icon: "AppIcon-hero2", festive: [:], ready: false),
    ]

    /// Art Designer 2's heroine icons (app-icons-female review 01, 2026-12-09), private development only: their
    /// 180-pixel previews read from the review folder at `TALES_OF_DORLUNE_ICONART` in a Debug launch, never
    /// bundled, so the picker shows them while iOS has no such icon to switch to (`isBundled`). Light only; the
    /// dark and tinted looks and the other seasons aren't drawn, so those fall back to the character's light icon.
    /// Their Halloween, New Year and Easter looks (review 02, 2026-12-09) come from a second review folder,
    /// `TALES_OF_DORLUNE_ICONART_SEASONS`, searched after the first; the same rules.
    private static let previewFolders: [String] = {
        guard DebugLaunch.isActive else { return [] }
        let environment = ProcessInfo.processInfo.environment
        return ["TALES_OF_DORLUNE_ICONART", "TALES_OF_DORLUNE_ICONART_SEASONS"].compactMap { key in
            guard let path = environment[key], FileManager.default.fileExists(atPath: path + "/previews") else { return nil }
            return path
        }
    }()

    /// A preview tile for AppIcon-<name>, 60 points at 3x, or nil.
    static func previewTile(_ name: String) -> UIImage? {
        for root in previewFolders {
            if let picture = UIImage(contentsOfFile: "\(root)/previews/AppIcon-\(name)-180px.png")?.cgImage,
               picture.width == 180, picture.height == 180 {
                return UIImage(cgImage: picture, scale: 3, orientation: .up)
            }
        }
        return nil
    }

    /// A previewed character's festive icons: each season whose preview is there.
    private static func previewFestive(_ id: String) -> [String: String] {
        Dictionary(uniqueKeysWithValues: seasons.compactMap { season in
            previewTile("\(id)-\(season)") == nil ? nil : (season, "AppIcon-\(id)-\(season)")
        })
    }

    /// The tile the picker shows: with the seasons on, on a festive day (debug `date=`), the character's
    /// festive look (a preview, or the default's IconTile-<Season>); else its own preview, else IconTile-<tile>.
    /// A season it has no look for shows its own light tile, as the home screen would.
    static func tileImage(_ character: Character, festive: Bool = Self.festive) -> Image {
        if festive, let season = season(on: GameSession.today), character.festive[season] != nil {
            if let preview = previewTile("\(character.id)-\(season)") { return Image(uiImage: preview) }
            if character.id == "default" { return Image("IconTile-\(season)") }
        }
        if let preview = previewTile(character.id) { return Image(uiImage: preview) }
        return Image("IconTile-\(character.tile)")
    }

    /// Whether iOS has this icon to switch to (nil, the primary, always): the previews aren't in the app.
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
        return characters.first { $0.id == id && $0.ready } ?? characters[0]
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
        if let character, character.ready { UserDefaults.standard.set(character.id, forKey: characterKey) }
        if let festive { UserDefaults.standard.set(festive, forKey: festiveKey) }
        let app = UIApplication.shared
        let icon = wanted(on: GameSession.today, character: Self.character, festive: Self.festive)
        guard app.supportsAlternateIcons, isBundled(icon), app.alternateIconName != icon else { return }
        app.setAlternateIconName(icon) { _ in }
    }

    static func update(on date: Date = GameSession.today) {
        UserDefaults.standard.removeObject(forKey: chosenKey)
        let environment = ProcessInfo.processInfo.environment
        guard environment["XCTestConfigurationFilePath"] == nil, (environment["TALES_OF_DORLUNE_DEBUG"] ?? "").isEmpty else { return }
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.applicationState == .active else { return }
        let wanted = wanted(on: date, character: character, festive: festive)
        guard isBundled(wanted), app.alternateIconName != wanted else { return }
        app.setAlternateIconName(wanted) { _ in }
    }
}
