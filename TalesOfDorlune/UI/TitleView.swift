import SpriteKit
import SwiftUI
import UniformTypeIdentifiers

/// Title screen: continue a saved game, or create a hero (name + race, like Fairyland Online).
struct TitleView: View {
    /// Where its logo stands, published for RootView's logo to move from when a game starts.
    var logoSpot: LogoSpot? = nil
    /// Its own logo hidden while RootView's is on its way to the loading screen.
    var logoHidden = false
    let onStart: (GameSession) -> Void

    @State private var creating = DebugLaunch.titlePage == "create"
    @State private var name = L("Hero")
    @State private var look = DebugLaunch.createLook(Look(hair: Look.standard.hair, outfit: Look.standard.outfit, skin: Look.standard.skin, gender: "male"))
    @State private var raceID = Content.shared.appearanceRace(DebugLaunch.createRace ?? "human").id
    /// Your games, the last played first; the carousel shows one at a time.
    @State private var saves = SaveStore.all()
    @State private var selectedSlot: String?
    @State private var showingChangelog = DebugLaunch.titlePage == "news"
    /// What's new's page (0 is the newest): turning it scrolls back up to the window's top.
    @State private var changelogPage = 0
    @State private var showingSettings = DebugLaunch.titlePage == "settings"
    /// The Settings window's tab (`SettingsPage`).
    @State private var settingsPage: SettingsPage = DebugLaunch.subTab.flatMap(SettingsPage.init(rawValue:)) ?? .general
    @State private var showingLanguages = DebugLaunch.titlePage == "languages"
    /// Start's window over the home screen (Jurgen, 2026-12-07, review 11): your adventurers and how to
    /// start, and Settings, Language, Import a backup, How to play and What's new. The home screen itself is
    /// only the logo and Start.
    @State private var adventurersOpen = ["adventurers", "settings", "news", "languages"].contains(DebugLaunch.titlePage ?? "")
    /// The cartoon home's storybook (its book corner button), and the page it's open at.
    @State private var storybookOpen = TitleView.cornerHome && DebugLaunch.titlePage == "book"
    @State private var bookPage = min(DebugLaunch.storybookPage ?? 0, StorybookArt.pageCount - 1)
    /// Its language: switching rebuilds the screen's text in place.
    @State private var localizer = Localizer.shared
    /// Import a backup: the file picker, and what came of it.
    @State private var importing = false
    @State private var importNote: String?
    /// The story pages: before a new hero is made, or read from the title menu.
    @State private var intro: IntroRequest? = DebugLaunch.introPage.map { IntroRequest(startPage: $0, thenCreate: false) }
    /// The newest release notes you've opened (What's new).
    @AppStorage(GameSettings.seenReleaseKey) private var seenRelease = ""
    /// The game the carousel is showing.
    private var selectedSave: SaveData? {
        saves.first { $0.slot == selectedSlot } ?? saves.first
    }

    private var newestRelease: String { Content.shared.releases.first?.version ?? Self.appVersion }

    /// What's new wears a gold dot until you've read the newest notes. A first game starts out
    /// with them read: there's nothing older to compare them with.
    private var hasUnreadNotes: Bool { !saves.isEmpty && seenRelease != newestRelease }

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// A phone on its side, too short for the logo above everything: the logo on the left, the
    /// rest on the right.
    private var wide: Bool { verticalSizeClass == .compact }
    /// The title's own menu, not hero creation or the languages (What's new and Settings cover the
    /// whole screen).
    private var onMenu: Bool { !creating && !showingLanguages }

    /// The cartoon home (Jurgen approved, 2026-12-08): Settings, How to play (the storybook) and Language as
    /// round buttons under Start, each opening its own window.
    static var cornerHome: Bool {
        FairyHUD.enabled && HomeBackdrop.available && StorybookArt.available && TitleCornerButtonStyle.available
    }

