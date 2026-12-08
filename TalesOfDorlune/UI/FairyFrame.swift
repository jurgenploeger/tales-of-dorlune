import SwiftUI
import UIKit

/// Art Designer 2's Fairyland window kit 01, revision 1 (Designer PASS 486c2ce4, 2026-12-08): a glossy
/// light-blue bevel round deep-blue glass, painted at 3 pixels a point (art/cartoon/ui, `tools/cartoon_ui.py`).
/// Only in a debug launch with the flag `fairyui`, while the rest of its kit (capsules, tabs, the HUD) is drawn.
///
/// Its contract (the kit's manifest.json): a titled window's top band is a fixed 48 points (`header`), its
/// middle stretched sideways only; every corner a fixed 36-point cap (`cap`); the pane stretches up and down.
/// A titled window is at least 200 points tall (`titledMinimum`). A window with no title, or a speech window,
/// takes the plain variant, no rule under its top. The close button is the kit's own art, 32 points in a
/// 44-point hit box, inside the window's corner (2 points from its top, 6 from its side). The outer shadow is
/// painted in, so the engine adds none.
enum FairyFrame {
    static let enabled = DebugLaunch.fairyUI

    static let header: CGFloat = 48
    static let cap: CGFloat = 36
    static let titledMinimum: CGFloat = 200
    /// The painted bevel's width, outside edge to the pane (about 28 pixels at 3x).
    static let border: CGFloat = 9.5
    /// The pane's own corners inside the bevel.
    static let paneRadius: CGFloat = 16
    static let closeArt: CGFloat = 32
    static let closeHit: CGFloat = 44
    static let closeTop: CGFloat = 2
    static let closeSide: CGFloat = 6

    /// The pane inside the bevel: what a window's content is clipped to, so it scrolls under the bevel.
    static var pane: some InsettableShape {
        RoundedRectangle(cornerRadius: paneRadius + border, style: .continuous).inset(by: border)
    }

    static let headerArt = picture("window_header")
    static let plainArt = picture("window_plain")
    static let closeButtonArt = picture("close")

    private static func picture(_ name: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/cartoon/ui"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data, scale: 3)
    }
}

/// Whether a window's top holds a title bar (`WindowBar`): it takes the kit's header variant, else the plain one.
struct FairyHeaderKey: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// The kit's window, nine-sliced: corners fixed, the header's middle stretched sideways, the pane up and down.
struct FairyWindowArt: View {
    let titled: Bool

    var body: some View {
        if let art = titled ? FairyFrame.headerArt : FairyFrame.plainArt {
            Image(uiImage: art)
                .resizable(capInsets: EdgeInsets(top: titled ? FairyFrame.header : FairyFrame.cap, leading: FairyFrame.cap,
                                                 bottom: FairyFrame.cap, trailing: FairyFrame.cap),
                           resizingMode: .stretch)
                .interpolation(.high)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        } else {
            FairyFrame.pane.fill(HUDStyle.glass)
        }
    }
}

/// The kit's orange close button, inside the window's top-right corner (`FairyFrame.closeTop`, `closeSide`).
struct FairyCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let art = FairyFrame.closeButtonArt {
                    Image(uiImage: art).resizable().interpolation(.high)
                } else {
                    Circle().fill(HUDStyle.orange)
                }
            }
            .frame(width: FairyFrame.closeArt, height: FairyFrame.closeArt)
            .frame(width: FairyFrame.closeHit, height: FairyFrame.closeHit)
            .contentShape(Rectangle())
        }
        .buttonStyle(RoundTilePressStyle())
        .padding(.top, FairyFrame.closeTop)
        .padding(.trailing, FairyFrame.closeSide)
        .accessibilityLabel(L("Close"))
    }
}

/// `gameWindow` in the kit's frame: the content on the glass (cream text, `offPaper`), clipped to the pane,
/// the header or plain art behind it, and its title's close button inside the corner.
struct FairyWindow: ViewModifier {
    @State private var titled = false

    func body(content: Self.Content) -> some View {
        content
            .offPaper()
            .frame(minHeight: titled ? FairyFrame.titledMinimum : nil, alignment: .top)
            .clipShape(FairyFrame.pane)
            .background(FairyWindowArt(titled: titled))
            .onPreferenceChange(FairyHeaderKey.self) { titled = $0 }
            .overlayPreferenceValue(WindowCloseKey.self, alignment: .topTrailing) { close in
                if let close { FairyCloseButton(action: close.run) }
            }
            .transformPreference(WindowCloseKey.self) { $0 = nil }
            .transformPreference(FairyHeaderKey.self) { $0 = false }
    }
}
