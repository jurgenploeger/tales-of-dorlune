import SwiftUI
import CoreImage

/// The whole world at a glance, RuneScape-style: the continent's lands as they really lie and look
/// (each land's minimap, `WorldOverview`), the sea all round, north up like a paper map (playtesting
/// 2026-10-26: turned like the game's isometric view, north up-left, its compass's points weren't a
/// quarter turn apart). Drag to look round, pinch (or the buttons) to zoom, twist with two fingers to
/// turn it: the compass turns with it, and a tap on the compass turns it as you see the land in the
/// game (north up and to the left, `asSeen`; playtesting 2026-11-01), turned and squashed as the
/// game's view is so north points where the minimap's does (playtesting 2026-11-02: turned only, the
/// two compasses pointed 18 degrees apart), and a tap again north back up, as you left it next time.
/// The names and
/// marks stay upright however it's turned. It opens on where you are. Places you haven't been to
/// are faded and named "???"; a quest's shut gate shows its lock; caves show where they open. A
/// dark land shows only where you've been, as its minimap does. Zoomed in, a land you've been to
/// shows who's where with the minimap's badges (the healer, the shop, a quest's "!" and so on). Tap
/// a place to pick out its name. A quest closes a road one way only (the way back is always open,
/// so you can't get stuck).
struct WorldAtlas: View {
    let session: GameSession
    /// Over the map's top left corner: the time and your coordinates (`MapOverlay`).
    private let topLeading: AnyView
    /// A land (or a cave) to open on in place of where you are, its name picked out: a quest's Show
    /// on map (`GameSession.questPlace`).
    private let focus: String?
    /// Only this land (the minimap's tap in the cartoon HUD, Jurgen's design, 2026-12-08): the other lands
    /// cut out of the picture so the sea shows where they lie, only its own pins, the zoom no further out
    /// than fits it and the middle kept over it.
    private let only: String?
    /// Badges, caves and locks on it; without them (the HUD's world map button) only the lands' names and you.
    private let pins: Bool
    /// The land's map's way out to the world map: a round button over the zoom (the iOS App Designer, 2026-12-10).
    private let onExpand: (() -> Void)?
    /// What's kept of the picture for `only`: opaque on its cells and the sea, clear over the other lands.
    @State private var onlyMask: CGImage?
    /// The zoom that fits `only`, the furthest out it goes.
    @State private var onlyFloor: CGFloat?
    @State private var selected: String?
    /// The filter's dropdown (`filterMenu`) open.
    @State private var filtering = DebugLaunch.opensMapFilter
    @State private var pulse = false
    /// The ring pulsing out from where you are, out and fading, then again.
    /// Which badges show (playtesting 2026-10-30: "Add filters to the map so you can quickly see
    /// stuff"), kept for the next time the map opens.
    @AppStorage("mapFilter") private var filter: MapFilter = .all
    /// Whether the map lies as you see the land in the game (`seenTurn`) rather than north up, kept
    /// for the next time it opens.
    @AppStorage("mapAsSeen") private var asSeen = false
    /// How the map lies in the view: its zoom, its turn and the spot in the middle.
    @State private var framing = Framing()
    @State private var openingFrame: Framing?
    /// The view's size, for the buttons over it.
    @State private var viewSize: CGSize = .zero
    /// A finger dragging the map: how it lay when the drag began, and the drag's translation then.
    @State private var drag: (framing: Framing, translation: CGSize)?
    /// Two fingers pinching and twisting it; `twoFingersDown` while they're on it, back to false
    /// however their touch ends.
    @State private var fingers: TwoFingers?
    @GestureState private var twoFingersDown = false
    /// The map gliding to where a button or the compass sends it.
    @State private var gliding: Task<Void, Never>?
    @State private var picture: CGImage?
    /// The painted map's sea, once it's been worked out (`seaArt`).
    @State private var seaBuilt: MapSea.Built?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let overview = WorldOverview.shared

    enum Status: Equatable {
        case here, visited, undiscovered
        case locked(quest: String?)
    }

    /// A land on the continent and its box's south-west cell there.
    private struct Land {
        let def: MapDef
        let origin: GridPoint
    }