    var body: some View {
        ZStack {
            if storybookOpen {
                StorybookView(page: $bookPage, onClose: {
                    withAnimation(.easeInOut(duration: 0.25)) { storybookOpen = false }
                }, onStart: {
                    withAnimation(.easeInOut(duration: 0.25)) { storybookOpen = false }
                    withAnimation(ModalMotion.fade) { adventurersOpen = true }
                })
                .id(localizer.language)
                .transition(.opacity)
            } else if let intro {
                IntroView(finishTitle: intro.thenCreate ? L("Create your hero") : L("Done"), skips: intro.thenCreate,
                          howToPlayOnly: intro.howToPlayOnly, startPage: intro.startPage,
                          onClose: { withAnimation(.easeInOut(duration: 0.25)) { self.intro = nil } }) {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        self.intro = nil
                        if intro.thenCreate { creating = true }
                    }
                }
                .transition(.opacity)
            } else if showingChangelog {
                // What's new and Settings open as the story pages do (playtesting 2026-10-26: "almost
                // full screen and no logo on the top"): one window over the sky, the logo and the
                // round buttons out of the way.
                ChangelogPanel(page: $changelogPage) {
                    withAnimation(ModalMotion.fade) { showingChangelog = false }
                }
                .padding(16)
                .modalFade()
            } else if showingSettings {
                settingsWindow
                    .padding(16)
                    .modalFade()
            } else if showingLanguages, Self.cornerHome {
                LanguagePanel { withAnimation(ModalMotion.fade) { showingLanguages = false } }
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .modalFade()
            } else if onMenu, adventurersOpen {
                adventurersWindow
                    .padding(16)
                    .modalFade()
            } else if onMenu {
                // The home screen: the logo and Start, together in the middle (review 11).
                // In the cartoon world Start sits close under the logo, the round buttons in a row under it
                // (Jurgen, 2026-12-09, from his phone).
                VStack(spacing: Self.cornerHome ? (wide ? 8 : 14) : (wide ? 18 : 26)) {
                    // The logo's box hugs the picture here, so no empty band sits between it and Start.
                    if Self.cornerHome { logo.fixedSize(horizontal: false, vertical: true) } else { logo }
                    startGameButton
                    if Self.cornerHome { cornerButtons }
                }
                .padding(Self.cornerHome && wide ? 12 : 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(localizer.language)
            } else if wide {
                // The logo on the left, with the round buttons under it on the menu (half the width
                // there, a narrower strip beside anything else), and the rest on the right: in the
                // middle of the screen when it fits, scrolling on its own when it doesn't.
                HStack(spacing: 28) {
                    VStack(spacing: 14) {
                        logo
                        if onMenu { roundButtons }
                    }
                    .frame(maxWidth: onMenu ? .infinity : 220)
                    GeometryReader { proxy in
                        ScrollView {
                            page
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: proxy.size.height)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .id(localizer.language)
                languageButton
            } else {
                // Upright, the round buttons sit at the bottom of the screen, under everything
                // else (scrolling with it when the screen is too short for all of it).
                GeometryReader { proxy in
                    ScrollView {
                        VStack(spacing: 18) {
                            logo.padding(.top, 12)
                            page
                            if onMenu {
                                Spacer(minLength: 10)
                                roundButtons
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: proxy.size.height)
                        .id(localizer.language)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                languageButton
            }
        }
        // The sky, its soft light behind the logo wherever the logo is (the story pages have
        // none: there, near the top).
        .homeBackground(sky: UnitPoint(x: 0.5, y: 0.18))
        .onAppear {
            MusicPlayer.shared.play("title")
            if saves.isEmpty { seenRelease = newestRelease }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            importBackup(result)
        }
        .alert(importNote ?? "", isPresented: Binding(get: { importNote != nil }, set: { if !$0 { importNote = nil } })) {
            Button(L("OK"), role: .cancel) {}
        }
    }

    /// A backup from Files becomes a game of its own on the carousel (never over another one).
    private func importBackup(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let raw = try? Data(contentsOf: url), let game = try? SaveStore.imported(raw) else {
            importNote = L("That file isn't a Tales of Dorlune backup.")
            return
        }
        SaveStore.save(game)
        saves = SaveStore.all()
        // A copy of a game you still have doesn't show up twice (SaveStore.all keeps the first).
        if saves.contains(where: { $0.slot == game.slot }) {
            selectedSlot = game.slot
            importNote = L("{hero}, level {level}, is back!", ["hero": game.hero.name, "level": game.hero.level])
        } else {
            importNote = L("You already have this game.")
        }
    }

    /// What shows with the logo: the menu, or what one of its buttons opened.
    @ViewBuilder
    private var page: some View {
        if creating {
            creation
        } else if showingLanguages {
            LanguagePanel { showingLanguages = false }
        } else {
            // Your game, and how to start. The round buttons wait at the bottom of the screen
            // (on a phone on its side, under the logo).
            VStack(spacing: 12) {
                games
                startButtons
            }
        }
    }

    /// Settings, its pages as tabs along the top as in the game's Settings window, the close button
    /// over the corner; as big as What's new.
    private var settingsWindow: some View {
        VStack(alignment: .leading, spacing: 0) {
            WindowTitle(L("Settings"))
            PageTabs(page: $settingsPage, title: { $0.title })
            // Closed by its close button alone, as the story pages and What's new are.
            ScrollView {
                SettingsView(onImportBackup: {
                    showingSettings = false
                    importing = true
                }, onSetUpTestHeroes: {
                    let shown = TestHeroes.setUp()
                    saves = SaveStore.all()
                    selectedSlot = shown
                    closeSettings()
                }, onWhatsNew: {
                    showingSettings = false
                    seenRelease = newestRelease
                    changelogPage = 0
                    withAnimation(ModalMotion.fade) { showingChangelog = true }
                }, whatsNewUnread: hasUnreadNotes, page: settingsPage)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Sliding in from its tab's side (`pageSlide`).
                .pageSlide(settingsPage)
            }
            .scrollBounceBehavior(.basedOnSize)
            .clipped()
        }
        .pageSlideScope()
        .frame(maxWidth: 720, maxHeight: .infinity)
        .gameWindow()
        .windowCloseButton(closeSettings)
        .popIn()
        // A language switch (General) rebuilds its text in place.
        .id(localizer.language)
    }

    private func closeSettings() {
        withAnimation(ModalMotion.fade) { showingSettings = false }
    }

    /// The language button, top right of the menu: the first thing a player who can't read English
    /// needs. Once there's a game, the language is chosen (and still in Settings).
    @ViewBuilder
    private var languageButton: some View {
        if onMenu, saves.isEmpty {
            Button {
                showingLanguages = true
            } label: {
                Label(localizer.current.name, icon: .globe)
            }
            .buttonStyle(PixelButtonStyle(compact: true))
            .accessibilityLabel(L("Language: {language}", ["language": localizer.current.name]))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, 8)
            .padding(.trailing, 12)
        }
    }

    /// As big as on the loading screen, so starting a game only moves it there.
    private var logo: some View {
        Image("Logo")
            .resizable()
            .scaledToFit()
            .logoSpot(logoSpot)
            .opacity(logoHidden ? 0 : 1)
            .raysAnchor(Brand.raysInLogo)
            .frame(maxWidth: LoadingCurtain.logoWidth, maxHeight: wide ? 190 : 260)
            .accessibilityLabel(L("Tales of Dorlune"))
    }

    /// Your games, one at a time, or before the first one, a hero waiting to be made.
    @ViewBuilder
    private var games: some View {
        if saves.isEmpty {
            SpriteImage(art: "player_walk", size: 134)
        } else {
            SaveCarousel(saves: saves, selection: $selectedSlot)
        }
    }

    /// Continue the game on show, or start another: the screen's main choices, so big, and as wide
    /// as each other (playtesting 2026-10-26: "they are primary").
    private var startButtons: some View {
        VStack(spacing: 14) {
            if let save = selectedSave {
                Button {
                    onStart(GameSession(data: save))
                } label: {
                    // No icon: the words alone, centred (playtesting 2026-10-30).
                    Text(L("Continue: {hero}, Lv {level}", ["hero": save.hero.name, "level": save.hero.level]))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
                // The blue sparkle gel, New game the smaller gold one under it (Jurgen, 2026-12-09:
                // "swap the style of the continue and new game buttons. The new game button should be smaller").
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.cream, primary: true))
            }
            if saves.isEmpty {
                // Before your first game, it's the one thing to do: big, as Continue is.
                newGameButton
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, primary: true))
            } else {
                // Beside a game to continue, the second choice: gold and smaller.
                newGameButton
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, gel: .gold))
                    .frame(maxWidth: 200)
            }
        }
        .frame(maxWidth: 320)
    }

    private var newGameButton: some View {
        Button {
            // A new game gets its own save, next to the others.
            startNewGame()
        } label: {
            Text(L("New game"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
    }

    /// The rest waits in small round buttons, only what fits the moment. A backup is for bringing
    /// a game over before you have one (later it's in Settings); How to play and What's new are
    /// for a player who already has a game.
    private var roundButtons: some View {
        HStack(alignment: .top, spacing: 4) {
            Button(L("Settings")) {
                withAnimation(ModalMotion.fade) { showingSettings = true }
            }
                .buttonStyle(TitleRoundButtonStyle(icon: .settings))
            if saves.isEmpty {
                Button(L("Import a backup")) { importing = true }
                    .buttonStyle(TitleRoundButtonStyle(icon: .save))
            } else {
                Button(L("How to play")) {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        intro = IntroRequest(startPage: 0, thenCreate: false, howToPlayOnly: true)
                    }
                }
                .buttonStyle(TitleRoundButtonStyle(icon: .book))
                Button(L("What's new")) {
                    seenRelease = newestRelease
                    changelogPage = 0
                    withAnimation(ModalMotion.fade) { showingChangelog = true }
                }
                .buttonStyle(TitleRoundButtonStyle(icon: .star, marked: hasUnreadNotes))
                .accessibilityValue(hasUnreadNotes ? L("Unread") : "")
            }
        }
    }

    /// The home screen's one button: Start, as wide as its word, opening your adventurers.
    private var startGameButton: some View {
        Button {
            withAnimation(ModalMotion.fade) { adventurersOpen = true }
        } label: {
            Text(L("Start game"))
                .lineLimit(1)
                .padding(.horizontal, FairyHUD.enabled && GelArt.available ? 8 : 28)
        }
        // The blue glossy primary, as the approved home composites have it (the designer, 2026-12-07).
        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, primary: true))
        .fixedSize()
    }

    /// Your adventurers and how to start, nothing else (the designer, 2026-12-10): Settings, Language and
    /// How to play are the home's corner buttons, Import a backup and What's new in Settings.
    private var adventurersWindow: some View {
        VStack(spacing: 0) {
            WindowTitle(L("Your adventurers"), onClose: { withAnimation(ModalMotion.fade) { adventurersOpen = false } })
            ScrollView {
                Group {
                    if wide {
                        // On a phone on its side, the game beside its buttons, so all of it fits the height.
                        HStack(spacing: 20) {
                            games.frame(maxWidth: 300)
                            startButtons
                        }
                    } else {
                        adventurerColumn
                    }
                }
                .padding(HUDStyle.windowInset)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: wide ? 680 : 400)
        .fixedSize(horizontal: false, vertical: true)
        .gameWindow()
        .popIn()
        .id(localizer.language)
    }

    private var adventurerColumn: some View {
        VStack(spacing: 12) {
            games
            startButtons
        }
        .frame(maxWidth: 320)
    }

    /// The cartoon home's round buttons in a row under Start: Settings, How to play and Language, 52 points
    /// seen and 8 apart (each drawn on a 60-point square, its rim 4 in).
    private var cornerButtons: some View {
        HStack(spacing: 0) {
            Button {
                withAnimation(ModalMotion.fade) { showingSettings = true }
            } label: { Color.clear }
            .buttonStyle(TitleCornerButtonStyle(art: "corner_settings"))
            // Unread release notes: What's new lives in Settings > General > About (since 0.9.342).
            .overlay(alignment: .topTrailing) {
                if hasUnreadNotes { NoticeDot(size: 14).offset(x: -6, y: 6) }
            }
            .accessibilityLabel(L("Settings"))
            .accessibilityValue(hasUnreadNotes ? L("What's new") + ", " + L("Unread") : "")
            Button {
                bookPage = 0
                withAnimation(.easeInOut(duration: 0.25)) { storybookOpen = true }
            } label: { Color.clear }
            .buttonStyle(TitleCornerButtonStyle(art: "corner_book"))
            .accessibilityLabel(L("How to play"))
            Button {
                withAnimation(ModalMotion.fade) { showingLanguages = true }
            } label: { Color.clear }
            .buttonStyle(TitleCornerButtonStyle(art: "corner_language"))
            .accessibilityLabel(L("Language"))
            .accessibilityValue(localizer.current.name)
        }
    }

    /// A new game opens with the story pages, then hero creation.
    private func startNewGame() {
        withAnimation(.easeInOut(duration: 0.25)) { intro = IntroRequest(startPage: 0, thenCreate: true) }
    }

    private var creation: some View {
        VStack(alignment: .leading, spacing: 0) {
            WindowTitle(L("Create your hero"), onClose: { creating = false })
            VStack(alignment: .leading, spacing: 12) {
                LookEditor(name: $name, look: $look, raceID: raceID)

                Text(L("Race")).font(HUDStyle.font(12)).foregroundStyle(HUDStyle.textDim)
                AdaptiveStack(spacing: 10) {
                    ForEach(Content.shared.playableRaces) { race in
                        RaceCard(race: race, selected: race.id == raceID)
                            .onTapGesture { raceID = race.id }
                    }
                }

                HStack {
                    Button(L("Back")) { creating = false }
                        .buttonStyle(PixelButtonStyle(compact: true))
                    Spacer()
                    Button {
                        let trimmed = name.trimmingCharacters(in: .whitespaces)
                        let session = GameSession.newGame(name: trimmed.isEmpty ? L("Hero") : String(trimmed.prefix(12)), raceID: raceID, look: look)
                        session.save()
                        onStart(session)
                    } label: {
                        Label(L("Begin adventure"), icon: .arrowRight)
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
                }
            }
            .padding(16)
        }
        .foregroundStyle(HUDStyle.text)
        .frame(maxWidth: 640)
        .gameWindow()
        .popIn()
    }
}

extension TitleView {
    /// The version from project.yml (MARKETING_VERSION), falling back to the newest changelog entry.
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? Content.shared.releases.first?.version ?? "?"
    }
}

