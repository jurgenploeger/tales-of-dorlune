import UIKit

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

    static func update(on date: Date = GameSession.today) {
        UserDefaults.standard.removeObject(forKey: chosenKey)
        let environment = ProcessInfo.processInfo.environment
        guard environment["XCTestConfigurationFilePath"] == nil, (environment["TALES_OF_DORLUNE_DEBUG"] ?? "").isEmpty else { return }
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.applicationState == .active else { return }
        let wanted = icon(on: date)
        guard app.alternateIconName != wanted else { return }
        app.setAlternateIconName(wanted) { _ in }
    }
}
