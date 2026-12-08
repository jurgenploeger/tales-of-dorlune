import SwiftUI
import UIKit

/// Art Designer 2's HUD (review-03, Jurgen's go for 0.9.325, 2026-12-08: the round buttons and the hero's
/// plate first): blue glass rings with cream pictures for every round button, in battle and on the HUD; the
/// hero's face in a gold ring on a blue pane, the level on a small gold ring, HP, MP and XP as bars; blue
/// capsule pills; the turn timer a gold line on a blue ring. Painted at 3 pixels a point (art/cartoon/hud,
/// `tools/cartoon_hud.py`). With the cartoon world (`DebugLaunch.cartoonWorld`); the debug flag `oldhud`
/// keeps the carved HUD beside it for comparison.
enum FairyHUD {
    static let enabled = DebugLaunch.cartoonWorld && !DebugLaunch.oldHUD

    // The review study's colours (review-03 render.py).
    static let cream = Color(red: 1, green: 0.957, blue: 0.847)
    static let gold = Color(red: 1, green: 0.855, blue: 0.471)
    static let track = Color(red: 0.141, green: 0.247, blue: 0.337)
    static let trackLine = Color(red: 0.502, green: 0.686, blue: 0.749)
    static let hp = Color(red: 0.580, green: 0.082, blue: 0.173)
    static let mp = Color(red: 0.082, green: 0.314, blue: 0.541)
    static let xp = Color(red: 0.510, green: 0.353, blue: 0.082)
    static let deep = Color(red: 0.071, green: 0.208, blue: 0.322)
    static let urgent = Color(red: 1, green: 0.45, blue: 0.4)

    /// The blank ring every button without a face of its own draws its picture on.
    static let ring = picture("ring")
    static let level = picture("level")
    static let pane = picture("pane")
    static let capsule = picture("capsule")
    /// The share of a ring's side its blue middle takes.
    static let middle: CGFloat = 0.66

    private static var faces: [String: UIImage] = [:]

    /// The face drawn for a button with its picture on it, where there is one: Attack, Guard and Items in
    /// battle; Chat, Bag and More on the HUD (More in battle too).
    static func face(_ icon: GameIcon, inBattle: Bool) -> UIImage? {
        let name: String? = switch (icon, inBattle) {
        case (.talk, false): "chat"
        case (.backpack, false): "bag"
        case (.more, _): "more"
        case (.sword, true): "attack"
        case (.backpack, true), (.heartPlus, true): "items"
        case (.shield, true): "guard"
        default: nil
        }
        guard enabled, let name else { return nil }
        if let face = faces[name] { return face }
        let face = picture(name)
        faces[name] = face
        return face
    }

    private static func picture(_ name: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/cartoon/hud"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data, scale: 3)
    }
}

/// A round button's face in the kit: its own face where it has one, else the blank ring with `picture` on
/// its blue middle.
struct FairyRoundFace<Picture: View>: View {
    let face: UIImage?
    let size: CGFloat
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        ZStack {
            if let face {
                Image(uiImage: face).resizable().interpolation(.high)
            } else {
                if let ring = FairyHUD.ring { Image(uiImage: ring).resizable().interpolation(.high) }
                picture()
                    .frame(width: size * RoundTile.inner, height: size * RoundTile.inner)
                    .scaleEffect(0.8)
                    .frame(width: size * FairyHUD.middle, height: size * FairyHUD.middle)
                    .clipShape(Circle())
                    .offPaper()
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
        .accessibilityHidden(true)
    }
}

/// The kit's blue capsule behind a pill, its round ends kept round at any height (drawn 44 points tall,
/// scaled to the pill's).
struct FairyCapsule: View {
    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let k = height / 44
            if let art = FairyHUD.capsule {
                Image(uiImage: art)
                    .resizable(capInsets: EdgeInsets(top: 0, leading: 22, bottom: 0, trailing: 22), resizingMode: .stretch)
                    .frame(width: max(44, proxy.size.width / k), height: 44)
                    .scaleEffect(k, anchor: .topLeading)
            } else {
                Capsule().fill(FairyHUD.mp)
            }
        }
    }
}

/// The kit's blue pane, nine-sliced: its 16-point corners kept, the rest stretched.
struct FairyPane: View {
    var body: some View {
        if let art = FairyHUD.pane {
            Image(uiImage: art)
                .resizable(capInsets: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16), resizingMode: .stretch)
        } else {
            RoundedRectangle(cornerRadius: 14).fill(FairyHUD.deep)
        }
    }
}