/// Release notes from content/changelog.json, newest first, as many releases a page as fill the
/// window (the user, 2026-11-18: five a page left it half empty on a tall phone and cut short on its
/// side), in a window nearly as big as the screen. Only the newest is open; tap any other to read it.
private struct ChangelogPanel: View {
    /// The page showing, 0 being the newest (turning it scrolls back up to the top).
    @Binding var page: Int
    let onClose: () -> Void
    @State private var open: Set<String> = Set(Content.shared.releases.prefix(1).map(\.id))
    /// How tall each release stands as it opens (the newest, with its notes) or closed (the rest),
    /// measured off screen at the notes' width; and how tall the room for them is.
    @State private var heights: [String: CGFloat] = [:]
    @State private var room: CGFloat = 0

    /// Before anything's measured, five a page, as it was.
    private static let perPage = 5
    private static let spacing: CGFloat = 12
    private static let inset: CGFloat = 16
    private var releases: [ReleaseNote] { Content.shared.releases }

    /// The releases a page at a time: each page as many as fit the room, one at least. Packed as they
    /// first stand (the newest open), so opening one later scrolls rather than reshuffling the pages.
    private var pages: [[ReleaseNote]] {
        let fits = room - Self.inset * 2
        guard fits > 40, heights.count == releases.count else {
            return stride(from: 0, to: releases.count, by: Self.perPage).map { Array(releases[$0..<min($0 + Self.perPage, releases.count)]) }
        }
        var pages: [[ReleaseNote]] = []
        var current: [ReleaseNote] = []
        var used: CGFloat = 0
        for release in releases {
            let tall = heights[release.id] ?? 0
            let added = current.isEmpty ? tall : used + Self.spacing + tall
            if !current.isEmpty, added > fits {
                pages.append(current)
                current = [release]
                used = tall
            } else {
                current.append(release)
                used = added
            }
        }
        if !current.isEmpty { pages.append(current) }
        return pages
    }

