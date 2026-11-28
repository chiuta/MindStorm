import XCTest
@testable import MindStorm

final class LogicTests: XCTestCase {
    func testSessionJsonRoundTrip() {
        var s = Session(id: "a", title: "T", createdAt: 1000, lang: "ro")
        s.participants = [Participant(id: "p", name: "Ana")]
        s.notes = [Note(id: "n", atMs: 5, text: "salut", speakerId: "p", importance: .important, kind: .decision, tags: ["x"], starred: true, createdAt: 1)]
        s.refineQueue = ["a.wav|0"]
        let back = SessionJson.fromJson(SessionJson.toJson(s))
        XCTAssertEqual(back, s)
    }

    func testVoiceCommandEnglish() {
        let r = VoiceCommands.parse("mark trial idea ship a pilot", "en")
        XCTAssertTrue(r.isCommand)
        XCTAssertEqual(r.importance, .trial)
        XCTAssertEqual(r.text, "ship a pilot")
    }

    func testPlainSentenceIsNotCommand() {
        XCTAssertFalse(VoiceCommands.parse("we met yesterday", "en").isCommand)
    }

    func testZipStartsWithLocalHeader() {
        let z = Zip.build([("a.txt", Data("hi".utf8))])
        XCTAssertEqual(Array(z.prefix(4)), [0x50, 0x4B, 0x03, 0x04])
    }

    func testMarkdownHasSections() {
        var s = Session(id: "a", title: "Titlu", createdAt: 0)
        s.notes = [Note(id: "1", atMs: 0, text: "hotărâm X", importance: .important, kind: .decision)]
        let md = Report.markdown(s)
        XCTAssertTrue(md.contains("Titlu"))
        XCTAssertTrue(md.contains("hotărâm X"))
    }

    func testCutPointPicksQuietSpot() {
        var a = [Float](repeating: 0.5, count: 16000 * 10)
        for i in (16000 * 4)..<(16000 * 5) { a[i] = 0 }
        let c = Refine.cutPoint(a, a.count, tail: 16000 * 8)
        XCTAssertTrue(c >= 16000 * 4 && c <= 16000 * 5 + 1)
    }
}
