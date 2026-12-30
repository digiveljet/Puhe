import XCTest
@testable import Puhu

final class DictionaryTests: XCTestCase {
    private let dictionary = [
        DictionaryEntry(written: "Supabase", heard: "superbase"),
        DictionaryEntry(written: "Claude Code"),
        DictionaryEntry(written: "Puhu"),
        DictionaryEntry(written: "C++", heard: "see plus plus"),
    ]

    func testReplacesWhatWasHeard() {
        XCTAssertEqual(dictionary.apply(to: "Deploy the Superbase functions."), "Deploy the Supabase functions.")
        XCTAssertEqual(dictionary.apply(to: "Written in see plus  plus, mostly."), "Written in C++, mostly.")
    }

    func testFixesCaseOfTheWordItself() {
        XCTAssertEqual(dictionary.apply(to: "Open claude code and puhu."), "Open Claude Code and Puhu.")
    }

    func testLeavesLongerWordsAlone() {
        XCTAssertEqual(dictionary.apply(to: "Puhuin pitkään, puhuja lähti."), "Puhuin pitkään, puhuja lähti.")
        XCTAssertEqual([DictionaryEntry(written: "Ä", heard: "a")].apply(to: "äa a"), "äa Ä")
    }

    func testEntriesNeverRewriteEachOther() {
        let chain = [DictionaryEntry(written: "b", heard: "a"), DictionaryEntry(written: "c", heard: "b")]
        XCTAssertEqual(chain.apply(to: "a b"), "b c")
        let overlap = [DictionaryEntry(written: "X", heard: "code"), DictionaryEntry(written: "Claude Code")]
        XCTAssertEqual(overlap.apply(to: "claude code, code"), "Claude Code, X")
    }

    func testSpecialCharactersAreWrittenLiterally() {
        XCTAssertEqual([DictionaryEntry(written: "$1 \\0", heard: "price")].apply(to: "The price."), "The $1 \\0.")
    }

    func testDecomposedLettersMatch() {
        XCTAssertEqual([DictionaryEntry(written: "Hämäläinen".decomposedStringWithCanonicalMapping)]
            .apply(to: "hämäläinen soitti"), "Hämäläinen soitti")
    }

    func testShortAcronymsDoNotCapitaliseOrdinaryWords() {
        let short = [DictionaryEntry(written: "IT"), DictionaryEntry(written: "US")]
        XCTAssertEqual(short.apply(to: "It works and it's fine, tell us."), "It works and it's fine, tell us.")
        XCTAssertEqual([DictionaryEntry(written: "CSS", heard: "css")].apply(to: "Fix the css."), "Fix the CSS.")
    }

    func testLowercaseWordKeepsItsSentenceCapital() {
        let words = [DictionaryEntry(written: "tilinpäätös", heard: "tili päätös"), DictionaryEntry(written: "npm"),
                     DictionaryEntry(written: "iPhone"), DictionaryEntry(written: "me@example.com", heard: "my email")]
        XCTAssertEqual(words.apply(to: "Tilinpäätös on valmis. Tili päätös myös, Tilinpäätös."),
                       "Tilinpäätös on valmis. Tilinpäätös myös, tilinpäätös.")
        XCTAssertEqual(words.apply(to: "NPM is here. Iphone too. My email is new."),
                       "npm is here. iPhone too. me@example.com is new.")
    }

    func testLoneShortcutDropsTheFullStopTheModelAdds() {
        let email = [DictionaryEntry(written: "me@example.com", heard: "my work email")]
        XCTAssertEqual(email.apply(to: "My work email."), "me@example.com")
        XCTAssertEqual(email.apply(to: "Use my work email."), "Use me@example.com.")
        XCTAssertEqual(email.apply(to: "My work email?"), "me@example.com?")
    }

    func testModelListensOnlyForSpokenWords() {
        let entries = ["Supabase", "Claude Code", "me@example.com", "https://example.com/a", "Main Street 12, 00100 Helsinki"]
        XCTAssertEqual(entries.map { DictionaryEntry(written: $0) }.words, ["Supabase", "Claude Code"])
    }

    func testBlankEntriesDoNothing() {
        let blank = [DictionaryEntry(), DictionaryEntry(written: " ", heard: "the")]
        XCTAssertEqual(blank.apply(to: "the text"), "the text")
        XCTAssertEqual(blank.words, [])
        XCTAssertEqual(blank.map(\.isBlank), [true, false])
    }
}