    private var pageCount: Int { max(1, pages.count) }

    /// This page's releases.
    private var shown: [ReleaseNote] {
        let all = pages
        guard !all.isEmpty else { return [] }
        return all[min(max(0, page), all.count - 1)]
    }

    /// The scroll anchor at the notes' top.
    private static let top = "top"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WindowTitle(L("What's new"), onClose: onClose)
            ScrollViewReader { reader in
                ScrollView {
                    notes
                        .padding(Self.inset)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(Self.top)
                }
                .scrollBounceBehavior(.basedOnSize)
                // A new page starts at its top, not where the last one was read to.
                .onChange(of: page) {
                    withAnimation(.easeInOut(duration: 0.25)) { reader.scrollTo(Self.top, anchor: .top) }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            // The room the notes have, and every release measured in it as it first stands.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            .background(alignment: .topLeading) {
                measuring
                    .padding(.horizontal, Self.inset)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            .onChange(of: pageCount) { if page > pageCount - 1 { page = pageCount - 1 } }
            // The pager stays at the window's foot, however short or long the page's notes.
            if pageCount > 1 {
                pager
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
        }
        .foregroundStyle(HUDStyle.text)
        .frame(maxWidth: 720, maxHeight: .infinity)
        .gameWindow()
        .popIn()
    }

    /// Every release as it first stands (the newest open), each reporting its height.
    private var measuring: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            ForEach(releases) { release in
                row(release, isOpen: release.id == releases.first?.id)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[release.id] = $0 }
            }
        }
    }

    /// This page's releases.
    private var notes: some View {
        VStack(alignment: .leading, spacing: Self.spacing) {
            ForEach(shown) { release in
                let isOpen = open.contains(release.id)
                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            if isOpen { open.remove(release.id) } else { open.insert(release.id) }
                        }
                    } label: {
                        header(release, isOpen: isOpen)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(isOpen ? L("Hides the notes") : L("Shows the notes"))
                    if isOpen { lines(release) }
                }
            }
        }
    }

    /// A release as it stands, for measuring: its header and, open, its notes.
    private func row(_ release: ReleaseNote, isOpen: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header(release, isOpen: isOpen)
            if isOpen { lines(release) }
        }
    }

    /// Its version, date and title.
    private func header(_ release: ReleaseNote, isOpen: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text("v\(release.version)").font(HUDStyle.display(16)).foregroundStyle(HUDStyle.textGold)
                Spacer()
                Text(release.date).font(HUDStyle.font(10)).foregroundStyle(HUDStyle.textDim)
                IconImage(isOpen ? .chevronUp : .chevronDown, size: 12)
                    .foregroundStyle(HUDStyle.textDim)
            }
            Text(release.title).font(HUDStyle.font(13))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Its notes, a line each.
    private func lines(_ release: ReleaseNote) -> some View {
        ForEach(release.notes, id: \.self) { note in
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").foregroundStyle(HUDStyle.textGold)
                Text(note).font(HUDStyle.body(11)).fixedSize(horizontal: false, vertical: true)
            }
            .font(HUDStyle.font(11))
        }
    }

    /// Newer and Older at the window's foot, and which page this is.
    private var pager: some View {
        HStack(spacing: 10) {
            Button {
                turn(to: page - 1)
            } label: {
                Label(L("Newer"), icon: .arrowLeft)
            }
            .buttonStyle(PixelButtonStyle(compact: true))
            .opacity(page <= 0 ? 0.4 : 1)
            .disabled(page <= 0)
            Spacer(minLength: 0)
            // "2 / 17", like the tour's steps: short enough beside the buttons in every language.
            Text(verbatim: "\(page + 1) / \(pageCount)")
                .font(HUDStyle.font(11))
                .foregroundStyle(HUDStyle.textDim)
                .accessibilityLabel(L("Page {page} of {count}", ["page": page + 1, "count": pageCount]))
            Spacer(minLength: 0)
            Button {
                turn(to: page + 1)
            } label: {
                // The arrow after the word, pointing the way it goes.
                HStack(spacing: 6) {
                    Text(L("Older"))
                    IconImage(.arrowRight, size: 15)
                }
            }
            .buttonStyle(PixelButtonStyle(compact: true))
            .opacity(page >= pageCount - 1 ? 0.4 : 1)
            .disabled(page >= pageCount - 1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func turn(to newPage: Int) {
        withAnimation(.easeInOut(duration: 0.2)) { page = min(max(0, newPage), pageCount - 1) }
    }
}

/// Your saved heroes, each as they look in the game; swipe between them when there's more than one.
private struct SaveCarousel: View {
    let saves: [SaveData]
    @Binding var selection: String?

    var body: some View {
        if saves.count == 1, let save = saves.first {
            SavedHeroCard(save: save)
        } else {
            let current = selection ?? saves.first?.slot
            VStack(spacing: 8) {
            TabView(selection: Binding(get: { current }, set: { selection = $0 })) {
                ForEach(saves, id: \.slot) { save in
                    SavedHeroCard(save: save)
                        .tag(save.slot)
                }
            }
            // The system's dots are white: on the cream window they vanished (Jurgen, 2026-12-09).
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 240)
            // The games either side fade out toward the edges as they slide by, instead of
            // being cut off sharp.
            .mask(
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.18),
                    .init(color: .black, location: 0.82),
                    .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing)
            )
            // Our own dots, in the window's dark ink: the one on show filled, the others faint.
            HStack(spacing: 8) {
                ForEach(saves, id: \.slot) { save in
                    Circle()
                        .fill(HUDStyle.ink.opacity(save.slot == current ? 0.85 : 0.25))
                        .frame(width: 8, height: 8)
                }
            }
            .frame(height: 14)
            .accessibilityHidden(true)
            }
        }
    }
}

