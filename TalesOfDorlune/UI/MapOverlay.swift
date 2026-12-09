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
    /// What it shows out on the continent (Jurgen's design, 2026-12-08): every land with its pins (a quest's
    /// Show on map, the carved HUD's minimap), only the land you're in with its pins (the cartoon HUD's
    /// minimap) in a square window, or the whole world with no pins (the cartoon HUD's world map button).
    enum Mode { case pinned, land, world }
    var mode: Mode = .pinned
    let onClose: () -> Void
    /// The level shown when it isn't the one you're on, and its map once it's drawn.
    @State private var level: MapDef?
    @State private var levelPicture: CaveMap.Picture?
    /// The land (or cave) to open the world map on in place of where you are (a quest's Show on map,
    /// `GameSession.mapFocus`): the world map then shows even in a cave.
    @State private var focus: String?

    init(session: GameSession, cave: CaveMap.Picture? = nil, levels: [MapDef] = [],
         loadLevel: @escaping @MainActor (MapDef) async -> CaveMap.Picture? = { _ in nil },
         rows: Int = 0, mode: Mode = .pinned, onClose: @escaping () -> Void) {
        self.mode = mode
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
                if let cave, focus == nil, mode != .world {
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
                    .padding([.horizontal, .bottom], 8)
                } else if mode == .land, Content.shared.world[session.data.mapID] != nil {
                    let land = session.data.mapID
                    WindowTitle(Content.shared.map(land)?.name ?? session.mapName, sageInlay: true, onClose: onClose)
                    WorldAtlas(session: session, only: land) {
                        pills
                    }
                    .padding([.horizontal, .bottom], 8)
                } else if mode == .world {
                    WindowTitle(L("World map"), sageInlay: true, onClose: onClose)
                    WorldAtlas(session: session, pins: false) {
                        pills
                    }
                    .padding([.horizontal, .bottom], 8)
                } else {
                    WindowTitle(L("World map"), sageInlay: true, onClose: onClose)
                    // The time and your coordinates at the top left, no name over them: the pulsing mark
                    // on the map says where you are (the user, 2026-11-11: "Remove the top left title of
                    // where you are, that's obvious"); the map's controls along the bottom.
                    WorldAtlas(session: session, focus: focus) {
                        pills
                    }
                    .padding([.horizontal, .bottom], 8)
                }
            }
            // Taken once: the next time the map opens, it opens on where you are.
            .onAppear { session.mapFocus = nil }
            // As big as a menu window, the map filling what's left under the title.
            // One land: a square window, as big as fits (Jurgen's design).
            .modifier(SquareWhen(on: mode == .land && (cave == nil || focus != nil)))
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
        return ArtPill(art: "pill_pin", text: "\(x):\(y)", size: 12, fallback: .map)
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
                let zoom = min(space.size.width * 0.9 / span, space.size.height * 0.72 / (span * 0.5))
                ZStack {
                    Image(uiImage: picture.image)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: CGFloat(picture.columns) * zoom, height: CGFloat(picture.rows) * zoom)
                        .rotationEffect(.degrees(-45))
                        .scaleEffect(x: 1, y: 0.5)
                    ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                        MinimapIcon(kind: mark.kind, art: mark.art)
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
        .frame(maxHeight: .infinity)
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
            let weather = Content.shared.map(session.data.mapID).flatMap {
                Weather.on($0, at: context.date, since: session.data.startedAt)
            }
            if let weather, let icon = FairyHUD.weatherIcon(weather, night: !daytime, large: false) {
                // The weather now, by day or night (Designer, 2026-12-08), over the chip's end as the moon is.
                WoodPillBody(text: Self.text(hour: hour), size: size) {
                    ChipPicture(image: icon, nudge: FairyHUD.inkNudge(icon, key: "weather_\(weather.rawValue)_\(daytime)"))
                }
            } else {
                // A pixel-art sun by day and moon by night (tools/hud_icon_art.py), as the gold's coin.
                ArtPill(art: daytime ? "pill_sun" : "pill_moon", text: Self.text(hour: hour), size: size,
                        fallback: daytime ? .sun : .moon)
            }
        }
    }

    static func text(hour: Int) -> String {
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

/// The weather where you are and what's coming (the user, 2026-12-08: tapping the time chip opens it):
/// the weather now, big, with its name, the land and the hour; then the next spells, each at the hour
/// it starts. Both come from `Weather`'s one seeded roll (`Weather.rolled`), so the forecast is never
/// wrong. Stand-in symbols until the weather pictures are drawn.
struct WeatherWindow: View {
    let session: GameSession
    let onClose: () -> Void
    @AppStorage(GameSettings.dayAndNightKey) private var dayAndNight = true

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                content(at: context.date)
            }
            .frame(maxWidth: 360, alignment: .leading)
            .gameWindow()
            .popIn()
            .padding(24)
        }
        .foregroundStyle(HUDStyle.text)
        .accessibilityAction(.escape, onClose)
    }

    @ViewBuilder
    private func content(at date: Date) -> some View {
        let map = Content.shared.map(session.data.mapID)
        let hours = GameClock.hours(at: date, since: session.data.startedAt)
        let hour = Int(hours) % 24
        let now = map.flatMap { Weather.on($0, at: date, since: session.data.startedAt) }
        let coming = map.map { Weather.forecast($0, at: date, since: session.data.startedAt) } ?? []
        let crossesMidnight = coming.contains { $0.hour <= hour }
        VStack(alignment: .leading, spacing: 0) {
            WindowTitle(L("Weather"), onClose: onClose)
            FitOrScroll {
                VStack(alignment: .leading, spacing: 12) {
                    if let now {
                        HStack(spacing: 14) {
                            WeatherPicture(weather: now, night: night(hour), size: 96)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(now.name)
                                    .font(HUDStyle.title(18))
                                    .foregroundStyle(HUDStyle.textGold)
                                Text(GameTimePill.text(hour: hour))
                                    .font(HUDStyle.font(14)).monospacedDigit()
                                if let map {
                                    Text(map.name)
                                        .font(HUDStyle.font(12))
                                        .foregroundStyle(HUDStyle.textDim)
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .background(GlassCard())
                        .accessibilityElement(children: .combine)
                        SectionTitle(text: L("Forecast"))
                        HStack(spacing: 6) {
                            ForEach(Array(coming.enumerated()), id: \.offset) { index, slot in
                                // Past midnight (a slot's hour not after now's: the forecast runs under a
                                // day), the first of tomorrow's slots says so (iOS App Designer, 2026-12-08);
                                // the others keep the line's room so the hours stay in a row.
                                let tomorrow = slot.hour <= hour
                                let firstTomorrow = tomorrow && (index == 0 || coming[index - 1].hour > hour)
                                VStack(spacing: 4) {
                                    if crossesMidnight {
                                        Text(firstTomorrow ? L("Tomorrow") : " ")
                                            .font(HUDStyle.font(10))
                                            .foregroundStyle(HUDStyle.textGold)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                            .accessibilityHidden(!firstTomorrow)
                                    }
                                    Text(GameTimePill.text(hour: slot.hour))
                                        .font(HUDStyle.font(11)).monospacedDigit()
                                        .foregroundStyle(HUDStyle.textDim)
                                    WeatherPicture(weather: slot.weather, night: night(slot.hour), size: 34)
                                    Text(slot.weather.name)
                                        .font(HUDStyle.font(10))
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.85)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(.horizontal, 4)
                        .background(GlassCard())
                    } else {
                        EmptyNote(L("No sky here: the weather can't reach you underground."))
                    }
                }
                .padding(HUDStyle.windowInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func night(_ hour: Int) -> Bool { dayAndNight && !(6..<18).contains(hour) }
}

/// A weather's picture: Art Designer 2's drawing (`FairyHUD.weatherIcon`, its 96-point set) where it's
/// loaded, else the HUD's own sun and moon for clear skies and stand-in symbols for the rest.
struct WeatherPicture: View {
    let weather: Weather
    let night: Bool
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let drawn = FairyHUD.weatherIcon(weather, night: night, large: true) {
                Image(uiImage: drawn).resizable().interpolation(.high).scaledToFit()
            } else if weather == .clear, let chip = FairyHUD.chipIcon(night ? "moon" : "sun") {
                Image(uiImage: chip).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName: symbol)
                    .resizable().scaledToFit()
                    .symbolRenderingMode(.multicolor)
                    .foregroundStyle(HUDStyle.cream)
                    .padding(size * 0.06)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var symbol: String {
        switch weather {
        case .clear: night ? "moon.stars.fill" : "sun.max.fill"
        case .cloudy: night ? "cloud.moon.fill" : "cloud.sun.fill"
        case .rain: "cloud.rain.fill"
        case .storm: "cloud.bolt.rain.fill"
        case .fog: "cloud.fog.fill"
        case .snow: "cloud.snow.fill"
        }
    }
}

extension View {
    /// A dark navy pill, for what the map says over itself (the time, your coordinates).
    func mapPill() -> some View {
        padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(HUDStyle.ink.opacity(0.88)))
            .offPaper()
            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }
}


/// A window square, as big as fits, or as big as a menu window.
private struct SquareWhen: ViewModifier {
    let on: Bool
    func body(content: _ViewModifier_Content<Self>) -> some View {
        if on {
            content.aspectRatio(1, contentMode: .fit)
        } else {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
