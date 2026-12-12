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
    /// Warm brown, not blue (Jurgen, 2026-12-08: "The HUD needs to be more light brown like before"): the hero's
    /// plate parchment in a honey rim, the round faces' blue recoloured brown (`tools/cartoon_hud.py`, `_warm`),
    /// the timer's ring walnut. Debug flag `bluehud` keeps the blue as reviewed.
    static let warm = !DebugLaunch.blueHUD

    // The review study's colours (review-03 render.py), and the warm HUD's.
    static let cream = Color(red: 1, green: 0.957, blue: 0.847)
    static let gold = Color(red: 1, green: 0.855, blue: 0.471)
    static let track = warm ? Color(red: 0.247, green: 0.153, blue: 0.075) : Color(red: 0.141, green: 0.247, blue: 0.337)
    static let trackLine = warm ? Color(red: 0.443, green: 0.278, blue: 0.133) : Color(red: 0.502, green: 0.686, blue: 0.749)
    // The carved HUD's bright red, blue and green (Jurgen, 2026-12-08: "they should have the previous
    // colors"; the review's wine, navy and brown read too dark).
    static let hp = HUDStyle.hp
    static let mp = HUDStyle.mp
    static let xp = HUDStyle.exp
    static let deep = warm ? Color(red: 0.247, green: 0.141, blue: 0.063) : Color(red: 0.071, green: 0.208, blue: 0.322)
    static let urgent = Color(red: 1, green: 0.45, blue: 0.4)
    /// The warm plate: parchment, its honey rim, its dark outline, and the ink on it.
    static let parchment = Color(red: 1, green: 0.957, blue: 0.851)
    static let parchmentDeep = Color(red: 0.961, green: 0.882, blue: 0.722)
    static let honey = Color(red: 0.882, green: 0.682, blue: 0.392)
    static let outline = Color(red: 0.302, green: 0.180, blue: 0.086)
    static let ink = Color(red: 0.239, green: 0.141, blue: 0.067)
    static let inkDim = Color(red: 0.420, green: 0.290, blue: 0.180)
    /// The chips' dark warm brown, see-through (Jurgen's reference, 2026-12-08).
    static let chip = Color(red: 0.200, green: 0.118, blue: 0.055)

    /// The blank ring every button without a face of its own draws its picture on.
    static let ring = picture(warm ? "ring_warm" : "ring")
    static let level = picture(warm ? "level_warm" : "level")
    static let pane = picture("pane")
    /// The world map button's picture (designer 2's world_map, 28 points on its 44-point ring).
    static let worldMap = picture("world_map")
    static let capsule = picture("capsule")
    /// The share of a ring's side its blue middle takes.
    static let middle: CGFloat = 0.66

    private static var faces: [String: UIImage] = [:]

    /// The face drawn for a button with its picture on it, where there is one: Attack, Guard and Items in
    /// battle; Chat, Bag and More on the HUD (More in battle too).
    static func face(_ icon: GameIcon, inBattle: Bool) -> UIImage? {
        let named: String? = switch (icon, inBattle) {
        case (.talk, false): "chat"
        case (.backpack, false): "bag"
        case (.more, _): "more"
        case (.sword, true): "attack"
        case (.backpack, true), (.heartPlus, true): "items"
        case (.shield, true): "guard"
        default: nil
        }
        guard enabled, let plain = named else { return nil }
        let name = warm ? plain + "_warm" : plain
        // Chat, Bag and More on the HUD: Art Designer 1's pictures on the blank ring (Design's HUD icons
        // review-02, 2026-12-11), where a debug launch has them.
        if !inBattle, ["chat", "bag", "more"].contains(plain), let composed = hudIconFace(plain) { return composed }
        if let face = faces[name] { return face }
        let face = picture(name)
        faces[name] = face
        return face
    }

    /// The middle of the ring's disc in its 168-pixel picture (`ring_warm`, measured), where every HUD
    /// picture's ink is centred, so the three sit alike.
    private static let discMiddle = CGPoint(x: 84, y: 83)

    /// `name`'s picture (90 pixels, 30 points at 3 a point, drawn at that size) on the blank ring, its ink's box
    /// centred on the ring's disc: one rule for all three, no face of its own per button.
    private static func hudIconFace(_ name: String) -> UIImage? {
        let key = "hudicon_" + name
        if let cached = faces[key] { return cached }
        guard let ring = ring?.cgImage, let icon = hudIcons[name]?.cgImage else { return nil }
        let box = inkBox(icon)
        let side = CGFloat(ring.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            UIImage(cgImage: ring).draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            let origin = CGPoint(x: (discMiddle.x - box.midX).rounded(), y: (discMiddle.y - box.midY).rounded())
            UIImage(cgImage: icon).draw(in: CGRect(origin: origin, size: CGSize(width: icon.width, height: icon.height)))
        }
        guard let cg = image.cgImage else { return nil }
        let face = UIImage(cgImage: cg, scale: 3, orientation: .up)
        faces[key] = face
        return face
    }

    /// The box round a picture's ink (alpha over 20), in its pixels, top down.
    private static func inkBox(_ image: CGImage) -> CGRect {
        let width = image.width, height = image.height
        var alpha = [UInt8](repeating: 0, count: width * height)
        let drawn: Bool = alpha.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return CGRect(x: 0, y: 0, width: width, height: height) }
        var minX = width, maxX = -1, minY = height, maxY = -1
        for y in 0..<height {
            for x in 0..<width where alpha[y * width + x] > 20 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= minX else { return CGRect(x: 0, y: 0, width: width, height: height) }
        // The context's memory holds the picture's rows top down, as drawn.
        return CGRect(x: CGFloat(minX), y: CGFloat(minY), width: CGFloat(maxX - minX + 1), height: CGFloat(maxY - minY + 1))
    }

    /// Art Designer 1's HUD pictures (`chat`, `bag`, `more`, review-02). Not in the repository yet: a debug
    /// launch loads them from the folder at `TALES_OF_DORLUNE_HUDICONS`, as the weather art is; without it, none.
    private static let hudIcons: [String: UIImage] = {
        // Bundled since 0.9.353 (art/cartoon/hud/icon_<name>.png, 90 pixels, 30 points at 3x); a debug
        // launch's TALES_OF_DORLUNE_HUDICONS folder still wins where it has the file.
        var out: [String: UIImage] = [:]
        for name in ["chat", "bag", "more"] {
            if let image = picture("icon_" + name) { out[name] = image }
        }
        #if DEBUG
        if DebugLaunch.isActive, let folder = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_HUDICONS"] {
            for name in ["chat", "bag", "more"] {
                if let data = FileManager.default.contents(atPath: (folder as NSString).appendingPathComponent(name + ".png")),
                   let image = UIImage(data: data, scale: 3) { out[name] = image }
            }
        }
        #endif
        return out
    }()

    /// Art Designer 2's chip pictures (2026-12-08, review-01, 34 points at 3 pixels a point, a point clear
    /// round them): `coin`, `sun`, `moon`, `location_pin`. Nil outside the cartoon HUD.
    static func chipIcon(_ name: String) -> UIImage? {
        guard enabled else { return nil }
        let key = "chip_" + name
        if let cached = faces[key] { return cached }
        let image = picture(key)
        faces[key] = image
        return image
    }

    /// How far right a chip's picture moves, as a share of its height, so the middle of its ink (not of
    /// its box) sits over the chip's left end: the moon's crescent is all at its left, and the chip's end
    /// showed clear of it (Jurgen, 2026-12-08: "the chip's left edge should sit visibly under the moon, like
    /// the coin does"). The coin, sun and pin come out at a point or less.
    static func chipNudge(_ name: String) -> CGFloat {
        inkNudge(chipIcon(name), key: name)
    }

    /// `chipNudge` for any chip picture, remembered under `key`.
    static func inkNudge(_ picture: UIImage?, key name: String) -> CGFloat {
        if let known = nudges[name] { return known }
        var nudge: CGFloat = 0
        if let image = picture?.cgImage {
            let width = image.width, height = image.height
            var alpha = [UInt8](repeating: 0, count: width * height)
            let drawn: Bool = alpha.withUnsafeMutableBytes { raw in
                guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            if drawn {
                var sum: Double = 0, moment: Double = 0
                for y in 0..<height {
                    for x in 0..<width {
                        let a = Double(alpha[y * width + x]); sum += a; moment += a * (Double(x) + 0.5)
                    }
                }
                if sum > 0 { nudge = CGFloat((Double(width) / 2 - moment / sum) / Double(height)) }
            }
        }
        nudges[name] = nudge
        return nudge
    }
    private static var nudges: [String: CGFloat] = [:]

    /// Art Designer 2's weather pictures (weather-icons review-01, 2026-12-08: clear, cloudy, rain, storm,
    /// fog and snow, by day and by night), bundled since 0.9.354 (art/cartoon/hud/weather, 3 pixels a point):
    /// `pixels` 288 for the weather window's 96 points, 102 for the chip's 34, 72 for 24. A debug launch's
    /// manifest at `TALES_OF_DORLUNE_WEATHERART` still wins where it has the file.
    static func weatherIcon(_ weather: Weather, night: Bool, large: Bool) -> UIImage? {
        weatherIcon(weather, night: night, pixels: large ? 288 : 102)
    }

    static func weatherIcon(_ weather: Weather, night: Bool, pixels: Int) -> UIImage? {
        let key = "\(weather.rawValue)_\(night ? "night" : "day")_\(pixels)"
        if let cached = faces["weather_" + key] { return cached }
        var data: Data?
        if let file = weatherFiles?[key] { data = FileManager.default.contents(atPath: file) }
        if data == nil, let url = Bundle.main.url(forResource: "weather_" + key, withExtension: "png", subdirectory: "art/cartoon/hud/weather") {
            data = try? Data(contentsOf: url)
        }
        guard let data, let image = UIImage(data: data, scale: 3) else { return nil }
        faces["weather_" + key] = image
        return image
    }

    /// The drawing's file size for a picture `points` across: the smallest of 72, 102 and 288 pixels that
    /// covers it at 3 pixels a point, so a forecast cell isn't a 288 shrunk.
    static func weatherPixels(for points: CGFloat) -> Int {
        let needed = points * 3
        return [72, 102, 288].first { CGFloat($0) >= needed - 0.5 } ?? 288
    }

    /// `weather_period_pixels` → its file, from a debug launch's manifest `files`.
    private static let weatherFiles: [String: String]? = {
        #if DEBUG
        guard DebugLaunch.isActive, let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_WEATHERART"],
              let data = FileManager.default.contents(atPath: path),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["files"] as? [[String: Any]] else { return nil }
        let folder = (path as NSString).deletingLastPathComponent
        var out: [String: String] = [:]
        for entry in list {
            guard let weather = entry["weather"] as? String, let period = entry["period"] as? String,
                  let file = entry["file"] as? String, let name = file.split(separator: "/").last,
                  let pixels = name.split(separator: "_").last?.split(separator: ".").first else { continue }
            out["\(weather)_\(period)_\(pixels)"] = (folder as NSString).appendingPathComponent(file)
        }
        return out.isEmpty ? nil : out
        #else
        return nil
        #endif
    }()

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
    /// A skill's colour (Jurgen, 2026-12-08: "the colors of the skills should flow in the button"): soft
    /// in the middle behind its picture, fading out into the brown ring's own middle at its edge.
    var glow: Color? = nil
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        ZStack {
            if let face {
                Image(uiImage: face).resizable().interpolation(.high)
            } else {
                if let ring = FairyHUD.ring { Image(uiImage: ring).resizable().interpolation(.high) }
                if let glow {
                    let middle = size * FairyHUD.middle
                    Circle()
                        .fill(RadialGradient(stops: [.init(color: glow.opacity(0.95), location: 0),
                                                     .init(color: glow.opacity(0.75), location: 0.55),
                                                     .init(color: glow.opacity(0), location: 1)],
                                             center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: middle * 0.56))
                        .overlay(Ellipse()
                            .fill(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                            .frame(width: middle * 0.62, height: middle * 0.34)
                            .offset(y: -middle * 0.24))
                        .frame(width: middle, height: middle)
                        .clipShape(Circle())
                }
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
                Capsule().fill(FairyHUD.track.opacity(0.75))
                if share > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0.8), color], startPoint: .top, endPoint: .bottom))
                        .frame(width: max(proxy.size.height - 2, (proxy.size.width - 2) * share))
                        .padding(1)
                }
                Capsule().strokeBorder(FairyHUD.trackLine, lineWidth: 1)
            }
            .overlay {
                HStack(spacing: 2) {
                    Text(tag)
                    Spacer(minLength: 0)
                    Text(verbatim: "\(value)/\(maximum)").monospacedDigit()
                }
                .font(HUDStyle.font(8))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.8), radius: 0, x: 0.5, y: 0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tag)
        .accessibilityValue("\(value) / \(maximum)")
    }
}

