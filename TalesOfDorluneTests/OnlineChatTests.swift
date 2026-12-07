import Foundation
import Testing
@testable import TalesOfDorlune

/// Chat with real players over Stream (`OnlineChat`): who you are, where two players whisper, and that
/// unit tests never go online.
@MainActor
struct OnlineChatTests {
    /// Two players whisper in one channel whoever starts, its id within Stream's 64 characters.
    @Test func twoPlayersShareOneWhisperChannel() {
        let a = OnlineChat.userID(slot: "3F2504E0-4F89-11D3-9A0C-0305E82C3301")
        let b = "p-demo-mira"
        let one = OnlineChat.whisperChannel(a, b), other = OnlineChat.whisperChannel(b, a)
        #expect(one == other)
        #expect(one.count <= 64)
        #expect(one.hasPrefix("dm-"))
        #expect(OnlineChat.whisperChannel(a, "p-someone-else") != one)
    }

    /// One player per hero on this phone, the same every launch, in characters Stream takes.
    @Test func eachHeroIsOnePlayer() {
        let first = OnlineChat.userID(slot: "slot-1"), again = OnlineChat.userID(slot: "slot-1")
        #expect(first == again)
        #expect(OnlineChat.userID(slot: "slot-2") != first)
        #expect(first.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
        #expect(first.count <= 64)
    }

    /// Unit tests never sign in.
    @Test func testsStayOffline() {
        #expect(OnlineChat.apiKey == nil)
    }

    /// A real player's line keeps the time it was said, and has no BOT badge.
    @Test func aPlayersLineKeepsItsTime() {
        let session = GameSession.newGame(name: "Tester", raceID: "human")
        let said = Date(timeIntervalSince1970: 1_800_000_000)
        session.postChat("Hi!", from: "Mira", kind: .player, onlineID: "p-demo-mira", onlineName: "Mira", at: said)
        let line = session.chat.first { $0.onlineID == "p-demo-mira" }
        #expect(line?.time == said)
        #expect(line?.badge == nil)
    }

    /// What was said before you came goes in at its time, so the chat still reads oldest to newest.
    @Test func earlierLinesGoInAtTheirTime() {
        let session = GameSession.newGame(name: "Tester", raceID: "human")
        session.postChat("Hello all", from: "Tester", kind: .you)
        session.postChat("Earlier", from: "Mira", kind: .player, onlineID: "p-demo-mira", onlineName: "Mira",
                         at: Date().addingTimeInterval(-600))
        let times = session.chat.map(\.time)
        #expect(times == times.sorted())
        #expect(session.chat.last?.text == "Hello all")
    }
}
