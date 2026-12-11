import SpriteKit

/// The cartoon world's painted ground (the ground contract, 2026-12-10: 132 × 132 pixels a cell, top-down,
/// seamless, four versions a ground tile): a land's plain ground drawn from them, smooth and ungraded, the version
/// hashed from where the cell lies in the world so no row or grid shows. From `art/cartoon/ground/<land>/`, or, in
/// a debug launch, from the folder at `TALES_OF_DORLUNE_GROUNDART` (art in review stays out of the repo), laid out
/// the same: `<land>/<tile>_00.png` to `_03.png` (`tile_grass_00.png`). Only with the cartoon world on.
nonisolated enum CartoonGround {
    static let side = 132

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: [SKTexture]] = [:]

    /// The launch's flags, read here as `BuildingScale` does (`DebugLaunch` is the main actor's; ground is drawn off it).
    private static let flags: Set<String> = {
        let raw = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_DEBUG"] ?? ""
        return Set(raw.split(separator: ",").map { String($0.split(separator: "=").first ?? "") })
    }()

    private static let cartoonWorld: Bool = {
        #if DEBUG
        if flags.contains("newgame") { return flags.contains("cartoonworld") }
        #endif
        return UserDefaults.standard.object(forKey: "cartoonWorld") as? Bool ?? true
    }()

    private static let reviewFolder: URL? = {
        guard flags.contains("newgame"), let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_GROUNDART"] else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }()

    /// The versions of `tile` drawn for `land`, or none.
    static func versions(_ tile: String, land: String) -> [SKTexture] {
        guard cartoonWorld else { return [] }
        let key = land + "/" + tile
        lock.lock()
        defer { lock.unlock() }
        if let known = cache[key] { return known }
        var found: [SKTexture] = []
        for index in 0..<8 {
            let name = String(format: "%@_%02d", tile, index)
            let url = reviewFolder.map { $0.appendingPathComponent(land).appendingPathComponent(name + ".png") }
                .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
                ?? Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/cartoon/ground/\(land)")
            guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil), image.width == side, image.height == side else { break }
            let texture = SKTexture(cgImage: image)
            texture.filteringMode = .linear
            found.append(texture)
        }
        cache[key] = found
        return found
    }

    nonisolated(unsafe) private static var images: [String: CGImage?] = [:]

    /// One drawn piece of `land`'s ground by its file name (`edge_grass_path_07`, `path_b`, `water_patch_2_1`), or nil.
    static func image(_ name: String, land: String) -> CGImage? {
        guard cartoonWorld else { return nil }
        let key = land + "/" + name
        lock.lock()
        defer { lock.unlock() }
        if let known = images[key] { return known }
        let url = reviewFolder.map { $0.appendingPathComponent(land).appendingPathComponent(name + ".png") }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            ?? Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/cartoon/ground/\(land)")
        var found: CGImage?
        if let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil), image.width == side, image.height == side { found = image }
        images[key] = found
        return found
    }

    nonisolated(unsafe) private static var decalTextures: [String: SKTexture?] = [:]

    /// A loose piece laid over `land`'s grass (`decal_moss`, `decal_flowers`…: the designers' soft-edged top-down
    /// decals, any size, 3 pixels a point), smoothed; nil where it isn't drawn.
    static func decal(_ name: String, land: String) -> SKTexture? {
        guard cartoonWorld else { return nil }
        let key = land + "/" + name
        lock.lock()
        defer { lock.unlock() }
        if let known = decalTextures[key] { return known }
        let url = reviewFolder.map { $0.appendingPathComponent(land).appendingPathComponent(name + ".png") }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            ?? Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/cartoon/ground/\(land)")
        var found: SKTexture?
        if let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            let texture = SKTexture(cgImage: image)
            texture.filteringMode = .linear
            found = texture
        }
        decalTextures[key] = found
        return found
    }

    nonisolated(unsafe) private static var cliffs: [String: (rock: SIMD3<Float>, ink: SIMD3<Float>, low: SIMD3<Float>, high: SIMD3<Float>)?] = [:]

    /// The colours of `land`'s drawn cliff rock (`cliff_face.png`, any piece of its cliff kit): the stone's mean, its
    /// moss (bluer than red) left out, and its outline's ink, the darkest twentieth of it; nil where none is drawn.
    static func cliffColours(land: String) -> (rock: SIMD3<Float>, ink: SIMD3<Float>, low: SIMD3<Float>, high: SIMD3<Float>)? {
        guard cartoonWorld else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if let known = cliffs[land] { return known }
        var found: (rock: SIMD3<Float>, ink: SIMD3<Float>, low: SIMD3<Float>, high: SIMD3<Float>)?
        let url = reviewFolder.map { $0.appendingPathComponent(land).appendingPathComponent("cliff_face.png") }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            ?? Bundle.main.url(forResource: "cliff_face", withExtension: "png", subdirectory: "art/cartoon/ground/\(land)")
        if let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            let width = image.width, height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
                guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            if drawn {
                var stone: [SIMD3<Float>] = []
                var all: [SIMD3<Float>] = []
                for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] > 250 {
                    let c = SIMD3(Float(bytes[i]), Float(bytes[i + 1]), Float(bytes[i + 2])) / 255
                    all.append(c)
                    if c.x > c.z { stone.append(c) }
                }
                if stone.count > 100 {
                    let rock = stone.reduce(SIMD3<Float>(repeating: 0), +) / Float(stone.count)
                    let dark = all.sorted { $0.sum() < $1.sum() }.prefix(max(1, all.count / 20))
                    let ink = dark.reduce(SIMD3<Float>(repeating: 0), +) / Float(dark.count)
                    // The stone's own shades for the shader's slabs (Design, 2026-12-11: its fallback cliffs read muddy beside
                    // the kit): the 20th, 50th and 80th percentile by brightness of its warm stone (red over blue).
                    let warm = stone.filter { $0.x - $0.z > 0.06 }.sorted { ($0 * SIMD3(0.3, 0.59, 0.11)).sum() < ($1 * SIMD3(0.3, 0.59, 0.11)).sum() }
                    if warm.count > 100 {
                        found = (warm[warm.count / 2], ink, warm[warm.count / 5], warm[warm.count * 4 / 5])
                    } else {
                        found = (rock, ink, rock * 0.8, rock * 1.05)
                    }
                }
            }
        }
        cliffs[land] = found
        return found
    }

    /// A smooth field over the world's cells, -1…1, changing over about `period` cells (value noise, two octaves):
    /// where the ground's cool and warm zones lie.
    static func zone(col: Int, row: Int, period: Double = 11) -> Double { zone(x: Double(col), y: Double(row), period: period) }

    /// The same field anywhere between cells' middles (`x`, `y` in world cells).
    static func zone(x px: Double, y py: Double, period: Double = 11) -> Double {
        func lattice(_ x: Int, _ y: Int, _ salt: Int) -> Double {
            Double(pick(10_000, col: x &+ salt, row: y &- salt)) / 9_999 * 2 - 1
        }
        func octave(_ p: Double, _ salt: Int) -> Double {
            let x = px / p, y = py / p
            let x0 = Int(x.rounded(.down)), y0 = Int(y.rounded(.down))
            let fx = x - Double(x0), fy = y - Double(y0)
            let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
            let top = lattice(x0, y0, salt) * (1 - sx) + lattice(x0 + 1, y0, salt) * sx
            let bottom = lattice(x0, y0 + 1, salt) * (1 - sx) + lattice(x0 + 1, y0 + 1, salt) * sx
            return top * (1 - sy) + bottom * sy
        }
        return max(-1, min(1, (octave(period, 7_919) * 0.75 + octave(period / 2.3, 104_729) * 0.25) * 1.5))
    }

    /// Whether `land` has its corner sets drawn for `under` ("path" or "water"): all 16 `edge_grass_<under>_NN`.
    static func hasEdges(_ under: String, land: String) -> Bool {
        (0..<16).allSatisfy { image(String(format: "edge_grass_%@_%02d", under, $0), land: land) != nil }
    }

    /// A bank tile over moving water: the land's own `ground` tile where the edge's grass lies, the edge's art (its
    /// stones and ferns) kept only near the water, `keep` pixels of the 132, fading into the ground over `fade` more,
    /// and clear over the water. The edge sets' grass was a darker, greyer mauve than the land's ground, a stepped
    /// band round every pond (the designer, 2026-12-10).
    static func bank(_ edge: CGImage, on ground: CGImage, keep: Float = 30, fade: Float = 14) -> SKTexture? {
        guard let image = bankImage(edge, on: ground, keep: keep, fade: fade) else { return nil }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        return texture
    }

    /// `bank(_:on:keep:fade:)`'s picture.
    static func bankImage(_ edge: CGImage, on ground: CGImage, keep: Float = 30, fade: Float = 14) -> CGImage? {
        let n = side
        func pixels(_ image: CGImage) -> [UInt8]? {
            var out = [UInt8](repeating: 0, count: n * n * 4)
            guard let context = CGContext(data: &out, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
            return out
        }
        guard let top = pixels(edge), let under = pixels(ground) else { return nil }
        // How far each pixel lies from the water (the edge's clear pixels): a two-pass chamfer distance.
        let far: Float = 1e6
        var distance = [Float](repeating: far, count: n * n)
        for i in 0..<(n * n) where top[i * 4 + 3] < 128 { distance[i] = 0 }
        let diagonal = Float(2).squareRoot()
        for y in 0..<n {
            for x in 0..<n {
                var d = distance[y * n + x]
                if x > 0 { d = min(d, distance[y * n + x - 1] + 1) }
                if y > 0 { d = min(d, distance[(y - 1) * n + x] + 1) }
                if x > 0, y > 0 { d = min(d, distance[(y - 1) * n + x - 1] + diagonal) }
                if x < n - 1, y > 0 { d = min(d, distance[(y - 1) * n + x + 1] + diagonal) }
                distance[y * n + x] = d
            }
        }
        for y in stride(from: n - 1, through: 0, by: -1) {
            for x in stride(from: n - 1, through: 0, by: -1) {
                var d = distance[y * n + x]
                if x < n - 1 { d = min(d, distance[y * n + x + 1] + 1) }
                if y < n - 1 { d = min(d, distance[(y + 1) * n + x] + 1) }
                if x < n - 1, y < n - 1 { d = min(d, distance[(y + 1) * n + x + 1] + diagonal) }
                if x > 0, y < n - 1 { d = min(d, distance[(y + 1) * n + x - 1] + diagonal) }
                distance[y * n + x] = d
            }
        }
        var out = [UInt8](repeating: 0, count: n * n * 4)
        for i in 0..<(n * n) {
            let o = i * 4
            let alpha = Float(top[o + 3]) / 255
            guard alpha > 0 else { continue }
            // Near the water the edge's art; further in the ground; an edge with no water at all (`_15`) keeps none.
            let t = distance[i] >= far ? 1 : min(1, max(0, (distance[i] - keep) / fade))
            let art = 1 - t * t * (3 - 2 * t)
            for c in 0..<3 {
                // Premultiplied: the edge's own colour over the ground, by its alpha, then toward the ground.
                let edgeOver = Float(top[o + c]) + Float(under[o + c]) * (1 - alpha)
                out[o + c] = UInt8(min(255, (edgeOver * art + Float(under[o + c]) * (1 - art)).rounded()))
            }
            out[o + 3] = UInt8(min(255, (Float(top[o + 3]) * art + 255 * (1 - art)).rounded()))
        }
        guard let provider = CGDataProvider(data: Data(out) as CFData),
              let image = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return image
    }

    /// `over` drawn on `under`, as one texture.
    static func layered(_ under: CGImage, _ over: CGImage?) -> SKTexture? {
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let box = CGRect(x: 0, y: 0, width: side, height: side)
        context.draw(under, in: box)
        if let over { context.draw(over, in: box) }
        guard let image = context.makeImage() else { return nil }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        return texture
    }

    /// A clear cell, for cartoon water drawn by its own layer.
    nonisolated(unsafe) static let clear: SKTexture = {
        let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        return context?.makeImage().map { SKTexture(cgImage: $0) } ?? SKTexture()
    }()

    nonisolated(unsafe) private static var fields: [String: SKTexture?] = [:]

    /// A land's whole water field, its 4 × 4 `water_patch_<y>_<x>` (y from the top) in one 528-pixel texture, as
    /// they're laid in the world (`GroundTiles.cartoonWang`), for the moving water (`CartoonWater`); nil where any is missing.
    static func waterField(land: String) -> SKTexture? {
        lock.lock()
        let known = fields[land]
        lock.unlock()
        if let known { return known }
        var made: SKTexture? = nil
        let n = side * 4
        if let context = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            var whole = true
            for y in 0..<4 {
                for x in 0..<4 {
                    guard let patch = image("water_patch_\(y)_\(x)", land: land) else { whole = false; continue }
                    // The context's rows run up from its foot: row 0 of the field is its top.
                    context.draw(patch, in: CGRect(x: x * side, y: (3 - y) * side, width: side, height: side))
                }
            }
            if whole, let picture = context.makeImage() {
                let texture = SKTexture(cgImage: picture)
                texture.filteringMode = .linear
                made = texture
            }
        }
        lock.lock()
        fields[land] = .some(made)
        lock.unlock()
        return made
    }

    /// The version for world cell `col`, `row`: a hash, so neighbours differ with no pattern along a row or column.
    static func pick(_ count: Int, col: Int, row: Int) -> Int {
        var hash = UInt64(bitPattern: Int64(col &* 73_856_093)) ^ UInt64(bitPattern: Int64(row &* 19_349_663))
        hash ^= hash >> 33
        hash = hash &* 0xFF51_AFD7_ED55_8CCD
        hash ^= hash >> 33
        hash = hash &* 0xC4CE_B9FE_1A85_EC53
        hash ^= hash >> 33
        return Int(hash % UInt64(max(1, count)))
    }
}