/// The hero's plate in the kit (review-03's study): the blue pane, the face in the gold ring at its top left
/// and the level on the small gold ring under it; the three bars beside them (no name or class since 0.9.330,
/// Jurgen, 2026-12-08: "The name and class can be removed from the hero HUD").
struct FairyHeroPlate: View {
    let face: UIImage
    let level: Int
    let hp: (Int, Int)
    let mp: (Int, Int)
    let exp: (Int, Int)
    let glowing: Bool
    let width: CGFloat
    @State private var pulse = false

    // The carved HUD's layout (Jurgen, 2026-12-08: "the bigger hero avatar and a small level badge"): the
    // face's ring as tall as the row over the plate's left end, the level small on its lower left, the
    // bars on the plate to its right (no name or class since 0.9.330).
    static let height: CGFloat = 76
    private static let ring: CGFloat = 76
    private static let plateX: CGFloat = 22
    // Bars as slim as the carved plate's (Jurgen, 2026-12-08: at 14 "way too big").
    private static let plateHeight: CGFloat = 56
    private static let bar: CGFloat = 10
    private static let badge: CGFloat = 26
    private static let barGap: CGFloat = 4

    var body: some View {
        let plateY = (Self.height - Self.plateHeight) / 2
        let barsX: CGFloat = Self.ring + 6
        ZStack(alignment: .topLeading) {
            Group {
                if FairyHUD.warm { FairyParchment() } else { FairyPane() }
            }
            .frame(width: width - Self.plateX, height: Self.plateHeight)
            .offset(x: Self.plateX, y: plateY)
            // The three bars in the plate's middle, now the name's line above them is gone.
            VStack(alignment: .leading, spacing: Self.barGap) {
                FairyBar(tag: L("HP"), value: hp.0, maximum: hp.1, color: FairyHUD.hp).frame(height: Self.bar)
                FairyBar(tag: L("MP"), value: mp.0, maximum: mp.1, color: FairyHUD.mp).frame(height: Self.bar)
                FairyBar(tag: L("XP"), value: exp.0, maximum: exp.1, color: FairyHUD.xp).frame(height: Self.bar)
            }
            .frame(width: width - barsX - 10, height: Self.plateHeight, alignment: .leading)
            .offset(x: barsX, y: plateY)
            ZStack {
                // The gold ring's middle is painted over: the face fills its window, head and shoulders.
                if let art = FairyHUD.level { Image(uiImage: art).resizable().interpolation(.high) }
                AvatarImage(image: face, size: Self.ring * 0.7, inset: 0, smooth: true)
                    .background(Circle().fill(RadialGradient(colors: [FairyHUD.parchment, FairyHUD.parchmentDeep],
                                                             center: UnitPoint(x: 0.4, y: 0.35), startRadius: 1, endRadius: Self.ring * 0.4)))
                    .clipShape(Circle())
            }
            .frame(width: Self.ring, height: Self.ring)
            .shadow(color: glowing ? FairyHUD.gold.opacity(pulse ? 1 : 0.3) : .black.opacity(0.35),
                    radius: glowing ? 8 : 2, y: glowing ? 0 : 2)
            FairyLevelBadge(level: level, size: Self.badge)
                .offset(x: -2, y: Self.height - Self.badge + 2)
        }
        .frame(width: width, height: Self.height, alignment: .topLeading)
        .onAppear {
            guard glowing else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// The warm hero plate's backdrop (Jurgen, 2026-12-08: "more light brown like before"): parchment in a honey
/// rim inside a dark brown outline, as the carved plate was.
struct FairyParchment: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        shape.fill(LinearGradient(colors: [FairyHUD.parchment, FairyHUD.parchmentDeep], startPoint: .top, endPoint: .bottom))
            .overlay(shape.inset(by: 2).strokeBorder(
                LinearGradient(colors: [Color(red: 0.976, green: 0.839, blue: 0.561), FairyHUD.honey], startPoint: .top, endPoint: .bottom),
                lineWidth: 4))
            .overlay(shape.strokeBorder(FairyHUD.outline, lineWidth: 2))
            .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 2)
    }
}

