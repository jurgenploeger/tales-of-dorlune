import ImageIO
import SwiftUI

/// The private game's optional control artwork. The original art is the default.
enum GreenHUDTrial {
    enum Face: String, CaseIterable { case primary, utility, more, pill }
    enum State: String, CaseIterable { case normal, pressed, disabled }

    enum Style: String, CaseIterable {
        case original, meadowGreen

        var title: String {
            switch self {
            case .original: L("Original")
            case .meadowGreen: L("Meadow Green")
            }
        }
    }

    /// Settings and the mounted HUD read the same observed selection. It is a device
    /// preference so switching styles also works from the title screen, before a save is open.
    @Observable final class Preference {
        static let shared = Preference()
        private static let key = "dorlune.hudStyle"
        var style: Style {
            didSet { UserDefaults.standard.set(style.rawValue, forKey: Self.key) }
        }

        private init() {
            style = UserDefaults.standard.string(forKey: Self.key).flatMap(Style.init(rawValue:))
                ?? (DebugLaunch.usesGreenHUD ? .meadowGreen : .original)
        }
    }

    static var available: Bool { pictures.count == 24 }
    static var enabled: Bool { Preference.shared.style == .meadowGreen && available }
    static let ink = Color(red: 48.0 / 255, green: 36.0 / 255, blue: 21.0 / 255)

    private static let pictures: [String: CGImage] = {
        var result: [String: CGImage] = [:]
        for face in Face.allCases {
            for appearance in ["day", "night"] {
                for state in State.allCases {
                    let name = "\(face.rawValue)_\(appearance)_\(state.rawValue)"
                    guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/green-hud"),
                          let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return [:] }
                    result[name] = image
                }
            }
        }
        return result
    }()

    struct Backdrop: View {
        let face: Face
        var pressed = false
        @Environment(\.colorScheme) private var scheme
        @Environment(\.isEnabled) private var enabled
        @Environment(\.greenHUDPressed) private var held

        var body: some View {
            let state: State = enabled ? (pressed || held ? .pressed : .normal) : .disabled
            let name = "\(face.rawValue)_\(scheme == .dark ? "night" : "day")_\(state.rawValue)"
            if let image = pictures[name] {
                if face == .primary || face == .pill {
                    // Keep the native ends at their drawn proportions as the center stretches.
                    let ends = face == .primary ? (16, 16) : (24, 14)
                    GeometryReader { box in
                        let ratio = box.size.height / CGFloat(image.height)
                        let squeeze = min(ratio, box.size.width / CGFloat(ends.0 + ends.1))
                        let left = (CGFloat(ends.0) * squeeze).rounded(.down)
                        let right = (CGFloat(ends.1) * squeeze).rounded(.down)
                        HStack(spacing: 0) {
                            slice(image, x: 0, width: ends.0).frame(width: left)
                            slice(image, x: ends.0, width: image.width - ends.0 - ends.1)
                                .frame(width: max(0, box.size.width - left - right))
                            slice(image, x: image.width - ends.1, width: ends.1).frame(width: right)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                } else {
                    Image(decorative: image, scale: 1).resizable().interpolation(.none)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }

        @ViewBuilder
        private func slice(_ image: CGImage, x: Int, width: Int) -> some View {
            if let crop = image.cropping(to: CGRect(x: x, y: 0, width: width, height: image.height)) {
                Image(decorative: crop, scale: 1).resizable().interpolation(.none)
            }
        }
    }
}

private struct GreenHUDPressKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var greenHUDPressed: Bool {
        get { self[GreenHUDPressKey.self] }
        set { self[GreenHUDPressKey.self] = newValue }
    }
}

struct GreenHUDPillPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.greenHUDPressed, GreenHUDTrial.enabled && configuration.isPressed)
    }
}