    /// How the map lies in the view. The picture is a pixel a cell, north up (`compose`); a spot on
    /// it is counted in cells, east from its west edge and south from its north edge. Turned, it
    /// turns about the middle of the view, so a spot's place on screen is the middle, plus its way
    /// from `focus`, zoomed and turned.
    private nonisolated struct Framing: Equatable {
        /// Points a cell (0 until the map's first laid out).
        var scale: CGFloat = 0
        /// How far it's turned clockwise, in radians: on screen, north points that way from straight up.
        var rotation: CGFloat = 0
        /// The spot of the picture in the middle of the view.
        var focus: CGPoint = .zero

        /// How tall the turned map stands on screen, for its width: half, as the game's view is
        /// (`WorldMap.project`), when it's turned as you see the land (`seenTurn`), easing back to
        /// whole as it turns toward north up or a quarter turn left, and whole turned any other way.
        /// So a glide or a twist between north up and the game's view tilts it gently into it.
        var squash: CGFloat {
            let quarter = CGFloat.pi / 2
            var turn = rotation.truncatingRemainder(dividingBy: 2 * .pi)
            if turn > .pi { turn -= 2 * .pi } else if turn <= -.pi { turn += 2 * .pi }
            guard turn < 0, turn > -quarter else { return 1 }
            return 1 - 0.5 * cos(2 * (turn - Self.seenTurn))
        }

        /// The turn as you see the land in the game (`WorldAtlas.seenTurn`): north up and to the left.
        static let seenTurn: CGFloat = -.pi / 4

        /// Where a spot of the picture shows, from the middle of the view.
        func offset(of spot: CGPoint) -> CGPoint {
            let x = (spot.x - focus.x) * scale, y = (spot.y - focus.y) * scale
            let cosine = cos(rotation), sine = sin(rotation)
            return CGPoint(x: x * cosine - y * sine, y: (x * sine + y * cosine) * squash)
        }

        /// The spot of the picture that shows `offset` from the middle of the view.
        func spot(at offset: CGPoint) -> CGPoint {
            guard scale > 0 else { return focus }
            let cosine = cos(rotation), sine = sin(rotation)
            let across = offset.x, down = offset.y / squash
            return CGPoint(x: focus.x + (across * cosine + down * sine) / scale,
                           y: focus.y + (down * cosine - across * sine) / scale)
        }

        /// `fraction` of the way from `start` to `end`: the zoom by even ratios, the turn and the
        /// middle along a line.
        static func between(_ start: Framing, _ end: Framing, _ fraction: CGFloat) -> Framing {
            func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * fraction }
            let scale = start.scale > 0 && end.scale > 0 ? start.scale * pow(end.scale / start.scale, fraction) : mix(start.scale, end.scale)
            return Framing(scale: scale, rotation: mix(start.rotation, end.rotation),
                           focus: CGPoint(x: mix(start.focus.x, end.focus.x), y: mix(start.focus.y, end.focus.y)))
        }
    }

    /// Two fingers on the map: how it lay when they came down, the spot between them then (from the
    /// middle of the view), and how far they've pinched and twisted since.
    private struct TwoFingers {
        let start: Framing
        let anchor: CGPoint
        var magnification: CGFloat = 1
        var turn: CGFloat = 0
        /// The twist they'd made when the map began turning with them (`turnThreshold`), taken off
        /// so it doesn't jump: nil till then.
        var held: CGFloat?
    }

    private var lands: [Land] { Self.allLands }
    private static var allLands: [Land] {
        let content = Content.shared
        return content.maps.compactMap { def in content.world[def.id].map { Land(def: def, origin: $0) } }
    }

    /// How many cells the canvas spans across (`bounds`), for the painted map's pixels a cell.
    static var canvasColumns: Int { canvas.columns }
    private var bounds: (low: GridPoint, columns: Int, rows: Int) { Self.canvas }
    /// The continent's cells, with a border of sea: its south-west cell and how many it spans.
    private static var canvas: (low: GridPoint, columns: Int, rows: Int) {
        let all = allLands
        let sea = 24
        let low = GridPoint(col: (all.map(\.origin.col).min() ?? 0) - sea, row: (all.map(\.origin.row).min() ?? 0) - sea)
        let high = GridPoint(col: (all.map { $0.origin.col + $0.def.width }.max() ?? 0) + sea,
                             row: (all.map { $0.origin.row + $0.def.height }.max() ?? 0) + sea)
        return (low, high.col - low.col, high.row - low.row)
    }

    init(session: GameSession, focus: String? = nil, only: String? = nil, pins: Bool = true,
         onExpand: (() -> Void)? = nil, @ViewBuilder topLeading: () -> some View) {
        self.session = session
        self.onExpand = onExpand
        self.focus = focus
        self.only = only
        self.pins = pins
        self.topLeading = AnyView(topLeading())
    }

    private static let seaColor = WorldMap.seaColor
    private static var sea: Color {
        Color(red: Double(seaColor.r) / 255, green: Double(seaColor.g) / 255, blue: Double(seaColor.b) / 255)
    }
    private static let minScale: CGFloat = 0.15
    private static let mostScale: CGFloat = 8
    /// The closest the map comes, in points a cell: with a painted picture (`curated`), no closer than
    /// shows its pixels at twice their size on the screen (the iOS App Designer, 2026-12-08: an upscale is
    /// soft past that); else 8.
    private var maxScale: CGFloat {
        guard let art = Self.curatedArt else { return Self.mostScale }
        return max(Self.minScale, min(Self.mostScale, 2 * art.perCell / UIScreen.main.scale))
    }
    /// The painted world map (Art Designer 2's master, revision 3, 2026-12-08; Jurgen approved its release):
    /// in the cartoon world (`DebugLaunch.cartoonWorld`) the bundled tiles in `art/cartoon/worldmap`, covering
    /// the same canvas of cells as the drawn one (`bounds`), shown in its place. Pins, names and you are laid
    /// over it by cell as before; the minimap keeps the real map. A debug launch can try other art by the
    /// path in `TALES_OF_DORLUNE_MAPART` (a tile manifest or one picture, `MapArtTiles`), which wins. Never
    /// decoded whole while shown, only its small overview (`curated`) and the full-size tiles in view.
    static let curatedArt: MapArtTiles? = {
        #if DEBUG
        if DebugLaunch.isActive, let path = ProcessInfo.processInfo.environment["TALES_OF_DORLUNE_MAPART"] {
            return MapArtTiles.load(path: path, columns: WorldAtlas.canvasColumns)
        }
        #endif
        guard DebugLaunch.cartoonWorld,
              let url = Bundle.main.url(forResource: "streaming-manifest", withExtension: "json",
                                        subdirectory: "art/cartoon/worldmap") else { return nil }
        return MapArtTiles.load(path: url.path, columns: WorldAtlas.canvasColumns)
    }()
    /// The painted map's overview, the whole of it small.
    static var curated: CGImage? { curatedArt?.overview }
    /// The painted picture's own edge colour (the mean of its outermost rows and columns), filling the
    /// view round it, so where it doesn't reach (fit-all on a tall phone) reads as more of its parchment, not a
    /// slab of another blue (the iOS App Designer, 2026-12-08).
    static let curatedEdge: Color? = {
        guard let image = curated else { return nil }
        let side = 64
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        var sum = (r: 0, g: 0, b: 0), count = 0
        for y in 0..<side {
            for x in 0..<side where x < 2 || y < 2 || x >= side - 2 || y >= side - 2 {
                let i = (y * side + x) * 4
                sum.r += Int(pixels[i]); sum.g += Int(pixels[i + 1]); sum.b += Int(pixels[i + 2]); count += 1
            }
        }
        guard count > 0 else { return nil }
        return Color(red: Double(sum.r) / Double(count) / 255, green: Double(sum.g) / Double(count) / 255,
                     blue: Double(sum.b) / Double(count) / 255)
    }()
    /// The painted picture carried on past its edges, three times its size with the picture in the middle:
    /// its outermost pixels stretched outward and blurred, so the sea and parchment run on softly into the
    /// view wherever the picture doesn't reach (the iOS App Designer, 2026-12-08: a flat band round it, in
    /// any one colour, read as unfinished; its rim is parchment at the corners and sea along the sides).
    /// Since review r2 (the iOS App Designer: the stretched edge showed streaks and a seam) it's a soft
    /// gradient of the edge's colours only: the picture shrunk to a dozen pixels across first, so no
    /// detail is left to stretch, and the picture's own edge feathered into it (`feather`).
    static let curatedSurround: CGImage? = {
        guard let image = curated else { return nil }
        let across: CGFloat = 12
        let factor = across / CGFloat(image.width)
        let small = CIImage(cgImage: image).transformed(by: CGAffineTransform(scaleX: factor, y: factor))
        let extent = small.extent
        let wider = extent.insetBy(dx: -extent.width, dy: -extent.height)
        let spread = small.clampedToExtent().applyingGaussianBlur(sigma: 2.5).cropped(to: wider)
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(spread, from: wider)
    }()
    /// The painted map's sea carried to the view's edges at any zoom (Jurgen, 2026-12-08: fully zoomed out,
    /// "the sea should extend to the edges of the modal window, so there is no gaps"): the picture's own
    /// parchment rim and edge repainted into a seamless sea tile (`MapSea`), laid under the whole view.
    static let seaArt = MapSeaArt()
    /// Starts working out the painted map's sea, off the main thread, once.
    private static func startSea() {
        guard let art = curatedArt else { return }
        let (low, columns, rows) = canvas
        var land = [Bool](repeating: false, count: columns * rows)
        let content = Content.shared
        for item in allLands {
            guard let region = content.regions[item.def.id] else { continue }
            let m = region.margin
            for r in -m..<(item.def.height + m) {
                for c in -m..<(item.def.width + m) where region.owns(GridPoint(col: c, row: r)) {
                    let x = item.origin.col + c - low.col, y = rows - 1 - (item.origin.row + r - low.row)
                    if x >= 0, y >= 0, x < columns, y < rows { land[y * columns + x] = true }
                }
            }
        }
        seaArt.start(art: art, land: land, columns: columns, rows: rows)
    }
    /// How far in from its edge, in cells, a painted picture fades into its surround.
    private static let feather: CGFloat = 8
    /// How far two fingers must twist before the map turns with them, so a pinch doesn't turn it
    /// (radians: about 7 degrees).
    private static let turnThreshold: CGFloat = 0.12
    /// A turn left this near north, or near the game's own view (`seenTurn`), settles on it
    /// (radians: about 6 degrees).
    private static let northSnap: CGFloat = 0.1
    /// The map turned as you see the land in the game (`WorldMap.project`): north up and to the left,
    /// east up and to the right, so pushing up walks you up the map. Squashed too, as the game's view
    /// is (`Framing.squash`), so north points where it does on screen and on the minimap.
    private static let seenTurn: CGFloat = Framing.seenTurn
    var body: some View {
        // Placed once.
        let shown = framing.scale > 0 ? marks : []
        GeometryReader { proxy in
            map(in: proxy.size, marks: shown)
        }
        .frame(maxHeight: .infinity)
        .background(seaBuilt?.color ?? Self.curatedEdge ?? Self.sea)
        // Touches go through to the map under them.
        // The time and where you are over the top left, straight on the map: no band or blur under
        // it, nor under the controls at the foot (the user, 2026-11-11: "Remove the top and bottom
        // gradient blurs"). Nothing up here takes a touch but the compass.
        .overlay(alignment: .top) {
            topLeading
                .allowsHitTesting(false)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
                // Clear of the compass on the right.
                .padding(.trailing, 76)
                .padding(.top, 16)
        }
        // As far in from the corner as everything else over the map (16).
        .overlay(alignment: .topTrailing) { compass.padding(.top, 10).padding(.trailing, 16) }
        // What's shown at the bottom left; the buttons in a column at the bottom right, where you are
        // over zoom in over zoom out (Jurgen, 2026-12-10: the row of three moved into a column, clear of
        // the filter). 14 round each and each button's 2-point tap margin: every edge you see 16 from the
        // window's, foot and sides alike (the user, 2026-11-11).
        .overlay(alignment: .bottomLeading) {
            if pins { filterMenu.padding(14).padding(.trailing, 58) }
        }
        .overlay(alignment: .bottomTrailing) {
            controls.fixedSize().padding(14)
        }
        .onAppear {
            overview.prepare()
            Self.startSea()
            if let only { onlyMask = Self.landMask(for: only) }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
        .onDisappear { gliding?.cancel() }
        // Drawn again as each land's picture comes in.
        .task(id: overview.images.count) { picture = compose() }
        .onReceive(Self.seaArt.$built) { built in
            seaBuilt = built
            if let built { picture = built.overview }
        }
    }

    // MARK: The map

    private func map(in size: CGSize, marks: [Mark]) -> some View {
        drawing(in: size, marks: marks)
            .clipped()
            .contentShape(Rectangle())
            .gesture(dragging(in: size).simultaneously(with: pinchingAndTwisting(in: size)))
            .onTapGesture(coordinateSpace: .local) { location in tap(at: location, in: size) }
            .onAppear {
                viewSize = size
                if framing.scale == 0 { open(in: size) }
            }
            .onChange(of: size) {
                viewSize = size
                if framing.scale == 0 || openingFrame == framing { open(in: size) }
            }
            // Two fingers lifted, or their touch cancelled (by a call coming in, say).
            .onChange(of: twoFingersDown) {
                if !twoFingersDown, fingers != nil { lifted() }
            }
    }

    /// The map as drawn, without its touches: the picture, zoomed and turned, and the marks over
    /// it, each upright at its place however the map's turned.
    private func drawing(in size: CGSize, marks: [Mark]) -> some View {
        let (_, columns, rows) = bounds
        let origin = framing.offset(of: .zero)
        let cosine = cos(framing.rotation) * framing.scale, sine = sin(framing.rotation) * framing.scale
        // Turned, then squashed down the screen (`Framing.squash`), as `Framing.offset` places a spot.
        let squash = framing.squash
        let turned = CGAffineTransform(a: cosine, b: sine * squash, c: -sine, d: cosine * squash,
                                       tx: size.width / 2 + origin.x, ty: size.height / 2 + origin.y)
        // Each land's name moved off the badges, locks, caves and you under it, or left out.
        let names = nameLayout(marks, in: size)
        return ZStack(alignment: .topLeading) {
            // The picture rides in an overlay, so its size never moves the view's.
            Color.clear
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .topLeading) {
                    if let seaBuilt, framing.scale > 0 {
                        MapSeaLayer(built: seaBuilt, turned: turned)
                            .frame(width: size.width, height: size.height)
                    } else if let surround = Self.curatedSurround, framing.scale > 0 {
                        Image(decorative: surround, scale: 1)
                            .interpolation(.medium)
                            .resizable()
                            .frame(width: CGFloat(columns) * 3, height: CGFloat(rows) * 3)
                            .transformEffect(CGAffineTransform(translationX: -CGFloat(columns), y: -CGFloat(rows)).concatenating(turned))
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let picture, framing.scale > 0 {
                        // A soft painted map (`MapArt`), smoothed as it's enlarged.
                        ZStack(alignment: .topLeading) {
                            Image(decorative: picture, scale: 1)
                                .interpolation(.medium)
                                .resizable()
                            // Past what the overview holds, the full-size tiles in view over it.
                            if let art = Self.curatedArt {
                                MapArtTileLayer(art: art, shown: tilesInView(art, size: size, turned: turned))
                            }
                        }
                            .frame(width: CGFloat(columns), height: CGFloat(rows), alignment: .topLeading)
                            .mask {
                                // One land only: the others cut out, the sea under them showing.
                                if let onlyMask {
                                    Image(decorative: onlyMask, scale: 1)
                                        .interpolation(.medium)
                                        .resizable()
                                } else if seaBuilt == nil, Self.curatedSurround != nil {
                                    // A painted picture's edge feathered into its surround, in cells.
                                    Rectangle().padding(Self.feather).blur(radius: Self.feather / 2)
                                } else {
                                    Rectangle()
                                }
                            }
                            .transformEffect(turned)
                    }
                }
            ForEach(marks) { mark in
                view(of: mark, named: names.shown.contains(mark.id))
                    .position(point(of: mark.spot, in: size))
                    .offset(y: names.nudges[mark.id] ?? 0)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// The painted map's tiles under the view (`turned` takes a cell of the map to the view), none while the
    /// overview holds as many pixels a cell as the screen shows.
    private func tilesInView(_ art: MapArtTiles, size: CGSize, turned: CGAffineTransform) -> [Int] {
        guard framing.scale * UIScreen.main.scale > art.overviewPerCell * 1.05 else { return [] }
        let back = turned.inverted()
        let corners = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: size.height),
                       CGPoint(x: size.width, y: size.height)].map { $0.applying(back) }
        let xs = corners.map(\.x), ys = corners.map(\.y)
        guard let x0 = xs.min(), let x1 = xs.max(), let y0 = ys.min(), let y1 = ys.max() else { return [] }
        return art.tiles(crossing: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0).insetBy(dx: -4, dy: -4))
    }

    /// Fit the land's extent around its centre. Centring on the hero could clip one coast when
    /// the hero stood near the opposite coast, especially on a narrow portrait screen.
    private func open(in size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let (_, columns, rows) = bounds
        var opening = Framing()
        opening.rotation = DebugLaunch.mapTurn.map { CGFloat($0 * Double.pi / 180) } ?? (asSeen ? Self.seenTurn : 0)
        let requestedCell = only == nil ? focus.flatMap { focusCell(of: $0) } : nil
        let centreCell = requestedCell ?? hereCell
        let mapID = requestedCell == nil ? session.data.mapID : focus
        if let land = lands.first(where: { $0.def.id == mapID })
            ?? centreCell.flatMap({ Continent.owner(atWorld: $0)?.id }).flatMap({ id in lands.first { $0.def.id == id } }) {
            let width = CGFloat(max(1, land.def.width)), height = CGFloat(max(1, land.def.height))
            opening.focus = spot(of: land.origin) + CGVector(dx: (width - 1) / 2, dy: -(height - 1) / 2)
            let cosine = abs(cos(opening.rotation)), sine = abs(sin(opening.rotation))
            let across = width * cosine + height * sine
            let down = (width * sine + height * cosine) * opening.squash
            opening.scale = clamped(min(size.width * 0.88 / across, size.height * 0.72 / down), in: size)
        } else {
            opening.focus = centreCell.map { spot(of: $0) } ?? CGPoint(x: CGFloat(columns) / 2, y: CGFloat(rows) / 2)
            opening.scale = clamped(min(size.width * 0.8 / 150, size.height * 0.7 / 120), in: size)
        }
        if requestedCell != nil { selected = focus }
        if let box = onlyBox {
            let fit = min(size.width * 0.9 / box.width, size.height * 0.8 / box.height)
            onlyFloor = min(maxScale, fit)
            opening.focus = CGPoint(x: box.midX, y: box.midY)
            opening.rotation = 0
            opening.scale = clamped(fit, in: size)
        }
        if DebugLaunch.mapFitAll || (!pins && only == nil) {
            opening.focus = CGPoint(x: CGFloat(columns) / 2, y: CGFloat(rows) / 2)
            opening.scale = clamped(min(size.width / CGFloat(columns), size.height / CGFloat(rows)), in: size)
        }
        if let spot = DebugLaunch.mapSpot {
            opening.focus = CGPoint(x: CGFloat(columns) * spot.x, y: CGFloat(rows) * spot.y)
        }
        if let zoom = DebugLaunch.mapZoom {
            opening.scale = zoom == "max" ? maxScale : clamped(CGFloat(Double(zoom) ?? 1), in: size)
        }
        framing = clampedFocus(opening)
        openingFrame = framing
    }

    /// `only`'s box on the picture, in cells (x east from the west edge, y south from the north edge).
    private var onlyBox: CGRect? {
        guard let only, let land = lands.first(where: { $0.def.id == only }) else { return nil }
        let corner = spot(of: land.origin)
        let width = CGFloat(max(1, land.def.width)), height = CGFloat(max(1, land.def.height))
        return CGRect(x: corner.x - 0.5, y: corner.y + 0.5 - height, width: width, height: height)
    }

    /// Masks worked out, by land.
    @MainActor private static var landMasks: [String: CGImage] = [:]
    /// A pixel a cell over the canvas (`canvas`): clear where another land owns the cell, opaque on `id`'s
    /// own and on the open sea, softened a little at the edge.
    @MainActor private static func landMask(for id: String) -> CGImage? {
        if let done = landMasks[id] { return done }
        let (low, columns, rows) = canvas
        guard columns > 0, rows > 0 else { return nil }
        var alpha = [UInt8](repeating: 255, count: columns * rows)
        let content = Content.shared
        func mark(_ item: Land, _ value: UInt8) {
            guard let region = content.regions[item.def.id] else { return }
            let m = region.margin
            for r in -m..<(item.def.height + m) {
                for c in -m..<(item.def.width + m) where region.owns(GridPoint(col: c, row: r)) {
                    let x = item.origin.col + c - low.col, y = rows - 1 - (item.origin.row + r - low.row)
                    if x >= 0, y >= 0, x < columns, y < rows { alpha[y * columns + x] = value }
                }
            }
        }
        for item in allLands where item.def.id != id { mark(item, 0) }
        for item in allLands where item.def.id == id { mark(item, 255) }
        var rgba = [UInt8](repeating: 0, count: columns * rows * 4)
        for i in 0..<(columns * rows) {
            let a = alpha[i]
            rgba[i * 4] = a; rgba[i * 4 + 1] = a; rgba[i * 4 + 2] = a; rgba[i * 4 + 3] = a
        }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let sharp = CGImage(width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        let soft = CIImage(cgImage: sharp).clampedToExtent().applyingGaussianBlur(sigma: 0.8).cropped(to: CGRect(x: 0, y: 0, width: columns, height: rows))
        let image = CIContext(options: [.useSoftwareRenderer: false]).createCGImage(soft, from: soft.extent) ?? sharp
        landMasks[id] = image
        return image
    }

    /// A cell's middle on the picture: cells east from its west edge, south from its north edge.
    private func spot(of cell: GridPoint) -> CGPoint {
        let (low, _, rows) = bounds
        return Self.spot(of: cell, low: low, rows: rows)
    }

    private static func spot(of cell: GridPoint, low: GridPoint, rows: Int) -> CGPoint {
        CGPoint(x: CGFloat(cell.col - low.col) + 0.5, y: CGFloat(rows - (cell.row - low.row)) - 0.5)
    }

    /// Where a spot of the picture shows in a view of `size`.
    private func point(of spot: CGPoint, in size: CGSize) -> CGPoint {
        let at = framing.offset(of: spot)
        return CGPoint(x: size.width / 2 + at.x, y: size.height / 2 + at.y)
    }

    /// The continent's cell under a point in a view of `size`, however the map's turned.
    private func cell(at location: CGPoint, in size: CGSize) -> GridPoint? {
        let (low, _, rows) = bounds
        let spot = framing.spot(at: CGPoint(x: location.x - size.width / 2, y: location.y - size.height / 2))
        // `Int` of a number that isn't one traps.
        guard spot.x.isFinite, spot.y.isFinite, abs(spot.x) < 1e6, abs(spot.y) < 1e6 else { return nil }
        return GridPoint(col: low.col + Int(spot.x.rounded(.down)), row: low.row + Int((CGFloat(rows) - spot.y).rounded(.down)))
    }

    private func clamped(_ value: CGFloat, in size: CGSize) -> CGFloat {
        let (_, columns, rows) = bounds
        // At the least, the whole continent in view.
        let whole = min(size.width / CGFloat(max(1, columns)), size.height / CGFloat(max(1, rows)))
        return min(maxScale, max(onlyFloor ?? min(whole, Self.minScale), value))
    }

    /// Keeps the middle of the view over the continent. A framing with a number that isn't one (a
    /// zoom, turn or middle gone infinite or NaN, from a pinch or twist of a view that has no size
    /// mid-turn) is refused and the map stays as it lay: the next tap on it made a cell of it, and
    /// `Int` of NaN traps (the user, 2026-11-11: "The map sometimes crashes when you rotate/zoom in
    /// out").
    private func clampedFocus(_ value: Framing) -> Framing {
        guard value.scale.isFinite, value.scale > 0, value.rotation.isFinite,
              value.focus.x.isFinite, value.focus.y.isFinite else { return framing }
        let (_, columns, rows) = bounds
        var kept = value
        let box = onlyBox ?? CGRect(x: 0, y: 0, width: CGFloat(columns), height: CGFloat(rows))
        kept.focus = CGPoint(x: min(box.maxX, max(box.minX, value.focus.x)), y: min(box.maxY, max(box.minY, value.focus.y)))
        return kept
    }

    /// The same turn, between half a turn back and half a turn on.
    private static func normalized(_ angle: CGFloat) -> CGFloat {
        let whole = 2 * CGFloat.pi
        var turn = angle.truncatingRemainder(dividingBy: whole)
        if turn > .pi {
            turn -= whole
        } else if turn <= -.pi {
            turn += whole
        }
        return turn
    }

    private func dragging(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                // While two fingers are down they move it; one left on carries on from there.
                guard fingers == nil else {
                    drag = nil
                    return
                }
                gliding?.cancel()
                let start = drag ?? (framing: framing, translation: value.translation)
                drag = start
                // The spot under the finger stays under it.
                var next = start.framing
                next.focus = start.framing.spot(at: CGPoint(x: start.translation.width - value.translation.width,
                                                            y: start.translation.height - value.translation.height))
                framing = clampedFocus(next)
            }
            .onEnded { _ in drag = nil }
    }

    /// Two fingers zoom it and, once they've twisted past `turnThreshold`, turn it, about the spot
    /// between them.
    private func pinchingAndTwisting(in size: CGSize) -> some Gesture {
        MagnifyGesture().simultaneously(with: RotateGesture())
            .updating($twoFingersDown) { _, down, _ in down = true }
            .onChanged { value in
                gliding?.cancel()
                let anchor = value.first.map { CGPoint(x: $0.startLocation.x - size.width / 2, y: $0.startLocation.y - size.height / 2) }
                var touch = fingers ?? TwoFingers(start: framing, anchor: anchor ?? .zero)
                if let pinch = value.first { touch.magnification = pinch.magnification }
                if let twist = value.second {
                    let turned = CGFloat(twist.rotation.radians)
                    if touch.held == nil, abs(turned) > Self.turnThreshold {
                        touch.held = turned > 0 ? Self.turnThreshold : -Self.turnThreshold
                    }
                    if let held = touch.held { touch.turn = turned - held }
                }
                fingers = touch
                framing = framed(by: touch, in: size)
            }
            .onEnded { _ in lifted() }
    }

    /// The two fingers off the map: one finger can drag it again, and its turn settles.
    private func lifted() {
        fingers = nil
        settleTurn()
    }

    /// How the map lies under two fingers: zoomed and turned about the spot that was between them,
    /// which stays there.
    private func framed(by touch: TwoFingers, in size: CGSize) -> Framing {
        let start = touch.start
        var next = start
        next.scale = clamped(start.scale * touch.magnification, in: size)
        next.rotation = start.rotation + touch.turn
        next.focus = start.spot(at: touch.anchor)
        next.focus = next.spot(at: CGPoint(x: -touch.anchor.x, y: -touch.anchor.y))
        return clampedFocus(next)
    }

    /// Once the fingers lift: the turn kept within half a turn either way, and settled on north, or
    /// on the game's view, when it's left near one.
    private func settleTurn() {
        var settled = framing
        settled.rotation = Self.normalized(framing.rotation)
        framing = settled
        guard let snap = [0, Self.seenTurn].first(where: { abs(settled.rotation - $0) < Self.northSnap }) else { return }
        asSeen = snap != 0
        guard settled.rotation != snap else { return }
        var snapped = settled
        snapped.rotation = snap
        glide(to: snapped, from: settled)
    }

    /// Whether the map lies north up now (or near enough).
    private var isNorthUp: Bool { abs(Self.normalized(framing.rotation)) < 0.01 }

    /// The compass's tap: north up, the map turns as you see the land in the game; turned any way,
    /// north back up. The short way round, about the middle of the view.
    private func turnByCompass() {
        var turned = framing
        turned.rotation = Self.normalized(framing.rotation)
        var target = turned
        target.rotation = isNorthUp ? Self.seenTurn : 0
        asSeen = target.rotation != 0
        glide(to: target, from: turned, duration: 0.4)
    }

    /// Glides the map from `origin` (where it is) to `target`, easing in and out; straight there
    /// with Reduce Motion. Stepped a frame at a time, so the picture and the marks over it move
    /// together, the marks round the middle as the map turns.
    private func glide(to target: Framing, from origin: Framing? = nil, duration: Double = 0.3) {
        gliding?.cancel()
        let start = origin ?? framing
        guard !reduceMotion, start != target else {
            framing = target
            return
        }
        gliding = Task {
            let began = Date()
            while !Task.isCancelled {
                let time = min(1, Date().timeIntervalSince(began) / duration)
                let eased = time < 0.5 ? 2 * time * time : 1 - pow(2 - 2 * time, 2) / 2
                framing = Framing.between(start, target, CGFloat(eased))
                if time >= 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    /// The compass, turned with the map; a tap turns it as you see the land, or north back up.
    private var compass: some View {
        Button {
            turnByCompass()
        } label: {
            // Smaller than the minimap's own, out of the way in the corner.
            MapCompass(size: 68, heading: .radians(Double(framing.rotation)), squash: framing.squash)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isNorthUp ? L("Turn the map as you see the land") : L("Turn the map north up"))
    }

    /// The map's buttons in a column at the bottom right, in reach of a thumb: where you are, zoom in,
    /// zoom out.
    private var controls: some View {
        // Close together (the user, 2026-11-16: "The gaps between these buttons should be way smaller"):
        // 8 points between their faces, each 2 in from its 44-point frame's edge.
        VStack(spacing: 4) {
            mapButton(IconImage(.user, size: 16), label: L("Where you are")) { centreOnHere() }
            // Where you are, the world map, then zoom (the iOS App Designer, 2026-12-10).
            if let onExpand {
                mapButton(IconImage(.map, size: 16), label: L("World map")) {
                    SoundEffects.shared.play(.tap, volume: 0.7)
                    onExpand()
                }
            }
            mapButton(Text("+").font(HUDStyle.title(18)), label: L("Zoom in")) { zoom(by: 1.6) }
            mapButton(Text("−").font(HUDStyle.title(18)), label: L("Zoom out")) { zoom(by: 1 / 1.6) }
        }
    }

    /// Zooms about the middle of the view.
    private func zoom(by factor: CGFloat) {
        guard framing.scale > 0 else { return }
        var next = framing
        next.scale = clamped(framing.scale * factor, in: viewSize)
        glide(to: next)
    }

    /// Where you are in the middle of the view, the map turned as it is.
    private func centreOnHere() {
        guard framing.scale > 0, let here = hereCell else { return }
        var next = framing
        next.focus = spot(of: here)
        glide(to: clampedFocus(next))
    }

    private func mapButton(_ face: some View, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            face
                .foregroundStyle(PaperInk.fixed(HUDStyle.cream))
                // 40 points across, 44 to tap (Apple's least: they were 30).
                .frame(width: 40, height: 40)
                // Style A's glossy round, as the HUD's (the user, 2026-12-03).
                .background(GameRoundTile(tint: RoundTile.commandTint, size: 44) { EmptyView() })
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(RoundTilePressStyle())
        .accessibilityLabel(label)
    }

    /// What the map's badges show, a dropdown at the bottom left: the one shown on its face, the rest
    /// in a panel opening up and to the right of it, a tick by the one shown. A tap anywhere else closes it. Kept for the next time the map opens.
    private var filterMenu: some View {
        Button {
            SoundEffects.shared.play(.tap, volume: 0.7)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { filtering.toggle() }
        } label: {
            WoodCapsuleContent {
                HStack(spacing: 6) {
                    Text(filter == .all ? L("Show all") : filter.title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    IconImage(.chevronUp, size: 14)
                        .rotationEffect(.degrees(filtering ? 180 : 0))
                }
                .font(HUDStyle.font(12))
                .foregroundStyle(PaperInk.fixed(HUDStyle.cream))
                .frame(minHeight: 40)
            }
            // Style A in the HUD's brown, as the round buttons beside it (Jurgen, 2026-12-10: the yellow
            // pill with its white keyline was the old look).
            .background(BrownCapsule(pressed: filtering))
            // 44 to tap, its face 2 in all round as the round buttons' is, so the row's edges line up.
            .padding(2)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Show on the map"))
        .accessibilityValue(filter.title)
        // Anywhere else closes it: a tap catcher round the button, under the panel.
        .background {
            if filtering {
                Color.clear
                    .frame(width: 4000, height: 4000)
                    .contentShape(Rectangle())
                    .onTapGesture { closeFilter() }
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if filtering {
                filterPanel
                    .offset(y: -50)
                    .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
            }
        }
    }

    private func closeFilter() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { filtering = false }
    }

    private var filterPanel: some View {
        FitOrScroll { filterRows }
            .frame(width: max(1, min(196, viewSize.width - 28)))
            .frame(maxHeight: max(1, viewSize.height - 72))
            .fixedSize()
            // The card's own shade only, as the Sort panel's (`SortMenu`): no shadow on the rows.
            .background(HUDStyle.panelSurface(RoundedRectangle(cornerRadius: 14)))
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { closeFilter() }
    }

    private var filterRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(MapFilter.allCases, id: \.self) { kind in
                let selected = kind == filter
                Button {
                    SoundEffects.shared.play(.tap, volume: 0.7)
                    withAnimation(.easeOut(duration: 0.2)) { filter = kind }
                    closeFilter()
                } label: {
                    // Led by the badge it shows on the map, so it's known at a glance (the user,
                    // 2026-11-16); in the Sort menu's look (`DropdownRow`).
                    DropdownRow(title: kind.title, selected: selected) {
                        Group {
                            if let badge = kind.badge {
                                MinimapIcon(kind: badge, compact: true, pointed: false)
                            } else {
                                MapPOIArt("all")
                            }
                        }
                        .frame(width: 22, height: 22)
                    }
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        // As far in all round, so the plate under the one in use is as far from the foot as from the
        // sides (the user, 2026-11-16).
        .padding(6)
    }

    private func tap(at location: CGPoint, in size: CGSize) {
        guard framing.scale > 0 else { return }
        // A group of badges zooms in on it, its badges parting as they come apart.
        // As far in as parts its badges in one go, a little past where they'd group (the user,
        // 2026-11-16: "you should be able to tap on it, and then it expands into the icons"); all the
        // way in, those still together fan out (`badges`).
        if let group = marks.first(where: { $0.count > 1 && point(of: $0.spot, in: size).distance(to: location) < Self.badgeSize }) {
            var nearest = CGFloat.infinity
            for (i, a) in group.members.enumerated() {
                for b in group.members.dropFirst(i + 1) { nearest = min(nearest, a.distance(to: b)) }
            }
            let parting = nearest > 0.0001 && nearest.isFinite ? Self.groupReach * 1.2 / nearest : maxScale
            var next = framing
            next.scale = clamped(max(framing.scale * 1.5, min(maxScale, parting)), in: viewSize)
            next.focus = group.spot
            glide(to: clampedFocus(next))
            return
        }
        // A cave's mark first, small as it is; else the land under the tap.
        // Its pin's head stands over the mouth (`view(of:)`): a tap on the head or the mouth.
        let head = MapPin.height(compact: false, pointed: true) - MapPin.size(compact: false) / 2
        if let cave = marks.first(where: { mark in
            guard mark.kind == .cave else { return false }
            let at = point(of: mark.spot, in: size)
            return at.distance(to: location) < 18 || CGPoint(x: at.x, y: at.y - head).distance(to: location) < 22
        }) {
            selected = cave.place
            return
        }
        selected = cell(at: location, in: size).flatMap { Continent.owner(atWorld: $0) }?.id
    }

    // MARK: Marks

    /// What's marked over the map: each land's name, the caves where they open, a quest's shut
    /// gate, who's where in the lands you've been to (`badge`), and you.
    private struct Mark: Identifiable {
        enum Kind { case land, cave, lock, here, badge }
        var id: String
        let kind: Kind
        /// The place it's about (a land or a cave).
        let place: String
        let cell: GridPoint
        /// A badge's icon, as on the minimap.
        var badge: GameSession.MinimapMark.Kind? = nil
        /// Whose badge it is (their NPC art), for their portrait on its pin (`MapPin`).
        var art: String? = nil
        /// How many badges it stands for: more than one is a group, shown as its number.
        var count = 1
        /// Its cell's middle on the picture (`spot(of:)`), filled in by `spotted`.
        var spot: CGPoint = .zero
        /// A group's badges' spots, for how far in to zoom to part them (`tap`).
        var members: [CGPoint] = []
    }

    /// The marks with their spots on the picture, the continent's bounds worked out once for them all.
    private func spotted(_ marks: [Mark]) -> [Mark] {
        let (low, _, rows) = bounds
        return marks.map { mark in
            var placed = mark
            placed.spot = Self.spot(of: mark.cell, low: low, rows: rows)
            return placed
        }
    }

    /// A badge across, in points, and how near (on screen) two must be to group: bigger than the
    /// minimap's (playtesting 2026-10-26: "The badges on the map should be bigger").
    private static let badgeSize: CGFloat = 22
    private static let groupReach: CGFloat = 26

    /// The badges of the lands you've been to (playtesting 2026-10-21: "On the world map, there
    /// should be the badges of what is where"), at their people's spots (`WorldOverview.spots`).
    /// Badges that would overlap at this zoom group into one showing how many (playtesting
    /// 2026-10-26: "If you're zoomed out, they should group together in a badge that shows a
    /// number"); a group of one shows its badge, the one that matters most leading the group (a
    /// quest to hand in or news first, then the town's services). Tapping a group zooms in.
    private var badges: [Mark] {
        guard framing.scale > 0 else { return [] }
        let filter = self.filter
        let order: [GameSession.MinimapMark.Kind] = [.lost, .questReady, .questNew, .healer, .bank, .shop, .smith, .weaver,
                                                     .barber, .guild, .waystone, .quest, .chest]
        var found: [Mark] = []
        for land in lands where session.hasVisited(land.def.id) && (only == nil || only == land.def.id) {
            guard let spots = overview.spots[land.def.id] else { continue }
            for npc in land.def.npcs ?? [] {
                guard let kind = session.minimapKind(for: npc), order.contains(kind), filter.shows(kind),
                      let spot = spots[npc.id] else { continue }
                found.append(Mark(id: "badge \(land.def.id) \(npc.id)", kind: .badge, place: land.def.id,
                                  cell: GridPoint(col: land.origin.col + spot.col, row: land.origin.row + spot.row), badge: kind, art: npc.art))
            }
        }
        // What you lost when you fell, where it lies (`LostPile`), in whichever land.
        for pile in session.lostPiles where filter.shows(.lost) {
            guard only == nil || only == pile.mapID,
                  let land = lands.first(where: { $0.def.id == pile.mapID }), let position = pile.position, position.count == 2 else { continue }
            let grid = WorldMap.unproject(CGPoint(x: position[0], y: position[1]))
            // `Int` of a number that isn't one traps.
            guard grid.x.isFinite, grid.y.isFinite else { continue }
            found.append(Mark(id: "lost \(pile.id)", kind: .badge, place: pile.mapID,
                              cell: GridPoint(col: land.origin.col + Int((grid.x / WorldMap.tileSize).rounded(.down)),
                                              row: land.origin.row + Int((grid.y / WorldMap.tileSize).rounded(.down))),
                              badge: .lost))
        }
        found.sort { (order.firstIndex(of: $0.badge ?? .chest) ?? 0) < (order.firstIndex(of: $1.badge ?? .chest) ?? 0) }
        // Grouped by how far apart they are on screen (as on the picture, however the map's turned):
        // each joins the first group whose leader is within reach, else leads a group of its own.
        var groups: [[Mark]] = []
        for mark in spotted(found) {
            if let index = groups.firstIndex(where: { $0[0].spot.distance(to: mark.spot) * framing.scale < Self.groupReach }) {
                groups[index].append(mark)
            } else {
                groups.append([mark])
            }
        }
        // All the way in, no numbers (the user, 2026-11-16: "when you zoom all the way in, there are
        // no numbers showing when two things are close together"): a group's badges fan out round
        // where they are, just far enough apart on screen not to overlap.
        let allIn = framing.scale >= maxScale * 0.98
        if allIn {
            return groups.flatMap { group -> [Mark] in
                guard group.count > 1 else { return group }
                let sum = group.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.spot.x, y: $0.y + $1.spot.y) }
                let middle = CGPoint(x: sum.x / CGFloat(group.count), y: sum.y / CGFloat(group.count))
                // The view may squash the map up and down (`Framing.squash`): far enough apart that way too.
                let apart = Self.groupReach / framing.scale / max(0.3, min(1, framing.squash))
                let radius = apart / (2 * sin(.pi / CGFloat(group.count)))
                return group.enumerated().map { index, mark in
                    var fanned = mark
                    let angle = -CGFloat.pi / 2 + 2 * .pi * CGFloat(index) / CGFloat(group.count)
                    fanned.spot = CGPoint(x: middle.x + radius * cos(angle), y: middle.y + radius * sin(angle))
                    return fanned
                }
            }
        }
        return groups.map { group -> Mark in
            guard group.count > 1 else { return group[0] }
            var leader = group[0]
            leader.id = "group " + leader.id
            leader.count = group.count
            // Where its badges are, on average.
            let sum = group.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.spot.x, y: $0.y + $1.spot.y) }
            leader.spot = CGPoint(x: sum.x / CGFloat(group.count), y: sum.y / CGFloat(group.count))
            leader.members = group.map(\.spot)
            return leader
        }
    }

    private var marks: [Mark] {
        // The badges first, under the names, caves and you.
        var marks: [Mark] = pins ? badges : []
        let content = Content.shared
        for land in lands {
            let def = land.def
            if let only, only != def.id { continue }
            let middle = content.regions[def.id]?.middle ?? GridPoint(col: def.width / 2, row: def.height / 2)
            // One land only: its name is the window's title.
            if only == nil {
                marks.append(Mark(id: "land " + def.id, kind: .land, place: def.id,
                                  cell: GridPoint(col: land.origin.col + middle.col, row: land.origin.row + middle.row)))
            }
            guard pins else { continue }
            for exit in def.exits {
                let crossing = Self.crossing(of: exit, in: land)
                if content.world[exit.to] == nil, content.map(exit.to) != nil {
                    marks.append(Mark(id: "cave \(def.id) \(exit.to)", kind: .cave, place: exit.to, cell: crossing))
                } else if !session.canTravel(exit), session.hasVisited(def.id) || session.hasVisited(exit.to) {
                    marks.append(Mark(id: "lock \(def.id) \(exit.to)", kind: .lock, place: exit.to, cell: crossing))
                }
            }
        }
        if let here = hereCell, only == nil || Continent.owner(atWorld: here)?.id == only {
            marks.append(Mark(id: "here", kind: .here, place: session.data.mapID, cell: here))
        }
        // Each mark once (two roads from a land into the same cave would make two of one id, and
        // SwiftUI's ForEach can fall over on a repeated id as the marks change with the zoom).
        var seen = Set<String>()
        return spotted(marks.filter { seen.insert($0.id).inserted })
    }

    /// Where a road leaves a land through `exit`, on the continent: where it crosses the land's border
    /// (`Region.Road`), else (a land with no shape) where it leaves its edge.
    private static func crossing(of exit: MapDef.Exit, in land: Land) -> GridPoint {
        let def = land.def
        if let road = Content.shared.regions[def.id]?.roads[exit.to] {
            return GridPoint(col: land.origin.col + road.at.col, row: land.origin.row + road.at.row)
        }
        let length = exit.edge == .east || exit.edge == .west ? def.height : def.width
        let along = length / 2 + (exit.at ?? 0)
        let local: GridPoint = switch exit.edge {
        case .east: GridPoint(col: def.width - 1, row: along)
        case .west: GridPoint(col: 0, row: along)
        case .north: GridPoint(col: along, row: def.height - 1)
        case .south: GridPoint(col: along, row: 0)
        }
        return GridPoint(col: land.origin.col + local.col, row: land.origin.row + local.row)
    }

    /// Where you are on the continent: in a land, where you stand; in a cave, where it opens.
    private var hereCell: GridPoint? {
        let id = session.data.mapID
        if let origin = Content.shared.world[id] {
            guard let position = session.playerPosition else { return nil }
            let grid = WorldMap.unproject(position)
            return GridPoint(col: origin.col + Int((grid.x / WorldMap.tileSize).rounded(.down)),
                             row: origin.row + Int((grid.y / WorldMap.tileSize).rounded(.down)))
        }
        return mouth(of: id)
    }

    /// Where a land lies on the continent (its middle), or where a cave opens there.
    private func focusCell(of place: String) -> GridPoint? {
        if let land = lands.first(where: { $0.def.id == place }) {
            let middle = Content.shared.regions[place]?.middle ?? GridPoint(col: land.def.width / 2, row: land.def.height / 2)
            return GridPoint(col: land.origin.col + middle.col, row: land.origin.row + middle.row)
        }
        return mouth(of: place)
    }

    /// Where a cave opens onto the continent: on a deeper level, where the cave over it does, up its
    /// stairs (`NPCRole.stairs`).
    private func mouth(of id: String) -> GridPoint? {
        var cave = id
        for _ in 0..<8 {
            guard let up = Content.shared.map(cave)?.npcs?.first(where: { $0.role == .stairs && !Content.shared.leadsDown($0) })?.to
            else { break }
            cave = up
        }
        for land in lands {
            if let exit = land.def.exits.first(where: { $0.to == cave }) { return Self.crossing(of: exit, in: land) }
        }
        return nil
    }

    @ViewBuilder
    private func view(of mark: Mark, named: Bool) -> some View {
        switch mark.kind {
        case .here:
            // Where you are, as map apps mark it (the user, 2026-11-11: "Have a pulsing yellow circle
            // around your current location, just like any other map app"): a gold dot in a white rim on
            // a soft halo, a ring pulsing out from it and fading, over and over.
            HereMarker()
        case .badge:
            if mark.count > 1 {
                // The count stays live and fits within the drawn rim as groups merge or split.
                // Round, in the pins' carved brown ring on their cream backing (the iOS App Designer,
                // 2026-12-08: the square cluster read as a placeholder beside the round pins).
                Text(verbatim: "\(mark.count)")
                    .font(HUDStyle.title(13))
                    .monospacedDigit()
                    .foregroundStyle(Color(red: 0x42 / 255, green: 0x28 / 255, blue: 0x1A / 255))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .frame(width: 18)
                    .frame(width: Self.badgeSize + 4, height: Self.badgeSize + 4)
                    .background {
                        Circle()
                            .fill(Color(red: 0xF6 / 255, green: 0xE6 / 255, blue: 0xBE / 255))
                            .overlay(Circle().strokeBorder(Color(red: 0x6E / 255, green: 0x46 / 255, blue: 0x28 / 255), lineWidth: 3))
                            .overlay(Circle().strokeBorder(Color(red: 0x42 / 255, green: 0x28 / 255, blue: 0x1A / 255), lineWidth: 1))
                            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
                    }
                    .scaleEffect(max(pinScale, 0.8))
                    .allowsHitTesting(false)
                    .accessibilityLabel(L("{count} places", ["count": mark.count]))
            } else if let kind = mark.badge {
                MinimapIcon(kind: kind, compact: false, art: mark.art)
                    .frame(width: Self.badgeSize, height: Self.badgeSize)
                    // Its point is the frame's middle (`MinimapIcon` lifts the pin by half its height).
                    .scaleEffect(pinScale)
                    .allowsHitTesting(false)
            }
        case .lock:
            MapPOIArt("lock")
                .frame(width: Self.badgeSize, height: Self.badgeSize)
                .allowsHitTesting(false)
        case .cave:
            // A pin like every other place's, its point on the cave's mouth (IMG_8205, 2026-12-04: "caves get
            // pins on the map like other places"; a small dark mouth alone was lost on the snow), its name under it.
            let known = session.hasVisited(mark.place)
            let height = MapPin.height(compact: false, pointed: true)
            ZStack {
                MapPin(kind: .stairsDown, icon: selected == mark.place ? "cave_selected" : "cave", compact: false, pointed: true, face: nil)
                    .scaleEffect(pinScale, anchor: .bottom)
                    .opacity(pinScale < 1 ? 0.88 : 1)
                    .offset(y: -height / 2)
                if framing.scale >= 1.2 || selected == mark.place {
                    label(known ? Content.shared.map(mark.place)?.name ?? "" : "???", size: 11, color: .white.opacity(known ? 1 : 0.6))
                        .fixedSize()
                        .offset(y: 10)
                }
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(known ? Content.shared.map(mark.place)?.name ?? "" : L("Undiscovered place"))
        case .land:
            if let def = Content.shared.map(mark.place) {
                let state = status(of: def)
                let known = state == .here || state == .visited
                // Out where the whole continent shows, only where you are and what you tapped.
                if named {
                    HStack(spacing: 3) {
                        if known, def.fence == true { IconImage(.star, size: 12).foregroundStyle(HUDStyle.textGold) }
                        // White and bigger, so they read over any land (playtesting 2026-10-26: gold
                        // names over the meadows couldn't be read, and they were too small).
                        label(known ? def.name : "???", size: 14, color: .white.opacity(known ? 1 : 0.7))
                    }
                    .allowsHitTesting(false)
                    .accessibilityLabel(known ? def.name : L("Undiscovered place"))
                }
            }
        }
    }

    /// How big the pins stand: 60% where the whole continent shows, growing to their own size by 1.2 points
    /// a cell (the iOS App Designer, 2026-12-08: at fit-all five 38-point cave pins hid the picture's landmarks).
    private var pinScale: CGFloat {
        min(1, max(0.6, 0.6 + 0.4 * (framing.scale - 0.6) / 0.6))
    }

    /// Which lands' names show, and how far up or down each moves on screen, by its mark's id. A name is
    /// kept clear of a badge, a group's number, a lock, a cave, the ring where you are (the user's UI
    /// review, 2026-11-19), the pills, compass and controls over the map, the view's edges and the names
    /// already placed (the iOS App Designer, 2026-12-08: at fit-all they all ran into each other): the
    /// first of a few places, nearest first, above or below its middle, that's clear; where none is, it's
    /// left out till you zoom in. Placed in turn: towns you've been to, your land, what you tapped, then
    /// the rest nearest the middle first. Out where the whole continent shows (under 0.45 points a cell),
    /// only your land and what you tapped. Each name's width is guessed from its letters.
    private func nameLayout(_ marks: [Mark], in size: CGSize) -> (nudges: [String: CGFloat], shown: Set<String>) {
        var obstacles: [CGRect] = [
            // The coordinates' pill at the top left, the compass at the top right, the filter and the
            // buttons along the foot (`body`'s overlays), with a few points to spare.
            CGRect(x: 0, y: 0, width: 170, height: 62),
            CGRect(x: size.width - 96, y: 0, width: 96, height: 96),
            CGRect(x: 0, y: size.height - 70, width: 180, height: 70),
            CGRect(x: size.width - 180, y: size.height - 70, width: 180, height: 70),
        ]
        let pin = MapPin.size(compact: false) * pinScale, height = MapPin.height(compact: false, pointed: true) * pinScale
        for mark in marks where mark.kind != .land {
            let at = point(of: mark.spot, in: size)
            // Off screen, it can't be in a name's way.
            guard at.x > -60, at.y > -60, at.x < size.width + 60, at.y < size.height + 60 else { continue }
            switch mark.kind {
            case .here:
                obstacles.append(CGRect(x: at.x - 15, y: at.y - 15, width: 30, height: 30))
            case .badge where mark.count == 1:
                // A pin whose point is on the spot (`MinimapIcon`).
                obstacles.append(CGRect(x: at.x - pin / 2, y: at.y - height, width: pin, height: height))
            case .badge, .lock:
                let reach = (Self.badgeSize + (mark.count > 1 ? 4 : 0)) / 2 + 1
                obstacles.append(CGRect(x: at.x - reach, y: at.y - reach, width: reach * 2, height: reach * 2))
            case .cave:
                // Its pin over the mouth, and its name under it when that shows (`view(of:)`).
                let named = framing.scale >= 1.2 || selected == mark.place
                let width: CGFloat = named ? max(pin, Self.guessedWidth(of: Content.shared.map(mark.place)?.name ?? "???", size: 11)) : pin
                obstacles.append(CGRect(x: at.x - width / 2, y: at.y - height, width: width, height: height + (named ? 18 : 0)))
            case .land:
                break
            }
        }
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let lands: [(mark: Mark, def: MapDef, at: CGPoint, rank: Int)] = marks.compactMap { mark in
            guard mark.kind == .land, let def = Content.shared.map(mark.place) else { return nil }
            let state = status(of: def)
            let known = state == .here || state == .visited
            let rank = known && def.fence == true ? 0 : state == .here ? 1 : selected == def.id ? 2 : 3
            guard framing.scale >= 0.45 || rank == 1 || rank == 2 else { return nil }
            return (mark, def, point(of: mark.spot, in: size), rank)
        }
        .sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.at.distance(to: middle) < $1.at.distance(to: middle) }
        let tries: [CGFloat] = [0, -20, 20, -36, 36, -52, 52]
        // On the picture, not out past it, and in the view.
        let (_, columns, rows) = bounds
        let corners = [CGPoint.zero, CGPoint(x: CGFloat(columns), y: 0), CGPoint(x: 0, y: CGFloat(rows)),
                       CGPoint(x: CGFloat(columns), y: CGFloat(rows))].map { point(of: $0, in: size) }
        let pictured = CGRect(x: corners.map(\.x).min() ?? 0, y: corners.map(\.y).min() ?? 0,
                              width: (corners.map(\.x).max() ?? 0) - (corners.map(\.x).min() ?? 0),
                              height: (corners.map(\.y).max() ?? 0) - (corners.map(\.y).min() ?? 0))
        let inside = CGRect(origin: .zero, size: size).intersection(pictured).insetBy(dx: 4, dy: 4)
        var nudges: [String: CGFloat] = [:], shown = Set<String>()
        for (mark, def, at, rank) in lands {
            let state = status(of: def)
            let known = state == .here || state == .visited
            let width = Self.guessedWidth(of: known ? def.name : "???", size: 14) + (known && def.fence == true ? 15 : 0) + 4
            func box(_ lift: CGFloat) -> CGRect { CGRect(x: at.x - width / 2, y: at.y + lift - 10, width: width, height: 20) }
            func clear(_ lift: CGFloat) -> Bool {
                let placed = box(lift)
                return inside.contains(placed) && !obstacles.contains { $0.intersects(placed) }
            }
            if let lift = tries.first(where: clear) {
                if lift != 0 { nudges[mark.id] = lift }
                obstacles.append(box(lift))
                shown.insert(mark.id)
            } else if rank == 2 {
                // What you tapped shows however crowded it is.
                shown.insert(mark.id)
            }
        }
        return (nudges, shown)
    }

    /// About how wide a line of the map's lettering is, in points: Latin letters a little over half
    /// their size across, wider scripts (Chinese, Japanese, Korean) their whole size.
    private static func guessedWidth(of text: String, size: CGFloat) -> CGFloat {
        text.unicodeScalars.reduce(CGFloat(0)) { width, scalar in
            width + (scalar.value < 0x2E80 ? size * 0.62 : size * 1.05)
        }
    }

    private func label(_ text: String, size: CGFloat, color: Color) -> some View {
        Text(text)
            .font(HUDStyle.title(size))
            .foregroundStyle(PaperInk.matching(color))
            .lineLimit(1)
            .fixedSize()
            .shadow(color: HUDStyle.ink, radius: 0, x: 1, y: 1)
            .shadow(color: HUDStyle.ink.opacity(0.6), radius: 1.5)
    }

    // MARK: The picture

    /// The continent in one picture, `MapArt.scale` pixels a cell, north up: the sea, and each land's own map (a
    /// rough patch of its ground's colour until that's drawn), faded where you haven't been, fogged
    /// where a dark land's still unseen.
    private func compose() -> CGImage? {
        if let built = seaBuilt { return built.overview }
        if let curated = Self.curated { return curated }
        let (low, columns, rows) = bounds
        // `MapArt.scale` pixels a cell, as the lands' pictures are drawn (`MapArt`).
        let scale = MapArt.scale, k = CGFloat(MapArt.scale)
        guard columns > 0, rows > 0,
              let context = CGContext(data: nil, width: columns * scale, height: rows * scale, bitsPerComponent: 8, bytesPerRow: columns * scale * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .none
        let sea = Self.seaColor
        context.setFillColor(red: CGFloat(sea.r) / 255, green: CGFloat(sea.g) / 255, blue: CGFloat(sea.b) / 255, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(columns) * k, height: CGFloat(rows) * k))
        for land in lands {
            let def = land.def
            let rect = CGRect(x: CGFloat(land.origin.col - low.col) * k, y: CGFloat(land.origin.row - low.row) * k,
                              width: CGFloat(def.width) * k, height: CGFloat(def.height) * k)
            guard var image = overview.images[def.id] else {
                // Its shape in a colour from its ground, till it's drawn.
                let tint = Self.tint(of: def)
                if let shape = WorldScene.silhouette(of: def, color: PixelColor(r: UInt8(tint.r * 255), g: UInt8(tint.g * 255), b: UInt8(tint.b * 255))) {
                    context.setAlpha(0.55)
                    context.draw(shape, in: rect)
                    context.setAlpha(1)
                }
                continue
            }
            if def.ambience?.darkness != nil,
               let fogged = WorldScene.fog(UIImage(cgImage: image), seen: session.explored(def.id), columns: def.width, rows: def.height).cgImage {
                image = fogged
            }
            if !session.hasVisited(def.id), def.id != session.data.mapID, let faded = Self.faded(image) { image = faded }
            context.draw(image, in: rect)
        }
        return context.makeImage()
    }

    /// A land's picture faded toward grey, its sea left as it is: a place you haven't been to yet.
    private static func faded(_ image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let sea = seaColor
        for index in stride(from: 0, to: width * height * 4, by: 4) {
            // Not the sea, nor where it's clear (a land next door's, in this one's box).
            if pixels[index + 3] == 0 || (pixels[index] == sea.r && pixels[index + 1] == sea.g && pixels[index + 2] == sea.b) { continue }
            for channel in 0..<3 {
                pixels[index + channel] = UInt8((Double(pixels[index + channel]) * 0.45 + 150 * 0.55).rounded())
            }
        }
        return context.makeImage()
    }

    /// A colour for a land not drawn yet, from its ground.
    static func tint(of map: MapDef) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        let ground = map.theme.ground
        if map.fence == true { return (0.98, 0.78, 0.45) }
        if ground.contains("snow") { return (0.9, 0.95, 1) }
        if ground.contains("desert") || ground.contains("sand") { return (0.95, 0.83, 0.5) }
        if ground.contains("cave") || ground.contains("scree") { return (0.62, 0.64, 0.72) }
        if ground.contains("dark") { return (0.55, 0.45, 0.75) }
        if ground.contains("swamp") { return (0.55, 0.62, 0.35) }
        if ground.contains("forest") { return (0.36, 0.68, 0.36) }
        return (0.52, 0.82, 0.42)
    }

    // MARK: State

    func status(of map: MapDef) -> Status {
        if map.id == session.data.mapID { return .here }
        if session.hasVisited(map.id) { return .visited }
        // Roads into it from places you've been.
        let roads = Content.shared.maps.filter { session.hasVisited($0.id) }.flatMap { from in from.exits.filter { $0.to == map.id } }
        if roads.isEmpty || roads.contains(where: { session.canTravel($0) }) { return .undiscovered }
        return .locked(quest: roads.lazy.compactMap(\.requires).first.flatMap { session.content.quest($0)?.title })
    }
}

/// A carved compass with a red north point. Its angle follows the map's turn and squash.
struct MapCompass: View {
    var size: CGFloat = 72
    var heading: Angle = .zero
    var squash: CGFloat = 1
    var isometric = false

    var body: some View {
        let turn = heading.radians
        let north = isometric ? atan2(-1.0, 0.5) + turn : atan2(sin(turn), cos(turn) * Double(squash))
        let canvas = size * 1280 / 1080
        ZStack {
            Image(decorative: "WoodCompass").resizable().frame(width: canvas, height: canvas)
            Image(decorative: "WoodNeedle").resizable().frame(width: canvas, height: canvas)
                .rotationEffect(.radians(north))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 1)
    }
}

/// Which of the world map's badges show (`WorldAtlas.filter`): all of them, or one kind, so what
/// you're looking for stands out and doesn't hide in a group's number. Names, caves, locked roads
/// and where you are always show.
nonisolated enum MapFilter: String, CaseIterable {
    case all, quests, town, waystones, treasure

    var title: String {
        switch self {
        case .all: L("All")
        case .quests: L("Quests")
        case .town: L("Town")
        case .waystones: L("Waystones")
        case .treasure: L("Treasure")
        }
    }

    /// The badge it shows on the map, to lead its row in the filter (`WorldAtlas.filterPanel`); none
    /// for all of them.
    @MainActor var badge: GameSession.MinimapMark.Kind? {
        switch self {
        case .all: nil
        // The star, quests' own mark (the user, 2026-11-17), not the "!" of one new to you.
        case .quests: .quest
        case .town: .shop
        case .waystones: .waystone
        case .treasure: .chest
        }
    }

    @MainActor func shows(_ kind: GameSession.MinimapMark.Kind) -> Bool {
        switch self {
        case .all: true
        case .quests: [.quest, .questNew, .questReady].contains(kind)
        case .town: [.healer, .bank, .shop, .smith, .weaver, .barber, .guild].contains(kind)
        case .waystones: kind == .waystone
        case .treasure: kind == .chest || kind == .lost
        }
    }
}

/// Where you are on a map, as map apps mark it (the user, 2026-11-11: "Have a pulsing yellow circle
/// around your current location, just like any other map app"): a gold dot in a white rim on a soft
/// halo, a ring pulsing out from it and fading, over and over (not under Reduce Motion). The world
/// map's and a cave's alike (the user, 2026-11-16).
struct HereMarker: View {
    @State private var ping = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .stroke(HUDStyle.gold, lineWidth: 3)
                .frame(width: 18, height: 18)
                .scaleEffect(ping ? 3.2 : 1)
                .opacity(ping ? 0 : 0.9)
            Circle().fill(HUDStyle.gold.opacity(0.3)).frame(width: 30, height: 30)
            Circle()
                .fill(HUDStyle.gold)
                .frame(width: 14, height: 14)
                .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                .shadow(color: .black.opacity(0.4), radius: 2, x: 0, y: 1)
        }
        .allowsHitTesting(false)
        .accessibilityLabel(L("Where you are"))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { ping = true }
        }
    }
}