private struct SavedHeroCard: View {
    let save: SaveData
    private let art: String

    init(save: SaveData) {
        self.save = save
        art = "title-hero-\(save.slot ?? "game")"
        GameSession.registerHero(save.hero, as: art)
    }

    var body: some View {
        let content = Content.shared
        // The companion walking with them, if one is out.
        let pet = save.pets.first { $0.id == save.activePetID }
        let petArt = pet.flatMap { content.monster($0.speciesID)?.art }
        // Big enough to read at a glance which game it is (playtesting 2026-10-26: the lines were small).
        VStack(spacing: 6) {
            IdlePair(hero: art, pet: petArt)
            Text(L("Lv {level} {class} · {map}", ["level": save.hero.level, "class": content.classDef(save.hero.classID).name, "map": content.map(save.mapID)?.name ?? ""]))
                .font(HUDStyle.font(17))
                .foregroundStyle(Brand.skyText.opacity(0.9))
            // When you last played it, so you can tell your games apart.
            if let savedAt = save.savedAt {
                Text(L("Played {time}", ["time": savedAt.formatted(.relative(presentation: .named).locale(Localizer.shared.locale))]))
                    .font(HUDStyle.font(14))
                    .foregroundStyle(Brand.skyText.opacity(0.7))
            }
        }
        .multilineTextAlignment(.center)
        // Room for the page dots, apart from the lines over them (playtesting 2026-10-30: they sat
        // right under "Played yesterday"; 2026-10-31: "Add some space between the carousel dots and
        // the heroes"). The carousel is as much taller (`SaveCarousel`).
        .padding(.bottom, 56)
    }
}

