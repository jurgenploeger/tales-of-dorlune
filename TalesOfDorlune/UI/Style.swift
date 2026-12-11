import SpriteKit
import SwiftUI

extension Color {
    /// A colour from its hex code, as the brand's and the mock-ups' are written (0x3D251F).
    nonisolated init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

private nonisolated struct OnPaperKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether what's drawn here stands on a window's paper (`gameWindow`, `paperPanel`): text in
    /// `PaperInk` reads dark on it. Off again on what's set on the paper in a dark
    /// colour of its own (a button, a badge, a plate: `offPaper()`).
    nonisolated var onPaper: Bool {
        get { self[OnPaperKey.self] }
        set { self[OnPaperKey.self] = newValue }
    }
}

/// A text colour that follows what it stands on: `paper` on a window's cream paper, `glass` (the HUD's
/// light colours) off the paper (`HUDStyle.text`). One look only, light (Jurgen, 2026-12-07: no Dark Mode).
nonisolated struct PaperInk: ShapeStyle {
    let glass: Color
    let paper: Color

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        (environment.onPaper ? paper : glass).resolve(in: environment)
    }
    /// One colour on and off the paper alike (dark ink on a light plate, a fixed tint).
    static func fixed(_ color: Color) -> PaperInk { PaperInk(glass: color, paper: color) }
}

extension PaperInk {
    /// The paper's version of a HUD text colour passed along as a `Color` (a row's tint, a chat line's):
    /// `HUDStyle.text` for cream, `textGold` for gold and so on; any other colour as it is.
    @MainActor static func matching(_ color: Color) -> PaperInk {
        switch color {
        case HUDStyle.cream: HUDStyle.text
        case HUDStyle.dim: HUDStyle.textDim
        case HUDStyle.gold: HUDStyle.textGold
        case HUDStyle.green: HUDStyle.textGreen
        case HUDStyle.orange: HUDStyle.textOrange
        case HUDStyle.adventurer: HUDStyle.textAdventurer
        case HUDStyle.hostile: HUDStyle.textHostile
        default: fixed(color)
        }
    }
}

extension View {
    /// Text here stands on the paper (see `PaperInk`).
    func onPaper() -> some View { environment(\.onPaper, true) }
    /// Text here stands on something dark set on the paper (a chocolate plate, a glossy button), not the paper.
    func offPaper() -> some View { environment(\.onPaper, false) }

    /// A panel of the windows' paper in its honey frame behind this, `shape` (the HUD's small panels,
    /// a speech bubble), its text on the paper.
    func paperPanel(_ shape: some InsettableShape) -> some View {
        background(HUDStyle.panel(shape: shape)).onPaper()
    }

    /// The same as a window's shape.
    func paperPanel() -> some View { paperPanel(HUDStyle.windowShape) }
}

/// The game's look since 0.9.306, "Cream & Gold" (the user, 2026-12-05, after Fairyland Online's relaunch
/// page: "implement the new look", docs/ai-sprite-test/hud-b): windows of warm cream paper in a quilted frame
/// of golden honey, a chocolate title bar edged in gold, glossy sky-blue main buttons and rose-pink ones,
/// four-point gold sparkles. Light only: the game has no Dark Mode (Jurgen, 2026-12-07).
/// Text on the paper is dark brown, off it cream: `text`, `textDim`, `textGold`, `textGreen`
/// (`PaperInk`) follow whichever they stand on.
enum HUDStyle {
    static let cream = Color(red: 1, green: 0.97, blue: 0.88)
    static let gold = Color(red: 1, green: 0.84, blue: 0.28)
    /// Coins on the tan plates, where `gold` all but disappears.
    static let coin = Color(red: 0.93, green: 0.6, blue: 0.08)
    static let nameYellow = Color(red: 1, green: 0.95, blue: 0.35)
    static let hp = Color(red: 0.93, green: 0.22, blue: 0.2)
    static let mp = Color(red: 0.24, green: 0.52, blue: 0.95)
    static let exp = Color(red: 0.55, green: 0.88, blue: 0.3)
    static let green = Color(red: 0.6, green: 0.97, blue: 0.62)
    static let dim = Color(red: 1, green: 0.93, blue: 0.82).opacity(0.72)
    /// Deep brown, the carved wood's darkest: dark text on light buttons, outlines.
    static let ink = Color(red: 0.24, green: 0.14, blue: 0.05)
    static let orange = Color(red: 0.98, green: 0.52, blue: 0.16)
    /// A fight or another risky action's button (Fight!, Rematch!, Remove friend): the glossy capsule
    /// warmed red (`PixelButtonStyle`).
    static let danger = Color(red: 1, green: 0.55, blue: 0.5)
    /// The close button's lit top and shaded foot, either side of `orange`.
    static let closeLight = Color(red: 1, green: 0.75, blue: 0.4)
    static let closeDeep = Color(red: 0.75, green: 0.3, blue: 0.05)
    /// The dark track under a bar's fill (at 85%).
    static let barTrack = Color(red: 0.12, green: 0.07, blue: 0.04)

    // The golden honey of the windows' frames (#FFE1A1 to #F2BF63, edged #AE7D4F), direction B (the user, 2026-12-05).
    static let frameLight = Color(hex: 0xFFE1A1)
    static let frameMid = Color(hex: 0xF2BF63)
    static let frameDark = Color(hex: 0xAE7D4F)
    /// The windows' paper and the line round what's set on it (a card, a slot, a field): #E8C38A,
    /// and its shade under a raised one, #D9A35E.
    static let paperLine = Color(hex: 0xE8C38A)
    static let paperShade = Color(hex: 0xD9A35E)
    /// A card or slot on the paper: white fading to cream.
    static let cardTop = Color.white
    static let cardFoot = Color(hex: 0xFFF3CE)
    /// The chocolate of the title bar and the plates for titles (#8A6040 to #5E3D24).
    static let chocolate = [Color(hex: 0x8A6040),
                            Color(hex: 0x5E3D24)]
    /// The deepest line, round a button or a badge (#3D251F).
    static let outline = Color(hex: 0x3D251F)
    /// The glossy sky blue of a main button (`PixelButtonStyle`'s gold tint) and the rose pink of a risky
    /// or second one (its `danger`): their base colours, white text 4.7 : 1 on either.
    static let skyBlue = Color(hex: 0x1F6FE0)
    static let rosePink = Color(hex: 0xC9416D)

    /// Text on a window's paper or off it (`PaperInk`): dark on the cream paper, the old light colours
    /// anywhere off the paper (the HUD over the map, a dark plate). Each dark
    /// one 4.5 : 1 or more against the paper's palest and deepest cream (measured: text 12.5, dim 6.1,
    /// gold 5.2, green 5.8, orange 5.4).
    static let text = PaperInk(glass: cream, paper: Color(hex: 0x3D251F))
    static let textDim = PaperInk(glass: dim, paper: Color(hex: 0x765334))
    static let textGold = PaperInk(glass: gold, paper: Color(hex: 0x8A5A10))
    static let textGreen = PaperInk(glass: green, paper: Color(hex: 0x1F6B2A))
    static let textOrange = PaperInk(glass: orange, paper: Color(hex: 0xA8430A))
    /// Other adventurers' names (bots included) and red-named ones': the pale cyan and coral of their
    /// name tags off the paper, a deep blue and a brick red on it (Jurgen, 2026-12-09: pale cyan names on
    /// cream were unreadable; measured 8.2 : 1 and 6.7 : 1 on white, 7.4 and 6.0 on the cream foot).
    static let adventurer = Color(uiColor: Crowd.adventurerColor)
    static let hostile = Color(uiColor: Crowd.hostileColor)
    static let textAdventurer = PaperInk(glass: adventurer, paper: Color(hex: 0x1A4F8F))
    static let textHostile = PaperInk(glass: hostile, paper: Color(hex: 0xB0261F))
    static let plate = Color(red: 0.97, green: 0.88, blue: 0.64)
    static let plateDark = Color(red: 0.55, green: 0.41, blue: 0.18)
    /// A plate's lit top edge and its shaded foot.
    static let plateLight = Color(red: 1, green: 0.95, blue: 0.78)
    static let plateShade = Color(red: 0.86, green: 0.72, blue: 0.44)

    /// The light buttons' face (`PixelButtonStyle`, the title's round buttons) and the shine along
    /// their top: cream and white.
    static let buttonFace = cream
    static let buttonShine = Color.white

    /// Behind a face in a portrait circle: cream, fading to sky blue at the rim.
    static let portrait = Color(red: 0.98, green: 0.95, blue: 0.85)
    static let portraitRim = Color(red: 0.92, green: 0.8, blue: 0.6)

