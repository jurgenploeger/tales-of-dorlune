import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// A painted world map too big to hold decoded at once (6480 × 7664 pixels is some 200 MB), shown as a
/// small overview of the whole (`overview`, at most `overviewSide` pixels on its long side) and, where the
/// map is zoomed in past what that holds, the full-size tiles under the view, each decoded off the main
/// thread when it comes into view and let go once it's well out of it (the iOS App Designer, 2026-12-08).
///
/// Read from a tile manifest (`tile-manifest.json`, as the art is delivered: the master's size, its pixels a
/// cell, and each tile's file, its rect on the master and its content's rect in the file, a gutter round
/// it), or from one PNG, cut once into 512-pixel tiles and a manifest of the same form in Caches.
final class MapArtTiles: ObservableObject {
    struct Tile {
        let file: URL
        /// The tile's content on the master, in pixels, from its top left.
        let rect: CGRect
        /// The whole file on the master, gutter and all: drawn overlapping its neighbours by the gutter, so
        /// no seam shows between two at any zoom.
        let drawn: CGRect
    }

    /// The master's size in pixels.
    let size: CGSize
    /// The master's pixels a cell.
    let perCell: CGFloat
    let overview: CGImage
    let tiles: [Tile]
    /// The art's own repeating sea tile, if it comes with one (`sea-manifest.json` beside a streaming
    /// manifest, the iOS App Designer's revision 2, 2026-12-08): its picture, its pixels a cell, and where
    /// on the master it starts. Laid under the view in place of the sea made here (`MapSea`).
    var seaTile: (image: CGImage, perCell: CGFloat, origin: CGPoint)?
    @Published private(set) var loaded: [Int: CGImage] = [:]
    private var loading: Set<Int> = []
    private var wanted: Set<Int> = []
    private let queue = DispatchQueue(label: "map-art-tiles", qos: .userInitiated)
    /// What each tile goes through once decoded (the sea repainted to the tile, `MapSeaArt`), given its
    /// picture and its rect on the master. Setting it lets go of the tiles decoded before it.
    var finish: (@Sendable (CGImage, CGRect) -> CGImage)? {
        didSet { loaded = [:]; loading = []; generation += 1; want(Array(wanted)) }
    }
    private var generation = 0

    static let overviewSide = 2048
    /// The tiles kept decoded beyond those in view, so a small pan back doesn't decode them again.
    static let spare = 6

    /// The overview's pixels a cell.
    var overviewPerCell: CGFloat { CGFloat(overview.width) / size.width * perCell }

    private init(size: CGSize, perCell: CGFloat, overview: CGImage, tiles: [Tile]) {
        self.size = size; self.perCell = perCell; self.overview = overview; self.tiles = tiles
    }

    // MARK: Loading

    /// The map art at `path`: a manifest (`.json`) or a picture, covering `columns` cells across.
    static func load(path: String, columns: Int) -> MapArtTiles? {
        let url = URL(fileURLWithPath: path)
        if url.pathExtension.lowercased() == "json" { return fromManifest(url) ?? fromStreaming(url) }
        guard let manifest = cut(url, columns: columns) else { return nil }
        return fromManifest(manifest)
    }

    private struct Manifest: Codable {
        struct Entry: Codable {
            let file: String
            let master_content_rect: [Double]
            let content_rect_in_file: [Double]
            let encoded_size: [Double]
        }
        let master_coordinate_system: [Double]
        let px_per_engine_cell: Double
        let tiles: [Entry]
    }

    private static func fromManifest(_ url: URL) -> MapArtTiles? {
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
              manifest.master_coordinate_system.count == 2, manifest.px_per_engine_cell > 0 else { return nil }
        let folder = url.deletingLastPathComponent()
        let size = CGSize(width: manifest.master_coordinate_system[0], height: manifest.master_coordinate_system[1])
        let tiles: [Tile] = manifest.tiles.compactMap { entry in
            let m = entry.master_content_rect, c = entry.content_rect_in_file, e = entry.encoded_size
            guard m.count == 4, c.count == 4, e.count == 2 else { return nil }
            let rect = CGRect(x: m[0], y: m[1], width: m[2], height: m[3])
            let drawn = CGRect(x: m[0] - c[0], y: m[1] - c[1], width: e[0], height: e[1])
            return Tile(file: folder.appendingPathComponent(entry.file), rect: rect, drawn: drawn)
        }
        guard !tiles.isEmpty, let overview = makeOverview(size: size, tiles: tiles) else { return nil }
        return MapArtTiles(size: size, perCell: CGFloat(manifest.px_per_engine_cell), overview: overview, tiles: tiles)
    }

