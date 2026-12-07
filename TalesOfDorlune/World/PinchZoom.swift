import SpriteKit
import UIKit

/// Pinch to zoom the map (Jurgen, 2026-12-07: "Bring back zooming in the game"; taken out in 0.9.293,
/// 2026-12-03, to keep every art pixel at its own size): two fingers on the map bring the ground closer
/// or take in more of it, within `WorldScene.zoomRange`. A pinch past either end gives a little
/// (`give`) and eases back once you let go (`settleTime`). Only the scene's camera scales: the HUD,
/// the joystick and the battle are SwiftUI or a scene of their own, untouched. Pixel art stays nearest
/// filtered and the camera on whole screen pixels (`WorldScene.updateCamera`, `ContinentScene`); the
/// cartoon art is linear filtered at any zoom (`smooth`). Checked at fractional zooms on the tiles'
/// edges: no seams, so the zoom isn't snapped to device-pixel steps at rest.
@MainActor
final class PinchZoom: NSObject {
    /// How far past the range a pinch stretches, as a share of it, before it eases back.
    static let give: CGFloat = 0.12
    static let settleTime: TimeInterval = 0.22

    private let camera: SKCameraNode
    private let read: () -> CGFloat
    private let write: (CGFloat) -> Void
    /// Whether a pinch may zoom now (not while crossing a border, behind a window or in a fight).
    var isEnabled: () -> Bool = { true }
    /// A pinch starting: its first finger's touch walked you toward it already (the scene's
    /// `touchesBegan`), so the scene stops that walk here.
    var onBegin: () -> Void = {}
    private var start: CGFloat = 1
    private lazy var recognizer = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
    private static let settleKey = "pinch-settle"

    /// `read`/`write`: the zoom kept (for the continent, all session: `WorldScene.zoom`).
    init(camera: SKCameraNode, read: @escaping () -> CGFloat, write: @escaping (CGFloat) -> Void) {
        self.camera = camera
        self.read = read
        self.write = write
    }

    func attach(to view: SKView) {
        recognizer.cancelsTouchesInView = true
        view.addGestureRecognizer(recognizer)
        camera.setScale(1 / read())
    }

    func detach(from view: SKView) {
        view.removeGestureRecognizer(recognizer)
        camera.removeAction(forKey: Self.settleKey)
    }

    /// The zoom a pinch gives: inside the range as asked, past it less and less (`give`).
    static func stretched(_ zoom: CGFloat, in range: ClosedRange<CGFloat>) -> CGFloat {
        let room = (range.upperBound - range.lowerBound) * give
        func soften(_ over: CGFloat) -> CGFloat { room * (1 - 1 / (1 + over / room)) }
        if zoom > range.upperBound { return range.upperBound + soften(zoom - range.upperBound) }
        if zoom < range.lowerBound { return range.lowerBound - soften(range.lowerBound - zoom) }
        return zoom
    }

    @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
        let range = WorldScene.zoomRange
        switch gesture.state {
        case .began:
            guard isEnabled() else {
                gesture.state = .cancelled
                return
            }
            camera.removeAction(forKey: Self.settleKey)
            start = 1 / max(camera.xScale, 0.01)
            onBegin()
        case .changed:
            let zoom = Self.stretched(start * gesture.scale, in: range)
            camera.setScale(1 / zoom)
            write(min(range.upperBound, max(range.lowerBound, zoom)))
        default:
            settle()
        }
    }

    /// Eases the camera back within the range, where the zoom kept already is.
    private func settle() {
        let from = 1 / max(camera.xScale, 0.01)
        let to = min(WorldScene.zoomRange.upperBound, max(WorldScene.zoomRange.lowerBound, from))
        write(to)
        guard abs(to - from) > 0.001 else { return }
        let camera = camera
        let ease = SKAction.customAction(withDuration: Self.settleTime) { _, elapsed in
            let t = min(1, elapsed / CGFloat(Self.settleTime))
            let eased = 1 - (1 - t) * (1 - t) * (1 - t)
            camera.setScale(1 / (from + (to - from) * eased))
        }
        camera.run(ease, withKey: Self.settleKey)
    }
}