    /// The toolbar buttons' glossy blue, top to bottom (`FLIconButton`).
    static let tile = [
        Color(red: 0.62, green: 0.44, blue: 0.29),
        Color(red: 0.46, green: 0.31, blue: 0.2),
        Color(red: 0.33, green: 0.21, blue: 0.13),
    ]

    /// The title and loading screens' display lettering only, in SF Pro Rounded Heavy: the version
    /// on the title screen and a loading card's place name. Those screens keep the face the user
    /// approved with the logo (2026-11-30); nothing inside a game window uses it.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }

    /// Headlines and titles inside the game, in Allo Dorlune Bold: a window's title, a section's
    /// title, the tabs, a card's or a hero's name as its heading, banners and big numbers (a level
    /// badge). The user, 2026-11-30: consolidate in-game UI on Allo Dorlune, replacing the separate
    /// rounded title face there; the title and loading screens keep `display`. Labels stay in
    /// `font`, body copy in `body`.
    static func title(_ size: CGFloat) -> Font {
        // Dorlune Title, Fredoka cut at weight 640 (tools/title_font.py; direction B, the user, 2026-12-05).
        .custom("DorluneTitle-SemiBold", fixedSize: size)
    }

    /// Every other label (names in a row, buttons, prices, rewards, chips, notes on a control) in
    /// Allo Dorlune Bold (Allo at roundness 60 and weight 760, `tools/allo_font.py`; the user,
    /// 2026-11-20: "use it more throughout the app"). Headlines are in `title`.
    static func font(_ size: CGFloat) -> Font {
        .custom("AlloDorlune-Bold", fixedSize: size)
    }

    /// Body text: what people say, stories, descriptions, explanations and notes, in Allo Dorlune
    /// Body (weight 620; 560 until 2026-11-20, the user: "slightly thicker"; the user's pick from a
    /// mock-up, 2026-11-18). Scripts Allo lacks (Cyrillic, Chinese, Japanese, Korean) fall back to
    /// the system's font, letter by letter, in `font` and `body` alike.
    static func body(_ size: CGFloat) -> Font {
        .custom("AlloDorlune-Body", fixedSize: size)
    }

