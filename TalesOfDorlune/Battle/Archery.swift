import SpriteKit

/// A physical projectile with hand-drawn headings. Axe, whip and staff use their ordinary attacks.
enum Archery {
    private static let arrowSide = 24
    private static let arrows = frames("flight_bow_arrow", size: arrowSide, count: 8)
    private static let chips = frames("flight_bow_hit", size: 12, count: 4)

    private static func frames(_ id: String, size: Int, count: Int) -> [SKTexture] {
        guard let image = ArtLibrary.shared.artImage(id)?.cgImage,
              image.width == size * count, image.height == size else { return [] }
        return (0..<count).compactMap { frame in
            let rect = CGRect(x: frame * size, y: 0, width: size, height: size)
            guard let cell = image.cropping(to: rect) else { return nil }
            let texture = SKTexture(cgImage: cell)
            texture.filteringMode = .nearest
            return texture
        }
    }

    static func heading(from start: CGPoint, to end: CGPoint) -> Int {
        let step = atan2(end.y - start.y, end.x - start.x) / (.pi / 4)
        return (Int(step.rounded()) + 8) % 8
    }

    static func travelTime(from start: CGPoint, to end: CGPoint) -> TimeInterval {
        max(0.14, min(0.45, hypot(end.x - start.x, end.y - start.y) / 820))
    }

    static func contact(at point: CGPoint, critical: Bool, in stage: SKNode) {
        guard let first = chips.first else { return }
        let still = UIAccessibility.isReduceMotionEnabled
        let side: CGFloat = critical ? 24 : 12
        let chip = SKSpriteNode(texture: still ? chips[1] : first, size: CGSize(width: side, height: side))
        chip.position = CGPoint(x: point.x.rounded(), y: point.y.rounded())
        chip.zPosition = 19_510
        stage.addChild(chip)
        let beat: SKAction = still ? .wait(forDuration: 0.2) : .animate(with: chips, timePerFrame: 0.05)
        chip.run(.sequence([beat, .removeFromParent()]))
    }

    static func fly(from start: CGPoint, to end: CGPoint, duration: TimeInterval, scale: CGFloat, in stage: SKNode) {
        guard !UIAccessibility.isReduceMotionEnabled, arrows.count == 8 else { return }
        let heading = heading(from: start, to: end)
        let density: CGFloat
        let origin: CGPoint
        if let scene = stage.scene, let view = scene.view {
            let viewOrigin = view.convert(stage.convert(CGPoint.zero, to: scene), from: scene)
            let unit = view.convert(stage.convert(CGPoint(x: 1, y: 0), to: scene), from: scene)
            let backing = view.contentScaleFactor
            density = max(0.01, hypot(unit.x - viewOrigin.x, unit.y - viewOrigin.y) * backing)
            origin = CGPoint(x: viewOrigin.x * backing, y: -viewOrigin.y * backing)
        } else {
            density = 1
            origin = .zero
        }
        let pitch = max(1, (density * scale).rounded()) / density
        let side = CGFloat(arrowSide) * pitch
        let arrow = SKSpriteNode(texture: arrows[heading], size: CGSize(width: side, height: side))
        arrow.zPosition = 19_500
        let angle = CGFloat(heading) * .pi / 4
        let tip = CGVector(dx: cos(angle) * 8 * pitch, dy: sin(angle) * 8 * pitch)
        let destination = end + tip * -1
        arrow.position = start
        stage.addChild(arrow)
        arrow.run(.sequence([.customAction(withDuration: duration) { node, time in
            let position = start + (destination - start) * min(1, time / CGFloat(duration))
            node.position = CGPoint(x: ((position.x * density + origin.x).rounded() - origin.x) / density,
                                    y: ((position.y * density + origin.y).rounded() - origin.y) / density)
        }, .removeFromParent()]))
    }
}
