import SwiftUI

/// Fairyland Online's target frame for another adventurer you're standing next to: who they are,
/// how strong, and what you can do (befriend, invite to your party, friend or not, ask to join
/// theirs, or duel in danger zones, where a beaten adventurer drops everything they carry). They
/// don't always say yes.
struct AdventurerCard: View {
    let coordinator: GameCoordinator
    let adventurer: Adventurer
    /// At least as wide as the HUD's buttons under it, to the menu button's right edge (the user,
    /// 2026-11-16), and as wide as its own content.
    var width: CGFloat = 0

    private var session: GameSession { coordinator.session }

    var body: some View {
        let content = session.content
        let danger = coordinator.currentLand.danger == true
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                // Their picture opens their stats.
                Button { coordinator.open(.profile(.adventurer(adventurer))) } label: {
                    avatar
                        // Keep their companion on the corner, shown as its own species sprite.
                        .overlay(alignment: .bottomTrailing) {
                            if let pet = adventurer.petSpecies.flatMap(content.monster) {
                                SpriteImage(art: pet.art, size: 24).offset(x: 10, y: 4)
                            }
                        }

                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("{name}'s stats", ["name": adventurer.name]))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(adventurer.name)
                            .foregroundStyle(Color(uiColor: adventurer.hostile ? Crowd.hostileColor : Crowd.adventurerColor))
                        // Computer-run for now, and says so.
                        NameBadge(badge: .bot)
                        Text(L("Lv {level}", ["level": adventurer.level])).foregroundStyle(HUDStyle.gold)
                        if session.isFriend(adventurer) {
                            IconImage(.heart, size: 12).foregroundStyle(HUDStyle.hp)
                        }
                    }
                    .font(HUDStyle.font(13))
                    Text("\(content.appearanceRace(adventurer.raceID).name) · \(content.classDef(adventurer.classID).name)")
                        .font(HUDStyle.font(10))
                        .foregroundStyle(HUDStyle.cream)
                    // Travelling with friends, as you do with your party.
                    if session.nearbyGroupSize > 1 {
                        Text(L("In a party of {count}", ["count": session.nearbyGroupSize])).font(HUDStyle.font(10)).foregroundStyle(HUDStyle.dim)
                    }
                }
            }
            // No HP bar, nor their companion's name: both are on their profile, a tap on their face
            // away; the companion shows at their feet (the user, 2026-11-16).
            // What you can do, on one row, each as wide as its word (the user, 2026-11-16: "The buttons
            // should be on one row. Trade should be the last one", then "Make the buttons auto width
            // instead of the same width, so then this card can be a bit less wide").
            HStack(spacing: 6) {
                if adventurer.hostile {
                    Text(L("Looking for trouble!")).font(HUDStyle.font(10)).foregroundStyle(Color(uiColor: Crowd.hostileColor))
                } else if !session.isFriend(adventurer) {
                    Button { coordinator.befriend(adventurer) } label: { word(L("Befriend")) }
                        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                }
                // Anyone can come along, friend or not (playtesting 2026-10-26).
                if !adventurer.hostile, !session.isInParty(adventurer), !session.partyIsFull {
                    Button { coordinator.invite(adventurer) } label: { word(L("Invite")) }
                        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
                }
                if danger, session.canChallenge(adventurer) {
                    Button { coordinator.challenge(adventurer) } label: { word(L("Duel")) }
                        .buttonStyle(PixelButtonStyle(tint: Color(red: 1, green: 0.55, blue: 0.5), compact: true))
                }
                if !adventurer.hostile {
                    Button { coordinator.trade(with: adventurer) } label: { word(L("Trade")) }
                        .buttonStyle(PixelButtonStyle(compact: true))
                }
            }
            // In a party, only whoever leads it takes up a duel, for them all.
            if danger, !session.canChallenge(adventurer), let leader = session.nearbyLeader {
                Text(L("To duel this party, challenge its leader, {name}.", ["name": leader.name]))
                    .font(HUDStyle.font(10)).foregroundStyle(HUDStyle.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Why there's no Invite.
            if !adventurer.hostile, !session.isInParty(adventurer), session.partyIsFull {
                Text(L("Your party is full")).font(HUDStyle.font(10)).foregroundStyle(HUDStyle.dim)
            }
            // Travelling with friends: ask whoever leads to let you join them, and follow them about.
            if !adventurer.hostile, session.nearbyGroupSize > 1, session.joinedParty == nil {
                Button { coordinator.askToJoin(adventurer) } label: { word(L("Ask to join their party")) }
                    .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, compact: true))
            }
        }
        .padding(10)
        .frame(minWidth: width, alignment: .leading)
        .fixedSize()
        .background(HUDStyle.panel)
    }

    @ViewBuilder
    private var avatar: some View {
        let id = session.artID(for: adventurer)
        if let portrait = ArtLibrary.shared.botAvatar(id) {
            AvatarImage(image: portrait, size: 46, inset: 0)
                .background(Circle().fill(HUDStyle.portrait))
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(HUDStyle.bevel, lineWidth: 1.5))
        } else {
            SpriteImage(art: id, size: 46)
                .background(Circle().fill(.white.opacity(0.08)))
        }
    }

    /// A button's word, without an icon so three fit side by side: on one line, shrinking a little
    /// in a longer language rather than wrapping.
    private func word(_ text: String) -> some View {
        Text(text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .allowsTightening(true)
    }
}