    /// For numbers only (amounts, counters, coordinates, a level on its own): names and other words,
    /// a number among them too, are in `font` (2026-10-26), with `.monospacedDigit()` where digits tick.
    static func mono(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .monospaced)
    }

    /// An amount in a few characters: in full below 10,000, then in thousands (12.3K, 457K),
    /// millions (1.45M) and billions (B), to three figures and rounded down, so it never shows
    /// more than you have. Numbers in `locale`'s way, like the HUD's others.
    static func short(_ amount: Int, locale: Locale = .autoupdatingCurrent) -> String {
        guard amount >= 10_000 else { return amount.formatted(.number.locale(locale)) }
        let (unit, suffix) = amount >= 1_000_000_000 ? (1_000_000_000, "B") : amount >= 1_000_000 ? (1_000_000, "M") : (1_000, "K")
        let whole = amount / unit
        let decimals = whole < 10 ? 2 : whole < 100 ? 1 : 0
        let scale = decimals == 2 ? 100 : decimals == 1 ? 10 : 1
        // Whole steps of the last figure shown, counted in integers (no rounding up in floating point).
        let value = Double(amount / (unit / scale)) / Double(scale)
        return value.formatted(.number.precision(.fractionLength(0...decimals)).locale(locale)) + suffix
    }

    static let bevel = LinearGradient(colors: [frameLight, frameMid, frameDark], startPoint: .top, endPoint: .bottom)

    /// A window's title bar (`WindowBar`): the bevel's light half only, so its foot stays clear of the
    /// glass under it (the user, 2026-11-11: "make the gradient less dark at the bottom, because now
    /// it almost looks like it merges with the darker bg below"). Ending in the bevel's dark, it was
    /// 1.1 : 1 against the glass's top; ending in its middle blue, 4.2 : 1.
    static let barGradient = LinearGradient(colors: chocolate, startPoint: .top, endPoint: .bottom)
    /// Lettering on the title bar: dark ink on its light blue (7.5 : 1 or more; white was 1.1 : 1 at
    /// its top, under the 3 : 1 large text needs, WCAG 1.4.3: "when the header just has a white
    /// title, the contrast is not enough").
    static let barText = Color(hex: 0xFFF4DF)
    /// Its 1-point shadow: a pale highlight under dark ink (pressed into the bar), a dark one under white.
    static let barTextShadow = Color(hex: 0x3D251F)

    /// The windows' paper, top to foot.
    static let glass = LinearGradient(
        colors: [glassTopLight,
                 glassFootLight],
        startPoint: .top, endPoint: .bottom
    )
    /// The glass at a window's top, solid: the tab you're on (`PageTabs`) is the window's own glass.
    static let glassTop = glassTopLight
    /// The glass at a window's foot, solid: what lies over the foot of a window is its own blue
    /// (the chat's bar, `ChatView`).
    static let glassFoot = glassFootLight
    // The windows' paper: warm cream fading warmer toward its foot (#FFFEF8 to #FFF0CB).
    private static let glassTopLight = Color(hex: 0xFFFEF8)
    private static let glassFootLight = Color(hex: 0xFFF0CB)

    /// Every window's corners: round and smooth (continuous, as iOS draws its own), 22 points
    /// (playtesting 2026-10-26: at 10 everything felt too sharp).
    /// How far in from a window's sides its content stands: as far as its title (`WindowTitle`), so
    /// everything lines up under it (the user, 2026-11-16: "Make sure that the paddings inside every
    /// modal window in the game is the same. It should align with the title in the header").
    static let windowInset: CGFloat = 22
    /// A card's or small panel's own room inside its edge (the player card, Jurgen, 2026-12-09).
    static let cardInset: CGFloat = 16
    /// Room above and below a title on a window's bar (`WindowTitle`), more above where the frame covers it.
    static let barTitleTop: CGFloat = 16
    static let barTitleBottom: CGFloat = 11
    /// Every window's title bar is this tall, with or without tabs (they stand in a row of their own under
    /// it, `PageTabs`), in either orientation, so the title, the close button and the page under it never
    /// move from one window to the next (Jurgen, 2026-12-11).
    static let headerHeight: CGFloat = 48
    static let windowRadius: CGFloat = 22
    /// A window's shape.
    static var windowShape: RoundedRectangle { RoundedRectangle(cornerRadius: windowRadius, style: .continuous) }
    /// The HUD's own small panels (the faces' stats, the party): as smooth, less round.
    static var hudPanelShape: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }

    /// A deep-blue glass window with a glossy light-blue bevel, as a background. A window with a
    /// title or tabs along its top uses `gameWindow()` instead, so its close button goes over the corner.
    static var panel: some View {
        windowShape
            .fill(glass)
            .overlay(WoodFrame())
            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
    }

    /// The same window in another shape (a speech bubble's), its bevel running all the way round.
    static func panel(shape: some InsettableShape) -> some View {
        shape
            .fill(glass)
            .overlay(HoneyFrame(shape: shape, width: 5))
            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
    }

    /// The HUD menu's face (the round menu button, its panel, the sort panel: `ItemSortMenu`): the
    /// HUD's blue tile with its bevel.
    static func panelSurface(_ shape: some InsettableShape) -> some View {
        // A card of the paper in a honey line, its shade under it (direction B, the user, 2026-12-05); what's
        // on it reads as on the paper (`onPaper()` on the content).
        shape
            .fill(LinearGradient(colors: [HUDStyle.cardTop, HUDStyle.cardFoot], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(HUDStyle.frameMid, lineWidth: 2))
            .shadow(color: HUDStyle.outline.opacity(0.35), radius: 4, x: 0, y: 2)
    }

    /// A window's frame, the same on every window and dialog: the glossy light-blue bevel with a
    /// dark inner edge, and a faint white line inside
    /// that catches the light on the glass. 4 pt in all, like the frame before it.
    static func frame(_ shape: some InsettableShape) -> some View {
        ZStack {
            shape.strokeBorder(bevel, lineWidth: 3)
            shape.inset(by: 2).strokeBorder(frameDark.opacity(0.85), lineWidth: 1)
            shape.inset(by: 3).strokeBorder(.white.opacity(0.22), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }

    /// Tan info plate (like Fairyland Online's calendar and coordinates boxes).
    static var plateBackground: some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(LinearGradient(colors: [plateLight, plate, plateShade], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(plateDark, lineWidth: 1.5))
    }
}

/// A toast: one short message, cream on a dark rounded plate. The battle's line of
/// what just happened (`BattleView`) and the map's (`WorldHUD`'s GameToasts) are the same, so every
/// message the game pops up looks alike (playtesting 2026-10-24: black pills down the right on the map).
struct ToastLabel: View {
    let text: String

    // The plate from before the carved wood (the user, 2026-12-03: "The toasts should go back to the
    // pre-HUD style"): ink at 78% in a continuous round, as 0.9.266 and earlier had it.
    var body: some View {
        Text(text)
            .font(HUDStyle.font(12))
            .foregroundStyle(HUDStyle.text)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(HUDStyle.ink.opacity(0.78)))
            .offPaper()
    }
}

/// Glossy Fairyland Online-style bar: coloured fill with a white shine, dark inset track.
struct StatBar: View {
    let label: String
    let value: Int
    let maximum: Int
    let color: Color
    var labelWidth: CGFloat = 28
    var height: CGFloat = 11
    var showsNumbers = true
    /// The label's and the numbers' sizes (bigger on the Character screen).
    var labelSize: CGFloat = 10
    var numberSize: CGFloat = 8
    /// What it says over the bar in place of value/maximum (how full an EXP bar is at the level cap).
    var caption: String? = nil

    private var fraction: CGFloat {
        maximum > 0 ? min(1, max(0, CGFloat(value) / CGFloat(maximum))) : 0
    }

    var body: some View {
        HStack(spacing: 6) {
            if !label.isEmpty {
                Text(label)
                    .frame(width: labelWidth, alignment: .leading)
            }
            GlossyBar(fraction: fraction, color: color, height: height)
                .overlay {
                    if showsNumbers {
                        Text(caption ?? "\(value)/\(maximum)")
                            .font(HUDStyle.mono(numberSize))
                            .foregroundStyle(.white)
                            .shadow(color: .black, radius: 0, x: 1, y: 1)
                    }
                }
        }
        .font(HUDStyle.font(labelSize))
        .foregroundStyle(HUDStyle.text)
        .animation(.easeOut(duration: 0.25), value: value)
    }
}

struct GlossyBar: View {
    let fraction: CGFloat
    let color: Color
    var height: CGFloat = 11

    /// How tall a progress bar is (a quest's, a bounty's, a title's, the Book's next milestone): 9
    /// (the user, 2026-11-11: "anywhere we show this progress bar, make them a bit taller"; they were
    /// 5 and 6).
    static let progress: CGFloat = 9

    var body: some View {
        // In the carved groove (`WoodGroove`, tools/hud_game_art.py), the fill inside its channel.
        let inset: CGFloat = max(1.5, height * 0.18)
        GeometryReader { proxy in
            let inner: CGFloat = max(0, proxy.size.width - 2 * inset)
            let fill: CGFloat = max(height - 2 * inset, inner * fraction)
            Capsule()
                .fill(LinearGradient(colors: [color.opacity(0.75), color, color.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                .frame(width: fill, height: height - 2 * inset)
                .opacity(fraction > 0 ? 1 : 0)
                .offset(x: inset, y: inset)
        }
        .frame(height: height)
        // A groove sunk in the paper (direction B): a pale brown inside, its shade along the top.
        .background(
            Capsule()
                .fill(HUDStyle.groove)
                .overlay(Capsule().stroke(HUDStyle.outline.opacity(0.35), lineWidth: 1).blur(radius: 0.5).offset(y: 0.75).clipShape(Capsule()))
                .overlay(Capsule().strokeBorder(HUDStyle.paperShade, lineWidth: 1))
        )
    }
}

/// A window's title: plain gold lettering on its glass, as the story pages' titles are (playtesting
/// 2026-10-26: "All modal in the game don't need to have the light blue modal header"), clear of the
/// close button over the window's corner. Given `onClose`, the window (`gameWindow`) draws that
/// button; one that draws its own (`windowCloseButton`, the menu's windows) leaves it out.
struct WindowTitle: View {
    let title: String
    var onClose: (() -> Void)?
    /// A few words after the title, smaller and dimmer ("Inventory 5/50"), in `detailTint` (else a
    /// soft white on the bar, the HUD's dim off it).
    var detail: String?
    var detailTint: Color?
    /// On the window's title bar (`WindowBar`), white, as every window's is; off for a title laid over
    /// something else (the world map's, over its atlas), gold as before.
    var bar = true
    /// Room kept clear at the title's right, under the bar (the character a speech window's stands by).
    var trailingRoom: CGFloat = 0
    var leadingInset: CGFloat
    /// How many the window holds, in a count badge trailing the title (the user, 2026-11-11: "The
    /// number of friends can be shown as a badge count trailing the header title"), or how full it
    /// is ("4/100", the Bag's; the user, 2026-11-19: "should be the same"), on `badgeFill` if given.
    var badge: String?
    var badgeFill: Color?
    var sageInlay: Bool

    init(_ title: String, detail: String? = nil, detailTint: Color? = nil, bar: Bool = true, trailingRoom: CGFloat = 0,
         badge: String? = nil, badgeFill: Color? = nil, sageInlay: Bool = false,
         leadingInset: CGFloat = HUDStyle.windowInset, onClose: (() -> Void)? = nil) {
        self.title = title
        self.badge = badge
        self.badgeFill = badgeFill
        self.sageInlay = sageInlay
        self.detail = detail
        self.detailTint = detailTint
        self.bar = bar
        self.trailingRoom = trailingRoom
        self.leadingInset = leadingInset
        self.onClose = onClose
    }

    /// Room for the frame's carved corner leaf, past the window's inset, before a title on the bar.
    static let cornerLeaf: CGFloat = 8

    private var text: Text {
        guard let detail else { return Text(title) }
        let tint = detailTint ?? (bar ? HUDStyle.barText.opacity(0.8) : HUDStyle.dim)
        return Text(title) + Text("  " + detail).font(HUDStyle.font(13)).foregroundStyle(PaperInk.matching(tint))
    }

    /// In the kit's frame (`FairyFrame`): a title on the bar stands in its fixed 48-point band, on one line.
    private var fairyBar: Bool { bar && FairyFrame.enabled }

    var body: some View {
        if fairyBar {
            fairyBody
        } else {
            classicBody
        }
    }

    /// The kit's header: cream lettering in the band above its painted rule (about 10 to 42 points down),
    /// shrinking rather than wrapping, so the band never changes height (`FairyFrame.header`).
    private var fairyBody: some View {
        HStack(spacing: 8) {
            Sparkle(size: 12)
            text
                .font(HUDStyle.title(17))
                .foregroundStyle(PaperInk.fixed(HUDStyle.cream))
                .shadow(color: Color.black.opacity(0.45), radius: 0, x: 0, y: 1.5)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let badge {
                Text(badge)
                    .font(HUDStyle.font(12))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .frame(minWidth: 24)
                    .background(Capsule().fill(badgeFill ?? HUDStyle.frameDark))
                    .fixedSize()
                    .accessibilityLabel(L("{count} in all", ["count": badge]))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, leadingInset + Self.cornerLeaf)
        .padding(.trailing, OrangeCloseButton.room + 8 + trailingRoom)
        .frame(height: FairyFrame.header - 4)
        .padding(.top, 4)
        .background { WindowBar(sageInlay: sageInlay) }
        .accessibilityAddTraits(.isHeader)
        .preference(key: WindowCloseKey.self, value: onClose.map { WindowCloseKey.Action(run: $0) })
    }

    private var classicBody: some View {
        HStack(spacing: 8) {
            if bar { Sparkle(size: 12) }
            text
                .font(HUDStyle.title(bar ? 17 : 18))
                .foregroundStyle(bar ? PaperInk(glass: HUDStyle.barText, paper: HUDStyle.barText) : HUDStyle.textGold)
                .shadow(color: bar ? HUDStyle.barTextShadow : .clear, radius: 0, x: 0, y: 1.5)
                // On the bar one line, shrinking rather than wrapping, so the bar is always `headerHeight`.
                .lineLimit(bar ? 1 : 2)
                .minimumScaleFactor(bar ? 0.7 : 0.8)
                .fixedSize(horizontal: false, vertical: !bar)
            if let badge {
                // White on the bar's own deep blue, as an app's badge is.
                Text(badge)
                    .font(HUDStyle.font(12))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .frame(minWidth: 24)
                    .background(Capsule().fill(badgeFill ?? HUDStyle.frameDark))
                    .fixedSize()
                    .accessibilityLabel(L("{count} in all", ["count": badge]))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
            // In line with the content under it (Jurgen, 2026-12-09: the Inventory's title started 8 points
            // in from its search field); the carved leaf it once kept clear of is gone with the honey frame.
            .padding(.leading, leadingInset)
            // The close button sits over the window's corner (playtesting 2026-10-25: "Put all the
            // close buttons overlayed top right of the modals"): its room kept clear here.
            .padding(.trailing, OrangeCloseButton.room + 8 + trailingRoom)
            // A taller bar, the title in its middle as it looks (Jurgen, 2026-12-09: the bar a bit taller,
            // the title sat high): the frame's honey edge covers the bar's top few points, so more above.
            // One height for every bar (`HUDStyle.headerHeight`), the title a little below its middle.
            .frame(height: bar ? HUDStyle.headerHeight - (HUDStyle.barTitleTop - HUDStyle.barTitleBottom) : nil)
            .padding(.top, bar ? HUDStyle.barTitleTop - HUDStyle.barTitleBottom : 14)
            .background { if bar { WindowBar(sageInlay: sageInlay) } }
            .accessibilityAddTraits(.isHeader)
            .preference(key: WindowCloseKey.self, value: onClose.map { WindowCloseKey.Action(run: $0) })
    }
}

/// A window's title bar, along its top out to the frame: the frame's own glossy light-blue bevel, a
/// dark line under it (Figma's `UI / Window`; the user, 2026-11-10: "We can have the title bars with
/// the tabs"). A window's name sits on it in white (`WindowTitle`), or its pages' tabs (`PageTabs`).
struct WindowBar: View {
    /// The dark line along its foot; none under a window's tabs (`PageTabs`), which draw their own.
    var foot = true
    var sageInlay = false

    var body: some View {
        if FairyFrame.enabled {
            // The kit's frame paints its own header band (`FairyWindowArt`): nothing here but the word that
            // this window has one.
            Color.clear
                .preference(key: FairyHeaderKey.self, value: true)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            classic
        }
    }

    private var classic: some View {
        // Chocolate edged in gold (direction B, the user, 2026-12-05), lit faintly along its top.
        Rectangle()
            .fill(HUDStyle.barGradient)
            .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1) }
            .overlay(alignment: .bottom) {
                if foot { Rectangle().fill(HUDStyle.frameMid).frame(height: 2) }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A plate sunk into a window's glass (a list's rows, a settings section, a stat, a summary): darker
/// than the glass, shadowed along its top edge and lit along its foot, so a window's content reads
/// as groups set into it and not one flat blue sheet (the user, 2026-11-11, on a mock-up's grouped
/// party list: "I want UX improvements like that in all windows"; 0.9.75's raised cards were too
/// faint to group anything). `lit` for one that's open or wants you (an unrolled quest): a little
/// lighter. `gold` for the one that's ready (a recipe you can forge, a bounty to claim): rimmed in gold.
struct GlassCard: View {
    var radius: CGFloat = 12
    var lit = false
    var gold = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if FairyFrame.enabled {
            // Stand-in until the kit's plates are drawn: sunk into the blue glass, darker than it, so the
            // window's cream text reads on it.
            shape.fill(Color.black.opacity(lit ? 0.14 : 0.24))
                .overlay {
                    if gold { shape.strokeBorder(HUDStyle.gold, lineWidth: 2) }
                    else { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1) }
                }
        } else {
            classic(shape)
        }
    }

    private func classic(_ shape: RoundedRectangle) -> some View {
        // A white card on the paper fading to cream, in the paper's honey line, its shade under it
        // (direction B, the user, 2026-12-05).
        shape
            .fill(LinearGradient(colors: [HUDStyle.cardTop, HUDStyle.cardFoot], startPoint: .top, endPoint: .bottom))
            .background(shape.fill(HUDStyle.paperShade).offset(y: 2))
            .overlay {
                if gold {
                    shape.fill(HUDStyle.frameLight.opacity(0.35))
                    shape.strokeBorder(HUDStyle.frameMid, lineWidth: 2)
                } else if lit {
                    shape.fill(HUDStyle.frameLight.opacity(0.18))
                    shape.strokeBorder(HUDStyle.paperLine, lineWidth: 2)
                } else {
                    shape.strokeBorder(HUDStyle.paperLine, lineWidth: 2)
                }
            }
    }
}

/// Rows in one sunk plate (`GlassCard`), split by hairlines (`Hairline`): a list reads as one group,
/// each row one thing (a friend in your party, a quest, something a shop sells). Each row lays
/// itself out with `groupRow()`. Under a `SectionTitle` that names the group, and its count.
struct GroupedRows<Data: RandomAccessCollection, ID: Hashable, Row: View>: View {
    let data: Data
    /// What tells the rows apart (ForEach's `id`).
    let key: KeyPath<Data.Element, ID>
    let row: (Data.Element) -> Row

    init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.data = data
        self.key = id
        self.row = row
    }

    var body: some View {
        let first = data.first.map { $0[keyPath: key] }
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(spacing: 0) {
            ForEach(data, id: key) { item in
                if item[keyPath: key] != first { Hairline() }
                row(item)
            }
        }
        .background(GlassCard())
        .clipShape(shape)
    }
}

extension GroupedRows where Data.Element: Identifiable, ID == Data.Element.ID {
    init(_ data: Data, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.init(data, id: \.id, row: row)
    }
}

/// The line between two rows of a `GroupedRows`.
struct Hairline: View {
    var body: some View {
        // A dashed honey line (direction B, the user, 2026-12-05).
        DashedRule()
            .stroke(HUDStyle.paperLine, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4]))
            .frame(height: 2)
            .padding(.horizontal, 10)
    }
}

extension View {
    /// A row in a `GroupedRows`: its padding, the full width, and a tint when it's open (`lit`) or
    /// ready (`gold`: a quest to report, a recipe you can forge).
    func groupRow(lit: Bool = false, gold: Bool = false) -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(gold ? HUDStyle.frameLight.opacity(0.35) : lit ? HUDStyle.frameLight.opacity(0.15) : Color.clear)
    }

    /// A row on a sunk plate of its own (`GlassCard`), for one that stands alone (a quest as its giver
    /// offers it); in a list, `GroupedRows` and `groupRow()`.
    func rowCard(lit: Bool = false, gold: Bool = false) -> some View {
        padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(GlassCard(radius: 10, lit: lit, gold: gold))
    }
}

/// A row that scrolls sideways when it doesn't all fit (tabs, filter chips, swatches), faded out at
/// an edge where there's more past it: the right at first, the left too once it's scrolled (the user,
/// 2026-11-11: "when the tabs don't fit horizontally, there should be a gradient mask. When you
/// scroll horizontally, the gradient mask also shows on the left"). When it all fits, no fade.
/// With `step`, a chevron button stands on each side with more past it, and only there (the user,
/// 2026-11-16, after a tabs design: "chevron buttons appear only on the sides with hidden tabs"),
/// 12 points in from the side, `chevronTop` lower than the middle; what scrolls under it is gone
/// (`chevronRoom`) and fades out beside it, so the chevron stands on whatever is behind the row (the
/// title bar's light blue: "the gradient behind the arrow button should be the color of that
/// background"). Tapped, `step` scrolls that way. No scrollbar either way.
struct SideScroll<Content: View>: View {
    /// How wide the fade is.
    var fade: CGFloat = 28
    /// Scrolls on toward the edge given, for the chevrons; nil, none.
    var step: ((HorizontalEdge) -> Void)?
    var chevronTop: CGFloat = 0
    /// Where it opens (`.trailing`: scrolled to its right end); nil, its left.
    var anchor: UnitPoint? = nil
    /// A chevron at the right edge too (the battle strip has one only at the left: it opens at its right end).
    var trailingChevron = true
    @ViewBuilder let content: () -> Content
    @State private var contentWidth: CGFloat = 0
    @State private var viewWidth: CGFloat = 0
    /// How far it's scrolled right.
    @State private var scrolled: CGFloat = 0
    @State private var space = UUID()

    init(fade: CGFloat = 28, step: ((HorizontalEdge) -> Void)? = nil, chevronTop: CGFloat = 0,
         anchor: UnitPoint? = nil, trailingChevron: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.fade = fade
        self.step = step
        self.chevronTop = chevronTop
        self.anchor = anchor
        self.trailingChevron = trailingChevron
        self.content = content
    }

    /// How much of each side a chevron takes (12 points in, 22 across, a little past it): nothing
    /// scrolls under it, and what's in it counts as hidden.
    static var chevronRoom: CGFloat { 38 }

    private var overflows: Bool { contentWidth > viewWidth + 1 }
    private var moreLeft: Bool { overflows && scrolled > 2 }
    private var moreRight: Bool { overflows && scrolled < contentWidth - viewWidth - 2 }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            content()
                .background(GeometryReader { proxy in
                    let frame = proxy.frame(in: .named(space))
                    Color.clear
                        .onAppear { contentWidth = frame.width; scrolled = -frame.minX }
                        .onChange(of: frame) { _, frame in
                            contentWidth = frame.width
                            scrolled = -frame.minX
                        }
                })
        }
        .coordinateSpace(name: space)
        .defaultScrollAnchor(anchor)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewWidth = $0 }
        .mask(
            HStack(spacing: 0) {
                Color.black.opacity(step != nil && moreLeft ? 0 : 1).frame(width: step != nil ? Self.chevronRoom : 0)
                LinearGradient(colors: [moreLeft ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: fade)
                Color.black
                LinearGradient(colors: [.black, moreRight ? .clear : .black], startPoint: .leading, endPoint: .trailing)
                    .frame(width: fade)
                Color.black.opacity(step != nil && trailingChevron && moreRight ? 0 : 1).frame(width: step != nil && trailingChevron ? Self.chevronRoom : 0)
            }
            .animation(.easeOut(duration: 0.15), value: moreLeft)
            .animation(.easeOut(duration: 0.15), value: moreRight)
        )
        .overlay(alignment: .leading) {
            if let step, moreLeft {
                SideChevron(edge: .leading) { step(.leading) }.padding(.top, 2 * chevronTop).transition(.opacity)
            }
        }
        .overlay(alignment: .trailing) {
            if let step, trailingChevron, moreRight {
                SideChevron(edge: .trailing) { step(.trailing) }.padding(.top, 2 * chevronTop).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: moreLeft)
        .animation(.easeOut(duration: 0.15), value: moreRight)
    }
}

