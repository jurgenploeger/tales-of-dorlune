import SwiftUI

/// The sea round a painted world map, out to the window's edges at any zoom (Jurgen, 2026-12-08: "Fully
/// zoomed out, the sea should extend to the edges of the modal window, so there is no gaps").
///
/// The painted picture ends in a parchment rim and a pale wash; past it the view showed bands of another
/// colour. So: a seamless watercolour sea tile in the picture's own open-sea blues (`tile`, made here, no
/// art of its own: low waves of colour that repeat exactly every `period` cells and a fine paper grain),
/// laid under everything the view shows; and the picture's own edge repainted with that same tile, cell
/// for cell (`repaint`), wherever it isn't land, fully where it's far out at sea, so the picture's edge
/// meets the tile with no seam, no rectangle and no parchment. The land and its painted shallows stay
/// as drawn: within a few cells of land (`Field`: each land's own cells, grown over what's painted as land
/// next to them) nothing changes.
nonisolated enum MapSea {
    /// How many cells the tile spans before it repeats.
    static let period = 160
    /// Within this many cells of land, the picture stays as painted.
    static let keep: Float = 3
    /// Over this many cells past `keep`, its parchment and pale wash turn to sea.
    static let ramp: Float = 8
    /// From this far out, the picture's own sea gives way to the tile too, over `farRamp` more.
    static let far: Float = 10
    static let farRamp: Float = 12

    /// How far each cell of the canvas lies from land, in cells (top row first).
    struct Field: Sendable {
        let columns: Int
        let rows: Int
        let distance: [Float]

        /// The distance at a point in cells, between the cells' middles.
        func at(_ x: Float, _ y: Float) -> Float {
            let fx = min(max(x - 0.5, 0), Float(columns - 1)), fy = min(max(y - 0.5, 0), Float(rows - 1))
            let x0 = Int(fx), y0 = Int(fy), x1 = min(x0 + 1, columns - 1), y1 = min(y0 + 1, rows - 1)
            let tx = fx - Float(x0), ty = fy - Float(y0)
            let top = distance[y0 * columns + x0] * (1 - tx) + distance[y0 * columns + x1] * tx
            let bottom = distance[y1 * columns + x0] * (1 - tx) + distance[y1 * columns + x1] * tx
            return top * (1 - ty) + bottom * ty
        }
    }

    /// What's built once for a picture: the tile, its pixels, and the field.
    struct Built: @unchecked Sendable {
        let tile: CGImage
        /// The tile's pixels a cell.
        let perCell: CGFloat
        let tilePixels: [UInt8]
        let tileSide: Int
        let field: Field
        let overview: CGImage
        /// The tile's middle tone, for what's behind everything.
        let color: Color
        /// How many cells the tile spans, and the cell its first copy starts at.
        var period = CGFloat(MapSea.period)
        var origin = CGPoint.zero
    }

    /// The art's own sea tile (`MapArtTiles.seaTile`; `overview` its picture small), used as delivered: the picture's sea already runs
    /// to its edges and matches the tile there, so nothing is repainted.
    static func supplied(_ sea: (image: CGImage, perCell: CGFloat, origin: CGPoint)?, overview: CGImage) -> Built? {
        guard let sea, sea.perCell > 0, let pixels = pixels(of: sea.image) else { return nil }
        var sum = SIMD3<Double>(0, 0, 0)
        let count = sea.image.width * sea.image.height
        for i in stride(from: 0, to: count, by: 7) {
            sum += SIMD3(Double(pixels[i * 4]), Double(pixels[i * 4 + 1]), Double(pixels[i * 4 + 2]))
        }
        let middle = sum / Double(max(1, (count + 6) / 7)) / 255
        return Built(tile: sea.image, perCell: sea.perCell, tilePixels: [], tileSide: sea.image.width,
                     field: Field(columns: 1, rows: 1, distance: [0]), overview: overview,
                     color: Color(red: middle.x, green: middle.y, blue: middle.z),
                     period: CGFloat(sea.image.width) / sea.perCell,
                     origin: CGPoint(x: sea.origin.x / sea.perCell, y: sea.origin.y / sea.perCell))
    }

    // MARK: Building

    /// Everything for `overview` (the whole picture small, `overviewPerCell` pixels a cell) over a canvas
    /// of `columns` × `rows` cells whose land is `land` (top row first), the tile at `perCell` pixels a cell.
    static func build(overview: CGImage, overviewPerCell: CGFloat, perCell: CGFloat, land: [Bool], columns: Int, rows: Int) -> Built? {
        guard columns > 0, rows > 0, land.count == columns * rows,
              var pixels = pixels(of: overview) else { return nil }
        let width = overview.width, height = overview.height
        // How sea-like each cell is, from the picture shrunk to a pixel a cell.
        guard let small = shrunk(overview, columns: columns, rows: rows) else { return nil }
        var seaCell = [Float](repeating: 0, count: columns * rows)
        for i in 0..<(columns * rows) {
            seaCell[i] = seaness(r: small[i * 4], b: small[i * 4 + 2])
        }
        // The land: each land's own cells, and what's painted as land touching them within 12 cells.
        let fromRegions = distances(from: land, columns: columns, rows: rows)
        var painted = land
        var queue: [Int] = land.indices.filter { land[$0] }
        var head = 0
        while head < queue.count {
            let i = queue[head]; head += 1
            let x = i % columns, y = i / columns
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                guard nx >= 0, ny >= 0, nx < columns, ny < rows else { continue }
                let n = ny * columns + nx
                guard !painted[n], seaCell[n] < 0.5, fromRegions[n] <= 12 else { continue }
                painted[n] = true
                queue.append(n)
            }
        }
        let field = Field(columns: columns, rows: rows, distance: distances(from: painted, columns: columns, rows: rows))
        // The open sea's blues: far from land, sea-like, its darker and lighter tenth.
        var open: [(Int, Int, Int)] = []
        let step = max(1, Int((Double(width * height) / 400_000).squareRoot()))
        let opc = Float(overviewPerCell)
        for y in stride(from: 0, to: height, by: step) {
            for x in stride(from: 0, to: width, by: step) {
                let i = (y * width + x) * 4
                let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
                guard seaness(r: pixels[i], b: pixels[i + 2]) > 0.95,
                      field.at((Float(x) + 0.5) / opc, (Float(y) + 0.5) / opc) > 18 else { continue }
                open.append((r, g, b))
            }
        }
        guard open.count > 50 else { return nil }
        open.sort { $0.0 + $0.1 + $0.2 < $1.0 + $1.1 + $1.2 }
        func mean(_ part: ArraySlice<(Int, Int, Int)>) -> SIMD3<Float> {
            var sum = SIMD3<Float>(0, 0, 0)
            for p in part { sum += SIMD3(Float(p.0), Float(p.1), Float(p.2)) }
            return sum / Float(max(1, part.count))
        }
        let tenth = max(1, open.count / 10)
        let dark = mean(open.prefix(tenth)), light = mean(open.suffix(tenth))
        // The tile.
        let side = max(64, Int((CGFloat(period) * perCell).rounded()))
        let tilePixels = tile(side: side, dark: dark, light: light)
        guard let tile = image(tilePixels, width: side, height: side) else { return nil }
        // The picture's edge repainted.
        repaint(&pixels, width: width, height: height, originX: 0, originY: 0, perCell: opc,
                field: field, tile: tilePixels, tileSide: side, tilePerCell: Float(perCell))
        guard let repainted = image(pixels, width: width, height: height) else { return nil }
        let middle = (dark + light) / 2 / 255
        return Built(tile: tile, perCell: perCell, tilePixels: tilePixels, tileSide: side, field: field, overview: repainted,
                     color: Color(red: Double(middle.x), green: Double(middle.y), blue: Double(middle.z)))
    }

    /// 1 for the painted sea's blues, 0 for parchment, cream and land.
    @inline(__always)
    private static func seaness(r: UInt8, b: UInt8) -> Float {
        min(max((Float(b) - Float(r) - 40) / 60, 0), 1)
    }

    /// Each cell's distance to the nearest `true` cell (chamfer 3-4, in cells).
    private static func distances(from set: [Bool], columns: Int, rows: Int) -> [Float] {
        let big: Float = 1e6
        var d = set.map { $0 ? Float(0) : big }
        let a: Float = 1, b: Float = 1.4142
        for y in 0..<rows {
            for x in 0..<columns {
                let i = y * columns + x
                var v = d[i]
                if x > 0 { v = min(v, d[i - 1] + a) }
                if y > 0 {
                    v = min(v, d[i - columns] + a)
                    if x > 0 { v = min(v, d[i - columns - 1] + b) }
                    if x < columns - 1 { v = min(v, d[i - columns + 1] + b) }
                }
                d[i] = v
            }
        }
        for y in stride(from: rows - 1, through: 0, by: -1) {
            for x in stride(from: columns - 1, through: 0, by: -1) {
                let i = y * columns + x
                var v = d[i]
                if x < columns - 1 { v = min(v, d[i + 1] + a) }
                if y < rows - 1 {
                    v = min(v, d[i + columns] + a)
                    if x < columns - 1 { v = min(v, d[i + columns + 1] + b) }
                    if x > 0 { v = min(v, d[i + columns - 1] + b) }
                }
                d[i] = v
            }
        }
        return d
    }

    /// The watercolour tile: soft waves of colour between the open sea's darker and lighter blues, each a
    /// whole number of times across the tile so it repeats with no seam, and a fine grain.
    private static func tile(side: Int, dark: SIMD3<Float>, light: SIMD3<Float>) -> [UInt8] {
        var generator = SeededRandom(seed: 7)
        struct Wave { let fx: Float; let fy: Float; let amplitude: Float; let phase: Float }
        var waves: [Wave] = []
        while waves.count < 40 {
            let fx = Float(Int(generator.next() % 13) - 6), fy = Float(Int(generator.next() % 13) - 6)
            if fx == 0 && fy == 0 { continue }
            waves.append(Wave(fx: fx, fy: fy, amplitude: 1 / pow((fx * fx + fy * fy).squareRoot(), 1.2),
                              phase: Float(generator.next() % 10_000) / 10_000 * 2 * .pi))
        }
        var field = [Float](repeating: 0, count: side * side)
        let unit = 2 * Float.pi / Float(side)
        // Each wave's cosine along x and y apart: cos(a + b) = cos a cos b - sin a sin b.
        for wave in waves {
            let cx = (0..<side).map { cos(wave.fx * unit * Float($0) + wave.phase) }
            let sx = (0..<side).map { sin(wave.fx * unit * Float($0) + wave.phase) }
            let cy = (0..<side).map { cos(wave.fy * unit * Float($0)) }
            let sy = (0..<side).map { sin(wave.fy * unit * Float($0)) }
            for y in 0..<side {
                let row = y * side, c = cy[y] * wave.amplitude, s = sy[y] * wave.amplitude
                for x in 0..<side { field[row + x] += cx[x] * c - sx[x] * s }
            }
        }
        let low = field.min() ?? 0, high = field.max() ?? 1
        // A fine grain, softened over its neighbours (wrapping, so it repeats too).
        var noise = (0..<(side * side)).map { _ in Float(generator.next() % 1000) / 1000 - 0.5 }
        var soft = noise
        for y in 0..<side {
            for x in 0..<side {
                var sum: Float = 0
                for dy in -1...1 { for dx in -1...1 { sum += noise[((y + dy + side) % side) * side + (x + dx + side) % side] } }
                soft[y * side + x] = sum / 9
            }
        }
        noise = soft
        var pixels = [UInt8](repeating: 255, count: side * side * 4)
        for i in 0..<(side * side) {
            let t = (field[i] - low) / max(high - low, 0.0001)
            let colour = dark + (light - dark) * t + SIMD3(repeating: noise[i] * 18)
            pixels[i * 4] = UInt8(min(max(colour.x, 0), 255))
            pixels[i * 4 + 1] = UInt8(min(max(colour.y, 0), 255))
            pixels[i * 4 + 2] = UInt8(min(max(colour.z, 0), 255))
        }
        return pixels
    }

    // MARK: Repainting

    /// Repaints `pixels` (RGBA, `width` × `height`, its top left at cell (`originX`, `originY`), `perCell`
    /// pixels a cell) with the tile wherever it isn't land: its parchment and pale wash, and far out its sea.
    static func repaint(_ pixels: inout [UInt8], width: Int, height: Int, originX: Float, originY: Float, perCell: Float,
                        field: Field, tile: [UInt8], tileSide: Int, tilePerCell: Float) {
        let scale = tilePerCell / perCell
        pixels.withUnsafeMutableBufferPointer { out in
            tile.withUnsafeBufferPointer { sea in
                for y in 0..<height {
                    let cy = originY + (Float(y) + 0.5) / perCell
                    let ty = Int(((originY * tilePerCell + (Float(y) + 0.5) * scale)).rounded(.down))
                    let tileRow = ((ty % tileSide) + tileSide) % tileSide * tileSide
                    for x in 0..<width {
                        let cx = originX + (Float(x) + 0.5) / perCell
                        let d = field.at(cx, cy)
                        guard d > keep else { continue }
                        var near = min((d - keep) / ramp, 1)
                        near = near * near * (3 - 2 * near)
                        let farOut = min(max((d - far) / farRamp, 0), 1)
                        let i = (y * width + x) * 4
                        let sea0 = seaness(r: out[i], b: out[i + 2])
                        let w = near * (1 - sea0 * (1 - farOut))
                        guard w > 0.002 else { continue }
                        let tx = Int(((originX * tilePerCell + (Float(x) + 0.5) * scale)).rounded(.down))
                        let j = (tileRow + ((tx % tileSide) + tileSide) % tileSide) * 4
                        // Premultiplied: the alpha blended too, so a half-covered pixel at the picture's edge
                        // doesn't come out brighter than white (a bright hairline along it).
                        for k in 0..<4 {
                            out[i + k] = UInt8(min(max(Float(out[i + k]) * (1 - w) + Float(sea[j + k]) * w, 0), 255))
                        }
                    }
                }
            }
        }
    }

    /// A piece of the full-size picture (`drawn`, in its master's pixels, `perCell` a cell) repainted, or
    /// itself if it lies all on land.
    static func repaint(_ image: CGImage, drawn: CGRect, perCell: CGFloat, built: Built) -> CGImage {
        let pc = Float(perCell)
        let x0 = Float(drawn.minX) / pc, y0 = Float(drawn.minY) / pc
        let x1 = Float(drawn.maxX) / pc, y1 = Float(drawn.maxY) / pc
        // Nothing to do where every corner and the middle lie on land, the piece far smaller than `keep`.
        var anyOut = false
        let stepX = max((x1 - x0) / 8, 0.5), stepY = max((y1 - y0) / 8, 0.5)
        var y = y0
        while y <= y1 && !anyOut {
            var x = x0
            while x <= x1 { if built.field.at(x, y) > keep - 1 { anyOut = true; break }; x += stepX }
            y += stepY
        }
        guard anyOut, var pixels = pixels(of: image) else { return image }
        repaint(&pixels, width: image.width, height: image.height, originX: x0, originY: y0, perCell: pc,
                field: built.field, tile: built.tilePixels, tileSide: built.tileSide, tilePerCell: Float(built.perCell))
        return self.image(pixels, width: image.width, height: image.height) ?? image
    }

    // MARK: Pixels

    private static func pixels(of image: CGImage) -> [UInt8]? {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? pixels : nil
    }

    private static func shrunk(_ image: CGImage, columns: Int, rows: Int) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: columns * rows * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: columns, height: rows, bitsPerComponent: 8,
                                          bytesPerRow: columns * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: columns, height: rows))
            return true
        }
        return drawn ? pixels : nil
    }

    private static func image(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// A small repeatable random source (SplitMix64), so the tile is the same every launch.
    private struct SeededRandom {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
}

/// The sea built for the painted map, off the main thread, once.
final class MapSeaArt: ObservableObject {
    @Published private(set) var built: MapSea.Built?
    private var started = false

    /// Builds it for `art`, whose canvas is `columns` × `rows` cells with `land` (top row first).
    func start(art: MapArtTiles, land: [Bool], columns: Int, rows: Int) {
        guard !started else { return }
        started = true
        if let built = MapSea.supplied(art.seaTile, overview: art.overview) { self.built = built; return }
        let overview = art.overview, opc = art.overviewPerCell, perCell = art.perCell
        DispatchQueue.global(qos: .userInitiated).async {
            let built = MapSea.build(overview: overview, overviewPerCell: opc, perCell: perCell, land: land, columns: columns, rows: rows)
            DispatchQueue.main.async { [weak self] in
                guard let self, let built else { return }
                self.built = built
                art.finish = { image, drawn in MapSea.repaint(image, drawn: drawn, perCell: perCell, built: built) }
            }
        }
    }
}

/// The sea tile laid under the whole view, carried with the map (`turned` takes a cell to the view).
struct MapSeaLayer: View {
    let built: MapSea.Built
    let turned: CGAffineTransform
    var body: some View {
        Canvas { context, size in
            let period = built.period, origin = built.origin
            let back = turned.inverted()
            let corners = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)]
                .map { $0.applying(back) }
            let xs = corners.map(\.x), ys = corners.map(\.y)
            guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max(),
                  minX.isFinite, maxX.isFinite, minY.isFinite, maxY.isFinite else { return }
            let first = (x: Int(((minX - origin.x) / period).rounded(.down)), y: Int(((minY - origin.y) / period).rounded(.down)))
            let last = (x: Int(((maxX - origin.x) / period).rounded(.down)), y: Int(((maxY - origin.y) / period).rounded(.down)))
            guard (last.x - first.x + 1) * (last.y - first.y + 1) < 2500 else { return }
            context.concatenate(turned)
            let tile = context.resolve(Image(decorative: built.tile, scale: 1).interpolation(.medium))
            for j in first.y...last.y {
                for i in first.x...last.x {
                    // A hair over its size, so no hairline shows between two.
                    context.draw(tile, in: CGRect(x: origin.x + CGFloat(i) * period, y: origin.y + CGFloat(j) * period,
                                                  width: period + 0.05, height: period + 0.05))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
