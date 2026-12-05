import SpriteKit

/// How a tree or bush moves in the wind (art/wind.json, written by tools/wind_art.py): its leaf
/// clumps, as runs of pixels (y, x, length, back to front), and each frame's whole-pixel move for
/// each (dx, dy, y down), a calm loop and then a gust. Everything else of the sprite stays put.
/// A building's hanging signs, lanterns and flags move the same way (tools/sway_art.py).
nonisolated struct WindRig: Decodable, Sendable {
    let size: [Int]
    let clumps: [[Int]]
    let frames: [[Int]]
    /// The clumps with nothing behind them (a sign hanging in the air): where they were is left
    /// clear as they move, not the crown's shade.
    let clear: [Int]?
}

/// art/wind.json: every rig, and the timing the game shares out among them (`WindField`).
nonisolated struct WindBook: Decodable, Sendable {
    /// Frames a second.
    let fps: Double
    /// Frames in the calm loop, and in a gust (two loops long).
    let loop: Int
    let gust: Int
    /// Points between the crests of the ripple that runs across the trees.
    let wavelength: Double
    /// Loops between one round of gusts and the next, and how tall a patch of gust is.
    let cycle: Int
    let band: Double
    /// The crown drawn again under its clumps, this much darker (red, green, blue): the shade
    /// inside the tree a gap between two shows.
    let inside: [Double]
    let rigs: [String: WindRig]

    static let shared: WindBook? = {
        guard let url = Bundle.main.url(forResource: "wind", withExtension: "json", subdirectory: "art"),
              let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(WindBook.self, from: data)
        } catch {
            print("⚠️ Couldn't read art/wind.json: \(error)")
            return nil
        }
    }()

    /// A sprite's frames in one strip, side by side: what stays, the crown's shade under the
    /// clumps, then each clump moved as that frame says. Pixels are only moved, never drawn, so
    /// it's the sprite as it's graded for the land it stands in.
    func strip(_ image: CGImage, rig: WindRig) -> CGImage? {
        let width = image.width, height = image.height
        let count = rig.frames.count
        guard rig.size == [width, height], count == loop + gust, inside.count == 3,
              let source = PixelImage.pixels(of: image, width: width, height: height) else { return nil }
        var label = [Int](repeating: 0, count: width * height)
        var clearUnder = [Bool](repeating: false, count: rig.clumps.count + 1)
        for k in rig.clear ?? [] where k >= 0 && k < rig.clumps.count { clearUnder[k + 1] = true }
        for (k, runs) in rig.clumps.enumerated() {
            for start in stride(from: 0, to: runs.count - 2, by: 3) {
                let y = runs[start], x = runs[start + 1], length = runs[start + 2]
                guard y >= 0, y < height, x >= 0, length > 0, x + length <= width else { return nil }
                for column in x..<(x + length) { label[y * width + column] = k + 1 }
            }
        }
        let rowWidth = width * count
        var out = [UInt8](repeating: 0, count: rowWidth * height * 4)
        for f in 0..<count {
            let moves = rig.frames[f]
            guard moves.count == rig.clumps.count * 2 else { return nil }
            let left = f * width
            for y in 0..<height {
                for x in 0..<width {
                    let from = (y * width + x) * 4, to = (y * rowWidth + left + x) * 4
                    let k = label[y * width + x]
                    if k == 0 {
                        for c in 0..<4 { out[to + c] = source[from + c] }
                    } else if clearUnder[k] {
                        continue
                    } else {
                        for c in 0..<3 { out[to + c] = UInt8(Double(source[from + c]) * inside[c]) }
                        out[to + 3] = source[from + 3]
                    }
                }
            }
            for (k, runs) in rig.clumps.enumerated() {
                let dx = moves[2 * k], dy = moves[2 * k + 1]
                for start in stride(from: 0, to: runs.count - 2, by: 3) {
                    let y = runs[start], x = runs[start + 1], length = runs[start + 2]
                    let ty = y + dy
                    guard ty >= 0, ty < height else { continue }
                    for column in x..<(x + length) {
                        let tx = column + dx
                        guard tx >= 0, tx < width else { continue }
                        let from = (y * width + column) * 4, to = (ty * rowWidth + left + tx) * 4
                        for c in 0..<4 { out[to + c] = source[from + c] }
                    }
                }
            }
        }
        return PixelImage.make(out, width: rowWidth, height: height)
    }

    /// Which frame a tree standing at `x`, `y` (the continent's points) shows `seconds` into the
    /// wind while a gust is passing over it, timed by where it stands so the gust runs from tree
    /// to tree; nil in still air, where it stands as it's drawn (tools/wind_art.py `frame_at`).
    /// Every tree used to turn through a calm loop all the time between gusts: it drew the eye
    /// from everything else and cost the most (the user, 2026-11-17: "it makes the game very slow
    /// and it kinda distracts"). Now the land is still, and a gust crosses a patch of it every
    /// quarter minute or so.
    func gustFrame(at seconds: Double, x: Double, y: Double) -> Int? {
        let slant = x + 0.35 * y
        let u = seconds * fps / Double(loop) - slant / wavelength
        let n = u.rounded(.down)
        guard let slot = gustSlot(Int(n), y: y) else { return nil }
        let f = min(loop - 1, max(0, Int((u - n) * Double(loop))))
        return loop + slot * loop + f
    }

    /// How long a gust has been passing over a tree standing at `x`, `y`, in seconds (0 up to its
    /// two loops), or nil in still air: `gustFrame`'s timing, not cut into frames, for what bends
    /// smoothly instead of swapping pictures (the cartoon props, `WindField.addBender`).
    func gustSeconds(at seconds: Double, x: Double, y: Double) -> Double? {
        let slant = x + 0.35 * y
        let u = seconds * fps / Double(loop) - slant / wavelength
        let n = u.rounded(.down)
        guard let slot = gustSlot(Int(n), y: y) else { return nil }
        return (Double(slot) + (u - n)) * Double(loop) / fps
    }

    /// How far a gust has bowed a crown (1 its furthest) `seconds` after it reached it, for a spring
    /// that swings back and forth in `period` seconds: shoved for its first second, it swings back past
    /// upright, bounces and settles by the gust's end (tools/wind_art.py `push`).
    func push(_ seconds: Double, period: Double) -> Double {
        let track = Self.springs.track(period: period, length: Double(gust) / fps)
        let i = min(track.count - 1, max(0, Int((seconds * 200).rounded())))
        return track[i]
    }

    /// `push`'s springs, worked out once a period.
    private static let springs = Springs()
    private final class Springs: @unchecked Sendable {
        private var tracks: [Double: [Double]] = [:]
        private let lock = NSLock()
        func track(period: Double, length: Double) -> [Double] {
            lock.lock()
            defer { lock.unlock() }
            if let known = tracks[period] { return known }
            let omega = 2 * Double.pi / period, damping = 2 * 0.32 * omega, dt = 1.0 / 200
            var x = 0.0, v = 0.0, peak = 0.0
            var track: [Double] = []
            for step in 0...Int(length / dt) {
                let t = Double(step) * dt
                let force = t < 1 ? omega * omega * pow(sin(Double.pi * t), 2) : 0
                v += (force - omega * omega * x - damping * v) * dt
                x += v * dt
                track.append(x)
                peak = max(peak, x)
            }
            let made = track.map { $0 / max(peak, 1e-9) }
            tracks[period] = made
            return made
        }
    }

    /// Which of a gust's two loops a tree's loop `n` falls in, or nil in still air: gusts come
    /// round every `cycle` loops, in patches of one to three `band`s, some patches none, some
    /// two in a row (tools/wind_art.py `gust_slot`).
    private func gustSlot(_ n: Int, y: Double) -> Int? {
        if Self.gusty { return Int(Self.floorDiv(n, 2) * 2 == n ? 0 : 1) }
        let cycle = Self.floorDiv(n, self.cycle), at = n - cycle * self.cycle
        let size = 1 + Int(Self.mix([cycle, 7]) % 3)
        let patch = Self.floorDiv(Int((y / self.band).rounded(.down)) + Int(Self.mix([cycle, 11]) % 3), size)
        let roll = Self.mix([cycle, patch, 3])
        if roll % 4 == 0 { return nil }
        let start = 1 + Int((roll >> 4) % UInt32(self.cycle - 4))
        if at >= start, at < start + 2 { return at - start }
        if (roll >> 9) % 3 == 0, at >= start + 2, at < start + 4 { return at - start - 2 }
        return nil
    }

    /// Debug flag `gusty`: one gust after another everywhere, for captures of the wind.
    private static let gusty: Bool = {
        #if DEBUG
        return (ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_DEBUG"] ?? "")
            .split(separator: ",").contains { $0.trimmingCharacters(in: .whitespaces) == "gusty" }
        #else
        return false
        #endif
    }()

    private static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }

    /// A small hash of whole numbers (FNV-1a, then mixed), the same as tools/wind_art.py `mix`.
    private static func mix(_ values: [Int]) -> UInt32 {
        var h: UInt32 = 2_166_136_261
        for value in values {
            h = (h ^ UInt32(truncatingIfNeeded: value)) &* 16_777_619
        }
        h ^= h >> 15
        h = h &* 2_246_822_519
        h ^= h >> 13
        return h
    }
}