/// A `SideScroll`'s chevron: a small glossy round in the frame's bevel, a chevron in the bar's ink
/// pointing the way there's more, 12 points in from the side, 34 points to tap.
private struct SideChevron: View {
    let edge: HorizontalEdge
    let action: () -> Void

    var body: some View {
        Button {
            SoundEffects.shared.play(.tap, volume: 0.6)
            action()
        } label: {
            IconImage(.chevronUp, size: 14)
                .rotationEffect(.degrees(edge == .leading ? -90 : 90))
                .foregroundStyle(HUDStyle.barText)
                .frame(width: 22, height: 22)
                .background(
                    Circle().fill(HUDStyle.bevel)
                        .overlay(Circle().strokeBorder(HUDStyle.frameDark.opacity(0.7), lineWidth: 1))
                        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
                )
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 6 in its 34-point frame, 12 in to the round.
        .padding(edge == .leading ? .leading : .trailing, 6)
        .accessibilityLabel(edge == .leading ? L("Scroll left") : L("Scroll right"))
    }
}

struct OrangeCloseButton: View {
    var minimumHitSize: CGFloat = 30
    let action: () -> Void

    static let controlSize: CGFloat = 34

    var body: some View {
        Button(action: action) {
            // A bright orange-red glossy disc in a thin white rim, a white cross on it, as Fairyland
            // Online's site has it (Jurgen, 2026-12-08: "shouldn't have that much dark border. It should be
            // more orange/red like the fairyland online website"); before, Style A's carved round in orange.
            CloseDisc(size: 30)
            .frame(width: minimumHitSize, height: minimumHitSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(RoundTilePressStyle())
        .frame(width: max(Self.controlSize, minimumHitSize), height: max(Self.controlSize, minimumHitSize))
        .contentShape(Rectangle())
        .accessibilityLabel(L("Close"))
    }

    /// How far out past a window's top-right corner the button sits, both ways. 4 since 0.9.336 (Jurgen,
    /// 2026-12-09): at 9 a menu window's button came within a point or two of the screen's edge, 8 points out.
    static let overhang: CGFloat = 4
    /// The room it covers inside the window along the top edge, to keep a title or tabs clear of; the
    /// kit's (`FairyFrame`) 44-point hit box 6 in from the side, less the 8 every title adds.
    static var room: CGFloat { FairyFrame.enabled ? FairyFrame.closeHit + FairyFrame.closeSide - 8 : 26 }
}

/// The close button's face: an orange-red disc lit from the top, a gloss over its upper half, a thin
/// white rim and a hairline of deep red round it (`OrangeCloseButton`).
struct CloseDisc: View {
    var size: CGFloat

    private static let top = Color(red: 1.0, green: 0.55, blue: 0.24)
    private static let foot = Color(red: 0.89, green: 0.22, blue: 0.1)
    private static let edge = Color(red: 0.6, green: 0.13, blue: 0.05)

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Self.top, Self.foot], startPoint: .top, endPoint: .bottom))
            Ellipse()
                .fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.68, height: size * 0.36)
                .offset(y: -size * 0.2)
            Circle().strokeBorder(Color.white.opacity(0.92), lineWidth: max(1.5, size * 0.065))
            Circle().strokeBorder(Self.edge.opacity(0.55), lineWidth: 0.75)
            IconImage(.close, size: size * 0.46)
                .foregroundStyle(.white)
                .shadow(color: Self.edge.opacity(0.7), radius: 0, x: 0, y: 1)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.25), radius: 1.5, x: 0, y: 1.5)
    }
}