/// The hero facing you, breathing like they do while standing in the game, and their companion
/// close beside them with its own idle motion (squish, hop, sway…). A tiny SpriteKit scene, so
/// both move exactly as they do on the map.
private struct IdlePair: View {
    @State private var scene: SKScene

    init(hero: String, pet: String?) {
        _scene = State(initialValue: Self.makeScene(hero: hero, pet: pet))
    }

    var body: some View {
        SpriteView(scene: scene, options: [.allowsTransparency])
            .frame(width: Self.size.width, height: Self.size.height)
            .accessibilityHidden(true)
    }

    /// Room under their feet for a squish or a sway to dip into (a swaying companion's corners
    /// drop a couple of points), and over the hero's head for a breath.
    /// Larger than at first (playtesting 2026-10-26: "The hero and companion can be shown a bit
    /// larger here"), about 1.4 times.
    private static let size = CGSize(width: 210, height: 156)
    private static let floor: CGFloat = 8

    private static func makeScene(hero: String, pet: String?) -> SKScene {
        let scene = SKScene(size: size)
        scene.backgroundColor = .clear
        scene.scaleMode = .aspectFit
        func add(_ art: String, height: CGFloat, x: CGFloat, motion: IdleMotion) {
            let cycle = ArtLibrary.shared.walkCycle(art)
            guard let texture = cycle.frames(.down).first, cycle.size.height > 0 else { return }
            texture.filteringMode = .nearest
            let node = SKSpriteNode(texture: texture, size: cycle.size * (height / cycle.size.height))
            node.anchorPoint = CGPoint(x: 0.5, y: 0.04)
            node.position = CGPoint(x: x, y: floor)
            scene.addChild(node)
            node.run(motion.action(height: node.size.height, delay: .random(in: 0..<0.6)))
        }
        if let pet {
            add(hero, height: 140, x: size.width / 2 - 25, motion: .breathe)
            add(pet, height: 81, x: size.width / 2 + 50, motion: IdleMotion.of(art: pet))
        } else {
            add(hero, height: 140, x: size.width / 2, motion: .breathe)
        }
        return scene
    }
}