/// A chip in the HUD (Jurgen's reference, 2026-12-08): a compact see-through dark brown capsule, the figures
/// bold and white, the picture bigger than the capsule and over its left end.
struct FairyChip<Picture: View>: View {
    let text: String
    let size: CGFloat
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        // Smaller than 0.9.326's 30-point chip (Jurgen, 2026-12-08: "the money and time chips are too big").
        let height = (size * 1.85).rounded()
        let icon = (height * 1.15).rounded()
        ZStack(alignment: .leading) {
            Text(text)
                .font(HUDStyle.font(size - 1).weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.7), radius: 0, x: 0, y: 1)
                .lineLimit(1)
                .fixedSize()
                // 10 points clear of the icon (iOS App Designer, 2026-12-08: the sun touched "1 PM" at 5).
                .padding(.leading, icon * 0.5 + 8)
                .padding(.trailing, 10)
                .frame(height: height)
                .background(Capsule().fill(FairyHUD.chip.opacity(0.78)))
                .overlay(Capsule().strokeBorder(.black.opacity(0.25), lineWidth: 1))
                .padding(.leading, icon * 0.5)
            // The picture as big as the chip's icon (its art keeps a point clear round it).
            picture()
                .frame(width: icon, height: icon)
                .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1.5)
        }
        .frame(height: icon)
    }
}

