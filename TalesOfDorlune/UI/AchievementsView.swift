import SwiftUI
import UIKit

/// Which achievements the list shows.
private nonisolated enum AchievementShelf: String, CaseIterable {
    case all, earned, going

    var title: String {
        switch self {
        case .all: L("All")
        case .earned: L("Unlocked")
        case .going: L("In progress")
        }
    }
}

extension AchievementDef.Family {
    var title: String {
        switch self {
        case .story: L("Story")
        case .quests: L("Quests")
        case .growth: L("Growing up")
        case .exploration: L("Exploring")
        case .monsters: L("Monsters")
        case .battle: L("Battle")
        case .bosses: L("Bosses")
        case .companions: L("Companions")
        case .social: L("Friends and trade")
        case .daily: L("Every day")
        case .wealth: L("Gold")
        }
    }
}

/// The Quests window's Achievements page (content/achievements.json; the designer's review-01 row: the
/// badge on the left, the name, what it takes, and a bar with its count or the day it was earned).
/// Opening it counts every earned one as seen once you leave (their dots show while you look).
struct AchievementsSection: View {
    let session: GameSession
    @State private var shelf: AchievementShelf = DebugLaunch.achievementShelf.flatMap(AchievementShelf.init(rawValue:)) ?? .all
    /// The ones unseen when the page opened: their dots stay till it closes.
    @State private var unseen: Set<String> = []

    var body: some View {
        let all = session.content.achievements
        let earned = all.filter { session.hasEarned($0) }
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Unlocked {count} of {total} achievements", ["count": earned.count, "total": all.count]))
                    .font(HUDStyle.font(12))
                    .foregroundStyle(HUDStyle.textGold)
                GlossyBar(fraction: CGFloat(earned.count) / CGFloat(max(1, all.count)), color: HUDStyle.gold, height: GlossyBar.progress)
                SideScroll {
                    HStack(spacing: 6) {
                        ForEach(AchievementShelf.allCases, id: \.self) { kind in
                            FilterChip(title: kind.title, on: shelf == kind) { shelf = kind }
                        }
                    }
                }
            }
            let shown = all.filter { achievement in
                switch shelf {
                case .all: true
                case .earned: session.hasEarned(achievement)
                case .going: !session.hasEarned(achievement)
                }
            }
            if shown.isEmpty {
                EmptyNote(shelf == .earned ? L("Nothing unlocked yet. Quests, battles and exploring all count.")
                          : L("You've unlocked every achievement!"))
            }
            ForEach(AchievementDef.Family.allCases, id: \.self) { family in
                let rows = shown.filter { $0.family == family }
                if !rows.isEmpty {
                    let got = rows.filter { session.hasEarned($0) }.count
                    SectionTitle(text: family.title, detail: "\(got)/\(rows.count)")
                    GroupedRows(rows) { achievement in
                        AchievementRow(session: session, achievement: achievement, unseen: unseen.contains(achievement.id))
                    }
                }
            }
        }
        .onAppear {
            session.checkAchievements()
            unseen = Set(session.content.achievements.filter { session.isUnseen($0) }.map(\.id))
        }
        .onDisappear { session.markAchievementsSeen() }
    }
}

private struct AchievementRow: View {
    let session: GameSession
    let achievement: AchievementDef
    let unseen: Bool

    var body: some View {
        let earned = session.hasEarned(achievement)
        let progress = session.achievementProgress(achievement)
        HStack(alignment: .top, spacing: 12) {
            AchievementBadge(session: session, achievement: achievement, earned: earned, size: 56)
                .overlay(alignment: .topTrailing) {
                    if unseen { NoticeDot(size: 14).offset(x: 2, y: -2) }
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(achievement.name)
                    .font(HUDStyle.title(15))
                    .foregroundStyle(HUDStyle.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(achievement.text)
                    .font(HUDStyle.body(12))
                    .foregroundStyle(HUDStyle.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                if earned {
                    Text(earnedLine)
                        .font(HUDStyle.font(11))
                        .foregroundStyle(HUDStyle.textGold)
                } else if progress.need > 1 {
                    HStack(spacing: 8) {
                        GlossyBar(fraction: CGFloat(min(progress.have, progress.need)) / CGFloat(max(1, progress.need)),
                                  color: HUDStyle.skyBlue, height: GlossyBar.progress)
                        Text("\(min(progress.have, progress.need).formatted())/\(progress.need.formatted())")
                            .font(HUDStyle.font(11))
                            .monospacedDigit()
                            .foregroundStyle(HUDStyle.text)
                            .fixedSize()
                    }
                }
            }
        }
        .groupRow(gold: unseen)
        .accessibilityElement(children: .combine)
        .accessibilityValue(earned ? earnedLine : L("{have} of {need}", ["have": min(progress.have, progress.need), "need": progress.need]))
    }

    private var earnedLine: String {
        if let date = session.earnedDate(achievement) {
            return L("Unlocked {date}", ["date": date.formatted(date: .abbreviated, time: .omitted)])
        }
        // Earned the first time the game looked at an older save: when isn't known.
        return L("Unlocked")
    }
}

/// An achievement's badge: its own drawing where it has one (art/achievements, the designer's approved
/// review-01 medals, earned and locked drawn), else the game's existing art for it on a round plate,
/// provisional until its medal is drawn (greyed while locked).
struct AchievementBadge: View {
    let session: GameSession
    let achievement: AchievementDef
    let earned: Bool
    var size: CGFloat = 56

    var body: some View {
        let art = achievement.art ?? ""
        if art.hasPrefix("badge:"), let image = Self.badge(String(art.dropFirst(6)), earned: earned, size: size) {
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            ZStack {
                Circle().fill(HUDStyle.cardFoot)
                Circle().strokeBorder(Self.metal(achievement.tier), lineWidth: max(3, size * 0.07))
                provisional
                    .frame(width: size * 0.6, height: size * 0.6)
            }
            .frame(width: size, height: size)
            .saturation(earned ? 1 : 0)
            .opacity(earned ? 1 : 0.6)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var provisional: some View {
        let art = achievement.art ?? ""
        if art.hasPrefix("icon:"), let icon = GameIcon(rawValue: String(art.dropFirst(5))) {
            IconImage(icon, size: size * 0.6)
        } else if art.hasPrefix("sprite:") {
            SpriteImage(art: String(art.dropFirst(7)), size: size * 0.6)
        } else if art == "boss", let npc = achievement.target.flatMap({ session.content.npc($0) }),
                  let monster = npc.monster.flatMap({ session.content.monster($0) }) {
            SpriteImage(art: monster.art, size: size * 0.6)
        } else {
            IconImage(.star, size: size * 0.6)
        }
    }

    /// The ring's metal on a provisional badge: bronze, silver, gold.
    static func metal(_ tier: Int) -> Color {
        switch tier {
        case 3: Color(hex: 0xD9A21B)
        case 2: Color(hex: 0xA7AEB8)
        default: Color(hex: 0xB0703A)
        }
    }

    private static var cache: [String: UIImage] = [:]

    /// art/achievements/badge_<name>_<earned|locked>_<168|360>.png.
    static func badge(_ name: String, earned: Bool, size: CGFloat) -> UIImage? {
        let file = "badge_\(name)_\(earned ? "earned" : "locked")_\(size > 60 ? 360 : 168)"
        if let image = cache[file] { return image }
        guard let url = Bundle.main.url(forResource: file, withExtension: "png", subdirectory: "art/achievements"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache[file] = image
        return image
    }
}