/// The cartoon world's water moving (Jurgen, 2026-12-10: "The water should be moving"; the Motion Designer's
/// `Shared/Design/water-motion/gumdrop-01`, gumdrop-straight, the designer's pass): the land's 4 × 4 water field
/// (`CartoonGround.waterField`) read twice in world points, the slower copy drifting right and down on screen at
/// 6 points a second, the quicker left and up at 9, the top one at half; two calm glints at a time swelling on the
/// field's bright caustics, at most 12% toward white. The banks stay put: their tiles are clear over the water
/// (`GroundTiles.cartoonWang`), this lies under them. One sprite a chunk over its water cells' box, a cell mask
/// picking the water; still under Reduce Motion and with the developer switch "water" off. The GPU does the
/// moving (`u_time`), and SpriteKit draws none of it off screen.
@MainActor
enum CartoonWater {
    /// The field's repeat, 4 cells, in points.
    static var period: CGFloat { WorldMap.tileSize * 4 }

    /// On screen the ground is turned 45° and squashed by half (`ContinentScene.projected`): a step along the
    /// grid's y is 0.79 of itself on screen, down and right going toward −y.
    private static let onScreen: Float = 0.790569

    static var moving: Bool { !(BattlePixels.reduceMotion || LandStage.isOffForDebug("water")) }