/// The joystick's knob in the warm HUD (Jurgen, 2026-12-08: the blue knob's star removed, "a clean brown"):
/// a honey-to-walnut dome in the plate's dark outline, a cream rim inside it and a soft light at its top
/// left, drawn, so nothing is baked into it.
struct FairyKnob: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(red: 0.902, green: 0.682, blue: 0.408),
                                                      Color(red: 0.690, green: 0.443, blue: 0.220),
                                                      Color(red: 0.471, green: 0.282, blue: 0.125)],
                                             center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0, endRadius: side * 0.62))
                Circle().inset(by: side * 0.07)
                    .strokeBorder(FairyHUD.parchment.opacity(0.55), lineWidth: max(1.5, side * 0.035))
                Ellipse()
                    .fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: side * 0.5, height: side * 0.3)
                    .offset(x: -side * 0.08, y: -side * 0.2)
                Circle().strokeBorder(FairyHUD.outline, lineWidth: max(2, side * 0.045))
            }
            .frame(width: side, height: side)
        }
    }
}

// MARK: - Gel buttons and the home screen

/// A gel capsule's colour (Art Designer 2's production 04, approved look): blue for every button, gold for
/// the title's Continue, green to confirm, danger for a risk or a loss; grey when it can't be used. Brown for
/// the HUD's own action buttons (Talk to, Open, Pick up, Trade), the round HUD buttons' warm brown (the iOS App
/// Designer, 2026-12-10: "do not leave that button blue, and do not make it gold either").
enum GelColour: String {
    case blue, gold, green, danger, brown