/// The title's small round buttons, for what you need now and then: the cream face of the other
/// buttons in a circle, the icon on it and the name underneath. `marked` puts the HUD's gold dot
/// on its corner (something new behind it).
private struct TitleRoundButtonStyle: ButtonStyle {
    let icon: GameIcon
    var marked = false

    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 6) {
            // Style A's glossy round (the user, 2026-12-03: every button glossy).
            GameRoundTile(tint: RoundTile.commandTint, size: 56) {
                if icon == .settings {
                    Image("TitleSettingsGear")
                        .resizable()
                        .interpolation(.none)
                        .frame(width: 28, height: 28)
                        .accessibilityHidden(true)
                } else {
                    IconImage(icon, size: 28).foregroundStyle(HUDStyle.text)
                }
            }
                .brightness(configuration.isPressed ? RoundTile.pressedDarken : 0)
                .shadow(color: .black.opacity(0.3), radius: 0, x: 0, y: configuration.isPressed ? 0 : 2)
                .overlay(alignment: .topTrailing) {
                    if marked {
                        // Centred on the rim at the top right (its middle 24 pt out at 45°),
                        // half over the button and half off it.
                        NoticeDot(size: 14)
                            .offset(x: -1.5, y: 1.5)
                    }
                }
                .offset(y: configuration.isPressed ? 2 : 0)
            configuration.label
                .font(HUDStyle.font(11))
                .foregroundStyle(Brand.skyText.opacity(0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 92)
        .contentShape(Rectangle())
        .onChange(of: configuration.isPressed) { _, pressed in
            if pressed { SoundEffects.shared.play(.tap, volume: 0.7) }
        }
    }
}

