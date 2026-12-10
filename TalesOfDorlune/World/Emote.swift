import SpriteKit
import UIKit

/// An emote: a little speech bubble with a picture in it, popped over someone's head for a few seconds
/// (the user, 2026-11-17: "Can we add these emote/reactions features to the game?"). You pick one by the
/// chat's box (`ChatView`); the adventurers round you use them too, and answer yours (`Crowd.answer`).
/// Exported from the picked ChatGPT sheet by `tools/emote_art.py` (`art/sprites/emote_<name>.png`), shown as drawn, not graded by a land.
enum Emote: String, CaseIterable, Identifiable {
    case heart, wave, happy, laugh, exclaim, question, dots, idea, music, check, sweat, sleep, gloom, sun, anger

    var id: String { rawValue }

    /// What it says, for VoiceOver and the picker.
    var label: String {
        switch self {
        case .heart: L("Love")
        case .wave: L("Wave")
        case .happy: L("Happy")
        case .laugh: L("Laugh")
        case .exclaim: L("Surprised")
        case .question: L("Puzzled")
        case .dots: L("Thinking")
        case .idea: L("Idea")
        case .music: L("Singing")
        case .check: L("Agreed")
        case .sweat: L("Nervous")
        case .sleep: L("Sleepy")
        case .gloom: L("Gloomy")
        case .sun: L("Sunny")
        case .anger: L("Angry")
        }
    }

    /// Its picture, as drawn.
    var image: UIImage? { ArtLibrary.shared.artImage("emote_" + rawValue) }

    /// Its picture alone, without the bubble drawn round it: what goes in a speech bubble over
    /// someone's head (`Nodes.emoteBubble`).
    var icon: UIImage? { ArtLibrary.shared.artImage("emote_" + rawValue + "_icon") }

    /// Art Designer 2's cartoon emotes (chat-emotes review 01, 2026-12-08), private development only: read
    /// from the review folder at `TALES_OF_DORLUNE_CHATEMOTES` in a Debug launch, never bundled; nil without it.
    /// Art Designer 2's cartoon emotes (review-01), bundled in `art/cartoon/emotes/{bubble,picker}` since 0.9.339
    /// (Jurgen, 2026-12-10: art cleared), shown in the cartoon world only; the pixel set stays the fallback.
    /// A debug launch can point `TALES_OF_DORLUNE_CHATEMOTES` at a review folder (`exports/3x`, `picker-3x`) instead.
    private static let cartoonFolder: String? = {
        if DebugLaunch.isActive, let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_CHATEMOTES"],
           FileManager.default.fileExists(atPath: path + "/manifest.json") { return path }
        guard DebugLaunch.cartoonWorld,
              let root = Bundle.main.resourceURL?.appendingPathComponent("art/cartoon/emotes").path,
              FileManager.default.fileExists(atPath: root + "/bubble") else { return nil }
        return root
    }()

    /// Bundled folders have their own names; a review folder keeps the designer's.
    private static var bundled: Bool { cartoonFolder?.hasSuffix("art/cartoon/emotes") ?? false }

    private static var cartoons: [String: UIImage] = [:]

    /// A cartoon picture at 3 pixels a point (`side` pixels square), or nil.
    private func cartoon(_ folder: String, side: CGFloat) -> UIImage? {
        guard let root = Self.cartoonFolder else { return nil }
        let key = folder + "/" + rawValue
        if let known = Self.cartoons[key] { return known }
        guard let picture = UIImage(contentsOfFile: "\(root)/\(folder)/\(rawValue).png")?.cgImage,
              CGFloat(picture.width) == side, CGFloat(picture.height) == side else { return nil }
        let image = UIImage(cgImage: picture, scale: 3, orientation: .up)
        Self.cartoons[key] = image
        return image
    }

    /// The cartoon glyph for a speech bubble: a 28-point transparent canvas, in its own colours.
    var cartoonGlyph: UIImage? { cartoon(Self.bundled ? "bubble" : "exports/3x", side: 84) }

    /// The cartoon glyph for the picker: 32 points, in a 48 × 40 cell.
    var pickerGlyph: UIImage? { cartoon(Self.bundled ? "picker" : "picker-3x", side: 96) }

    /// It in the bubble it pops up in (`Nodes.emoteBubbleImage`), for the chat's button and picker.
    var bubble: UIImage? {
        if let known = Self.bubbles[self] { return known }
        if let glyph = cartoonGlyph {
            let image = Nodes.emoteBubbleImage(cartoon: glyph).image
            Self.bubbles[self] = image
            return image
        }
        guard let icon else { return nil }
        let image = Nodes.emoteBubbleImage(icon).image
        Self.bubbles[self] = image
        return image
    }
    private static var bubbles: [Emote: UIImage] = [:]

    /// Its picture for the map, hard-edged; nil if it isn't drawn.
    var texture: SKTexture? {
        if let known = Self.textures[self] { return known }
        guard let picture = image?.cgImage else { return nil }
        let texture = SKTexture(cgImage: picture)
        texture.filteringMode = .nearest
        Self.textures[self] = texture
        return texture
    }
    private static var textures: [Emote: SKTexture] = [:]

    /// The emote someone answers this one with: a heart for a heart, a wave for a wave, a laugh at a
    /// laugh, a question met with thinking.
    var answer: Emote {
        switch self {
        case .heart: .heart
        case .wave: .wave
        case .happy, .laugh, .music: [.laugh, .happy, .music].randomElement() ?? .happy
        case .exclaim: .question
        case .question: .dots
        case .dots, .idea: .idea
        case .check: .check
        case .sweat, .gloom: .sweat
        case .sleep: .sleep
        case .sun: .sun
        case .anger: .sweat
        }
    }
}
