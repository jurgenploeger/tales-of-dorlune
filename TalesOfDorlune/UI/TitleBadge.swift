import SpriteKit
import SwiftUI

/// The equipped title on the Hero page and adventurer profiles uses the same seal and plaque
/// as the title picker.
struct TitleBadge: View {
    let title: TitleDef
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 6) {
            GuildSealArt.medal(title.tier)
                .resizable().interpolation(.none)
                .frame(width: 23, height: 25)
            Text(title.name)
                .font(HUDStyle.title(size))
                .foregroundStyle(HUDStyle.cream)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(GuildSealArt.wood(banner: false))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Title: {title}", ["title": title.name]))
    }
}

/// The map uses the same native seal next to the outlined title text, so it stays legible
/// on terrain and can sit above the existing name without a wide panel.
final class MapTitleTag: SKNode {
    private static var medals: [Int: SKTexture] = [:]

    init(_ title: TitleDef) {
        super.init()
        let label = NameTag(title.name, color: UIColor(red: 1, green: 0.97, blue: 0.88, alpha: 1), size: 9)
        addChild(label)
        accessibilityLabel = L("Title: {title}", ["title": title.name])
        if let texture = Self.medal(title.tier) {
            let width = label.calculateAccumulatedFrame().width
            let icon = SKSpriteNode(texture: texture, size: texture.size() * 0.5)
            let gap: CGFloat = 2
            label.position.x = (icon.size.width + gap) / 2
            icon.position = CGPoint(x: -(width + gap) / 2, y: label.calculateAccumulatedFrame().midY)
            icon.zPosition = label.zPosition
            addChild(icon)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private static func medal(_ tier: Int) -> SKTexture? {
        if let known = medals[tier] { return known }
        guard let image = UIImage(named: GuildSealArt.medalName(tier)) else { return nil }
        let texture = SKTexture(image: image)
        texture.filteringMode = .nearest
        medals[tier] = texture
        return texture
    }
}