/// The wind over the land you're in: one clock for every tree and bush that moves in it, so the
/// ripple and the gusts run on from one to the next. Each shows the frame of its strip
/// (`ArtLibrary.windFrames`) the wind says for where it stands (`WindBook.frame`), ten times a
/// second, while it's in the scene. Its clock stops while the scene does (a battle, a menu).
final class WindField {
    static let shared = WindField()

    /// One tree or bush in the wind. A class, so going through them each tick copies none: as a
    /// struct with weak references every copy went through the weak table, thousands ten times a
    /// second, and a run from Xcode stopped in one being destroyed (`weak_entry_for_referent`,
    /// 2026-11-17).
    private final class Tree {
        weak var node: SKSpriteNode?
        /// Its picture as drawn: what it shows in still air.
        let rest: SKTexture?
        /// The land it's in (`LandStage.world`), by its identity: hidden, far from you, its trees
        /// keep still (`hide`).
        let land: ObjectIdentifier?
        let frames: [SKTexture]
        let x: Double
        let y: Double

        init(node: SKSpriteNode, land: ObjectIdentifier?, frames: [SKTexture], x: Double, y: Double) {
            self.node = node
            rest = node.texture
            self.land = land
            self.frames = frames
            self.x = x
            self.y = y
        }
    }