    private static var shaders: [String: SKShader] = [:]

    private static func shader(land: String, field: SKTexture) -> SKShader {
        if let known = shaders[land] { return known }
        let shader = SKShader(source: """
        void main() {
            float inside = step(0.5, texture2D(u_texture, v_tex_coord).a);
            vec2 p = a_origin + v_tex_coord * a_span;
            float t = u_time * u_motion;
            vec2 slow = p - vec2(0.0, -u_slow) * t;
            vec2 quick = p - vec2(0.0, u_quick) * t;
            vec4 a = texture2D(u_field, vec2(fract(slow.x / u_period), fract(slow.y / u_period + 0.75)));
            vec4 b = texture2D(u_field, vec2(fract(quick.x / u_period), fract(quick.y / u_period + 0.75)));
            vec3 water = mix(a.rgb, b.rgb, 0.5);
            float lum = dot(water, vec3(0.299, 0.587, 0.114));
            vec2 block = floor(p / (u_period * 0.75));
            float h = fract(sin(dot(block, vec2(12.9898, 78.233))) * 43758.5453);
            float h2 = fract(h * 91.7);
            vec2 spot = (block + 0.25 + 0.5 * vec2(h, h2)) * (u_period * 0.75);
            vec2 d = (p - spot) / vec2(14.0, 6.0);
            float phase = fract(u_time / 4.0 + h2);
            float swell = sin(3.14159 * clamp(phase * 2.0, 0.0, 1.0));
            float glint = step(h, 0.22) * swell * exp(-dot(d, d)) * smoothstep(0.55, 0.85, lum) * u_motion;
            water += (1.0 - water) * 0.12 * glint;
            gl_FragColor = vec4(water * inside, inside);
        }
        """)
        shader.uniforms = [
            SKUniform(name: "u_field", texture: field),
            SKUniform(name: "u_period", float: Float(period)),
            SKUniform(name: "u_slow", float: 6 / onScreen),
            SKUniform(name: "u_quick", float: 9 / onScreen),
            SKUniform(name: "u_motion", float: moving ? 1 : 0),
        ]
        shader.attributes = [SKAttribute(name: "a_origin", type: .vectorFloat2), SKAttribute(name: "a_span", type: .vectorFloat2)]
        shaders[land] = shader
        return shader
    }