    /// The production master's streaming manifest (`streaming-manifest.json`: `size`, and each tile's `file`,
    /// its `content_box` on the master, its `stored_size` and `gutter` round it), at 8 pixels a cell unless
    /// a `sea-manifest.json` beside it says otherwise, with that sea's tile.
    private struct Streaming: Codable {
        struct Entry: Codable {
            let file: String
            let content_box: [Double]
            /// Revision 3's manifest leaves it out: then the content and a gutter on every side.
            let stored_size: [Double]?
            let gutter: Double
        }
        let size: [Double]
        let tiles: [Entry]
    }

    private struct SeaManifest: Codable {
        let tile: String
        let origin: [Double]?
        let scale_px_per_cell: Double?
    }

    private static func fromStreaming(_ url: URL) -> MapArtTiles? {
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(Streaming.self, from: data), manifest.size.count == 2 else { return nil }
        let folder = url.deletingLastPathComponent()
        let size = CGSize(width: manifest.size[0], height: manifest.size[1])
        let tiles: [Tile] = manifest.tiles.compactMap { entry in
            let m = entry.content_box, g = entry.gutter
            guard m.count == 4 else { return nil }
            let e = entry.stored_size ?? [m[2] + 2 * g, m[3] + 2 * g]
            guard e.count == 2 else { return nil }
            // A gutter on every side, its edge pixels repeated where the master ends.
            let rect = CGRect(x: m[0], y: m[1], width: m[2], height: m[3])
            let drawn = CGRect(x: m[0] - g, y: m[1] - g, width: e[0], height: e[1])
            return Tile(file: folder.appendingPathComponent(entry.file), rect: rect, drawn: drawn)
        }
        let seaURL = folder.appendingPathComponent("sea-manifest.json")
        let sea = (try? Data(contentsOf: seaURL)).flatMap { try? JSONDecoder().decode(SeaManifest.self, from: $0) }
        let perCell = CGFloat(sea?.scale_px_per_cell ?? 8)
        guard !tiles.isEmpty, let overview = makeOverview(size: size, tiles: tiles) else { return nil }
        let art = MapArtTiles(size: size, perCell: perCell, overview: overview, tiles: tiles)
        if let sea, let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(sea.tile) as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            let origin = sea.origin ?? [0, 0]
            art.seaTile = (image, perCell, CGPoint(x: origin.first ?? 0, y: origin.count > 1 ? origin[1] : 0))
        }
        return art
    }

    /// The whole map small: each tile's file shrunk as it's read (ImageIO's thumbnail, never decoded whole),
    /// drawn where it lies, clipped to its content.
    private static func makeOverview(size: CGSize, tiles: [Tile]) -> CGImage? {
        let factor = min(1, CGFloat(overviewSide) / max(size.width, size.height))
        let width = max(1, Int((size.width * factor).rounded())), height = max(1, Int((size.height * factor).rounded()))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        let flip = { (r: CGRect) in CGRect(x: r.minX * factor, y: (size.height - r.maxY) * factor,
                                           width: r.width * factor, height: r.height * factor) }
        // A tile's content clipped on whole pixels, the same edge as its neighbour's: clipped at a fraction
        // of one, the two half-covered rows let the background through, a hairline along every seam.
        let snapped = { (r: CGRect) -> CGRect in
            let f = flip(r)
            let x0 = f.minX.rounded(), y0 = f.minY.rounded(), x1 = f.maxX.rounded(), y1 = f.maxY.rounded()
            return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        }
        for tile in tiles {
            let side = Int((max(tile.drawn.width, tile.drawn.height) * factor).rounded(.up)) + 2
            guard let source = CGImageSourceCreateWithURL(tile.file as CFURL, nil),
                  let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceThumbnailMaxPixelSize: side,
                  ] as CFDictionary) else { continue }
            context.saveGState()
            context.clip(to: snapped(tile.rect))
            context.draw(small, in: flip(tile.drawn))
            context.restoreGState()
        }
        return context.makeImage()
    }

    /// One picture cut into 512-pixel tiles with a 2-pixel gutter, written with a manifest to Caches once
    /// (kept while the picture's size and date stay the same). The picture is decoded whole here, once.
    private static func cut(_ url: URL, columns: Int) -> URL? {
        let fm = FileManager.default
        guard let attributes = try? fm.attributesOfItem(atPath: url.path),
              let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let bytes = (attributes[.size] as? NSNumber)?.intValue ?? 0
        let stamp = Int((attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)
        let folder = caches.appendingPathComponent("map-art-tiles/\(url.deletingPathExtension().lastPathComponent)-\(bytes)-\(stamp)")
        let manifestURL = folder.appendingPathComponent("tile-manifest.json")
        if fm.fileExists(atPath: manifestURL.path) { return manifestURL }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        try? fm.removeItem(at: folder)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let side = 512, gutter = 2
        var entries: [Manifest.Entry] = []
        for y in stride(from: 0, to: image.height, by: side) {
            for x in stride(from: 0, to: image.width, by: side) {
                let content = CGRect(x: x, y: y, width: min(side, image.width - x), height: min(side, image.height - y))
                let file = content.insetBy(dx: -CGFloat(gutter), dy: -CGFloat(gutter))
                    .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
                guard let piece = image.cropping(to: file) else { return nil }
                let name = "tile-\(x / side)-\(y / side).png"
                guard let destination = CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL,
                                                                        UTType.png.identifier as CFString, 1, nil) else { return nil }
                CGImageDestinationAddImage(destination, piece, nil)
                guard CGImageDestinationFinalize(destination) else { return nil }
                entries.append(Manifest.Entry(
                    file: name,
                    master_content_rect: [content.minX, content.minY, content.width, content.height].map(Double.init),
                    content_rect_in_file: [content.minX - file.minX, content.minY - file.minY, content.width, content.height].map(Double.init),
                    encoded_size: [file.width, file.height].map(Double.init)))
            }
        }
        let manifest = Manifest(master_coordinate_system: [Double(image.width), Double(image.height)],
                                px_per_engine_cell: Double(image.width) / Double(max(1, columns)), tiles: entries)
        guard let data = try? JSONEncoder().encode(manifest), (try? data.write(to: manifestURL)) != nil else { return nil }
        return manifestURL
    }

    // MARK: In view

    /// The tiles that cross `rect` (in cells, from the map's top left).
    func tiles(crossing rect: CGRect) -> [Int] {
        let master = CGRect(x: rect.minX * perCell, y: rect.minY * perCell, width: rect.width * perCell, height: rect.height * perCell)
        return tiles.indices.filter { tiles[$0].rect.intersects(master) }
    }

    /// Decodes the tiles in `shown` that aren't yet, off the main thread, and lets go of the rest beyond `spare`.
    func want(_ shown: [Int]) {
        wanted = Set(shown)
        if loaded.count > shown.count + Self.spare {
            loaded = loaded.filter { wanted.contains($0.key) }
        }
        for index in shown where loaded[index] == nil && !loading.contains(index) {
            loading.insert(index)
            let file = tiles[index].file, drawn = tiles[index].drawn, finish = finish, generation = generation
            queue.async { [weak self] in
                var image = Self.decode(file)
                if let decoded = image, let finish { image = finish(decoded, drawn) }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.loading.remove(index)
                    if let image, generation == self.generation, self.wanted.contains(index) { self.loaded[index] = image }
                }
            }
        }
    }

    /// A tile's file decoded now, so drawing it doesn't decode it on the main thread.
    private static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return image
    }
}

/// The decoded tiles in view, each at its place on a frame of the whole map in cells (`cells` across a
/// master pixel), over the overview.
struct MapArtTileLayer: View {
    @ObservedObject var art: MapArtTiles
    let shown: [Int]
    var body: some View {
        let cells = 1 / art.perCell
        ZStack(alignment: .topLeading) {
            ForEach(shown, id: \.self) { index in
                if let image = art.loaded[index] {
                    let drawn = art.tiles[index].drawn
                    Image(decorative: image, scale: 1)
                        .interpolation(.medium)
                        .resizable()
                        .frame(width: drawn.width * cells, height: drawn.height * cells)
                        .offset(x: drawn.minX * cells, y: drawn.minY * cells)
                }
            }
        }
        .frame(width: art.size.width * cells, height: art.size.height * cells, alignment: .topLeading)
        .task(id: shown) { art.want(shown) }
    }
}
