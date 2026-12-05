import SwiftUI

/// The three paths presented by Meadowbrook's guild masters, in banner order.
enum GuildPath: String, CaseIterable {
    case fighter, mage, tamer

    var icon: GameIcon {
        switch self {
        case .fighter: .shield
        case .mage: .wand
        case .tamer: .paw
        }
    }

    func banner(selected: Bool) -> String {
        "GuildBanner" + rawValue.capitalized + (selected ? "Selected" : "Idle")
    }
}

struct GuildWindow: View {
    let session: GameSession
    let npc: NPCDef
    let localPath: GuildPath
    let onClose: () -> Void

    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 15
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var preview: GuildPath?
    @State private var confirming = false
    @State private var showsSkills = false
    @State private var reply: String?

    private var selected: GuildPath { preview ?? localPath }
    private var classDef: ClassDef { session.content.classDef(selected.rawValue) }
    private var master: NPCDef? { master(for: selected) }

    private func master(for path: GuildPath) -> NPCDef? {
        if path == localPath { return npc }
        return session.content.maps.lazy.compactMap { map in
            map.npcs?.first { $0.role == .guild && $0.classId == path.rawValue }
        }.first
    }

    // The approved guild window uses parchment by day and a dark walnut pane in the other look.
    private let paper = LinearGradient(colors: [
        .adaptive(light: Color(red: 1, green: 0.95, blue: 0.85), dark: Color(red: 0.27, green: 0.22, blue: 0.22)),
        .adaptive(light: Color(red: 0.95, green: 0.87, blue: 0.72), dark: Color(red: 0.20, green: 0.16, blue: 0.17))
    ], startPoint: .topLeading, endPoint: .bottomTrailing)
    private let text = Color.adaptive(light: Color(red: 0.22, green: 0.18, blue: 0.23), dark: HUDStyle.cream)
    private let secondary = Color.adaptive(light: Color(red: 0.36, green: 0.26, blue: 0.25),
                                           dark: Color(red: 0.92, green: 0.82, blue: 0.75))
    private let rule = Color.adaptive(light: Color(red: 0.79, green: 0.70, blue: 0.56),
                                      dark: Color(red: 0.51, green: 0.41, blue: 0.34))