    private var trees: [Tree] = []

    /// A cartoon prop in the wind (`addBender`): drawn smooth at 3 pixels a point, it bends (`bendShader`)
    /// rather than swapping whole-pixel frames, whose strips at that size came to some 200 MB.
    private final class Bender {
        weak var node: SKSpriteNode?
        let land: ObjectIdentifier?
        let x: Double
        let y: Double
        /// How far its top bows at a gust's height, as a share of its width, and its spring's period.
        let reach: Float
        let period: Double
        var shown: Float = 0

        init(node: SKSpriteNode, land: ObjectIdentifier?, x: Double, y: Double, reach: Float, period: Double) {
            self.node = node
            self.land = land
            self.x = x
            self.y = y
            self.reach = reach
            self.period = period
        }
    }
    private var benders: [Bender] = []

    /// Bends a sprite's picture downwind by `a_bend` (a share of its width at its top), none at its foot and
    /// growing with the square of the height, so the trunk stays put and the crown bows, dipping a little.
    /// One shader for them all, its bend an attribute, so a grove still draws in one batch.
    private static let bendShader: SKShader = {
        let shader = SKShader(source: """
        void main() {
            vec2 uv = v_tex_coord;
            float h = clamp(uv.y, 0.0, 1.0);
            float k = h * h;
            vec2 at = vec2(uv.x - a_bend * k, uv.y + abs(a_bend) * k * 0.25);
            if (at.x < 0.0 || at.x > 1.0 || at.y > 1.0) {
                gl_FragColor = vec4(0.0);
            } else {
                gl_FragColor = texture2D(u_texture, at) * v_color_mix.a;
            }
        }
        """)
        shader.attributes = [SKAttribute(name: "a_bend", type: .float)]
        return shader
    }()