extension View {
    /// The orange close button over a window's top-right corner, hanging a little past it (playtesting
    /// 2026-10-25: "Put all the close buttons overlayed top right of the modals"): every window closes
    /// the same way, those with a title too (`gameWindow`). Keep the window's own top line clear
    /// of the corner (`OrangeCloseButton.room`).
    func windowCloseButton(_ action: @escaping () -> Void) -> some View {
        overlay(alignment: .topTrailing) {
            if FairyFrame.enabled {
                // The kit's close button, inside the corner.
                FairyCloseButton(action: action)
            } else {
                OrangeCloseButton(action: action)
                    .offset(x: OrangeCloseButton.overhang, y: -OrangeCloseButton.overhang)
            }
        }
    }
}

/// A window title's close action (`WindowTitle`), for its window to draw the close button over its corner
/// (`gameWindow`): the title sits inside the window's clip, where a button hanging past the
/// corner would be cut off.
struct WindowCloseKey: PreferenceKey {
    struct Action {
        let run: () -> Void
    }

    static var defaultValue: Action? { nil }

    static func reduce(value: inout Action?, nextValue: () -> Action?) {
        value = value ?? nextValue()
    }
}

/// Every round game button's face, in battle and on the world HUD (the user, 2026-12-05, after Kingdom
/// Rush Origins' round buttons): a rim of the HUD's warm wood lit from the top (lighter and thinner than
/// its first dark iron, the user, 2026-12-05), a glint along its top, a light tan band round a sunk disc in `tint` (lighter in its middle, darker to its edge, the rim's
/// shadow along its top), the picture big on the disc and cut to it, a soft shadow under it all. It
/// was Style A before (2026-12-01): a glossy round in `tint` with a thin dark edge and a white rim.
nonisolated enum RoundTile {
    /// One size for every round button, HUD and battle alike (at least 44 points to tap).
    static let size: CGFloat = 56
    /// The picture's share of the tile: nearly all of the disc inside the rim.
    static let inner: CGFloat = 0.66
    /// The rim's share of the tile, each side.
    static let rim: CGFloat = 0.085
    /// Attack, Items, Capture, More, Chat, Bag: the HUD's warm wood.
    @MainActor static var commandTint: Color { HUDStyle.tile[1] }
    /// Pressed: a shade darker and a point lower.
    static let pressedDarken: Double = -0.12
    /// The line round the outside and between the rim and the band.
    static let outline = Color(red: 0.22, green: 0.13, blue: 0.06)
    /// The rim's wood, top to bottom: the HUD's brown (`HUDStyle.tile`), a touch lighter.
    static let wood = [Color(red: 0.72, green: 0.55, blue: 0.37), Color(red: 0.55, green: 0.38, blue: 0.24),
                       Color(red: 0.36, green: 0.24, blue: 0.15)]
    /// The light tan band round the disc, top to bottom.
    static let band = [Color(red: 0.94, green: 0.85, blue: 0.66), Color(red: 0.8, green: 0.65, blue: 0.45),
                       Color(red: 0.59, green: 0.44, blue: 0.28)]
    /// The glint along the rim's top.
    static let glint = Color(red: 1, green: 0.96, blue: 0.9)
}

struct GameRoundTile<Picture: View>: View {
    let tint: Color
    let size: CGFloat
    /// In Art Designer 2's HUD (`FairyHUD`), the button's own face, drawn whole in place of the picture.
    var face: UIImage? = nil
    /// Drawn in Art Designer 2's HUD where it's on (not the orange close button: orange means closing).
    var fairy = true
    /// A skill's own colour flowing through the face's middle in Art Designer 2's HUD (`FairyRoundFace`).
    var glow: Color? = nil
    @ViewBuilder let picture: () -> Picture

