import UIKit

/// The app icon for the festive time of year: Halloween's all October and Christmas's all December (the
/// user's call, 2026-10-25: whole months, whatever the in-game seasons' own dates), Easter's while its
/// season runs (rewards.json `seasons`, `GameSession.season`), the usual one the rest of the year. Each is an
/// alternate icon in the asset catalog (AppIcon-<Season>, drawn by tools/season_icon_art.py; listed in
/// project.yml's ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES). iOS tells the player whenever the icon
/// changes, so it's only asked when the icon is wrong, and never in tests or debug launches, where that
/// notice would sit over the screenshots.
enum SeasonalIcon {
    /// The icon for `date`: October's and December's by the month, Easter's by its season (it moves
    /// every year); nil for the usual one (the New Year's party has none of its own).
    static func icon(on date: Date) -> String? {
        switch Calendar(identifier: .gregorian).component(.month, from: date) {
        case 10: return "AppIcon-Halloween"
        case 12: return "AppIcon-Christmas"
        default: return GameSession.season(on: date)?.season.id == "easter" ? "AppIcon-Easter" : nil
        }
    }

    /// The icons the player can pick in Settings > General (`AppIconPicker`): Classic (the usual one, nil to
    /// iOS) first, then the festive ones (the iOS App Designer for Jurgen, 2026-12-08). Each has a tile,
    /// IconTile-<name> in the asset catalog.
    static let choices: [(name: String, icon: String?)] = [
        ("Classic", nil), ("Christmas", "AppIcon-Christmas"), ("NewYear", "AppIcon-NewYear"),
        ("Halloween", "AppIcon-Halloween"), ("Easter", "AppIcon-Easter"),
    ]

    /// Set once the player picks an icon: from then on theirs stays, and the seasons no longer switch it.
    static let chosenKey = "appIconChosen"

    /// Shows `icon` (nil: Classic) and keeps it as the player's choice.
    static func choose(_ icon: String?) {
        UserDefaults.standard.set(true, forKey: chosenKey)
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != icon else { return }
        app.setAlternateIconName(icon) { _ in }
    }

    static func update(on date: Date = GameSession.today) {
        guard !UserDefaults.standard.bool(forKey: chosenKey) else { return }
        let environment = ProcessInfo.processInfo.environment
        guard environment["XCTestConfigurationFilePath"] == nil, (environment["TALES_OF_DORLUNE_DEBUG"] ?? "").isEmpty else { return }
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.applicationState == .active else { return }
        let wanted = icon(on: date)
        guard app.alternateIconName != wanted else { return }
        app.setAlternateIconName(wanted) { _ in }
    }
}
