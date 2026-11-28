import SpriteKit

/// A physical projectile with hand-drawn headings. Axe, whip and staff use their ordinary attacks.
enum Archery {
    private static let arrowSide = 24
    private static let arrows = frames("flight_bow_arrow", size: arrowSide, count: headings.count)
    // Image-space tips for the eight compass frames, followed by the two shallow launch frames.
    // The held full-draw texture contains the same launch raster, with its tip at (21, 14).
    static let heldTip = CGPoint(x: 5.5, y: 1.5)
    private static let tips = [
        (22, 12), (19, 4), (12, 2), (4, 4), (2, 11), (4, 19), (11, 22), (19, 19),
        (21, 9), (2, 9),
    ]
    private static let headings = (0..<8).map { CGFloat($0) * .pi / 4 }
        + [atan(CGFloat(1) / 3), .pi - atan(CGFloat(1) / 3)]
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

    /// The tip leaves on the drawn bow's upward line, then curves all the way to the same hit point.
    struct Shot {
        let start: CGPoint
        let end: CGPoint
        let control: CGPoint

        init(from start: CGPoint, to end: CGPoint, way: CGFloat, pitch: CGFloat) {
            self.start = start
            self.end = end
            let lead = max(8 * pitch, abs(end.x - start.x) / 2)
            self.control = start + CGVector(dx: way * lead, dy: lead / 3)
        }

        func tip(at t: CGFloat) -> CGPoint {
            let remaining = 1 - t
            return start + (control - start) * (2 * remaining * t) + (end - start) * (t * t)
        }

        func heading(at t: CGFloat) -> Int {
            let first = (control - start) * (1 - t)
            let last = (end - control) * t
            let angle = atan2(first.dy + last.dy, first.dx + last.dx)
            return Archery.headings.indices.max {
                cos(Archery.headings[$0] - angle) < cos(Archery.headings[$1] - angle)
            } ?? 0
        }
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

    static func fly(_ shot: Shot, duration: TimeInterval, pitch: CGFloat, in stage: SKNode) {
        guard !UIAccessibility.isReduceMotionEnabled, arrows.count == headings.count else { return }
        let density: CGFloat
        if let scene = stage.scene, let view = scene.view {
            let origin = view.convert(stage.convert(CGPoint.zero, to: scene), from: scene)
            let unit = view.convert(stage.convert(CGPoint(x: 1, y: 0), to: scene), from: scene)
            density = max(0.01, hypot(unit.x - origin.x, unit.y - origin.y) * view.contentScaleFactor)
        } else {
            density = 1
        }
        let side = CGFloat(arrowSide) * pitch
        let arrow = SKSpriteNode(texture: nil, size: CGSize(width: side, height: side))
        arrow.zPosition = 19_500

        func show(_ arrow: SKSpriteNode, at t: CGFloat) {
            let heading = shot.heading(at: t)
            arrow.texture = arrows[heading]
            // Anchor each pre-drawn heading at its tip, so a frame swap never nudges the flight path.
            let (x, y) = tips[heading]
            arrow.anchorPoint = CGPoint(x: (CGFloat(x) + 0.5) / CGFloat(arrowSide),
                                        y: 1 - (CGFloat(y) + 0.5) / CGFloat(arrowSide))
            let offset = shot.tip(at: t) - shot.start
            arrow.position = t == 1 ? shot.end : shot.start + CGVector(dx: (offset.dx * density).rounded() / density,
                                                                       dy: (offset.dy * density).rounded() / density)
        }

        show(arrow, at: 0)
        stage.addChild(arrow)
        arrow.run(.sequence([.customAction(withDuration: duration) { node, time in
            guard let arrow = node as? SKSpriteNode else { return }
            show(arrow, at: min(1, time / CGFloat(duration)))
        }, .removeFromParent()]))
    }
}
