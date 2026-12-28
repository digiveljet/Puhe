import FluidAudio
import XCTest
@testable import Puhe

final class ParagraphsTests: XCTestCase {
    /// Tokens as the model times them: each lasts until the next one, and a full stop comes just before the next word.
    private func split(_ tokens: [(String, TimeInterval)], text: String? = nil) -> [String] {
        let timings = tokens.enumerated().map { i, token in
            TokenTiming(token: token.0, tokenId: i, startTime: token.1,
                        endTime: i + 1 < tokens.count ? tokens[i + 1].1 : token.1 + 0.1, confidence: 1)
        }
        return Paragraphs.split(text ?? tokens.map(\.0).joined().trimmingCharacters(in: .whitespaces), timings: timings)
    }

    func testPauseAfterASentenceStartsAParagraph() {
        XCTAssertEqual(split([(" Rea", 0), ("dy", 0.2), (".", 3.0), (" Next", 3.1), (" week", 3.4), (".", 3.6)]),
                       ["Ready.", "Next week."])
    }

    func testShortPauseAndPauseInsideASentenceDoNot() {
        XCTAssertEqual(split([(" Ready", 0), (".", 1.2), (" Next", 1.3)]), ["Ready. Next"])
        XCTAssertEqual(split([(" Send", 0), (" it", 0.3), (" to", 5.0), (" Anna", 9.0), (".", 9.2)]), ["Send it to Anna."])
    }

    func testTrailingOffIsNotTheEndOfASentence() {
        XCTAssertEqual(split([(" I", 0), (" think", 0.2), (" um", 0.6), ("...", 3.9), (" we", 4.0), (" go", 4.2), (".", 4.4)]),
                       ["I think um... we go."])
        XCTAssertEqual(split([(" Well", 0), ("...", 3.9), (" we", 4.0), (" go", 4.2)]), ["Well... we go"])
        XCTAssertEqual(split([(" Lasku", 0), (",", 0.5), (" öö", 0.6), (".", 3.9), (" Mikolle", 4.0)]), ["Lasku, öö. Mikolle"])
    }

    func testHesitationInsideAPauseBelongsToTheNextParagraph() {
        XCTAssertEqual(split([(" Done", 0), (".", 1.4), (" Um", 1.5), (",", 3.3), (" next", 3.5), (" week", 3.8)]),
                       ["Done.", "Um, next week"])
        let split = split([(" Valmis", 0), (".", 0.8), (" Ö", 0.9), (".", 3.9), (" Voisitko", 4.0), (" tulla", 4.4), ("?", 4.8)])
        XCTAssertEqual(split, ["Valmis.", "Ö. Voisitko tulla?"])
        XCTAssertEqual(FillerWords.remove(from: split, onFinnishMac: true), ["Valmis.", "Voisitko tulla?"])
        XCTAssertEqual(self.split([(" Um", 0), (".", 3), (" Hi", 3.1), (".", 3.3), (" Uh", 7), (".", 7.2)]), ["Um. Hi. Uh."])
    }

    func testTimingsThatDoNotSpellTheTextAreIgnored() {
        XCTAssertEqual(split([(" Ready", 0), (".", 4), (" Next", 5)], text: "Ready. Next week."), ["Ready. Next week."])
        XCTAssertEqual(Paragraphs.split("Ready. Next.", timings: []), ["Ready. Next."])
    }
}
