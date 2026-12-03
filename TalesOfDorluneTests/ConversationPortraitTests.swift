import Testing
import UIKit
@testable import TalesOfDorlune

/// Every speaker the conversation window shows big has a picture: every townsperson (a paused dwarf by
/// their human look) and every boss (the user, 2026-12-02: 38 new portraits, so none falls back to the
/// walking sprite). Chests, waystones and stairs aren't people and have none.
@MainActor
struct ConversationPortraitTests {
    @Test func everySpeakerHasAPortrait() {
        let things: Set<NPCRole> = [.chest, .waystone, .stairs]
        var missing: [String] = []
        var bosses = 0
        for map in Content.shared.maps {
            for npc in map.npcs ?? [] where !things.contains(npc.role) {
                guard let image = ArtLibrary.shared.npcConversationPortrait(npc.art) else {
                    missing.append("\(map.id)/\(npc.name) (\(npc.art))")
                    continue
                }
                #expect(image.size.width > 0 && image.size.height > 0, "\(npc.name): empty portrait")
                if npc.role == .boss { bosses += 1 }
            }
        }
        #expect(missing.isEmpty, "No portrait for: \(missing.joined(separator: ", "))")
        #expect(bosses >= 16, "Only \(bosses) bosses have a portrait")
    }
}
