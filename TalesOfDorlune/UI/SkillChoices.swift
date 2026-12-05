import SwiftUI

/// New skills to learn and known skills to raise, each for one skill point: a grid of their tiles
/// (playtesting 2026-10-24: "show them as thumbnails, and when you tap on them you can increase the
/// level"), and under it the one tapped, to learn, raise or cast. Used on the Character screen and the
/// Level Up card after a battle.
struct SkillChoices: View {
    let session: GameSession
    /// The skill tapped, shown under the grid; until one is, the first new one, else the first known.
    @State private var selected: String?

    private static let columns = [GridItem(.adaptive(minimum: 62, maximum: 86), spacing: 8, alignment: .top)]

    /// On the Level Up card: the grid and its hint scroll in this much room, and the skill tapped stays
    /// under them, its Learn or raise button always in sight (playtesting 2026-10-31: "Because the button
    /// is hidden I keep hitting the decide later button"). Nil: all of it in one column, as the Character
    /// screen's scroll view holds it.
    var gridHeight: CGFloat? = nil
    /// Whose skills: the hero's (nil) or a companion's, by its id (the Companions page: playtesting
    /// 2026-11-01, "When they level up we should also be able to choose their skills").
    var owner: UUID? = nil
    /// In groups (the Character screen's Skills page): what you know on a plate of its own under its
    /// name and count, what's still to learn on another, with where to learn it (the user, 2026-11-11:
    /// "Make improvements to the skills and titles"; every window's content in groups, 0.9.76).
    var grouped = false

