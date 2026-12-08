import SwiftUI

/// The carved-wood HUD's pieces (tools/hud_game_art.py, `Assets.xcassets/Wood`): ChatGPT's drawings at 3
/// pixels a point, light only (no Dark Mode since 0.9.318, Jurgen 2026-12-07) (the user's
/// pick, direction A "Birch & Leaf", 2026-11-27; docs/ai-sprite-test/hud/HANDOVER.md).
enum WoodArt {
    /// The round button with its enamel picture for `icon`, or nil where none is drawn (it keeps its
    /// pixel icon on the plain round, `WoodButtonRound`). In battle the Bag is Items' potion.
    static func button(for icon: GameIcon, inBattle: Bool = false) -> String? {
        switch icon {
        case .talk: "WoodButtonChat"
        case .backpack: inBattle ? "WoodButtonItems" : "WoodButtonInventory"
        case .user: "WoodButtonCharacter"
        case .paw: "WoodButtonCompanions"
        case .users: "WoodButtonFriends"
        case .star: inBattle ? nil : "WoodButtonQuests"
        case .settings: "WoodButtonSettings"
        case .map: "WoodButtonWorldMap"
        case .sword: "WoodButtonAttack"
        case .wind: "WoodButtonRunAway"
        case .sparkles: inBattle ? "WoodButtonSpells" : nil
        default: nil
        }
    }
}

/// A window's frame, over its paper: the honey frame (`HoneyFrame`) since 0.9.306; the carved
/// `WoodWindowFrame` before it.
struct WoodFrame: View {
    var body: some View {
        HoneyFrame(shape: HUDStyle.windowShape)
    }
}

/// A round carved button's face, `size` across: its picture (`WoodArt.button`), or the plain round
/// with `icon` over it; pressed, the pressed drawing.
struct WoodButtonFace: View {
    let icon: GameIcon
    let size: CGFloat
    var pressed = false
    var inBattle = false

    var body: some View {
        if let name = WoodArt.button(for: icon, inBattle: inBattle) {
            Image(pressed ? name + "Pressed" : name)
                .resizable()
                .frame(width: size, height: size)
        } else {
            Image(pressed ? "WoodButtonRoundPressed" : "WoodButtonRound")
                .resizable()
                .frame(width: size, height: size)
                .overlay {
                    // The plain down arrow means scrolling. Its pixel-art counterpart depicts a tray.
                    IconImage(icon, size: icon == .arrowDown ? 17 : (size * 0.5).rounded())
                        .foregroundStyle(HUDStyle.woodText)
                }
        }
    }
}

/// The brass studs are shared by world and battle.
struct MoreButtonFace: View {
    let size: CGFloat
    var pressed = false
    var inBattle = false