/// Style A's capsule in the cartoon HUD's brown (`ring_warm`'s own shades): a dark edge, a thin honey line
/// inside it as the round buttons' band, a shine across its top and a soft warm glow round it. For a
/// light label: the map's filter.
struct BrownCapsule: View {
    var pressed = false

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height, width = proxy.size.width
            Capsule()
                .fill(LinearGradient(colors: [Color(red: 0.45, green: 0.27, blue: 0.13),
                                              Color(red: 0.34, green: 0.19, blue: 0.09)],
                                     startPoint: .top, endPoint: .bottom))
                // The round buttons' ring (`ring_warm`): a dark edge, a gold band lit along its top, a dark line inside.
                .overlay(Capsule().strokeBorder(Color(red: 0.29, green: 0.16, blue: 0.02), lineWidth: 1.5))
                .overlay(Capsule().inset(by: 1.5).strokeBorder(
                    LinearGradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.6), Color(red: 0.8, green: 0.58, blue: 0.3),
                                            Color(red: 0.62, green: 0.4, blue: 0.18)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 3.5))
                .overlay(Capsule().inset(by: 5).strokeBorder(Color(red: 0.25, green: 0.13, blue: 0.03).opacity(0.8), lineWidth: 1))
                .overlay(alignment: .top) {
                    Capsule().fill(.white.opacity(0.16))
                        .frame(width: max(0, width - height * 0.9), height: height * 0.2)
                        .padding(.top, height * 0.12)
                }
                .brightness(pressed ? RoundTile.pressedDarken : 0)
                .shadow(color: Color(red: 0.96, green: 0.8, blue: 0.5).opacity(0.35), radius: 4)
                .shadow(color: .black.opacity(0.35), radius: 2, x: 0, y: 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
