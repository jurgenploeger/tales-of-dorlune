import SpriteKit

/// Shared waystone travel on the continent and inside individual maps. Its portal and sparks use
/// native pixels in the rune colours of the source and destination stones.
@MainActor
enum WaystoneMagic {
    /// The light's two colours: `light`, its runes' brightest, and `accent`, their deepest, at the
    /// light's edges.
    struct Glow {
        let light: UIColor
        let accent: UIColor

        /// The stone's own, ungraded: cyan (its role's colour on the HUD) and a violet.
        static let standard = Glow(light: UIColor(red: 0.4, green: 0.95, blue: 1, alpha: 1),
                                   accent: UIColor(red: 0.62, green: 0.5, blue: 1, alpha: 1))
        private static var found: [String: Glow] = [:]

        /// The waystone's colours in land `mapID` (a cave, or a land with no palette: `standard`).
        static func of(_ mapID: String?) -> Glow {
            guard let mapID else { return standard }
            if let known = found[mapID] { return known }
            let glow = runes(in: mapID) ?? standard
            found[mapID] = glow
            return glow
        }

        /// The runes' pixels (the sprite's blues) as the land's palette grades them: the brightest
        /// lit up as the light, the deepest as the accent.
        private static func runes(in mapID: String) -> Glow? {
            guard let palette = Content.shared.map(mapID)?.theme.palette,
                  let source = ArtLibrary.shared.gradedTile("waystone", palette: nil),
                  let graded = ArtLibrary.shared.gradedTile("waystone", palette: palette),
                  source.width == graded.width, source.height == graded.height,
                  let before = PixelImage.pixels(of: source, width: source.width, height: source.height),
                  let after = PixelImage.pixels(of: graded, width: graded.width, height: graded.height)
            else { return nil }
            func hsb(_ pixels: [UInt8], _ index: Int) -> (h: CGFloat, s: CGFloat, b: CGFloat)? {
                let alpha = CGFloat(pixels[index + 3])
                guard alpha >= 200 else { return nil }
                var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                UIColor(red: CGFloat(pixels[index]) / alpha, green: CGFloat(pixels[index + 1]) / alpha,
                        blue: CGFloat(pixels[index + 2]) / alpha, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
                return (h, s, b)
            }
            var runes: [(h: CGFloat, s: CGFloat, b: CGFloat)] = []
            for index in stride(from: 0, to: before.count, by: 4) {
                // A rune as drawn: blue (its moss and stone aren't), coloured and lit.
                guard let drawn = hsb(before, index), (0.5...0.7).contains(drawn.h), drawn.s > 0.3, drawn.b > 0.45,
                      let shown = hsb(after, index), shown.s > 0.2 else { continue }
                runes.append(shown)
            }
            guard let brightest = runes.max(by: { $0.s * $0.b < $1.s * $1.b }),
                  let deepest = runes.min(by: { $0.b < $1.b }) else { return nil }
            return Glow(light: UIColor(hue: brightest.h, saturation: min(1, brightest.s) * 0.75, brightness: 1, alpha: 1),
                        accent: UIColor(hue: deepest.h, saturation: min(1, deepest.s), brightness: 0.95, alpha: 1))
        }
    }
    static let gather = 1.15, vanish = 0.45
    static var length: Double { gather + vanish }
    static let arrival = 1.3

    static func away(_ player: Walker, from stone: CGPoint?, glow: Glow, in parent: SKNode, then done: @escaping () -> Void) {
        let feet = player.position
        let still = BattlePixels.reduceMotion
        TravelPixels.portal("waystone", at: feet, duration: length, tint: glow.light, in: parent)
        let rune = BattlePixels.art("rune", 64, 32, 4)
        BattlePixels.play(rune, at: feet, scale: 1.15, tint: glow.accent, z: TravelPixels.depth - 2, in: parent)
        if let stone {
            let start = stone + CGVector(dx: 0, dy: 24)
            BattlePixels.play(BattlePixels.spark, at: start, scale: 1.3, tint: glow.light, z: TravelPixels.depth, in: parent)
            if !still {
                for index in 0..<4 {
                    TravelPixels.mote(from: start, to: feet + CGVector(dx: 0, dy: 16), tint: glow.accent,
                                      delay: 0.25 + Double(index) * 0.09, in: parent)
                }
            }
        }
        let blend = SKAction.sequence([.wait(forDuration: gather), .run { [weak player, weak parent] in
            guard let parent else { return }
            BattlePixels.play(BattlePixels.spark, at: feet + CGVector(dx: 0, dy: 19), scale: 1.65,
                              tint: glow.light, z: TravelPixels.depth + 2, in: parent)
            if !still {
                player?.sprite.color = glow.light
                player?.sprite.colorBlendFactor = 0.5
            }
        }])
        parent.run(blend)
        let departure = still ? TravelPixels.opacity([0], step: vanish)
            : TravelPixels.opacity([0.7, 0.35, 0], step: vanish / 3)
        player.run(.sequence([.wait(forDuration: gather), departure]), withKey: "waystone")
        parent.run(.sequence([.wait(forDuration: length), .run(done)]))
    }

    static func hold(_ player: Walker) {
        player.removeAction(forKey: "waystone")
        player.alpha = 0
        player.sprite.colorBlendFactor = 0
        player.sprite.position = .zero
    }

    static func arrive(_ player: Walker, glow: Glow, in parent: SKNode, then done: @escaping () -> Void) {
        let feet = player.position
        TravelPixels.portal("waystone", at: feet, duration: arrival, tint: glow.light, in: parent)
        BattlePixels.play(BattlePixels.art("rune", 64, 32, 4), at: feet, scale: 1.15, tint: glow.accent,
                          z: TravelPixels.depth - 2, in: parent)
        let reveal = BattlePixels.reduceMotion ? TravelPixels.opacity([1], step: 0.35)
            : TravelPixels.opacity([0.35, 0.7, 1], step: 0.35 / 3)
        player.run(.sequence([.wait(forDuration: 0.1), reveal]), withKey: "waystone")
        parent.run(.sequence([.wait(forDuration: arrival), .run(done)]))
    }
}