    private var line: CGFloat { max(1.5, size * 0.025) }
    private var rim: CGFloat { size * RoundTile.rim }
    private var band: CGFloat { max(1, size * 0.028) }
    /// The coloured disc inside the band.
    private var disc: CGFloat { size - 2 * (line + rim) }

    var body: some View {
        if fairy && FairyHUD.enabled {
            FairyRoundFace(face: face, size: size, glow: glow, picture: picture)
        } else {
            carved
        }
    }

    private var carved: some View {
        ZStack {
            Circle()
                .fill(RoundTile.outline)
                .shadow(color: .black.opacity(0.45), radius: 3, x: 0, y: 2)
            Circle()
                .fill(LinearGradient(stops: [.init(color: RoundTile.wood[0], location: 0),
                                             .init(color: RoundTile.wood[1], location: 0.45),
                                             .init(color: RoundTile.wood[2], location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .padding(line)
            // A glint along the rim's top (a circle's path starts at its right and runs down first).
            Circle()
                .inset(by: line + 1)
                .trim(from: 0.56, to: 0.94)
                .stroke(RoundTile.glint.opacity(0.45), style: StrokeStyle(lineWidth: max(1, size * 0.02), lineCap: .round))
            Circle()
                .fill(RoundTile.outline)
                .frame(width: disc + 2 * (band + 1), height: disc + 2 * (band + 1))
            Circle()
                .fill(LinearGradient(colors: RoundTile.band, startPoint: .top, endPoint: .bottom))
                .frame(width: disc + 2 * band, height: disc + 2 * band)
            ZStack {
                Circle().fill(tint)
                Circle().fill(RadialGradient(stops: [.init(color: .white.opacity(0.18), location: 0),
                                                     .init(color: .clear, location: 0.45),
                                                     .init(color: .black.opacity(0.38), location: 1)],
                                             center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: disc * 0.58))
                picture()
                    .frame(width: size * RoundTile.inner, height: size * RoundTile.inner)
                    // On its own dark disc, not the paper.
                    .offPaper()
                // The rim's shadow along the disc's top: it's sunk in the wood.
                Circle()
                    .stroke(.black.opacity(0.5), lineWidth: size * 0.06)
                    .blur(radius: size * 0.025)
                    .offset(y: size * 0.03)
                    .allowsHitTesting(false)
            }
            .frame(width: disc, height: disc)
            .clipShape(Circle())
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A round tile pressed: a shade darker and a point lower; disabled, greyed.
struct RoundTilePressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? RoundTile.pressedDarken : 0)
            .offset(y: configuration.isPressed ? 1 : 0)
            .saturation(enabled ? 1 : 0)
            .opacity(enabled ? 1 : 0.45)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// Style A on a capsule (the user, 2026-12-03: every button in the HUD's style glossy, as the round ones
/// are): `GameRoundTile`'s finish (its tint, a shine from the top, a dark edge, a light rim inside it, a
/// highlight across its top) on the text buttons (`PixelButtonStyle`) and the map's filter. Pressed, a
/// shade darker.
struct GlossyCapsule: View {
    let tint: Color
    var pressed = false
    /// The line round it, outside its white rim: the tint's own deep shade on a coloured one (direction B).
    var outline: Color = HUDStyle.outline

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height, width = proxy.size.width
            let edge = max(1, (height * 0.05).rounded())
            Capsule()
                .fill(tint)
                .overlay(Capsule().fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.22)],
                                                       startPoint: .top, endPoint: .bottom)))
                .overlay(Capsule().strokeBorder(outline, lineWidth: edge + 0.5))
                .overlay(Capsule().inset(by: edge + 0.5).strokeBorder(.white.opacity(0.95), lineWidth: 2))
                .overlay(alignment: .top) {
                    Capsule().fill(.white.opacity(0.28))
                        .frame(width: max(0, width - height * 0.9), height: height * 0.2)
                        .padding(.top, height * 0.1)
                }
                .brightness(pressed ? RoundTile.pressedDarken : 0)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The one notice dot (something new behind it), on every button, tab and row that has news: a gold
/// glossy dot in a dark ring, Style A's finish (the user, 2026-12-03: "The notification dots are not
/// consistent now": Chat had a gold dot of its own, the menu the carved wood one).
struct NoticeDot: View {
    var size: CGFloat = 14

    var body: some View {
        Circle()
            .fill(HUDStyle.gold)
            .overlay(Circle().fill(LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center)))
            .padding(max(2, (size * 0.18).rounded()))
            .background { Circle().fill(HUDStyle.ink) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Glossy square toolbar button (Fairyland Online's top-right / hotbar icons), optionally captioned.
struct FLIconButton: View {
    let icon: GameIcon
    let label: String
    var size: CGFloat = 46
    var badge: Bool = false
    /// Writes the label under the button, so it's clear what it opens.
    var showsLabel = false
    var freestanding = false
    let action: () -> Void

    var body: some View {
        Group {
            // Style A everywhere (the user, 2026-12-03), freestanding or in a window.
            button.buttonStyle(RoundTilePressStyle())
        }
        .accessibilityLabel(label)
    }

    private var button: some View {
        Button {
            SoundEffects.shared.play(.tap, volume: 0.7)
            action()
        } label: {
            VStack(spacing: 2) {
                tile
                if showsLabel {
                    Text(label)
                        .font(HUDStyle.font(10))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: size + 8)
                        .shadow(color: .black, radius: 0, x: 1, y: 1)
                }
            }
        }
    }

    private var tile: some View {
        Group {
            // Style A's round tile, as in battle (the user, 2026-12-01; every round button, 2026-12-03).
            GameRoundTile(tint: RoundTile.commandTint, size: size, face: FairyHUD.face(icon, inBattle: false)) {
                GameControlArt(icon: icon, size: size * RoundTile.inner)
            }
            .contentShape(Circle())
        }
            .overlay(alignment: .topTrailing) {
                // On the rim, where the round's corner would be.
                if badge {
                    NoticeDot(size: 14)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// The game's on/off switch: gold when on; off, a well a shade darker than the panel, so the switch
/// still reads as one. VoiceOver hears a standard switch.
struct PixelSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.label
            Spacer(minLength: 0)
            // Glossy sky blue on, the honey groove off; a cream knob (direction B, the user, 2026-12-05).
            Capsule()
                .fill(configuration.isOn ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x8FD0FF), HUDStyle.skyBlue], startPoint: .top, endPoint: .bottom))
                                         : AnyShapeStyle(HUDStyle.groove))
                .overlay(Capsule().strokeBorder(configuration.isOn ? Color(hex: 0x1557C0) : HUDStyle.paperShade, lineWidth: 2))
                .frame(width: 52, height: 30)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(LinearGradient(colors: [.white, Color(hex: 0xFFF0CB)], startPoint: .top, endPoint: .bottom))
                        .overlay(Circle().strokeBorder(HUDStyle.frameDark, lineWidth: 1.5))
                        .frame(width: 24, height: 24)
                        .shadow(color: .black.opacity(0.3), radius: 1, x: 0, y: 1)
                        .padding(.horizontal, 3)
                }
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isOn)
        }
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
        .accessibilityRepresentation {
            // The system switch, so this style doesn't draw itself again inside its own stand-in.
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Pixel art from ArtLibrary, scaled up with crisp square pixels.
/// A walking sprite on the spot: one step cycle, then a turn to face the next way (down, right, up,
/// left), so you see the whole outfit in motion.
struct WalkingSprite: View {
    let art: String
    var size: CGFloat = 156
    /// A weapon in hand, held as on the map (the hero's, in the Character tab).
    var weapon: ItemDef?
    private static let frameTime = 0.125
    private static let order: [Direction] = [.down, .right, .up, .left]

    var body: some View {
        let cycle = ArtLibrary.shared.walkCycle(art)
        let interval = cycle.chibi?.walkStep ?? Self.frameTime
        TimelineView(.periodic(from: .now, by: interval)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate / interval)
            // However many headings and frames it has: the cartoon hero standing on one frame a heading (no walk
            // atlas yet) crashed here at `[tick % 8]` (2026-12-09, chat with cartoon bots).
            if let chibi = cycle.chibi, !chibi.walk.isEmpty {
                let row = (tick / 8 + ChibiHeading.south.rawValue) % chibi.walk.count
                let frames = chibi.walk[row]
                if frames.isEmpty {
                    SpriteImage(art: art, size: size)
                } else {
                    picture(frames[tick % frames.count])
                }
            } else {
                let facing = Self.order[(tick / 4) % Self.order.count]
                let frames = cycle.frames(facing)
                ZStack {
                    if frames.isEmpty {
                        SpriteImage(art: art, size: size)
                    } else {
                        picture(frames[tick % frames.count])
                    }
                    if let weapon, let held = GearArt.heldImage(weapon, facing: facing) {
                        let hand = frames.isEmpty ? nil : GearArt.hand(in: frames[tick % frames.count], facing: facing)
                        HeldWeapon(image: held.image, grip: held.grip, scale: held.scale, facing: facing, size: size, hand: hand)
                            .zIndex(facing == .down || facing == .right ? 1 : -1)
                    }
                }
                .frame(width: size, height: size)
            }
        }
    }

    private func picture(_ texture: SKTexture) -> some View {
        Image(uiImage: UIImage(cgImage: ArtLibrary.shared.picture(of: texture)))
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

/// A weapon in a walking sprite's hand, posed for the way they face like `GearArt.pose` does on
/// the map: at the hand in the frame showing (`hand`, a unit point, y up), or where it usually is.
private struct HeldWeapon: View {
    let image: UIImage
    /// The grip as a unit point, y up (an anchor point).
    let grip: CGPoint
    let scale: CGFloat
    let facing: Direction
    let size: CGFloat
    let hand: CGPoint?

    var body: some View {
        let side = size * scale
        let mirrored = facing == .up || facing == .left
        let spot = hand ?? CGPoint(x: facing == .left ? 0.42 : facing == .right ? 0.56 : facing == .up ? 0.33 : 0.6, y: 0.4)
        let point = CGPoint(x: size * spot.x, y: size * (1 - spot.y))
        Image(uiImage: image)
            .interpolation(.none)
            .resizable()
            .frame(width: side, height: side)
            .scaleEffect(x: mirrored ? -1 : 1, y: 1)
            .position(x: point.x + (mirrored ? -1 : 1) * (0.5 - grip.x) * side, y: point.y + (grip.y - 0.5) * side)
    }
}

struct SpriteImage: View {
    let art: String
    var size: CGFloat = 64

    var body: some View {
        Image(uiImage: ArtLibrary.shared.image(art))
            .interpolation(ArtLibrary.shared.isCartoonPicture(art) ? .high : .none)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

/// Glossy pill button (light, with dark text).
extension HUDStyle {
    /// Name colour for friends travelling in your party.
    static let partyGreen = UIColor(red: 0.55, green: 1, blue: 0.55, alpha: 1)
}

extension PlayerBadge {
    /// Its pill's colour: slate for BOT.
    var uiColor: UIColor {
        switch self {
        case .bot: UIColor(red: 0.42, green: 0.5, blue: 0.64, alpha: 1)
        }
    }
}

/// BOT in a little pill after someone's name, as on their name tag over their head.
struct NameBadge: View {
    let badge: PlayerBadge

    var body: some View {
        Text(badge.title)
            .font(HUDStyle.font(8))
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(Color(uiColor: badge.uiColor)))
            .overlay(Capsule().strokeBorder(.black.opacity(0.35), lineWidth: 0.5))
            .fixedSize()
            .accessibilityLabel(L("bot"))
    }
}

/// A button's icon and word (`PixelButtonStyle`): close together, and the icon a little nearer the
/// button's edge than the word is to the other, as an icon's lighter edge looks farther in than a
/// word's (the user, 2026-11-16: "The gap between the icon and the label is too big. Also the padding
/// left of the arrow icon looks optically bigger than the right padding behind the label").
struct ButtonLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
            configuration.title
        }
        .padding(.leading, -2)
    }
}

struct PixelButtonStyle: ButtonStyle {
    var tint: Color = HUDStyle.buttonFace
    var compact = false
    /// A screen's main choice (the title screen's Continue and New game): bigger lettering and room.
    var primary = false
    /// The gel capsule's colour where it isn't the tint's own (`GelColour.for`): the title's Continue is gold.
    var gel: GelColour? = nil

    /// Art Designer 2's gel capsules in the cartoon world (Jurgen, 2026-12-08: "We need the new homescreen,
    /// buttons and HUD"); the drawn glossy capsule without them.
    private var gelColour: GelColour? {
        guard FairyHUD.enabled, GelArt.available else { return nil }
        return gel ?? GelColour.for(tint)
    }

    /// Whether it's in a colour of its own (gold, red to undo or fight, green, orange); the cream and dim
    /// ones are on the light button face. Either way Style A's glossy capsule (`GlossyCapsule`).
    private var coloured: Bool {
        !(tint == HUDStyle.buttonFace || tint == HUDStyle.cream || tint == HUDStyle.dim)
    }

    /// The main buttons are glossy sky blue and the risky ones rose pink, with white lettering (direction B,
    /// the user, 2026-12-05): the gold tint and `danger`.
    private var lightText: Bool { tint == HUDStyle.gold || tint == HUDStyle.danger }

    /// The face's colour: sky blue for gold, rose pink for danger, the light face for the light ones.
    private var faceTint: Color {
        if tint == HUDStyle.gold { return HUDStyle.skyBlue }
        if tint == HUDStyle.danger { return HUDStyle.rosePink }
        return coloured ? tint : HUDStyle.buttonFace
    }

    /// The line round it: the face's own deep shade.
    private var outline: Color {
        if tint == HUDStyle.gold { return Color(hex: 0x1557C0) }
        if tint == HUDStyle.danger { return Color(hex: 0xA8325A) }
        return coloured ? HUDStyle.outline : HUDStyle.frameDark
    }

    func makeBody(configuration: Configuration) -> some View {
        let gel = gelColour
        let white = lightText || gel != nil
        let label = configuration.label
            .labelStyle(ButtonLabelStyle())
            .font(HUDStyle.font(primary ? 18 : compact ? 11 : 13))
            .foregroundStyle(white ? Color.white : HUDStyle.ink)
            .shadow(color: gel?.ink ?? (lightText ? outline : .clear), radius: 0, x: 0, y: 1.5)
            // A light face reads as the paper (dark text in `PaperInk`), a blue or pink one as a dark plate.
            .environment(\.onPaper, !white)
            .padding(.vertical, primary ? 15 : compact ? 6 : 9)
        // The blue gel's sparkles stand two thirds of its height in from each end: the word keeps clear of them.
        // Only the full-size buttons wear them; the small compact ones in rows (a price, Buy, Use) are plain
        // blue (Jurgen, 2026-12-08: "the stars in the buttons should go in those smaller non-important buttons").
        let sparkles = gel == .blue && !compact
        return WoodCapsuleContent(inset: sparkles ? 0.7 : 0.55) {
            label
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
        }
        .contentShape(Rectangle())
        .background {
            if let gel {
                GelButtonFace(colour: gel, pressed: configuration.isPressed, sparkles: sparkles)
            } else {
                face(pressed: configuration.isPressed)
            }
        }
        .offset(y: configuration.isPressed ? (gel == nil ? 2 : 1) : 0)
        .onChange(of: configuration.isPressed) { _, pressed in
            if pressed { SoundEffects.shared.play(.tap, volume: 0.7) }
        }
    }
}

extension PixelButtonStyle {
    @ViewBuilder
    private func face(pressed: Bool) -> some View {
        // Style A's glossy capsule in its own tint (the user, 2026-12-03), the light ones on the button face.
        GlossyCapsule(tint: faceTint, pressed: pressed, outline: outline)
            .opacity(tint == HUDStyle.dim ? 0.8 : 1)
            .shadow(color: outline.opacity(0.9), radius: 0, x: 0, y: pressed ? 0 : 3)
    }
}

/// HStack in landscape, VStack in portrait.
struct AdaptiveStack<Content: View>: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    var spacing: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        if verticalSizeClass == .compact {
            HStack(alignment: .top, spacing: spacing, content: content)
        } else {
            VStack(alignment: .leading, spacing: spacing, content: content)
        }
    }
}

