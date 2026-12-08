import SwiftUI
import UniformTypeIdentifiers

/// The settings' pages, the Settings window's tabs (playtesting 2026-10-25: "Separate settings in
/// different groups that make sense and show them as modal tabs"). Its raw value is the debug name
/// (`sub=sound`).
nonisolated enum SettingsPage: String, CaseIterable {
    /// The language and what the game is.
    case general
    /// Music and sound effects.
    case sound
    /// How fights go.
    case gameplay
    /// Saving, backing up and leaving a game; on the title screen, bringing one back.
    case saves
    /// What's seldom changed, last (playtesting 2026-10-26, progressive disclosure): footsteps and
    /// vibration, the world's day and night and weather, and deleting the game.
    case advanced

    var title: String {
        switch self {
        case .general: L("General")
        case .sound: L("Sound")
        case .gameplay: L("Gameplay")
        case .saves: L("Saves")
        case .advanced: L("Advanced")
        }
    }
}

/// Sound, feel and game options, a page at a time (`SettingsPage`). A window of the menu, and a panel
/// on the title screen (where there's no game to save or leave, so `session` is nil).
struct SettingsView: View {
    var session: GameSession?
    var onQuitToTitle: (() -> Void)?
    /// The title screen's Import a backup (its file picker lives there).
    var onImportBackup: (() -> Void)?
    /// The title screen's Set up test heroes (`TestHeroes`): it lists the games again after.
    var onSetUpTestHeroes: (() -> Void)?
    /// The page shown: the window's tab you're on.
    var page: SettingsPage = .general