    var body: some View {
        let learnable = session.learnableSkills(owner: owner)
        let known = session.knownSkills(owner: owner)
        // Your hero's new skills are learned at the guild, so what you know comes first here; a
        // skill a level just unlocked is shown first, to say where to learn it.
        let first = owner == nil
            ? learnable.first { session.isNewSkill($0.id) } ?? known.first ?? learnable.first
            : learnable.first ?? known.first
        let shown = selected.flatMap { id in (learnable + known).first { $0.id == id } } ?? first
        VStack(alignment: .leading, spacing: 10) {
            if let gridHeight {
                ScrollView {
                    grid(learnable: learnable, known: known, shown: shown)
                        .padding(.top, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
                // As tall as the grid, up to `gridHeight`; less on a phone on its side, where it gives
                // way first so the skill tapped and its button still show.
                .frame(maxHeight: gridHeight)
                .layoutPriority(-1)
            } else if grouped {
                groups(learnable: learnable, known: known, shown: shown)
            } else {
                grid(learnable: learnable, known: known, shown: shown)
            }
            if let shown {
                SkillDetail(session: session, skill: shown, isNew: learnable.contains { $0.id == shown.id }, owner: owner)
                    .id(shown.id)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: shown?.id)
    }

    /// The tiles still to learn: a companion's first, your hero's last, greyed (learned at the guild).
    @ViewBuilder
    private func toLearn(_ learnable: [SkillDef], shown: SkillDef?) -> some View {
        ForEach(learnable) { skill in
            SkillTileButton(session: session, skill: skill, isNew: true, isSelected: skill.id == shown?.id, owner: owner,
                            showsColumn: grouped) { selected = skill.id }
        }
    }

    /// The tiles (a companion's new skills first, your hero's after what you know), and under them
    /// how to reorder.
    @ViewBuilder
    private func grid(learnable: [SkillDef], known: [SkillDef], shown: SkillDef?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 10) {
                if owner != nil { toLearn(learnable, shown: shown) }
                knownTiles(known, shown: shown)
                if owner == nil { toLearn(learnable, shown: shown) }
            }
            if known.count > 1 { reorderHint }
        }
    }

    /// The skills you know, each held and dragged to reorder.
    @ViewBuilder
    private func knownTiles(_ known: [SkillDef], shown: SkillDef?) -> some View {
        ForEach(Array(known.enumerated()), id: \.element.id) { index, skill in
            SkillTileButton(session: session, skill: skill, isNew: false, isSelected: skill.id == shown?.id, owner: owner,
                            showsColumn: grouped) { selected = skill.id }
                // Held and dragged onto another, it takes that one's place: your order is the
                // battle row's (`GameSession.heroSkills`).
                .draggable(skill.id) { SkillIcon(skill: skill, size: 54) }
                .dropDestination(for: String.self) { ids, _ in
                    guard let id = ids.first else { return false }
                    return move(id, onto: skill.id)
                }
                .accessibilityAction(named: L("Move earlier")) {
                    if index > 0 { move(skill.id, onto: known[index - 1].id) }
                }
                .accessibilityAction(named: L("Move later")) {
                    if index + 1 < known.count { move(skill.id, onto: known[index + 1].id) }
                }
        }
    }

    /// How to reorder, under the tiles you know.
    private var reorderHint: some View {
        Text(owner == nil ? L("Hold a skill and drag it to reorder. In battle the first ones are buttons of their own; the rest wait behind More.")
             : L("Hold a skill and drag it to reorder: in battle its row shows them in this order."))
            .font(HUDStyle.font(10))
            .foregroundStyle(HUDStyle.dim)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// `grouped`: what you know, under its name and count on a plate sunk into the glass
    /// (`GlassCard`), then what's still to learn on another, with where to learn it.
    @ViewBuilder
    private func groups(learnable: [SkillDef], known: [SkillDef], shown: SkillDef?) -> some View {
        if !known.isEmpty {
            SectionTitle(text: L("Known"), detail: "\(known.count)")
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 10) {
                    knownTiles(known, shown: shown)
                }
                if known.count > 1 { reorderHint }
            }
            .padding(12)
            .background(GlassCard())
        }
        if !learnable.isEmpty {
            SectionTitle(text: L("To learn"), detail: "\(learnable.count)")
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 10) {
                    toLearn(learnable, shown: shown)
                }
                if owner == nil {
                    // Your hero's new skills come from the guild master (greyed till then).
                    Text(L("New skills are learned at your guild, a skill point each. {hint}", ["hint": session.guildHint]))
                        .font(HUDStyle.body(10))
                        .foregroundStyle(HUDStyle.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(12)
            .background(GlassCard())
        }
    }

    @discardableResult
    private func move(_ id: String, onto target: String) -> Bool {
        let moved = withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { session.moveSkill(id, onto: target, owner: owner) }
        if moved { session.save() }
        return moved
    }
}

/// "Bash (12 MP)": a skill's name with what it costs.
private func skillTitle(_ skill: SkillDef, mp: Int) -> Text {
    Text(skill.name) + Text(L(" ({cost} MP)", ["cost": mp])).foregroundStyle(HUDStyle.mp)
}

/// A skill's tile in the grid: its icon, its level under it, a gold plus when a point would raise
/// it, ringed in gold while it's the one shown below. One still to learn: a companion's wears NEW;
/// your hero's is greyed (learned at the guild), NEW only while a level-up has just unlocked it
/// (`GameSession.isNewSkill`).
private struct SkillTileButton: View {
    let session: GameSession
    let skill: SkillDef
    let isNew: Bool
    let isSelected: Bool
    /// Whose skill: the hero's (nil) or a companion's (`SkillChoices.owner`).
    let owner: UUID?
    /// Its level as a column of sockets over it (`SkillGauge(upright:)`): on the Skills page (the user,
    /// 2026-12-05, after Kingdom Rush Origins' hero skills). One still to learn has its sockets empty.
    var showsColumn = false
    let onTap: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        let level = session.skillLevel(skill.id, owner: owner)
        let mastered = !isNew && level >= GameSession.maxSkillLevel
        let atGuild = isNew && owner == nil
        let canRaise = session.unspentSkillPoints(owner: owner) > 0 && (isNew ? !atGuild : level < GameSession.skillLevelCap)
        let tag: String? = !isNew ? L("Lv {level}", ["level": level])
            : (!atGuild || session.isNewSkill(skill.id) ? L("NEW") : nil)
        Button(action: onTap) {
            VStack(spacing: 4) {
                if showsColumn {
                    // Upright, five sockets of two levels each; on its side, one a level.
                    SkillGauge(level: isNew ? 0 : level, upright: true,
                               sockets: verticalSizeClass == .compact ? GameSession.maxSkillLevel : 5)
                        .saturation(atGuild ? 0.15 : 1)
                        .opacity(atGuild ? 0.55 : 1)
                        .padding(.bottom, 6)
                }
                SkillIcon(skill: skill, size: 54)
                    .saturation(atGuild ? 0.15 : 1)
                    .opacity(atGuild ? 0.55 : 1)
                    .overlay {
                        RoundedRectangle(cornerRadius: 54 * 0.26 + 4)
                            .strokeBorder(isSelected ? HUDStyle.gold : .clear, lineWidth: 2.5)
                            .padding(-4)
                    }
                    .shadow(color: isSelected || mastered ? HUDStyle.gold.opacity(0.6) : .clear, radius: 5)
                    .overlay(alignment: .topTrailing) {
                        if canRaise {
                            IconImage(.plus, size: 11)
                                .foregroundStyle(HUDStyle.ink)
                                .frame(width: 19, height: 19)
                                .background(Circle().fill(HUDStyle.gold))
                                .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                                .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
                                .offset(x: 6, y: -6)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if let tag {
                            Text(tag)
                                .font(HUDStyle.font(9))
                                .foregroundStyle(HUDStyle.ink)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(isNew || mastered ? HUDStyle.gold : HUDStyle.cream))
                                .overlay(Capsule().strokeBorder(.white.opacity(0.8), lineWidth: 1))
                                .fixedSize()
                                .offset(y: 7)
                        }
                    }
                Text(skill.name)
                    .font(HUDStyle.font(10))
                    .foregroundStyle(isSelected ? HUDStyle.gold : (atGuild ? HUDStyle.dim : HUDStyle.cream))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(Text(skill.name + ", " + (tag ?? session.guildHint)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The skill tapped in the grid: what it does and costs, how far it's grown, and Learn, raise it a
/// level for a point, or (a field spell) Cast it here.
private struct SkillDetail: View {
    let session: GameSession
    let skill: SkillDef
    let isNew: Bool
    /// Whose skill: the hero's (nil) or a companion's (`SkillChoices.owner`).
    let owner: UUID?

    var body: some View {
        let level = isNew ? 1 : session.skillLevel(skill.id, owner: owner)
        let points = session.unspentSkillPoints(owner: owner)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                SkillIcon(skill: skill, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        skillTitle(skill, mp: GameSession.mpCost(of: skill, level: level))
                        if let element = skill.element {
                            ElementBadge(element: element)
                        }
                    }
                    if let description = skill.description {
                        Text(description)
                            .font(HUDStyle.body(10))
                            .foregroundStyle(HUDStyle.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if !isNew { SkillGauge(level: level) }
                Spacer(minLength: 0)
                // Your field spells are cast from here, outside battle.
                if !isNew, owner == nil, skill.kind == .field, let cast = session.onCastField {
                    let affordable = session.data.hero.mp >= GameSession.mpCost(of: skill, level: level)
                    Button(L("Cast")) { cast(skill) }
                        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                        .disabled(!affordable)
                        .opacity(affordable ? 1 : 0.5)
                }
                if isNew, owner == nil {
                    // Your hero learns new skills from the guild master, not here.
                    Text(session.guildHint)
                        .font(HUDStyle.body(10))
                        .foregroundStyle(HUDStyle.gold)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                } else if isNew {
                    Button(L("Learn")) { session.learnSkill(skill.id, owner: owner) }
                        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                        .disabled(points == 0)
                        .opacity(points == 0 ? 0.5 : 1)
                } else if level < GameSession.skillLevelCap {
                    // Up a level for a point: the level it rises to on the button.
                    Button {
                        session.upgradeSkill(skill.id, owner: owner)
                    } label: {
                        HStack(spacing: 4) {
                            IconImage(.plus, size: 12)
                            Text(L("Lv {level}", ["level": level + 1]))
                        }
                    }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                    .disabled(points == 0)
                    .opacity(points == 0 ? 0.5 : 1)
                    .accessibilityLabel(L("Raise {skill} to level {level}", ["skill": skill.name, "level": level + 1]))
                }
            }
        }
        .font(HUDStyle.font(12))
        .padding(12)
        // On a plate sunk into the glass, as every group is, rimmed in gold: the one you tapped.
        .background(GlassCard(gold: true))
    }
}

/// After a battle that levelled you up: spend the new point now, or keep it for later. The same for a
/// companion that grew (`owner`, its id, and its `name`; playtesting 2026-11-02: "If my companion
/// levels up, it should have the same skill level up picker as the hero").
struct LevelUpCard: View {
    let session: GameSession
    let level: Int
    let onDone: () -> Void
    var owner: UUID? = nil
    var name: String? = nil
    /// Skill points just earned from mastery at the level cap (`GameSession.gainMastery`), for a
    /// card of their own in place of a level's (the user, 2026-11-18).
    var mastery = 0

    private var title: String {
        if owner == nil, mastery > 0 {
            return mastery == 1 ? L("You earned a skill point!") : L("You earned {count} skill points!", ["count": mastery])
        }
        guard owner != nil, let name else { return L("Level {level}!", ["level": level]) }
        return L("{name} grew to level {level}!", ["name": name, "level": level])
    }

    private func hint(_ points: Int) -> String {
        guard points > 0 else { return L("All points spent. Good choice!") }
        if owner != nil, let name {
            return points == 1 ? L("{name} has 1 skill point to spend.", ["name": name])
                : L("{name} has {count} skill points to spend.", ["name": name, "count": points])
        }
        return points == 1 ? L("You have 1 skill point. Power up a skill, or learn a new one at your guild.")
            : L("You have {count} skill points. Power up a skill, or learn a new one at your guild.", ["count": points])
    }

    var body: some View {
        let points = session.unspentSkillPoints(owner: owner)
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(title)
                    .font(HUDStyle.title(owner == nil ? 26 : 22))
                    .foregroundStyle(HUDStyle.gold)
                    .multilineTextAlignment(.center)
                Text(hint(points))
                    .font(HUDStyle.body(12))
                    .foregroundStyle(HUDStyle.cream)
                    .multilineTextAlignment(.center)
            }
            // The grid scrolls; the skill tapped stays in sight under it, Learn or raise on it.
            SkillChoices(session: session, gridHeight: 210, owner: owner)
                .foregroundStyle(HUDStyle.cream)
            Button(points > 0 ? L("Decide later") : L("Done"), action: onDone)
                .buttonStyle(PixelButtonStyle(tint: points > 0 ? HUDStyle.cream : HUDStyle.gold))
        }
        .padding(HUDStyle.windowInset)
        .frame(maxWidth: 440)
        // Hugs the list, whose grid scrolls past 210 points, the skill tapped under it.
        .fitHeight()
        .gameWindow()
        // Closing it is Decide later: unspent points wait in the Character menu.
        .windowCloseButton(onDone)
        .popIn()
        .padding(20)
    }
}

/// A skill's progress: ten segments in a little bar that fill as you raise it, warming from bronze
/// through silver to gold, and glowing in rainbow colours once mastered. Past mastery the bar fills
/// again toward the next milestone (`GameSession.skillRank`: Heroic at 20, Epic, Mythic, Legendary at
/// 50) in that milestone's colour, its name and the level under it. Its label sits under it, so the bar
/// fits at the end of a skill's row.
struct SkillGauge: View {
    let level: Int
    /// Upright and with no label: the column of sockets over a skill's tile on the Skills page (the user,
    /// 2026-12-05, after Kingdom Rush Origins' hero skills), filling from the bottom, each dark till its
    /// level is reached.
    var upright = false
    /// The column's width, upright.
    var columnWidth: CGFloat = 32
    /// How many sockets the column has, upright: one a level (10), or 5 on a phone held upright, each
    /// two levels, half-lit at an odd level (the user, 2026-12-05: "max 5 bars per skill").
    var sockets = GameSession.maxSkillLevel

    private var mastered: Bool { level >= GameSession.maxSkillLevel }
    private var rank: Int { GameSession.skillRank(level) }
    /// Past mastery and on the way to the next milestone (or at one, the bar full in its colour).
    private var growing: Bool { level > GameSession.maxSkillLevel }
    private var legendary: Bool { level >= GameSession.skillLevelCap }

    /// Bronze for the first steps, then silver, then gold.
    private func color(for step: Int) -> Color {
        switch step {
        case ...3: Color(red: 0.85, green: 0.55, blue: 0.3)
        case 4...6: Color(red: 0.8, green: 0.85, blue: 0.92)
        default: HUDStyle.gold
        }
    }

    /// The colour of the milestone a growing skill is filling toward (or has just reached).
    private var rankColor: Color {
        let toward = level % 10 == 0 ? rank : rank + 1
        switch toward {
        case 2: return Color(red: 1, green: 0.62, blue: 0.3)       // Heroic, a warm flame
        case 3: return Color(red: 0.75, green: 0.5, blue: 1)       // Epic, violet
        case 4: return Color(red: 1, green: 0.4, blue: 0.5)        // Mythic, crimson
        default: return HUDStyle.gold                              // Legendary
        }
    }

    /// How many of the ten segments are filled.
    private var filled: Int {
        guard growing else { return level }
        return level % 10 == 0 ? 10 : level % 10
    }

    private var label: String {
        if !mastered { return L("Lv {level}/{max}", ["level": level, "max": GameSession.maxSkillLevel]) }
        let name = GameSession.skillRankName(rank) ?? L("Mastered")
        return growing ? L("{rank} Lv {level}", ["rank": name, "level": level]) : name
    }

    private static let rainbow = [Color(red: 1, green: 0.45, blue: 0.45), Color(red: 1, green: 0.8, blue: 0.35),
                                  Color(red: 0.5, green: 0.9, blue: 0.5), Color(red: 0.45, green: 0.75, blue: 1),
                                  Color(red: 0.75, green: 0.55, blue: 1)]

    var body: some View {
        Group {
            if upright { column } else { bar }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mastered && !growing ? L("Mastered")
                            : growing ? L("{rank}, level {level} of {max}", ["rank": GameSession.skillRankName(rank) ?? L("Mastered"), "level": level, "max": GameSession.skillLevelCap])
                            : L("Level {level} of {max}", ["level": level, "max": GameSession.maxSkillLevel]))
    }

    /// Mastered, and Legendary: the whole gauge shimmers in rainbow colours.
    private var shimmers: Bool { mastered && (!growing || legendary) }

    /// Upright: the ten sockets stacked, the first at the foot, in a dark frame (gold once mastered).
    private var column: some View {
        let count = max(1, min(sockets, GameSession.maxSkillLevel))
        let few = count < GameSession.maxSkillLevel
        return VStack(spacing: few ? 2 : 1.5) {
            ForEach(Array((1...count).reversed()), id: \.self) { index in
                socket(index, of: count, height: few ? 6 : 3.5)
            }
        }
        .padding(2.5)
        .overlay {
            if shimmers {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: Self.rainbow, startPoint: .bottom, endPoint: .top))
                    .opacity(0.75)
                    .blendMode(.screen)
            }
        }
        .background(RoundedRectangle(cornerRadius: 4).fill(HUDStyle.ink.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(mastered ? HUDStyle.gold : .white.opacity(0.3), lineWidth: 1))
        .shadow(color: mastered ? (growing && !legendary ? rankColor : HUDStyle.gold).opacity(0.7) : .clear, radius: 4)
    }

    /// One socket of `count`, the first at the foot, standing for its share of the ten levels: lit in
    /// gold with a subtle glow, paler at its top (the user, 2026-12-05, after Kingdom Rush Origins'
    /// trained levels), a rank's colour past mastery; part lit from the left when only part of its
    /// share is reached (half, at an odd level of five sockets); else sunk and dark.
    private func socket(_ index: Int, of count: Int, height: CGFloat) -> some View {
        let share = Double(GameSession.maxSkillLevel) / Double(count)
        let lit = min(1, max(0, (Double(filled) - Double(index - 1) * share) / share))
        let width = columnWidth - 5
        let glow = growing ? rankColor : Self.socketGold[1]
        let fill: AnyShapeStyle = growing ? AnyShapeStyle(rankColor)
            : AnyShapeStyle(LinearGradient(colors: Self.socketGold, startPoint: .top, endPoint: .bottom))
        return RoundedRectangle(cornerRadius: 1.2)
            .fill(Color.black.opacity(0.6))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(.white.opacity(0.1))
                    .frame(height: 0.5)
                    .padding(.horizontal, 1.5)
            }
            .overlay(alignment: .leading) {
                if lit > 0 {
                    RoundedRectangle(cornerRadius: 1.2)
                        .fill(fill)
                        .overlay(alignment: .top) {
                            Rectangle()
                                .fill(.white.opacity(0.4))
                                .frame(height: 1)
                                .padding(.horizontal, 1.5)
                        }
                        .frame(width: width * CGFloat(lit))
                        .shadow(color: glow.opacity(0.7), radius: 2.5)
                }
            }
            .frame(width: width, height: height)
    }

    /// A lit socket's gold, top to bottom: pale gold to a warm orange.
    private static let socketGold = [Color(red: 1, green: 0.86, blue: 0.45), Color(red: 1, green: 0.7, blue: 0.2),
                                     Color(red: 0.93, green: 0.55, blue: 0.12)]

    /// Lying down, with its label under it: a skill's row.
    private var bar: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 1.5) {
                ForEach(1...GameSession.maxSkillLevel, id: \.self) { step in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(step <= filled ? (growing ? rankColor : color(for: step)) : Color.white.opacity(0.12))
                        .frame(width: 7, height: 8)
                }
            }
            .padding(2)
            .overlay {
                if shimmers {
                    // Mastered, and Legendary: the whole bar shimmers in rainbow colours.
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: Self.rainbow, startPoint: .leading, endPoint: .trailing))
                        .opacity(0.75)
                        .blendMode(.screen)
                }
            }
            .background(RoundedRectangle(cornerRadius: 3).fill(HUDStyle.ink.opacity(0.8)))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(mastered ? HUDStyle.gold : .white.opacity(0.35), lineWidth: 1))
            .shadow(color: mastered ? (growing && !legendary ? rankColor : HUDStyle.gold).opacity(0.7) : .clear, radius: 4)
            Text(label)
                .font(HUDStyle.font(10))
                .foregroundStyle(mastered ? HUDStyle.gold : HUDStyle.cream)
        }
    }
}