    /// `node`, a cartoon tree or bush, bends in the gusts from now on (`push`, timed by `point` as
    /// `gustFrame` times a rigged one), its top as far as `points` downwind at a gust's height.
    func addBender(_ node: SKSpriteNode, at point: CGPoint, points: CGFloat, period: Double, land: SKNode? = nil) {
        guard node.size.width > 0 else { return }
        node.shader = Self.bendShader
        node.setValue(SKAttributeValue(float: 0), forAttribute: "a_bend")
        benders.append(Bender(node: node, land: land.map { ObjectIdentifier($0) }, x: Double(point.x), y: Double(point.y),
                              reach: Float(points / node.size.width), period: period))
        if benders.count > prunedAt { benders.removeAll { $0.node == nil } }
    }
    /// The lands hidden far off (`hide`).
    private var hidden: Set<ObjectIdentifier> = []
    private var clock: TimeInterval = 0
    private var shownTick = -1
    /// Whether every tree was put back as drawn while the wind is switched off (`tick`).
    private var stilled = false
    /// How many there may be before those gone (a land let go) are dropped.
    private var prunedAt = 4096

    /// `node` moves in the wind from now on, by `frames`, standing at `point` (the continent's
    /// points, or a cave's own).
    func add(_ node: SKSpriteNode, frames: [SKTexture], at point: CGPoint, land: SKNode? = nil) {
        guard let book = WindBook.shared, frames.count == book.loop + book.gust else { return }
        let tree = Tree(node: node, land: land.map { ObjectIdentifier($0) }, frames: frames, x: Double(point.x), y: Double(point.y))
        if !LandStage.isOffForDebug("wind"), let frame = book.gustFrame(at: clock, x: tree.x, y: tree.y) { node.texture = frames[frame] }
        trees.append(tree)
        if trees.count > prunedAt {
            trees.removeAll { $0.node == nil }
            prunedAt = max(4096, trees.count * 2)
        }
    }

    /// A land's trees keep still while it's hidden far off, and move again once it's shown
    /// (`ContinentScene.lookAround`; the speed audit, 2026-11-17: they kept swapping pictures).
    func hide(_ land: SKNode, _ isHidden: Bool) {
        if isHidden {
            hidden.insert(ObjectIdentifier(land))
        } else {
            hidden.remove(ObjectIdentifier(land))
        }
    }

    /// Moves the wind on by `dt` (the scene's `update`).
    func tick(_ dt: TimeInterval) {
        guard let book = WindBook.shared else { return }
        clock += dt
        bend(book)
        let tick = Int(clock * book.fps)
        guard tick != shownTick else { return }
        shownTick = tick
        // Switched off (Settings → Developer): every tree back as drawn once, then left alone.
        if LandStage.isOffForDebug("wind") {
            if !stilled {
                stilled = true
                for tree in trees { if let node = tree.node, node.texture !== tree.rest { node.texture = tree.rest } }
            }
            return
        }
        stilled = false
        for tree in trees {
            if let land = tree.land, hidden.contains(land) { continue }
            // Only what's on stage: a chunk out of sight waits.
            guard let node = tree.node, node.scene != nil else { continue }
            let texture = book.gustFrame(at: clock, x: tree.x, y: tree.y).map { tree.frames[$0] } ?? tree.rest
            if node.texture !== texture { node.texture = texture }
        }
    }

    /// The cartoon props bent for the gust over them every frame (smooth art moves smoothly), upright in
    /// still air, while the wind is on and they're on stage.
    private func bend(_ book: WindBook) {
        let off = LandStage.isOffForDebug("wind")
        for bender in benders {
            guard let node = bender.node, node.scene != nil else { continue }
            if let land = bender.land, hidden.contains(land) { continue }
            var wanted: Float = 0
            if !off, let seconds = book.gustSeconds(at: clock, x: bender.x, y: bender.y) {
                wanted = bender.reach * Float(book.push(seconds, period: bender.period))
            }
            guard abs(wanted - bender.shown) > 0.0005 || (wanted == 0 && bender.shown != 0) else { continue }
            bender.shown = wanted
            node.setValue(SKAttributeValue(float: wanted), forAttribute: "a_bend")
        }
    }
}