    /// The button's tint as a gel: green and the warning tints as theirs, everything else blue.
    static func `for`(_ tint: Color) -> GelColour {
        switch tint {
        case HUDStyle.green: .green
        case HUDStyle.danger, HUDStyle.orange: .danger
        default: .blue
        }
    }

    /// The lettering's 1-point shadow: the gel's own deep shade.
    var ink: Color {
        switch self {
        case .blue: Color(red: 0.035, green: 0.157, blue: 0.392)
        case .gold: Color(red: 0.420, green: 0.235, blue: 0.020)
        case .green: Color(red: 0.039, green: 0.235, blue: 0.067)
        case .danger: Color(red: 0.333, green: 0.035, blue: 0.020)
        case .brown: Color(red: 0.149, green: 0.078, blue: 0.031)
        }
    }
}

/// The gel capsules' pictures (art/cartoon/buttons, `tools/cartoon_home.py`): drawn at 34, 44 and 56 points
/// tall, scaled evenly to the button's own height so their round ends stay round, and stretched across
/// their middle only.
enum GelArt {
    private struct Cap: Decodable { let height: CGFloat; let cap: CGFloat }
    private static let caps: [String: Cap] = {
        guard let url = Bundle.main.url(forResource: "buttons", withExtension: "json", subdirectory: "art/cartoon/buttons"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: Cap].self, from: data)) ?? [:]
    }()
    private static var pictures: [String: CGImage] = [:]

    static let available = !caps.isEmpty

    /// The master nearest above `height` (the 56 for anything taller), named as the art is.
    /// `sparkles` false: blue's plain twin, its two painted sparkles cleared (`-plain`, tools/cartoon_home.py),
    /// for the small compact buttons (Jurgen, 2026-12-08).
    static func name(_ colour: GelColour, pressed: Bool, enabled: Bool, height: CGFloat, sparkles: Bool = true) -> String {
        let drawn = height <= 38 ? 34 : height <= 49 ? 44 : 56
        guard enabled else { return "gel-grey-disabled-h\(drawn)" }
        let name = "gel-\(colour.rawValue)-\(pressed ? "pressed" : "normal")-h\(drawn)"
        return !sparkles && caps[name + "-plain"] != nil ? name + "-plain" : name
    }

    /// The picture at `height` points tall, and its ends' width at that size.
    static func picture(_ name: String, height: CGFloat) -> (image: UIImage, cap: CGFloat)? {
        guard let cap = caps[name], height > 0 else { return nil }
        let cgImage: CGImage
        if let cached = pictures[name] {
            cgImage = cached
        } else {
            guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/cartoon/buttons"),
                  let data = try? Data(contentsOf: url), let image = UIImage(data: data)?.cgImage else { return nil }
            pictures[name] = image
            cgImage = image
        }
        let scale = CGFloat(cgImage.height) / height
        return (UIImage(cgImage: cgImage, scale: scale, orientation: .up), cap.cap * height / cap.height)
    }
}

