import SwiftUI

/// A little square badge with an icon on a tinted tile, like an inventory slot.
struct IconTile: View {
    let icon: GameIcon
    var tint: Color = .clear
    var size: CGFloat = 32
    /// Pixel art shown instead of the icon when there is some.
    var picture: UIImage? = nil
    /// In the carved item slot (`WoodSlot`, tools/hud_game_art.py; the user, 2026-11-28) instead of a
    /// tinted tile: an item's, in the Bag, a shop or on the hero.
    var wood = false

    /// The dark edge round it, thicker on a bigger tile.
    private var edge: CGFloat { max(1, (size * 0.035).rounded()) }

    var body: some View {
        if wood {
            woodSlot
        } else {
            tile
        }
    }

    private var woodSlot: some View {
        // A white slot fading to cream in a honey line, its shade under it (direction B, the user, 2026-12-05).
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [HUDStyle.cardTop, HUDStyle.cardFoot], startPoint: .top, endPoint: .bottom))
            .background(shape.fill(HUDStyle.paperShade).offset(y: 2))
            .overlay(shape.strokeBorder(HUDStyle.paperLine, lineWidth: 2))
            .frame(width: size, height: size)
            .overlay {
                if let picture {
                    Image(uiImage: picture)
                        .interpolation(picture.size.width > 64 ? .high : .none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size * 0.62, height: size * 0.62)
                } else {
                    IconImage(icon, size: size * 0.5)
                        .foregroundStyle(HUDStyle.ink)
                }
            }
            .accessibilityHidden(true)
    }

    private var tile: some View {
        RoundedRectangle(cornerRadius: size * 0.26)
            .fill(tint)
            .overlay(RoundedRectangle(cornerRadius: size * 0.26)
                .fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.22)], startPoint: .top, endPoint: .bottom)))
            // A dark edge round it, then its light rim just inside (playtesting 2026-10-31: "the items
            // should have a bit more border contrast"): on the windows' blue a pale rim alone washed out.
            .overlay(RoundedRectangle(cornerRadius: size * 0.26).strokeBorder(HUDStyle.ink.opacity(0.9), lineWidth: edge))
            .overlay(RoundedRectangle(cornerRadius: size * 0.26).inset(by: edge)
                .strokeBorder(.white.opacity(0.85), lineWidth: 1.5))
            .overlay(alignment: .top) {
                // Glossy top, like Fairyland Online's inventory icons.
                Capsule().fill(.white.opacity(0.28)).frame(height: size * 0.22).padding(.horizontal, size * 0.14).padding(.top, size * 0.08)
            }
            .overlay {
                if let picture {
                    // Pixel art stays crisp; the skills' icons, drawn as light at 128 pixels, smooth.
                    Image(uiImage: picture)
                        .interpolation(picture.size.width > 64 ? .high : .none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size * 0.84, height: size * 0.84)
                } else {
                    IconImage(icon, size: size * 0.6)
                        .foregroundStyle(.white)
                        .shadow(color: HUDStyle.ink.opacity(0.7), radius: 0, x: 0, y: 1)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ItemIcon: View {
    let item: ItemDef
    var size: CGFloat = 32
    /// How many there are: from two up, a blue badge in the top-right corner says so.
    var count = 1
    /// Better than what the hero has on in its slot (`GameSession.isUpgrade`): the gold arrow in the
    /// top-left corner.
    var upgrade = false

    var body: some View {
        let treasure = Content.shared.isTreasure(item.id)
        IconTile(icon: item.icon.flatMap(GameIcon.init) ?? .gift, size: size,
                 picture: item.art.flatMap(ArtLibrary.shared.artImage), wood: true)
            .overlay(alignment: .bottomLeading) {
                if treasure && size >= 28 { TreasureBadge(size: min(17, size * 0.36)).offset(x: -4, y: 4) }
            }
            .overlay(alignment: .topTrailing) {
                if count > 1 { CountBadge(count: count).offset(x: 5, y: -5) }
            }
            .overlay(alignment: .topLeading) {
                if upgrade { UpgradeBadge().offset(x: -5, y: -5) }
            }
    }
}

func inventoryTileSide(_ slot: CGFloat) -> CGFloat {
    max(1, slot - (slot >= 66 ? 4 : 2))
}

/// The light padded tile shared by the Inventory grid and the Hero's equipment ring.
struct PaddedItemTile: View {
    var item: ItemDef? = nil
    let size: CGFloat
    var artSize: CGFloat? = nil
    var empty = false
    var selected = false
    var dimmed = false
    var count = 1
    var upgrade = false
    var forTrade = false
    var compactUpgradeBadge = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }
    private var pictureSize: CGFloat { min(artSize ?? size - 18, size - 18) }

    var body: some View {
        shape
            .fill(empty ? HUDStyle.frameMid.opacity(0.36) : selected ? HUDStyle.plateLight : HUDStyle.plate)
            .overlay { shape.strokeBorder(selected ? HUDStyle.gold : HUDStyle.plateDark, lineWidth: 1) }
            .frame(width: size, height: size)
            .overlay {
                if let item {
                    picture(item)
                        .saturation(empty ? 0 : 1)
                        .opacity(empty ? 0.5 : dimmed ? 0.5 : 1)
                        .offset(y: 1)
                } else if empty {
                    Capsule().fill(HUDStyle.cream.opacity(0.26)).frame(width: 6, height: 1)
                }
            }
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text(count > 99 ? 99.formatted() + "+" : count.formatted())
                        .font(HUDStyle.font(10))
                        .monospacedDigit()
                        .foregroundStyle(HUDStyle.text)
                        .padding(.horizontal, 3)
                        .frame(minWidth: 19, minHeight: 18)
                        .background(Capsule().fill(HUDStyle.ink))
                        .offPaper()
                        .overlay { Capsule().strokeBorder(HUDStyle.cream.opacity(0.8)) }
                        .fixedSize()
                        .offset(x: 4, y: -4)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                if upgrade {
                    UpgradeBadge(size: compactUpgradeBadge ? 12 : 16)
                        .offset(x: -3, y: -4)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if forTrade {
                    GoldCoin(size: 11)
                        .padding(2)
                        .background(Circle().fill(HUDStyle.ink.opacity(0.85)))
                        .offPaper()
                        .padding(3)
                } else if let item, !empty, Content.shared.isTreasure(item.id) {
                    TreasureBadge(size: 14).padding(3)
                }
            }
            .overlay(alignment: .bottom) {
                if selected {
                    Capsule().fill(HUDStyle.ink.opacity(0.8))
                        .frame(width: 22, height: 2)
                        .padding(.bottom, 4)
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func picture(_ item: ItemDef) -> some View {
        if let art = item.art.flatMap(ArtLibrary.shared.trimmedArtImage) {
            Image(uiImage: art)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: max(1, pictureSize), height: max(1, pictureSize))
        } else {
            IconImage(item.icon.flatMap(GameIcon.init) ?? .gift, size: max(1, pictureSize * 0.75))
                .foregroundStyle(HUDStyle.ink)
        }
    }
}

/// The coins you carry, in their slot of the bag as RuneScape's pack shows them (playtesting
/// 2026-10-25): a pile that grows with the amount (`item_coins_1` to `_4`, tools/coin_art.py), the amount
/// in its top-left corner, yellow under 100,000, white under 10 million, green from there.
struct CoinsTile: View {
    let amount: Int
    var size: CGFloat = 32

    /// The pile for an amount: one coin, a few, a stack, a heap.
    static func art(for amount: Int) -> String {
        "item_coins_" + (amount < 5 ? "1" : amount < 100 ? "2" : amount < 10_000 ? "3" : "4")
    }

    var body: some View {
        IconTile(icon: .coins, tint: Color(red: 0.62, green: 0.48, blue: 0.24), size: size,
                 picture: ArtLibrary.shared.artImage(Self.art(for: amount)))
            .overlay(alignment: .topLeading) {
                Text(HUDStyle.short(amount))
                    .font(HUDStyle.mono(max(9, size * 0.2)))
                    .foregroundStyle(amount < 100_000 ? Color(red: 1, green: 0.95, blue: 0.2) : amount < 10_000_000 ? .white : Color(red: 0.3, green: 1, blue: 0.45))
                    .shadow(color: .black, radius: 0, x: 1, y: 1)
                    .padding(.leading, size * 0.08)
                    .padding(.top, size * 0.04)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("{gold} gold", ["gold": amount]))
    }
}

/// An amount of gold as Pixel Heroes shows it (playtesting 2026-10-26: "just a coin with numbers in a
/// pill"): the bag's coin (`item_coins_1`) over the left end of a dark pill, the amount in it in light
/// figures, the same on any backdrop. `size` is the figures' point size; `short` puts a big amount in
/// a few characters (`HUDStyle.short`), and `sign` goes before it ("+" for gold just won).
struct GoldPill: View {
    let amount: Int
    var size: CGFloat = 13
    var short = false
    var sign = ""

    var body: some View {
        // The carved pill (`WoodPill`): the bag's coin in its round socket, the amount in its groove.
        WoodPillBody(text: sign + (short ? HUDStyle.short(amount) : amount.formatted()), size: size) {
            if let chip = FairyHUD.chipIcon("coin") {
                ChipPicture(image: chip, nudge: FairyHUD.chipNudge("coin"))
            } else if let picture = ArtLibrary.shared.artImage(CoinsTile.art(for: 1)) {
                Image(uiImage: picture).resizable().interpolation(.none)
            } else {
                IconImage(.coins, size: size * 1.4).foregroundStyle(HUDStyle.textGold)
            }
        }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("{gold} gold", ["gold": amount]))
    }
}

/// Gold won, as a reward card shows it beside its EXP: the bag's coin and the amount in the card's
/// own lettering, with no pill round it (the user, 2026-11-18: "The coin doesn't need to show in
/// the label"). `coin`: the coin's size, a little smaller than EXP's star (`RewardStar`).
struct GoldReward: View {
    let amount: Int
    var coin: CGFloat = 22

    var body: some View {
        HStack(spacing: 6) {
            if FairyHUD.chipIcon("coin") != nil {
                GoldCoin(size: coin)
            } else {
                Group {
                    if let picture = ArtLibrary.shared.artImage(CoinsTile.art(for: 1)) {
                        Image(uiImage: picture).resizable().interpolation(.none)
                    } else {
                        IconImage(.coins, size: coin * 0.8).foregroundStyle(HUDStyle.textGold)
                    }
                }
                .frame(width: coin, height: coin)
                .shadow(color: .black.opacity(0.4), radius: 0, x: 0, y: 1)
            }
            Text("+" + amount.formatted())
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("{gold} gold", ["gold": amount]))
    }
}

/// Gold's coin beside an amount: the cartoon HUD's chip coin wherever it's in (Jurgen, 2026-12-08: "The coin
/// visual is still old here. Check everywhere for consistency"), else the old glyph.
struct GoldCoin: View {
    var size: CGFloat

    var body: some View {
        if let chip = FairyHUD.chipIcon("coin") {
            Image(uiImage: chip)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            IconImage(.coins, size: size)
        }
    }
}

/// EXP won's star on a reward card, bigger than the gold's coin beside it (the user, 2026-11-18).
struct RewardStar: View {
    var body: some View {
        IconImage(.star, size: 26).foregroundStyle(HUDStyle.exp)
    }
}

/// A pill like the gold's (`GoldPill`), a pixel-art picture (`art`, from art/sprites) hanging over its
/// left end in place of the coin: the world map's time of day and where you are (tools/hud_icon_art.py:
/// the user, 2026-11-11, "The top left pills should become the same as the coin pill").
struct ArtPill: View {
    /// The cartoon chips' own pictures for these (`FairyHUD.chipIcon`).
    private static let chips = ["pill_sun": "sun", "pill_moon": "moon", "pill_pin": "location_pin"]
    let art: String
    let text: String
    var size: CGFloat = 13
    /// Drawn when the picture is missing.
    var fallback: GameIcon = .star

    var body: some View {
        WoodPillBody(text: text, size: size) {
            if let chip = FairyHUD.chipIcon(Self.chips[art] ?? "") {
                ChipPicture(image: chip, nudge: FairyHUD.chipNudge(Self.chips[art] ?? ""))
            } else if let image = ArtLibrary.shared.artImage(art) {
                // In the chips the picture fills its place as the coin does (Jurgen's reference, 2026-12-08).
                Image(uiImage: image).resizable().interpolation(.none).scaledToFit()
                    .frame(maxWidth: FairyHUD.enabled ? .infinity : image.size.width,
                           maxHeight: FairyHUD.enabled ? .infinity : image.size.height)
            } else {
                IconImage(fallback, size: size * 1.4).foregroundStyle(HUDStyle.textGold)
            }
        }
    }
}

/// A cartoon chip's picture (`FairyHUD.chipIcon`), moved right by `nudge` of its height so its ink's
/// middle sits over the chip's end (`FairyHUD.chipNudge`).
struct ChipPicture: View {
    let image: UIImage
    let nudge: CGFloat

    var body: some View {
        GeometryReader { proxy in
            Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .offset(x: nudge * proxy.size.height)
        }
    }
}

/// A carved pill (`WoodThreeSlice.pill`, tools/hud_game_art.py; the user's pick, 2026-11-27): `picture` in
/// the round socket at its left and `text` in the groove after it. `size` controls the pill's
/// height and icon socket, with the figures set a point smaller.
struct WoodPillBody<Picture: View>: View {
    let text: String
    let size: CGFloat
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        if FairyHUD.enabled {
            FairyChip(text: text, size: size, picture: picture)
        } else {
            carved
        }
    }

    private var carved: some View {
        let height = (size * 2.3).rounded()
        return HStack(spacing: 0) {
            picture()
                .frame(width: height * 0.62, height: height * 0.62)
                .frame(width: height * 0.98, height: height)
            Text(text)
                .font(HUDStyle.mono(max(10, size - 1)))
                .monospacedDigit()
                // Cream on the pill's chocolate, in both looks (kit B).
                .foregroundStyle(FairyHUD.enabled ? FairyHUD.cream : HUDStyle.barText)
                .lineLimit(1)
                .fixedSize()
                // Leave clearance beyond the icon socket and before the right cap's leaf.
                .padding(.leading, (height * (FairyHUD.enabled ? 0.05 : 0.19)).rounded())
                .padding(.trailing, (height * 0.50).rounded())
        }
        .frame(height: height)
        .background {
            // Art Designer 2's blue capsule in the cartoon world (`FairyHUD`).
            if FairyHUD.enabled { FairyCapsule() } else { WoodThreeSlice.pill }
        }
    }
}

extension Rarity {
    /// Its name, as the item's card says it (`||item`: said of an item, `L`).
    var name: String {
        switch self {
        case .common: L("Common||item")
        case .uncommon: L("Uncommon||item")
        case .rare: L("Rare||item")
        case .epic: L("Epic||item")
        case .legendary: L("Legendary||item")
        }
    }

    /// The rarity label's colour on the item card.
    var color: Color? {
        switch self {
        case .common: nil
        case .uncommon: Color(red: 0.45, green: 0.86, blue: 0.42)
        case .rare: Color(red: 0.42, green: 0.7, blue: 1)
        case .epic: Color(red: 0.88, green: 0.5, blue: 0.94)
        case .legendary: Color(red: 1, green: 0.74, blue: 0.24)
        }
    }

}

/// Something better to wear: a gold arrow pointing up, on a badge like `CountBadge`.
struct UpgradeBadge: View {
    var size: CGFloat = 17

    var body: some View {
        IconImage(.arrowUp, size: size * 0.62)
            .foregroundStyle(HUDStyle.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(HUDStyle.gold))
            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
            .accessibilityLabel(L("Better than yours"))
    }
}

/// A quest treasure (`Content.questGiving`): sparkles on a rose badge, like `UpgradeBadge`.
struct TreasureBadge: View {
    var size: CGFloat = 17

    var body: some View {
        IconImage(.sparkles, size: size * 0.62)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(red: 0.86, green: 0.36, blue: 0.62)))
            .overlay(Circle().strokeBorder(HUDStyle.gold, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
            .accessibilityLabel(L("Quest treasure"))
    }
}

/// How many of an item there are, as a small blue badge with a white rim, like an app's badge.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(HUDStyle.font(10))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .frame(minWidth: 20, minHeight: 20)
            // Rose pink with a white rim, as an app's badge (direction B, the user, 2026-12-05).
            .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFF8FB1), HUDStyle.rosePink], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
            .fixedSize()
    }
}

struct SkillIcon: View {
    let skill: SkillDef
    var size: CGFloat = 32

    var body: some View {
        IconTile(icon: skill.icon.flatMap(GameIcon.init) ?? .sparkles, tint: tint, size: size,
                 picture: skill.art.flatMap(ArtLibrary.shared.artImage))
    }

    private var tint: Color { Color(uiColor: skill.tileColor) }
}

extension SkillDef {
    /// The colour behind a skill's icon: its element's, else its kind's.
    var tileColor: UIColor {
        if let element { return element.color }
        return switch kind {
        case .heal, .revive: UIColor(red: 0.3, green: 0.72, blue: 0.45, alpha: 1)
        case .buff: UIColor(red: 0.3, green: 0.55, blue: 0.85, alpha: 1)
        case .curse: UIColor(red: 0.45, green: 0.28, blue: 0.62, alpha: 1)
        case .field: UIColor(red: 0.85, green: 0.65, blue: 0.25, alpha: 1)
        case .magic: UIColor(red: 0.55, green: 0.42, blue: 0.9, alpha: 1)
        case .physical: UIColor(red: 0.85, green: 0.42, blue: 0.32, alpha: 1)
        }
    }
}
