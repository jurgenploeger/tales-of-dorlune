import SwiftUI

/// Tapping the minimap: the world map, with where you are. In a cave, the cave's own map instead,
/// as far as you've explored it, and its other levels a tap away.
struct MapOverlay: View {
    let session: GameSession
    /// The cave you're in, if you're in one (`GameCoordinator.caveMap`).
    var cave: CaveMap.Picture? = nil
    /// The cave's levels it can show, the top first (`GameCoordinator.caveLevels`): with more than
    /// one, a chip for each over the map.
    var levels: [MapDef] = []
    /// Another level's map (`GameCoordinator.caveMap(of:)`).
    var loadLevel: @MainActor (MapDef) async -> CaveMap.Picture? = { _ in nil }
    /// How many rows the land you're in has, to number your cell from its north edge
    /// (`GameCoordinator.mapRows`).
    var rows = 0
    let onClose: () -> Void
    /// The level shown when it isn't the one you're on, and its map once it's drawn.
    @State private var level: MapDef?
    @State private var levelPicture: CaveMap.Picture?
    /// The land (or cave) to open the world map on in place of where you are (a quest's Show on map,
    /// `GameSession.mapFocus`): the world map then shows even in a cave.
    @State private var focus: String?

    init(session: GameSession, cave: CaveMap.Picture? = nil, levels: [MapDef] = [],
         loadLevel: @escaping @MainActor (MapDef) async -> CaveMap.Picture? = { _ in nil },
         rows: Int = 0, onClose: @escaping () -> Void) {
        self.session = session
        self.cave = cave
        self.levels = levels
        self.loadLevel = loadLevel
        self.rows = rows
        self.onClose = onClose
        _focus = State(initialValue: session.mapFocus)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            // The game's window, like every other: its title on the title bar along the top (the user,
            // 2026-11-11: "Also update the map with the new modal header"). A cave's: the time and
            // where you are under it, its map below. The world's: the atlas under the bar out to the
            // frame, the time and where you are over its top (playtesting 2026-10-26).
            VStack(spacing: 0) {
                if let cave, focus == nil {
                    // The pills over the map's top left, the compass at its top right, as on the world
                    // map, and the levels' chips along its foot where the world map's controls are; no
                    // way to the world map (the user, 2026-11-16: "The two pills should be in exactly
                    // the same location as the main map. Remove the button at the bottom").
                    WindowTitle(level?.name ?? session.mapName, onClose: onClose)
                    CaveMap(picture: level != nil ? levelPicture : Optional(cave), cell: level != nil ? nil : session.mapCell,
                            marks: level != nil ? [] : session.minimapMarks) {
                        if level == nil { pills }
                    } foot: {
                        if levels.count > 1 { levelChips }
                    }
                } else {
                    WindowTitle(L("World map"), onClose: onClose)
                    // The time and your coordinates at the top left, no name over them: the pulsing mark
                    // on the map says where you are (the user, 2026-11-11: "Remove the top left title of
                    // where you are, that's obvious"); the map's controls along the bottom.
                    WorldAtlas(session: session, focus: focus) {
                        pills
                    }
                }
            }
            // Taken once: the next time the map opens, it opens on where you are.
            .onAppear { session.mapFocus = nil }
            // As big as a menu window, the map filling what's left under the title.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gameWindow()
            .popIn()
            .menuWindowMargins()
        }
    }

    /// Your coordinates on a dark pill (playtesting 2026-10-26: "The coordinates should also show in a
    /// dark blue pill"). The time of day was beside it till 0.9.265; it's on the HUD now, by the gold
    /// (the user, 2026-11-27: "The world map can drop its time pill").
    private var pills: some View {
        let x = session.mapCell.col, y = rows - 1 - session.mapCell.row
        // As the gold's pill (`ArtPill`): a map pin by your coordinates.
        // Close together: a thin space either side of the colon.
        return WoodPillBody(text: "\(x)\u{2009}:\u{2009}\(y)", size: 12) {
            // The carved map pin (tools/hud_game_art.py).
            Image("WoodMapPin").resizable().scaledToFit()
        }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L("Coordinates {x}, {y}", ["x": x, "y": y]))
    }

    /// One chip a level, gold for the one shown.
    private var levelChips: some View {
        SideScroll {
            HStack(spacing: 6) {
                ForEach(levels) { option in
                    FilterChip(title: option.name, on: option.id == (level?.id ?? session.data.mapID)) { show(option) }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func show(_ option: MapDef) {
        guard option.id != (level?.id ?? session.data.mapID) else { return }
        levelPicture = nil
        guard option.id != session.data.mapID else {
            level = nil
            return
        }
        level = option
        Task {
            let picture = await loadLevel(option)
            if level?.id == option.id { levelPicture = picture }
        }
    }
}

/// A cave's map (playtesting 2026-10-17: "When I'm in a cave, it should show the map of that"): its
/// minimap's picture, dark where you haven't been, turned and squashed as the minimap is, so it
/// lies the way the cave does on screen, fitted to the window. Where you are and who does what (the
/// minimap's icons); over its top left what `topLeading` shows and along its foot `foot`, placed as
/// the world map's (`WorldAtlas`).
struct CaveMap: View {
    /// The cave's minimap, one pixel a cell (`WorldScene.minimapImage`), rows north at the top.
    struct Picture {
        let image: UIImage
        let columns: Int
        let rows: Int
    }

    /// Nil while it's drawn (another level's, laid out the first time it's shown).
    let picture: Picture?
    /// Where you are: nil on another level.
    let cell: GridPoint?
    let marks: [GameSession.MinimapMark]
    private let topLeading: AnyView
    private let foot: AnyView

    init(picture: Picture?, cell: GridPoint?, marks: [GameSession.MinimapMark],
         @ViewBuilder topLeading: () -> some View, @ViewBuilder foot: () -> some View) {
        self.picture = picture
        self.cell = cell
        self.marks = marks
        self.topLeading = AnyView(topLeading())
        self.foot = AnyView(foot())
    }

    var body: some View {
        GeometryReader { space in
            if let picture {
                // Turned 45 degrees and squashed by half, the cave spans (columns + rows) / sqrt(2)
                // cells across and half that down: as big as fits.
                let half = CGFloat(0.5).squareRoot()
                let span = CGFloat(picture.columns + picture.rows) * half
                let zoom = max(1, min(space.size.width / span, space.size.height / (span * 0.5)))
                ZStack {
                    Image(uiImage: picture.image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: CGFloat(picture.columns) * zoom, height: CGFloat(picture.rows) * zoom)
                        .rotationEffect(.degrees(-45))
                        .scaleEffect(x: 1, y: 0.5)
                    ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                        MinimapIcon(kind: mark.kind)
                            .offset(offset(of: mark.cell, in: picture, zoom: zoom))
                    }
                    // Where you are, pulsing as on the world map (`HereMarker`).
                    if let cell {
                        HereMarker()
                            .offset(offset(of: cell, in: picture, zoom: zoom))
                    }
                }
                .frame(width: space.size.width, height: space.size.height)
            } else {
                ProgressView()
                    .tint(HUDStyle.cream)
                    .frame(width: space.size.width, height: space.size.height)
            }
        }
        .frame(minHeight: 260, maxHeight: .infinity)
        .background(Color(red: 0.03, green: 0.05, blue: 0.1))
        .clipped()
        // Where the world map has them (`WorldAtlas.body`): the pills 16 in from the top left, clear
        // of the compass, and the compass, as big, 10 down and 16 in from the right.
        .overlay(alignment: .top) {
            topLeading
                .allowsHitTesting(false)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 16)
                .padding(.trailing, 76)
                .padding(.top, 16)
        }
        // Its compass as the cave lies, turned like the game's view (`MapCompass.isometric`).
        .overlay(alignment: .topTrailing) {
            MapCompass(size: 68, isometric: true).padding(.top, 10).padding(.trailing, 16)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        .overlay(alignment: .bottom) {
            foot.padding(.bottom, 16)
        }
    }

    /// Where a cell lies from the middle of the turned map, as the minimap places its dots.
    private func offset(of other: GridPoint, in picture: Picture, zoom: CGFloat) -> CGSize {
        let x = (CGFloat(other.col) + 0.5 - CGFloat(picture.columns) / 2) * zoom
        let y = (CGFloat(picture.rows) / 2 - CGFloat(other.row) - 0.5) * zoom
        let half = CGFloat(0.5).squareRoot()
        return CGSize(width: (x + y) * half, height: (y - x) * half * 0.5)
    }
}

/// The time of day on the game's clock (`GameClock`) with a sun by day and a moon by night, on a
/// dark pill: on the HUD, right of the gold (the user, 2026-11-27; on the world map before). Only the
/// hour, in the player's own way of writing it ("8 PM", "20 Uhr"; playtesting 2026-10-26: "Don't show
/// the minutes").
struct GameTimePill: View {
    let session: GameSession
    /// The figures' point size, as the gold's pill beside it.
    var size: CGFloat = 12
    /// With night and day switched off in Settings, the sun shines on the pill around the clock.
    @AppStorage(GameSettings.dayAndNightKey) private var dayAndNight = true

    var body: some View {
        // An in-game minute passes every real second by day.
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let hours = GameClock.hours(at: context.date, since: session.data.startedAt)
            let hour = Int(hours) % 24
            let daytime = (6..<18).contains(hour) || !dayAndNight
            // A pixel-art sun by day and moon by night (tools/hud_icon_art.py), as the gold's coin.
            ArtPill(art: daytime ? "pill_sun" : "pill_moon", text: Self.text(hour: hour), size: size,
                    fallback: daytime ? .sun : .moon)
        }
    }

    private static func text(hour: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        let utc = TimeZone(identifier: "UTC") ?? .current
        calendar.timeZone = utc
        guard let date = calendar.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: hour)) else {
            return String(format: "%02d", hour)
        }
        return date.formatted(Date.FormatStyle(locale: Localizer.shared.locale, calendar: calendar, timeZone: utc)
            .hour(.defaultDigits(amPM: .abbreviated)))
    }
}

extension View {
    /// A dark navy pill, for what the map says over itself (the time, your coordinates).
    func mapPill() -> some View {
        padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(HUDStyle.ink.opacity(0.88)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }
}