/// A button's gel capsule, as big as the button: the picture scaled to its height, its ends kept whole and
/// its middle stretched; on a button too short for both ends, squeezed whole.
struct GelButtonFace: View {
    let colour: GelColour
    let pressed: Bool
    var sparkles = true
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let name = GelArt.name(colour, pressed: pressed, enabled: isEnabled, height: size.height, sparkles: sparkles)
            if let (image, cap) = GelArt.picture(name, height: size.height) {
                if size.width >= cap * 2 {
                    Image(uiImage: image)
                        .resizable(capInsets: EdgeInsets(top: 0, leading: cap, bottom: 0, trailing: cap), resizingMode: .stretch)
                        .frame(width: size.width, height: size.height)
                } else {
                    Image(uiImage: image).resizable().frame(width: size.width, height: size.height)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The home screen's painted clearing (Jurgen chose "A Sunlit Adventure Clearing"; home production 12):
/// upright or on its side as the screen is, centred and filling it. Nil when the art isn't there.
struct HomeBackdrop: View {
    static let available = Bundle.main.url(forResource: "home_portrait", withExtension: "jpg", subdirectory: "art/cartoon/home") != nil

    private static let portrait = picture("home_portrait")
    private static let landscape = picture("home_landscape")

    private static func picture(_ name: String) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "art/cartoon/home"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data, scale: 3)
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height
            if let image = wide ? Self.landscape : Self.portrait {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