    var body: some View {
        GeometryReader { screen in
            let sideBySide = screen.size.width >= 590 && screen.size.width > screen.size.height && !dynamicTypeSize.isAccessibilitySize
            let width = min(max(1, screen.size.width - 24), sideBySide ? 806 : 428)
            ZStack {
                Color.black.opacity(0.27).ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    WindowTitle(L("Guild"), leadingInset: 38, onClose: onClose)
                    FitOrScroll {
                        layout(width: width - 2 * HUDStyle.windowInset, sideBySide: sideBySide)
                            .padding(.horizontal, HUDStyle.windowInset)
                            .padding(.vertical, 16)
                    }
                }
                .foregroundStyle(text)
                .background(paper)
                .gameWindow()
                .popIn()
                .frame(width: width)
                .padding(.vertical, 12)
                .accessibilityAddTraits(.isModal)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func layout(width: CGFloat, sideBySide: Bool) -> some View {
        let bannerRoom = sideBySide ? (width - 33) * 0.48 : width
        let bannerWidth = min(96, max(1, floor((bannerRoom - 12) / 3)))
        return Group {
            if sideBySide {
                HStack(spacing: 16) {
                    banners(width: bannerWidth).frame(width: bannerRoom)
                    details
                        .padding(.leading, 16)
                        .overlay(alignment: .leading) { Rectangle().fill(rule).frame(width: 1).accessibilityHidden(true) }
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    banners(width: bannerWidth).frame(maxWidth: .infinity)
                    Rectangle().fill(rule).frame(height: 1).accessibilityHidden(true)
                    details
                }
            }
        }
    }

    private func banners(width: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(GuildPath.allCases, id: \.self) { path in
                let name = session.content.classDef(path.rawValue).name
                let isSelected = path == selected
                Button {
                    guard path != selected else { return }
                    SoundEffects.shared.play(.tap, volume: 0.7)
                    preview = path
                    confirming = false
                    showsSkills = false
                } label: {
                    VStack(spacing: 4) {
                        Image(path.banner(selected: isSelected))
                            .resizable()
                            .interpolation(.none)
                            .frame(width: width, height: width * 154 / 96)
                            .overlay(alignment: .top) {
                                if let master = master(for: path) {
                                    let mapID = session.content.home(ofNPC: master.id)?.id ?? session.data.mapID
                                    Image(uiImage: ArtLibrary.shared.npcDoll(master, mapID: mapID))
                                        .resizable()
                                        .interpolation(.none)
                                        .scaledToFit()
                                        .frame(width: width * 80 / 96, height: width * 80 / 96)
                                        .padding(.top, width * 10 / 96)
                                        .accessibilityHidden(true)
                                }
                            }
                            .overlay(alignment: .top) {
                                if !dynamicTypeSize.isAccessibilitySize {
                                    Text(name)
                                        .font(HUDStyle.font(13))
                                        .foregroundStyle(Color(red: 0.25, green: 0.17, blue: 0.24))
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.75)
                                        .frame(width: width * 78 / 96, height: width * 29 / 96)
                                        .padding(.top, width * 86 / 96)
                                }
                            }
                            .padding(.top, isSelected ? 0 : 3)
                            .padding(.bottom, isSelected ? 3 : 0)
                        if dynamicTypeSize.isAccessibilitySize {
                            Text(name)
                                .font(.subheadline.bold())
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(width: width, alignment: .top)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("guild.banner." + path.rawValue)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                IconImage(selected.icon, size: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(classDef.name).font(HUDStyle.title(titleSize)).accessibilityAddTraits(.isHeader)
                    if let guild = classDef.guild {
                        Text(master.map { "\($0.name) · \(guild)" } ?? guild)
                            .font(HUDStyle.font(bodySize * 0.85))
                            .foregroundStyle(secondary)
                    }
                }
            }
            Text(classDef.description).font(HUDStyle.body(bodySize))
            skillDisclosure
            status
            ErrandPanel(session: session, npcID: npc.id, reply: $reply)
            if let reply {
                Text(reply).font(HUDStyle.body(bodySize))
            } else if selected == localPath, session.data.hero.classID != "novice" {
                Text(npc.greeting)
                    .font(HUDStyle.body(bodySize * 0.85))
                    .foregroundStyle(secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var skillDisclosure: some View {
        DisclosureGroup(isExpanded: $showsSkills) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(classDef.skills, id: \.skill) { unlock in
                    if let skill = session.content.skill(unlock.skill) {
                        Text(L("{skill} (Lv {level})", ["skill": skill.name, "level": unlock.level]))
                            .font(HUDStyle.font(bodySize * 0.85))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 4)
        } label: {
            Text(L("Skills"))
                .font(HUDStyle.font(bodySize * 0.9))
                .frame(minHeight: 44, alignment: .leading)
        }
        .tint(secondary)
        .foregroundStyle(secondary)
    }

    @ViewBuilder
    private var status: some View {
        let heroClass = session.data.hero.classID
        if heroClass == selected.rawValue, selected == localPath {
            statusText(L("Welcome back, {className}!", ["className": classDef.name]))
            lessons
        } else if heroClass != "novice" {
            statusText(L("You've already chosen the path of the {className}.", ["className": session.heroClass.name]))
        } else if !session.canChooseClass {
            statusText(L("Come back when you reach level {level}.", ["level": session.content.classChoiceLevel]))
        } else if selected != localPath {
            if let master, let guild = classDef.guild {
                statusText(L("Speak to {master} at the {guild} to join.", ["master": master.name, "guild": guild]))
            }
        } else if confirming {
            statusText(L("This choice is permanent. Sure?"))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    confirmButton
                    cancelButton
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 8) {
                    confirmButton
                    cancelButton
                }
            }
        } else {
            Button {
                confirming = true
            } label: {
                Text(L("Join and become a {className}", ["className": classDef.name]))
                    .frame(minHeight: 26)
            }
            .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
            .accessibilityIdentifier("guild.join")
        }
    }

    private func statusText(_ message: String) -> some View {
        Text(message).font(HUDStyle.font(bodySize * 0.9)).foregroundStyle(secondary)
    }

    private var confirmButton: some View {
        Button {
            guard confirming, selected == localPath, session.canChooseClass else { return }
            let path = classDef
            session.chooseClass(path.id)
            session.save()
            reply = L("Welcome to the {guild}, {className}! Your new skills await.",
                      ["guild": path.guild ?? L("guild"), "className": path.name])
            confirming = false
        } label: {
            Text(L("Yes, become a {className}", ["className": classDef.name]))
                .frame(minHeight: 26)
        }
        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold))
        .accessibilityIdentifier("guild.confirm")
    }

    private var cancelButton: some View {
        Button {
            confirming = false
        } label: {
            Text(L("Not yet")).frame(minHeight: 26)
        }
        .buttonStyle(PixelButtonStyle())
        .accessibilityIdentifier("guild.cancel")
    }

    /// What your guild master teaches you: every skill your level has unlocked and you've still to
    /// learn, a skill point each (playtesting 2026-11-02: "learning new skills should go through your
    /// guild"). NEW on those a level has just unlocked.
    @ViewBuilder
    private var lessons: some View {
        let learnable = session.learnableSkills
        let points = session.unspentSkillPoints
        if learnable.isEmpty {
            Text(L("You know every skill your level allows. Come back when you've grown."))
                .font(HUDStyle.font(11))
                .foregroundStyle(secondary)
        } else {
            Text(points == 0 ? L("You need a skill point to learn one: you earn one every five levels.")
                 : (points == 1 ? L("1 skill point to spend") : L("{count} skill points to spend", ["count": points])))
                .font(HUDStyle.font(11))
                .foregroundStyle(secondary)
            ForEach(learnable) { skill in
                HStack(spacing: 8) {
                    SkillIcon(skill: skill, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(skill.name).font(HUDStyle.font(12))
                            if session.isNewSkill(skill.id) {
                                Text(L("NEW"))
                                    .font(HUDStyle.font(10))
                                    .foregroundStyle(HUDStyle.ink)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(HUDStyle.gold))
                            }
                        }
                        if let description = skill.description {
                            Text(description)
                                .font(HUDStyle.body(10))
                                .foregroundStyle(secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                    Button(L("Learn")) {
                        session.learnSkill(skill.id)
                        session.save()
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                    .disabled(points == 0)
                    .opacity(points == 0 ? 0.5 : 1)
                }
            }
        }
    }
}