    /// The moving water under a chunk's `cells` (world cells of the land's cartoon water), at its place in the
    /// ground's grid, or nil where there's none.
    static func node(land: String, cells: [GridPoint]) -> SKNode? {
        guard !cells.isEmpty, let field = CartoonGround.waterField(land: land) else { return nil }
        let minCol = cells.map(\.col).min()!, maxCol = cells.map(\.col).max()!
        let minRow = cells.map(\.row).min()!, maxRow = cells.map(\.row).max()!
        let w = maxCol - minCol + 1, h = maxRow - minRow + 1
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        // The context's rows run up from its foot, as the grid's do.
        for cell in cells { context.fill(CGRect(x: cell.col - minCol, y: cell.row - minRow, width: 1, height: 1)) }
        guard let picture = context.makeImage() else { return nil }
        let mask = SKTexture(cgImage: picture)
        mask.filteringMode = .nearest
        let tile = WorldMap.tileSize
        let sprite = SKSpriteNode(texture: mask, size: CGSize(width: CGFloat(w) * tile, height: CGFloat(h) * tile))
        sprite.anchorPoint = .zero
        sprite.position = CGPoint(x: CGFloat(minCol) * tile, y: CGFloat(minRow) * tile)
        sprite.shader = shader(land: land, field: field)
        sprite.setValue(SKAttributeValue(vectorFloat2: vector_float2(Float(sprite.position.x), Float(sprite.position.y))), forAttribute: "a_origin")
        sprite.setValue(SKAttributeValue(vectorFloat2: vector_float2(Float(sprite.size.width), Float(sprite.size.height))), forAttribute: "a_span")
        // Under the land's ground (its tiles clear over the water), over the banks along the sea.
        sprite.zPosition = -0.01
        return sprite
    }
}