/// As tall as its content would like, like `.fixedSize(horizontal: false, vertical: true)`, but
/// never taller than the room on offer: on a short screen (a phone on its side) a window's
/// scrolling part gives way, instead of the window running off the top and bottom.
struct FitHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        return view.sizeThatFits(fitted(proposal, view))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(bounds.size))
    }

    /// The width on offer, and the content's own height if there's room for it.
    private func fitted(_ proposal: ProposedViewSize, _ view: LayoutSubview) -> ProposedViewSize {
        let ideal = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height
        return ProposedViewSize(width: proposal.width, height: min(ideal, proposal.height ?? ideal))
    }
}

extension View {
    /// As tall as it would like, but no taller than the room on offer (see `FitHeight`).
    func fitHeight() -> some View {
        FitHeight { self }
    }
}

/// Its content as tall as it needs, or, on a screen too short for all of it (a phone on its
/// side), the same content scrolling in the room there is.
struct FitOrScroll<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content()
            ScrollView { content() }
                .scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension Stats {
    /// "ATK +4 · DEF +2" for item descriptions.
    var bonusSummary: String {
        [(L("HP"), hp), (L("MP"), mp), (L("ATK"), attack), (L("DEF"), defense), (L("MAG"), magic), (L("SPD"), speed)]
            .filter { $0.1 != 0 }
            .map { "\($0.0) +\($0.1)" }
            .joined(separator: " · ")
    }
}