    @AppStorage(GameSettings.musicVolumeKey) private var musicVolume = 1.0
    @AppStorage(GameSettings.soundVolumeKey) private var soundVolume = 1.0
    @AppStorage(GameSettings.soundEffectsKey) private var soundEffects = true
    @AppStorage(GameSettings.footstepsKey) private var footsteps = true
    @AppStorage(GameSettings.hapticsKey) private var haptics = true
    @AppStorage(GameSettings.showJoystickKey) private var showJoystick = true
    @AppStorage(GameSettings.dayAndNightKey) private var dayAndNight = true
    @AppStorage(GameSettings.weatherKey) private var weather = true
    @AppStorage(GameSettings.curveNightKey) private var curveNight = false
    @AppStorage(GameSettings.cartoonHeroKey) private var cartoonHero = GameSettings.cartoonHeroByDefault
    @AppStorage(GameSettings.cartoonWorldKey) private var cartoonWorld = true
    @AppStorage(GameSettings.commandCompanionKey) private var commandCompanion = true
    @AppStorage(GameSettings.turnTimerKey) private var turnTimer = 10.0
    @AppStorage(GameSettings.battleSpeedKey) private var battleSpeed = 1.0
    @AppStorage(GameSettings.autoBattleKey) private var autoBattle = false
    @AppStorage(GameSettings.devOffKey) private var devOff = ""
    @AppStorage(GameSettings.devStatsKey) private var devStats = false
    @AppStorage(GameSettings.devTimingKey) private var devTiming = false
    @State private var music = MusicPlayer.shared
    @State private var justSaved = false
    @State private var confirmQuit = false
    @State private var confirmDelete = false
    /// Debug builds and TestFlight only (`TestHeroes.isAvailable`).
    @State private var testHeroesShown = false
    @State private var confirmTestHeroes = false
    /// The same, in a game: Finish all quests and achievements (`TestHeroes.finishQuestsAndAchievements`).
    @State private var devToolsShown = false
    @State private var confirmFinishAll = false
    @State private var finishedAll = false
    @State private var backup: SaveBackup?
    @State private var exporting = false
    @State private var backedUp = false
    /// The language you play in shows as one line; Change opens the whole list.
    @State private var choosingLanguage = false
    @State private var localizer = Localizer.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch page {
            case .general:
                section(L("Language"), icon: .globe) {
                    Button {
                        withAnimation(Reveal.animation) { choosingLanguage.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Text(localizer.current.name)
                            Spacer(minLength: 6)
                            Text(choosingLanguage ? L("Done") : L("Change"))
                                .foregroundStyle(HUDStyle.textGold)
                            IconImage(.chevronDown, size: 14)
                                .foregroundStyle(HUDStyle.textGold)
                                .rotationEffect(.degrees(choosingLanguage ? 180 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Language: {language}", ["language": localizer.current.name]))
                    // Picking one rebuilds the menu in it, which folds the list away again.
                    if choosingLanguage {
                        LanguageList()
                            .transition(.reveal)
                    }
                }

                if UIApplication.shared.supportsAlternateIcons {
                    section(L("App icon"), icon: .star) {
                        if DebugLaunch.iconPicker { AppIconPicker() } else { AppIconNote() }
                    }
                }

                section(L("About"), icon: .star) {
                    Text(L("Tales of Dorlune {version}", ["version": Self.version]))
                    Text(L("Art made with Retro Diffusion, icons by Iconaut (MIT). Music and sound effects are synthesized in the game."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .sound:
                // Every kind of sound has its own switch, and its volume under it.
                section(L("Sound"), icon: .volume) {
                    SoundRow(title: L("Music"), icon: music.isMuted ? .musicOff : .music,
                             isOn: Binding(get: { !music.isMuted }, set: { on in if on == music.isMuted { music.toggleMute() } }),
                             volume: $musicVolume)
                        .onChange(of: musicVolume) { _, volume in MusicPlayer.shared.setVolume(volume) }
                    SoundRow(title: L("Sound effects"), icon: .volume, isOn: $soundEffects, volume: $soundVolume) {
                        SoundEffects.shared.play(.coins)
                    }
                    .onChange(of: soundEffects) { _, on in if on { SoundEffects.shared.play(.coins) } }
                }
            case .gameplay:
                section(L("Controls"), icon: .tap) {
                    Toggle(L("Show the joystick"), isOn: $showJoystick)
                    Text(L("Off, tap the map where you want to walk."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                section(L("Battle"), icon: .paw) {
                    Toggle(L("Choose your companion's moves"), isOn: $commandCompanion)
                    Text(L("After your own choice, tell your companion what to do. Off, it fights on its own."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                    TurnTimerRow(seconds: $turnTimer)
                    Text(L("How long you have to pick each move before your hero attacks on their own. With VoiceOver or Switch Control on, there's no clock."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    // The same switches as Pace and Auto behind More in a fight, kept from fight to fight.
                    Toggle(L("Double-speed fights"), isOn: Binding(get: { battleSpeed > 1 }, set: { battleSpeed = $0 ? 2 : 1 }))
                    Toggle(L("Auto in easy fights"), isOn: $autoBattle)
                    Text(L("Easy fights are against wild monsters at least {count} levels below you. Both switches are also behind More in a fight.", ["count": BattleController.autoLevelGap]))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .saves:
                if let session {
                    section(L("Game"), icon: .book) {
                        HStack(spacing: 10) {
                            Button {
                                session.save()
                                SoundEffects.shared.play(.questAccept, volume: 0.6)
                                justSaved = true
                            } label: {
                                Label(justSaved ? L("Saved") : L("Save now"), icon: justSaved ? .check : .save)
                            }
                            .buttonStyle(PixelButtonStyle(compact: true))
                            if let onQuitToTitle {
                                Button {
                                    confirmQuit = true
                                } label: {
                                    Label(L("Back to title"), icon: .arrowLeft)
                                }
                                .buttonStyle(PixelButtonStyle(compact: true))
                                .alert(L("Back to the title screen?"), isPresented: $confirmQuit) {
                                    Button(L("Save and leave")) {
                                        session.save()
                                        onQuitToTitle()
                                    }
                                    Button(L("Cancel"), role: .cancel) {}
                                } message: {
                                    Text(L("Your game is saved first, so you can continue where you left off."))
                                }
                            }
                        }
                        Text(L("Your progress also saves by itself every few seconds."))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                        Button {
                            session.save()
                            if let contents = try? JSONEncoder().encode(session.data) {
                                backup = SaveBackup(contents: contents)
                                exporting = true
                            }
                        } label: {
                            Label(backedUp ? L("Backed up") : L("Back up to Files"), icon: backedUp ? .check : .arrowUp)
                        }
                        .buttonStyle(PixelButtonStyle(compact: true))
                        .fileExporter(isPresented: $exporting, document: backup, contentType: .json,
                                      defaultFilename: SaveBackup.fileName(for: session.data)) { result in
                            if case .success = result { backedUp = true }
                        }
                        Text(L("Keep a copy in Files or iCloud Drive, for a new phone or in case the app is deleted. Bring it back with Import a backup on the title screen."))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let onImportBackup {
                    section(L("Backups"), icon: .save) {
                        Button(action: onImportBackup) {
                            Label(L("Import a backup"), icon: .save)
                        }
                        .buttonStyle(PixelButtonStyle(compact: true))
                        Text(L("A backup from Files or iCloud Drive comes back as a game of its own, next to your others."))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            case .advanced:
                // Fine-tuning the sound and feel: footsteps (on by default) and the Taptic Engine.
                section(L("Sound and feel"), icon: .tap) {
                    Toggle(L("Footsteps"), isOn: $footsteps)
                    Toggle(L("Vibration on hits and rewards"), isOn: $haptics)
                        .onChange(of: haptics) { _, on in if on { Haptics.impact(.medium) } }
                }

                // The cartoon hero to try in TestFlight (the user, 2026-12-05): your hero redrawn at once,
                // on the map, in fights and on the HUD; the save and your gear and dyes don't change.
                section(L("Hero"), icon: .user) {
                    Toggle(L("Cartoon hero (preview)"), isOn: $cartoonHero)
                        .onChange(of: cartoonHero) { _, _ in session?.cartoonHeroChanged() }
                    Text(L("Draws your hero in the new cartoon style."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // The sky over the maps: the light follows the clock, and the weather comes and goes.
                section(L("World"), icon: .sun) {
                    Toggle(L("Day and night"), isOn: $dayAndNight)
                    Text(L("Off, it's always daytime."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                    if dayAndNight {
                        Toggle(L("Richer night colours (test)"), isOn: $curveNight)
                        Text(L("Dusk and night keep their colours and contrast. It may slow the game: switch it off if it does."))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                    }
                    Toggle(L("Weather"), isOn: $weather)
                    Text(L("Off, the sky stays clear: no rain, storms, fog or snow."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    // The world's cartoon art to try in TestFlight (Jurgen, 2026-12-07), read at launch.
                    Toggle(L("Cartoon world (preview)"), isOn: $cartoonWorld)
                    Text(L("Cartoon buildings, scenery, trees, bridges and townsfolk. Changes the next time you open the game."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // For testing what slows the game (the user, 2026-11-25): the frame rate in the corner,
                // and parts of the world's drawing switched off (`GameSettings.devParts`).
                section(L("Developer"), icon: .hammer) {
                    Toggle(L("Show frame rate"), isOn: $devStats)
                    Text(L("Frames a second, nodes and draw calls, in the corner of the map and fights."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle(L("Frame timing"), isOn: $devTiming)
                        .onChange(of: devTiming) { _, on in FrameTiming.isOn = on }
                    Text(L("How long each part of the map's frame takes, in milliseconds, over the joystick."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(GameSettings.devParts, id: \.self) { part in
                        Toggle(Self.devTitle(part), isOn: devBinding(part))
                    }
                    Text(L("Trees in the wind, shade, footprints and frame rate change at once. The rest changes in lands drawn after it: go back to the title and continue."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                    if testHeroesShown, let onSetUpTestHeroes {
                        Button {
                            confirmTestHeroes = true
                        } label: {
                            Label(L("Set up test heroes"), icon: .hammer)
                        }
                        .buttonStyle(PixelButtonStyle(compact: true))
                        .alert(L("Set up test heroes?"), isPresented: $confirmTestHeroes) {
                            Button(L("Set up"), role: .destructive, action: onSetUpTestHeroes)
                            Button(L("Cancel"), role: .cancel) {}
                        } message: {
                            Text(testHeroesMessage)
                        }
                        Text(L("Three level {level} heroes, one of each class, and one who has beaten the game, to test with. Only in TestFlight and Xcode.", ["level": GameSession.levelCap]))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if devToolsShown, let session {
                        Button {
                            confirmFinishAll = true
                        } label: {
                            Label(finishedAll ? L("All finished") : L("Finish all quests and achievements"), icon: .hammer)
                        }
                        .buttonStyle(PixelButtonStyle(compact: true))
                        .disabled(finishedAll)
                        .alert(L("Finish everything?"), isPresented: $confirmFinishAll) {
                            Button(L("Finish all"), role: .destructive) {
                                TestHeroes.finishQuestsAndAchievements(session)
                                finishedAll = true
                            }
                            Button(L("Cancel"), role: .cancel) {}
                        } message: {
                            Text(L("Every quest in {hero}'s game is handed in and every achievement earned. It can't be undone.", ["hero": session.data.hero.name]))
                        }
                        Text(L("Hands in every quest (their treasures go to the bank) and earns every achievement in this game, to test with. Level, gold and gear stay as they are. Only in TestFlight and Xcode."))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .task {
                    let available = await TestHeroes.isAvailable()
                    testHeroesShown = onSetUpTestHeroes != nil && available
                    devToolsShown = available
                }

                if let session, let onQuitToTitle {
                    section(L("Danger zone"), icon: .close) {
                        Text(L("Deleting a game can't be undone."))
                            .font(HUDStyle.font(10))
                            .foregroundStyle(HUDStyle.textDim)
                        Button {
                            confirmDelete = true
                        } label: {
                            Label(L("Delete this game"), icon: .close)
                        }
                        .buttonStyle(PixelButtonStyle(tint: Color(red: 0.9, green: 0.35, blue: 0.35), compact: true))
                        .alert(L("Delete {hero}'s game?", ["hero": session.data.hero.name]), isPresented: $confirmDelete) {
                            Button(L("Delete for good"), role: .destructive) {
                                session.deleteGame()
                                onQuitToTitle()
                            }
                            Button(L("Cancel"), role: .cancel) {}
                        } message: {
                            Text(L("{hero}, level {level}, and everything they carry will be gone for good.", ["hero": session.data.hero.name, "level": session.data.hero.level]))
                        }
                    }
                }
            }
        }
        .font(HUDStyle.font(12))
        .foregroundStyle(HUDStyle.text)
        .tint(HUDStyle.gold)
        .toggleStyle(PixelSwitchStyle())
    }

    /// What Set up test heroes will do to the games there are (`TestHeroes.plan`).
    private var testHeroesMessage: String {
        let plan = TestHeroes.plan()
        guard let kept = plan.kept else {
            return L("There's no game of {hero}'s, so none is deleted: three level {level} heroes are added, one of each class, and one who has beaten the game.", ["hero": TestHeroes.keptName, "level": GameSession.levelCap])
        }
        return L("{hero}'s game is kept at level {level}, {count} other games are deleted for good, and a level {level} hero is added for each other class, with one who has beaten the game.", ["hero": kept.hero.name, "count": plan.deleted.count, "level": GameSession.levelCap])
    }

    /// A group of settings: its name over it with a gold rule, as every window's groups are
    /// (`SectionTitle`), and its controls on a plate sunk into the glass (`GlassCard`).
    /// No picture before its name (the user, 2026-11-17: "Remove the icons leading for each section
    /// heading"); `icon` is what each group was given, kept for whoever wants it back.
    private func section<Content: View>(_ title: String, icon _: GameIcon, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(HUDStyle.title(13))
                    .foregroundStyle(HUDStyle.textGold)
                    .fixedSize()
                HUDStyle.gold.opacity(0.3).frame(height: 1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10, content: content)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GlassCard())
        }
    }

    /// A developer switch: on while its part of the world is drawn, kept in `devOff` and in
    /// `GameSettings.devOff`, which the game reads every frame.
    private func devBinding(_ part: String) -> Binding<Bool> {
        Binding(get: { !devOff.split(separator: ",").contains(Substring(part)) }, set: { on in
            var off = Set(devOff.split(separator: ",").map(String.init))
            if on { off.remove(part) } else { off.insert(part) }
            devOff = GameSettings.devParts.filter { off.contains($0) }.joined(separator: ",")
            GameSettings.devOff = off
        })
    }

    /// What each developer switch is called (`GameSettings.devParts`).
    private static func devTitle(_ part: String) -> String {
        switch part {
        case "wind": L("Trees and signs in the wind")
        case "shade": L("Shade under trees and buildings")
        case "grass": L("Tall grass")
        case "water": L("Water ripples, floaters and reflections")
        case "footprints": L("Footprints in snow and sand")
        case "ambience": L("Petals, fireflies and cloud shadows")
        case "lighting": L("Sunbeams, light pools and haze")
        default: part
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}

/// The app's icon, picked (debug flag `iconpicker` for now; the iOS App Designer for Jurgen, 2026-12-08): a
/// grid of the characters (`SeasonalIcon.characters`), each a rounded-square tile with its name under it, the
/// one on the home screen in a gold ring with a check; then a switch for the festive looks, which the seasons
/// put on and take off by themselves (`SeasonalIcon.wanted`). A character whose art isn't in yet is greyed,
/// marked Soon and can't be picked. Light, dark or tinted stays the Home Screen's own choice.
private struct AppIconPicker: View {
    @State private var chosen = SeasonalIcon.character.id
    @State private var festive = SeasonalIcon.festive

    static let tile: CGFloat = 60

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Four across on every phone, SE included (adaptive wrapped the fourth onto a row of its own there).
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: Self.tile + 8), spacing: 4, alignment: .top), count: 4),
                      alignment: .leading, spacing: 12) {
                ForEach(SeasonalIcon.characters) { character in
                    tile(character)
                }
            }
            Hairline()
            Toggle(isOn: Binding(get: { festive }, set: { on in
                festive = on
                SeasonalIcon.choose(festive: on)
            })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Festive icons"))
                    Text(L("Halloween, Christmas, New Year and Easter dress your icon up for a few days, then it goes back."))
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(L("Light, dark or tinted: touch and hold the Home Screen, tap Edit, then Customize."))
                .font(HUDStyle.font(10))
                .foregroundStyle(HUDStyle.textDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ character: SeasonalIcon.Character) -> some View {
        let picked = chosen == character.id
        let radius = Self.tile * 0.225
        return Button {
            chosen = character.id
            SeasonalIcon.choose(character)
        } label: {
            VStack(spacing: 6) {
                SeasonalIcon.tileImage(character, festive: festive)
                    .resizable()
                    .frame(width: Self.tile, height: Self.tile)
                    .saturation(character.ready ? 1 : 0)
                    .opacity(character.ready ? 1 : 0.45)
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    .padding(4)
                    .overlay(RoundedRectangle(cornerRadius: radius + 4, style: .continuous)
                        .strokeBorder(picked ? HUDStyle.gold : .clear, lineWidth: 3))
                    .overlay(alignment: .topTrailing) {
                        if picked {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .black))
                                .foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(HUDStyle.gold))
                                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                                .offset(x: 4, y: -4)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if !character.ready {
                            Text(L("Soon"))
                                .font(HUDStyle.font(10))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.black.opacity(0.55)))
                                .padding(.bottom, 8)
                        }
                    }
                Text(character.title)
                    .font(HUDStyle.font(11))
                    .foregroundStyle(picked ? HUDStyle.textGold : (character.ready ? HUDStyle.text : HUDStyle.textDim))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!character.ready)
        .accessibilityLabel(character.ready ? character.title : L("{name}, coming soon", ["name": character.title]))
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// The app's icon, read-only (Jurgen via the iOS App Designer, 2026-12-08): the one on the home screen now,
/// that the seasons dress it up by themselves (`SeasonalIcon`), and where its light, dark or tinted look is
/// set, the Home Screen's Customize, as iOS keeps that choice and an app can't make it. No picker.
private struct AppIconNote: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(SeasonalIcon.currentTile)
                .resizable()
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Changes with the seasons"))
                    .font(HUDStyle.font(13))
                    .foregroundStyle(HUDStyle.text)
                Text(L("Halloween, Christmas, New Year and Easter dress it up for a few days, then it goes back."))
                    .font(HUDStyle.body(12))
                    .foregroundStyle(HUDStyle.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L("Light, dark or tinted: touch and hold the Home Screen, tap Edit, then Customize."))
                    .font(HUDStyle.body(12))
                    .foregroundStyle(HUDStyle.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Time to choose in a fight: Off, 10, 20 or 30 seconds, as a row of pills.
private struct TurnTimerRow: View {
    @Binding var seconds: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                IconImage(.sword, size: 14)
                    .frame(width: 18)
                Text(L("Time to choose"))
            }
            .accessibilityElement(children: .combine)
            PillChoices(choices: GameSettings.turnTimerChoices, selection: $seconds) { choice in
                choice == 0 ? L("Off") : L("{seconds} s", ["seconds": Int(choice)])
            }
        }
    }
}

/// A row of pills to pick one of a few choices: the chosen one gold.
private struct PillChoices<Value: Hashable>: View {
    let choices: [Value]
    @Binding var selection: Value
    var minimumHeight: CGFloat = 32
    let title: (Value) -> String

    /// Side by side, all as wide, when every name fits whole; else a row that scrolls sideways
    /// (playtesting 2026-10-26: names shouldn't get truncated).
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(filling: true)
            SideScroll {
                row(filling: false)
            }
        }
    }

    private func row(filling: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(choices, id: \.self) { choice in
                let chosen = selection == choice
                Button {
                    selection = choice
                } label: {
                    Text(title(choice))
                        .font(HUDStyle.font(11))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .foregroundStyle(chosen ? PaperInk.fixed(HUDStyle.ink) : HUDStyle.text)
                        .frame(maxWidth: filling ? .infinity : nil, minHeight: minimumHeight)
                        .background(Capsule().fill(chosen ? HUDStyle.gold : HUDStyle.groove))
                        .overlay(Capsule().strokeBorder(HUDStyle.cream.opacity(chosen ? 0 : 0.4), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }
}

/// One kind of sound: its switch, and under it (when it has one) a volume slider that plays a
/// preview when you let go. The slider dims while the sound is switched off.
private struct SoundRow: View {
    let title: String
    let icon: GameIcon?
    @Binding var isOn: Bool
    var volume: Binding<Double>?
    var onRelease: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $isOn) {
                HStack(spacing: 10) {
                    Group {
                        if let icon { IconImage(icon, size: 14) } else { Color.clear }
                    }
                    .frame(width: 18, height: 14)
                    Text(title)
                }
            }
            if let volume {
                HStack(spacing: 10) {
                    Slider(value: volume, in: 0...1, onEditingChanged: { editing in
                        if !editing { onRelease() }
                    })
                    Text("\(Int((volume.wrappedValue * 100).rounded()))%")
                        .font(HUDStyle.font(10))
                        .monospacedDigit()
                        .frame(width: 38, alignment: .trailing)
                }
                .padding(.leading, 28)
                .disabled(!isOn)
                .opacity(isOn ? 1 : 0.4)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L("{title} volume", ["title": title]))
                .accessibilityValue(L("{percent} percent", ["percent": Int((volume.wrappedValue * 100).rounded())]))
            }
        }
    }
}