    var body: some View {
        Group {
            if !FairyHUD.enabled, GameControlArt.approvedImage(inBattle ? "more" : "menu", inBattle: inBattle) != nil {
                GameControlArt(icon: .more, size: inBattle ? size : 48, inBattle: inBattle)
            } else {
                GameRoundTile(tint: RoundTile.commandTint, size: size, face: FairyHUD.face(.more, inBattle: inBattle)) {
                    GameControlArt(icon: .more, size: size * RoundTile.inner, inBattle: inBattle)
                }
                .brightness(pressed ? RoundTile.pressedDarken : 0)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Controls that use their pictogram directly on the play field.
struct GameControlArt: View {
    let icon: GameIcon
    let size: CGFloat
    var inBattle = false
    var command: String? = nil

    static func approvedImage(_ name: String, inBattle: Bool) -> UIImage? {
        ArtLibrary.shared.artImage("control_frameless_\(inBattle ? "battle" : "map")_" + name)
    }

    private var approved: String? {
        if let command { return command }
        return switch (icon, inBattle) {
        case (.talk, false): "chat"
        case (.backpack, false): "inventory"
        case (.more, false): "menu"
        case (.more, true): "more"
        case (.sword, true): "attack"
        case (.backpack, true), (.heartPlus, true): "items"
        case (.wind, true): "run"
        case (.shield, true): "guard"
        case (.paw, true): "auto"
        case (.sealStone, true): "capture"
        case (.close, true): "close"
        default: nil
        }
    }

    private var legacy: String? {
        switch icon {
        case .talk: "control_chat"
        case .backpack: inBattle ? "control_items" : "control_inventory"
        case .sword: "control_attack"
        case .wind: inBattle ? "control_run_away" : nil
        default: nil
        }
    }

    var body: some View {
        Group {
            if let picture = approved.flatMap({ Self.approvedImage($0, inBattle: inBattle) })
                ?? legacy.flatMap(ArtLibrary.shared.artImage) {
                Image(uiImage: picture)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
            } else {
                IconImage(icon, size: size * 0.82)
                    .foregroundStyle(HUDStyle.text)
            }
        }
        .shadow(color: .black.opacity(0.85), radius: 1, x: 0, y: 2)
        .accessibilityHidden(true)
    }
}

/// A carved button pressed: its pressed drawing over it, a touch smaller.
struct WoodPressStyle: ButtonStyle {
    let pressed: String
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed {
                    Image(pressed).resizable().frame(width: size, height: size)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A round carved button that shows its own pressed drawing (`WoodButtonFace`).
struct WoodRoundButtonStyle: ButtonStyle {
    let icon: GameIcon
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(alignment: .top) {
                if configuration.isPressed { WoodButtonFace(icon: icon, size: size, pressed: true) }
            }
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A carved piece stretched along its length (tools/hud_game_art.py `THREE`): its left cap, a strip of its
/// middle stretched, its right cap, all as tall as it's drawn; the caps keep their shape, squeezed only
/// where it's narrower than both together.
struct WoodThreeSlice: View {
    let name: String
    /// The caps' widths, as shares of the height.
    let left: CGFloat
    let right: CGFloat
    var leadingInlay: String? = nil

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height, width = proxy.size.width
            let squeeze = min(1, width / max(1, (left + right) * height))
            let leading = (left * height * squeeze).rounded(), trailing = (right * height * squeeze).rounded()
            HStack(spacing: 0) {
                Image(name + "L").resizable().frame(width: leading, height: height)
                    .overlay {
                        if let leadingInlay {
                            Image(decorative: leadingInlay).resizable()
                        }
                    }
                Image(name + "M").resizable().frame(width: max(0, width - leading - trailing), height: height)
                Image(name + "R").resizable().frame(width: trailing, height: height)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func titleBar(sageInlay: Bool = false) -> WoodThreeSlice {
        WoodThreeSlice(name: "WoodTitleBar", left: 0.913, right: 0.913,
                       leadingInlay: sageInlay ? "WoodMapTitleSage" : nil)
    }
    /// The tab you're on, flaring at its foot into the window's pane (walnut in both looks, as the pane is).
    static var tab: WoodThreeSlice { WoodThreeSlice(name: "WoodTab", left: 0.77, right: 0.77) }
    static func capsule(gold: Bool, pressed: Bool) -> WoodThreeSlice {
        WoodThreeSlice(name: "WoodCapsule" + (gold ? "Gold" : "") + (pressed ? "Pressed" : ""), left: 0.889, right: 0.889)
    }
    /// The speaker's name plaque over the speech window.
    static var plaque: WoodThreeSlice { WoodThreeSlice(name: "WoodPlaque", left: 0.614, right: 0.614) }
    /// A HUD pill: its round socket for a picture at the left (as wide as it's tall), the number's groove after it.
    static var pill: WoodThreeSlice { WoodThreeSlice(name: "WoodPill", left: 1.148, right: 0.626) }
    static var heroPlate: WoodThreeSlice { WoodThreeSlice(name: "WoodHeroPlate", left: 1.235, right: 0.596) }
}

/// Space measured inside the carved rims at the rendered height. A wrapped label has a taller
/// capsule and wider end caps, so size it again using the wrapped height.
struct WoodCapsuleContent: Layout {
    /// How far in from each end the label stands, in the capsule's heights.
    var inset: CGFloat = 0.55

    private func contentWidth(_ width: CGFloat, height: CGFloat) -> CGFloat {
        max(0, width - 2 * min(width * 0.24, inset(height)))
    }

    private func inset(_ height: CGFloat) -> CGFloat {
        (height * inset).rounded(.up) + 3
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let label = subviews.first else { return .zero }
        let ideal = label.sizeThatFits(.unspecified)
        let width = min(proposal.width ?? .infinity, ideal.width + 2 * inset(ideal.height))
        let first = label.sizeThatFits(ProposedViewSize(width: contentWidth(width, height: ideal.height), height: nil))
        let fitted = label.sizeThatFits(ProposedViewSize(width: contentWidth(width, height: first.height), height: nil))
        return CGSize(width: width, height: fitted.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                              proposal: ProposedViewSize(width: contentWidth(bounds.width, height: bounds.height), height: nil))
    }
}

/// A HUD panel's frame, thinner than a window's (`HoneyFrame`, 5 points).
struct WoodPanelFrame: View {
    var body: some View {
        HoneyFrame(shape: HUDStyle.hudPanelShape, width: 5)
    }
}

/// Lettering on the HUD's own pieces (kit B: the round button, hero plate, portrait ring): dark ink, in
/// both looks, as the pieces are light in both (the user, 2026-12-05: "keep the light mode HUD only").
extension HUDStyle {
    static let woodText = ink
}