/// A number on the kit's small gold ring: the hero's level.
struct FairyLevelBadge: View {
    let level: Int
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            if let art = FairyHUD.level { Image(uiImage: art).resizable().interpolation(.high) }
            Text(verbatim: "\(level)")
                .font(HUDStyle.title(size * 0.43))
                .monospacedDigit()
                .foregroundStyle(FairyHUD.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: size * 0.58)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 1.5, x: 0, y: 1)
    }
}

/// A bar in the kit: a dark blue track in a light line, filled in its colour, its tag at the left and the
/// figures at the right, cream.
struct FairyBar: View {
    let tag: String
    let value: Int
    let maximum: Int
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let share: CGFloat = maximum > 0 ? min(1, max(0, CGFloat(value) / CGFloat(maximum))) : 0
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6).fill(FairyHUD.track)
                if share > 0 {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(LinearGradient(colors: [color.opacity(0.85), color], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(8, (proxy.size.width - 4) * share))
                        .padding(2)
                }
                RoundedRectangle(cornerRadius: 6).strokeBorder(FairyHUD.trackLine, lineWidth: 1.2)
            }
            .overlay {
                HStack(spacing: 2) {
                    Text(tag)
                    Spacer(minLength: 0)
                    Text(verbatim: "\(value)/\(maximum)").monospacedDigit()
                }
                .font(HUDStyle.font(11))
                .foregroundStyle(FairyHUD.cream)
                .shadow(color: .black.opacity(0.6), radius: 0, x: 0.5, y: 0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tag)
        .accessibilityValue("\(value) / \(maximum)")
    }
}

/// The hero's plate in the kit (review-03's study): the blue pane, the face in the gold ring at its top left
/// and the level on the small gold ring under it; the name and class in gold and the three bars beside them.
struct FairyHeroPlate: View {
    let face: UIImage
    let level: Int
    let name: String
    let detail: String
    let hp: (Int, Int)
    let mp: (Int, Int)
    let exp: (Int, Int)
    let glowing: Bool
    let width: CGFloat
    @State private var pulse = false

    static let height: CGFloat = 100
    private static let ring: CGFloat = 50
    private static let bar: CGFloat = 18

    var body: some View {
        let barsX: CGFloat = 12 + Self.ring + 6
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 2) {
                ZStack {
                    // The gold ring's middle is painted blue: the face goes over it, inside the ring's 0.7.
                    if let art = FairyHUD.level { Image(uiImage: art).resizable().interpolation(.high) }
                    AvatarImage(image: face, size: Self.ring * 0.7, inset: Self.ring * 0.04)
                        .background(Circle().fill(RadialGradient(colors: [HUDStyle.portrait, HUDStyle.portraitRim],
                                                                 center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: Self.ring * 0.4)))
                        .clipShape(Circle())
                }
                .frame(width: Self.ring, height: Self.ring)
                .shadow(color: glowing ? FairyHUD.gold.opacity(pulse ? 1 : 0.3) : .black.opacity(0.35),
                        radius: glowing ? 8 : 2, y: glowing ? 0 : 2)
                FairyLevelBadge(level: level, size: 30)
            }
            .frame(width: Self.ring)
            .padding(.leading, 12)
            .padding(.top, 9)
            VStack(alignment: .leading, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    identity(HUDStyle.title(13)).fixedSize()
                    identity(HUDStyle.title(11)).fixedSize()
                    identity(HUDStyle.font(10)).minimumScaleFactor(0.7)
                }
                .frame(height: 16, alignment: .leading)
                FairyBar(tag: L("HP"), value: hp.0, maximum: hp.1, color: FairyHUD.hp).frame(height: Self.bar)
                FairyBar(tag: L("MP"), value: mp.0, maximum: mp.1, color: FairyHUD.mp).frame(height: Self.bar)
                FairyBar(tag: L("XP"), value: exp.0, maximum: exp.1, color: FairyHUD.xp).frame(height: Self.bar)
            }
            .frame(width: width - barsX - 12, alignment: .leading)
            .padding(.leading, 6)
            .padding(.top, 10)
        }
        .frame(width: width, height: Self.height, alignment: .topLeading)
        .background(FairyPane())
        .onAppear {
            guard glowing else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private func identity(_ font: Font) -> some View {
        Text("\(Text(name).font(font))  \(Text(detail).font(HUDStyle.font(10)).foregroundStyle(FairyHUD.cream.opacity(0.85)))")
            .foregroundStyle(FairyHUD.gold)
            .lineLimit(1)
    }
}
