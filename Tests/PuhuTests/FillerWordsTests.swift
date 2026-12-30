import XCTest
@testable import Puhu

final class FillerWordsTests: XCTestCase {
    private func check(_ said: String, _ expected: String, line: UInt = #line) {
        XCTAssertEqual(FillerWords.remove(from: [said], onFinnishMac: true), [expected], line: line)
    }

    // The inputs are what the speech model wrote for hesitant speech.
    func testEnglish() {
        check("Um so the feature would be um how would I say? So the all the all the all these words.",
              "So the feature would be how would I say? So the all these words.")
        check("Um, so the feature would be, um, how would I say it?", "So the feature would be how would I say it?")
        check("We need eggs, uh, milk, and um, some bread.", "We need eggs, milk, and some bread.")
        check("Um, yes, um, I don't know.", "Yes, I don't know.")
        check("I think, um. Uh, uhm, we should go, erm.", "I think. We should go.")
        check("I was, uh, thinking that we could uh move the meeting.", "I was thinking that we could move the meeting.")
        check("If you can, um, call me tomorrow.", "If you can, call me tomorrow.")
        check("I think um... we should go.", "I think we should go.")
        check("Really, uh?", "Really?")
        check("I don't I don't know", "I don't know")
    }

    func testFinnish() {
        check("Ö. Voisitko lähettää sen laskun, öö, Mikolle perjantaina?", "Voisitko lähettää sen laskun, Mikolle perjantaina?")
        check("Se on niinku tota, ÖÖH, vähän vaikea juttu.", "Se on niinku tota, vähän vaikea juttu.")
        check("Se on, öö, vaikea.", "Se on vaikea.")
        check("Mä mietin, että se olisi hyvä Ä, idea.", "Mä mietin, että se olisi hyvä idea.")
        check("Suomen kielessä on kirjaimet Å, Ä ja Ö.", "Suomen kielessä on kirjaimet Å, Ä ja Ö.")
    }

    func testUmStaysWhereItIsAWord() {
        check("Äh, ich komme um 8 Uhr, ähm, um das Paket abzuholen.", "Ich komme um 8 Uhr, um das Paket abzuholen.")
        check("Um acht Uhr.", "Um acht Uhr.")
        check("Um momento, por favor, eu quero um café.", "Um momento, por favor, eu quero um café.")
        check("Um café.", "Um café.")
        check("Um 8.", "Um 8.")
    }

    func testEstonianNightStays() {
        XCTAssertEqual(FillerWords.remove(from: ["Öö oli pime ja külm."], onFinnishMac: false), ["Öö oli pime ja külm."])
    }

    func testRealWordsStay() {
        for text in ["Oh, I see. Ah, that explains it.", "Hmm, that is odd.", "Uh-huh, that works. Uh-oh, it broke.",
                     "It is very very good, no no.", "The UM and UH campuses.", "The umbrella is 5 mm thick.",
                     "Call 555 123 555 123.", "It went on and on and on, day by day by day.",
                     "The code is five five five five.", "The code is one two one two.", "No no no no that is wrong.",
                     "We met week after week after week.", "Quiero más y más y más.",
                     "Sana alkaa kirjaimella Ö, joka on viimeinen.", "Puhelin soi, kun söin öljyä."] {
            check(text, text)
        }
    }

    func testNumbersAfterAFillerStay() {
        check("Um, 50 people are coming. Uh, 5 euros.", "50 people are coming. 5 euros.")
        check("I think so, um. 20 of them.", "I think so. 20 of them.")
    }

    func testPauseBeforeAFillerIsNotASentence() {
        check("I think... um, we should go.", "I think... we should go.")
    }

    func testDictionaryPhrasesStay() {
        let names = [DictionaryEntry(written: "Umm Kulthum"), DictionaryEntry(written: "New York New York")]
        XCTAssertEqual(FillerWords.remove(from: ["Um, play Umm Kulthum and New York New York now."], keeping: names.phrases),
                       ["Play Umm Kulthum and New York New York now."])
    }

    func testParagraphOfOnlyFillersIsDropped() {
        XCTAssertEqual(FillerWords.remove(from: ["All done.", "Um.", "Uh, next week."]), ["All done.", "Next week."])
    }

    func testOnlyFillersAreKept() {
        check("Um.", "Um.")
        check("", "")
    }
}