/// A notice in a window: a line that tells you something worth knowing about what's above it (what
/// the mastery bar at the level cap is for), on a lit plate (`GlassCard`) with an accent down its
/// left side and an icon in the accent's colour, cream text wrapping as it needs. Not a warning:
/// orange stays for those. (The user, 2026-11-18: "show a notice bar below it, instead of just this
/// label".)
struct NoticeBar: View {
    let text: String
    var icon: GameIcon = .sparkles
    var tint: Color = HUDStyle.gold

    var body: some View {
        HStack(spacing: 10) {
            IconImage(icon, size: 16).foregroundStyle(PaperInk.matching(tint))
            Text(text)
                .font(HUDStyle.body(12))
                .foregroundStyle(HUDStyle.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GlassCard(radius: 10, lit: true))
        .overlay(alignment: .leading) {
            Capsule().fill(tint).frame(width: 3).padding(.vertical, 8).padding(.leading, 6)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A friendly "nothing here yet" line, centred in the space it's given. Use "\n" to pick
/// where it breaks so it wraps into even lines.
struct EmptyNote: View {
    let text: String
    var size: CGFloat = 12

    init(_ text: String, size: CGFloat = 12) {
        self.text = text
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(HUDStyle.font(size))
            .foregroundStyle(HUDStyle.textDim)
            .multilineTextAlignment(.center)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
    }
}

/// Opening like a drawer, for what a tap shows under a row (a quest's reward, a finished quest's
/// story): the part unrolls down from its top edge, clipped as it grows, and the rows below slide
/// along with it, rather than just fading in. Use it with a spring, `Reveal.animation`.
extension AnyTransition {
    static var reveal: AnyTransition {
        .modifier(active: Reveal(shown: false), identity: Reveal(shown: true))
    }
}

struct Reveal: ViewModifier {
    let shown: Bool

    /// Quick to open, settling without a wobble.
    static let animation = Animation.spring(response: 0.38, dampingFraction: 0.86)

    // `Self.Content`: plain `Content` is the game's data store.
    func body(content: Self.Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: shown ? nil : 0, alignment: .top)
            .clipped()
            .opacity(shown ? 1 : 0)
    }
}

extension View {
    /// The game's window around this content: deep-blue glass behind it, the content clipped to the
    /// window's shape, and the frame drawn over it all the way round, and its title's close button
    /// (`WindowTitle`) over the corner. Every modal and dialog uses it.
    @ViewBuilder
    func gameWindow(_ shape: some InsettableShape) -> some View {
        if FairyFrame.enabled {
            modifier(FairyWindow())
        } else {
            classicGameWindow(shape)
        }
    }

    private func classicGameWindow(_ shape: some InsettableShape) -> some View {
        onPaper()
            .clipShape(shape)
            .background(shape.fill(HUDStyle.glass).shadow(color: HUDStyle.outline.opacity(0.4), radius: 9, x: 0, y: 5))
            .overlay(HoneyFrame(shape: shape))
            // Its title's close button, over the corner; the window's own, not passed on to one
            // it sits in.
            .overlayPreferenceValue(WindowCloseKey.self, alignment: .topTrailing) { close in
                if let close {
                    OrangeCloseButton(action: close.run)
                        .offset(x: OrangeCloseButton.overhang, y: -OrangeCloseButton.overhang)
                }
            }
            .transformPreference(WindowCloseKey.self) { $0 = nil }
    }

    func gameWindow() -> some View {
        gameWindow(HUDStyle.windowShape)
    }
}

/// Windows share one backdrop fade and one opening scale. Reduce Motion keeps just the fade.
enum ModalMotion {
    static let fade = Animation.easeInOut(duration: 0.24)
    static let opening = Animation.spring(response: 0.3, dampingFraction: 0.86)
}

/// A modal window popping in: from a touch smaller to full size. Only the window scales; the
/// modal's dimmed backdrop just fades (present the modal with `.transition(.opacity)`), so the
/// backdrop covers the whole screen from the first frame instead of shrinking with the window.
/// Every window opens with it (the user, 2026-11-11: "Not all modals have the same opening animation
/// yet. This should be consistent throughout the whole app"): after `gameWindow()` and its
/// `windowCloseButton`, so the close button grows with it, and before the margins round it.
private struct PopIn: ViewModifier {
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Self.Content) -> some View {
        content
            .scaleEffect(shown || reduceMotion ? 1 : 0.94)
            .onAppear {
                withAnimation(ModalMotion.opening) { shown = true }
            }
    }
}

extension View {
    /// See `PopIn`.
    func popIn() -> some View { modifier(PopIn()) }

    /// Apply to the whole modal so the backdrop fades without scaling.
    func modalFade() -> some View { transition(.opacity.animation(ModalMotion.fade)) }

    /// A modal window as big as a menu window (`HUDMargins`; playtesting 2026-10-25: "the modal should
    /// be bigger like the other modals"): out to 8 points from the screen's sides and top, and the
    /// menu button's gap from the bottom. Apply it to the framed window, `gameWindow` and all.
    func menuWindowMargins() -> some View { modifier(MenuWindowMargins()) }
}

private struct MenuWindowMargins: ViewModifier {
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    func body(content: Self.Content) -> some View {
        let onItsSide = verticalSizeClass == .compact
        content
            .padding(.horizontal, HUDMargins.side)
            .padding(.top, HUDMargins.side)
            .padding(.bottom, HUDMargins.bottom(onItsSide: onItsSide))
            .ignoresSafeArea(.container, edges: HUDMargins.bottomEdge(onItsSide: onItsSide))
    }
}


// MARK: - Direction B, "Cream & Gold" (the user, 2026-12-05)

extension HUDStyle {
    /// A groove sunk in the paper (a bar's track, a switch off): a pale brown.
    static let groove = Color(hex: 0xEAD7B5)
    /// A faint well on the paper (behind a portrait, an unpicked choice): honey.
    static let well = Color(hex: 0xF2BF63).opacity(0.2)
}

/// A window's frame (`gameWindow`, `HUDStyle.panel`): a band of golden honey round its paper, quilted in a
/// faint diamond, edged outside in a warm brown with a cream glint inside that edge, and a honey line where it
/// meets the paper. 9 points on a window, 5 on the HUD's small panels.
struct HoneyFrame<S: InsettableShape>: View {
    let shape: S
    var width: CGFloat = 9

    var body: some View {
        ZStack {
            shape.strokeBorder(LinearGradient(colors: [HUDStyle.frameLight, HUDStyle.frameMid], startPoint: .top, endPoint: .bottom),
                               lineWidth: width)
            Quilt(spacing: width > 6 ? 10 : 7)
                .stroke(Color.white.opacity(0.22), lineWidth: 1.2)
                .mask(shape.strokeBorder(Color.black, lineWidth: width))
            shape.inset(by: width).strokeBorder(HUDStyle.paperShade, lineWidth: 1.5)
            shape.strokeBorder(HUDStyle.frameDark, lineWidth: 2.5)
            shape.inset(by: 2.5).strokeBorder(Color(hex: 0xFFF4DF).opacity(0.7), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The honey frame's quilting: lines both ways on the diagonal, `spacing` apart.
nonisolated struct Quilt: Shape {
    var spacing: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let reach = rect.width + rect.height
        var offset: CGFloat = -rect.height
        while offset < reach {
            path.move(to: CGPoint(x: rect.minX + offset, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + offset + rect.height, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX + offset + rect.height, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + offset, y: rect.maxY))
            offset += spacing
        }
        return path
    }
}

/// A line across the middle of its frame, for a dashed rule (`Hairline`, `SectionTitle`).
nonisolated struct DashedRule: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// The look's one ornament: a small four-point gold sparkle (✦), beside a title.
struct Sparkle: View {
    var size: CGFloat = 12
    var color = Color(hex: 0xFFE687)

    var body: some View {
        Text("\u{2726}")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(PaperInk.matching(color))
            .accessibilityHidden(true)
    }
}