/// The cartoon home's round corner buttons (art/cartoon/home: review-03's cog, review-01's book and globe):
/// the drawn button, its darker pressed twin while held and a touch smaller (not with Reduce Motion).
private struct TitleCornerButtonStyle: ButtonStyle {
    let art: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "art/cartoon/home"),
              let data = try? Data(contentsOf: url), let image = UIImage(data: data, scale: 3) else { return nil }
        cache[name] = image
        return image
    }

    static var available: Bool { image("corner_settings") != nil }

    private static var shifts: [String: CGSize] = [:]

    /// How far (in the picture's points) to move it so the middle of its drawn button (alpha over half)
    /// lands on the middle of its canvas.
    static func centring(_ image: UIImage, key: String) -> CGSize {
        if let known = shifts[key] { return known }
        var shift = CGSize.zero
        if let cg = image.cgImage {
            let width = cg.width, height = cg.height
            var alpha = [UInt8](repeating: 0, count: width * height)
            let drawn: Bool = alpha.withUnsafeMutableBytes { raw in
                guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                              bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
                context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            var minX = width, maxX = -1, minY = height, maxY = -1
            if drawn {
                for y in 0..<height {
                    for x in 0..<width where alpha[y * width + x] > 128 {
                        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                    }
                }
            }
            if maxX >= minX {
                let scale = image.scale
                shift = CGSize(width: (CGFloat(width - 1) / 2 - CGFloat(minX + maxX) / 2) / scale,
                               height: (CGFloat(height - 1) / 2 - CGFloat(minY + maxY) / 2) / scale)
            }
        }
        shifts[key] = shift
        return shift
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        ZStack {
            if let image = Self.image(pressed ? art + "_pressed" : art) ?? Self.image(art) {
                // Each picture's ring sits a point or so off its canvas's middle (the globe's a point left and
                // low, Design 2026-12-11): moved so the ring you see is centred in the button.
                let shift = Self.centring(image, key: pressed ? art + "_pressed" : art)
                Image(uiImage: image).resizable().frame(width: 60, height: 60)
                    .offset(x: shift.width * 60 / image.size.width, y: shift.height * 60 / image.size.height)
            }
            configuration.label
        }
        .frame(width: 60, height: 60)
        .scaleEffect(pressed && !reduceMotion ? 0.94 : 1)
        .animation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.6), value: pressed)
        .contentShape(Circle())
        .onChange(of: pressed) { _, down in
            if down { SoundEffects.shared.play(.tap, volume: 0.7) }
        }
    }
}

private struct IntroRequest {
    let startPage: Int
    /// Go on to hero creation afterwards (a new game), rather than back to the menu.
    let thenCreate: Bool
    /// How to play's slides alone (the title screen's How to play), not the story before them.
    var howToPlayOnly = false
}

private struct RaceCard: View {
    let race: RaceDef
    let selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(race.name).font(HUDStyle.font(14)).foregroundStyle(selected ? HUDStyle.textGold : HUDStyle.text)
            Text(race.description).font(HUDStyle.body(10)).foregroundStyle(HUDStyle.textDim)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("HP {hp} · MP {mp} · ATK {attack} · DEF {defense} · MAG {magic} · SPD {speed}", ["hp": race.base.hp, "mp": race.base.mp, "attack": race.base.attack, "defense": race.base.defense, "magic": race.base.magic, "speed": race.base.speed]))
                .font(HUDStyle.font(9))
                .foregroundStyle(HUDStyle.text)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.white.opacity(selected ? 0.14 : 0.05))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? HUDStyle.gold : .clear, lineWidth: 2))
        )
        .contentShape(Rectangle())
    }
}

private extension View {
    /// The home screen's painted clearing in the cartoon world (`HomeBackdrop`), else the brand's sky with its
    /// light behind the logo.
    @ViewBuilder
    func homeBackground(sky fallback: UnitPoint) -> some View {
        if FairyHUD.enabled, HomeBackdrop.available {
            frame(maxWidth: .infinity, maxHeight: .infinity).background { HomeBackdrop() }
        } else {
            talesOfDorluneSky(fallback: fallback)
        }
    }
}
