import SwiftUI

/// A town blacksmith: pick a weapon line or armour, see what each recipe needs, and forge it. Armour
/// (playtesting 2026-10-25: "I should be able to create armor with metals I have found") is the
/// metal and gem sets, plate, robe and hide: forged from what monsters drop, worn, sold or traded.
struct SmithPanel: View {
    let session: GameSession
    @Binding var reply: String?
    /// Tap a weapon for everything about it (who can use it, how it compares with yours).
    @Binding var info: ItemDef?
    @State private var line: String?
    @State private var motion = PageSlide()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct WeaponLine: Identifiable {
        /// Weapons are drawn in the hero's hand by their icon, so it also names the line; armour's is
        /// `armor`, every kind of it.
        let icon: String
        let name: String
        var id: String { icon }
    }

    private static var lines: [WeaponLine] { [
        WeaponLine(icon: "sword", name: L("Swords")), WeaponLine(icon: "axe", name: L("Axes")),
        WeaponLine(icon: "wand", name: L("Staffs")), WeaponLine(icon: "paw", name: L("Whips")),
        WeaponLine(icon: "armor", name: L("Armor")),
    ] }

    private static func belongs(_ item: ItemDef, to line: String) -> Bool {
        line == "armor" ? item.type == .armor : item.type == .weapon && item.icon == line
    }

    /// Starts on the line the hero's class fights with.
    private var defaultLine: String {
        switch session.data.hero.classID {
        case "mage": "wand"
        case "tamer": "paw"
        default: "sword"
        }
    }

    var body: some View {
        let chosen = line ?? defaultLine
        let level = session.data.hero.level
        // Around the hero's level: a little behind (to catch up) and a little ahead (to aim for).
        let shown = session.recipes.filter { !$0.type.isPaused && Self.belongs($0, to: chosen) && ($0.level ?? 1) >= level - 8 && ($0.level ?? 1) <= level + 5 }
        VStack(alignment: .leading, spacing: 8) {
            // The weapon lines in a row, each name whole, scrolling sideways when they don't all fit
            // (playtesting 2026-10-26: "If it doesn't fit, there should just be a horizontal scroll").
            SideScroll {
                HStack(spacing: 6) {
                    ForEach(Self.lines) { tab($0, chosen: chosen) }
                }
            }
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    if shown.isEmpty {
                        EmptyNote(L("Nothing to forge in this line at your level."))
                    }
                    // One group (`GroupedRows`), as every list is (the user, 2026-11-11).
                    GroupedRows(shown) { item in
                        SmithRecipeRow(session: session, item: item, reply: $reply, info: $info)
                    }
                }
                .pageSlide(chosen)
            }
            .clipped()
        }
        .environment(\.pageMotion, motion)
    }

    private func tab(_ option: WeaponLine, chosen: String) -> some View {
        Button {
            let selection = Binding(get: { line ?? defaultLine }, set: { line = $0 })
            motion.select(option.icon, in: Self.lines.map(\.id), selection: selection, reduceMotion: reduceMotion)
        } label: {
            Text(option.name)
                .lineLimit(1)
                .fixedSize()
        }
        .buttonStyle(PixelButtonStyle(tint: option.icon == chosen ? HUDStyle.gold : HUDStyle.dim, compact: true))
    }
}

private struct SmithRecipeRow: View {
    let session: GameSession
    let item: ItemDef
    @Binding var reply: String?
    @Binding var info: ItemDef?

    var body: some View {
        let ready = session.canCraft(item)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                // Tap it for everything about it (who can use it, how it compares with yours).
                Button { info = item } label: {
                    HStack(alignment: .top, spacing: 10) {
                        ItemIcon(item: item, size: 36)
                        details
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(L("Shows what it does and who can use it"))
                forge(ready: ready)
            }
            // Under the name, past the icon.
            Group {
                materials
                if let issue = session.equipIssue(item) {
                    Text(issue).font(HUDStyle.font(10)).foregroundStyle(HUDStyle.textOrange)
                }
            }
            .padding(.leading, 46)
        }
        .font(HUDStyle.font(12))
        // Gold when you have all it takes.
        .groupRow(gold: ready)
    }

    /// Forge, gold when you have all it takes; else greyed and faded, as a control you can't use yet
    /// looks, with why short and quiet under it ("Need 5 more", as the shop's "Need 30" under a price
    /// you can't pay), and in full for VoiceOver. Still tappable: the smith says what's missing.
    private func forge(ready: Bool) -> some View {
        let missing = session.ingredients(of: item).filter { $0.owned < $0.needed }
        let short = missing.reduce(0) { $0 + $1.needed - $1.owned }
        let list: String = missing.map { "\($0.material.name) ×\($0.needed - $0.owned)" }.joined(separator: ", ")
        return VStack(spacing: 3) {
            forgeButton(ready: ready)
                .opacity(ready ? 1 : 0.5)
                .accessibilityHint(ready ? "" : L("You still need {materials}", ["materials": list]))
            if !ready && short > 0 {
                Text(L("Need {count} more", ["count": short]))
                    .font(HUDStyle.font(10))
                    .monospacedDigit()
                    .foregroundStyle(HUDStyle.textDim)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
    }

    private func forgeButton(ready: Bool) -> some View {
        Button(L("Forge")) {
            if session.craft(item.id) {
                session.post(L("Forged a {item}!", ["item": item.name]), .reward)
                session.save()
                reply = L("Clang, clang… done! One {item}, fresh from the anvil.", ["item": item.name])
            } else {
                reply = L("You're missing some materials. Monsters out in the wilds drop them.")
            }
        }
        .buttonStyle(PixelButtonStyle(tint: ready ? HUDStyle.gold : HUDStyle.dim, compact: true))
        .fixedSize()
    }

    /// Name and level, and its stats.
    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L("{item}  ·  Lv {level}", ["item": item.name, "level": item.level ?? 1]))
            Text(item.stats?.bonusSummary ?? "").font(HUDStyle.font(10)).foregroundStyle(HUDStyle.textGreen)
        }
    }

    /// The materials it takes and how many you have of each, under the whole row and wrapping onto
    /// more lines as they need: four in a row squeezed each name into a column of letters. Tap one
    /// for its card, which says where it comes from (which monsters drop it, and where they live).
    private var materials: some View {
        WrapRows(spacing: 6) {
            ForEach(session.ingredients(of: item)) { part in
                Button { info = part.material } label: {
                    HStack(spacing: 3) {
                        ItemIcon(item: part.material, size: 16)
                        Text("\(part.material.name) \(part.owned)/\(part.needed)")
                            .lineLimit(1)
                            .foregroundStyle(part.owned >= part.needed ? HUDStyle.textGreen : HUDStyle.textDim)
                    }
                    // A small label, a full-size tap (`frame(minHeight:)`), as it's a button now.
                    .padding(.trailing, 4)
                    .frame(minHeight: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("{item}: you have {have} of {need}", ["item": part.material.name, "have": part.owned, "need": part.needed]))
                .accessibilityHint(L("Shows where it comes from"))
            }
        }
        .font(HUDStyle.font(10))
    }
}
