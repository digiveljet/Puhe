import Foundation
import NaturalLanguage

/// Drops hesitation sounds ("um", "öö") and phrases said twice in a row, then repairs commas, spaces and capitals.
/// Words that can carry meaning ("oh", "hmm", "like", "niinku") stay.
enum FillerWords {
    /// `UH` and `UM` in capitals are names, so those two are matched only as "uh" and "Uh".
    private static let sounds = "[Uu]+h+m*|[Uu]mm+|[Ee]rm+|[Ee]+uh+|[Ee]hm+|[ÖöØø]+[Hh]+[Mm]*|[Ää]+[Hh]+[Mm]*|[Ää]{2,}"
    /// No comma belongs after these, so one there was only the pause: "I was, uh, thinking". Elsewhere it may be a list.
    private static let neverBeforeComma: Set<String> = [
        "a", "an", "the", "to", "of", "and", "or", "but", "is", "are", "was", "were", "be", "it's", "i'm", "my", "for", "with",
        "i", "we", "they",
        "ja", "tai", "mutta", "että", "on", "oli", "olisi", "kun", "jos",
    ]
    private static let wordStart = "(?<![\\p{L}\\p{N}'’-])"
    private static let wordEnd = "(?![\\p{L}\\p{N}'’-])"

    /// True for a hesitation in any language, even where "um" is a word: only for timing, never for removing.
    static func isHesitation(_ word: String) -> Bool {
        word.range(of: "^(?:\(sounds)|[Uu]m|[Öö]{2,}|[ÖöÄä])[,.!?…]*$", options: .regularExpression) != nil
    }

    /// `keeping`: the user's dictionary, so a name like "Umm Kulthum" survives.
    static func remove(
        from paragraphs: [String], keeping phrases: [String] = [], onFinnishMac: Bool = isFinnishMac
    ) -> [String] {
        var fillers = sounds
        let text = paragraphs.joined(separator: " ")
        let language = Languages(of: text)
        if !language.mayHaveWordUm { fillers += "|[Uu]m" }
        if onFinnishMac {
            fillers += "|[Öö]{2,}"
            // The model often writes a hesitation as a lone "Ö." or "Ä,". Text about letters is left alone.
            let aboutLetters = text.range(of: "kirjai|aakko|ääkkö|vokaali", options: [.regularExpression, .caseInsensitive]) != nil
            if language.isFinnish, !aboutLetters {
                fillers += "|(?<!(?<!\\p{L})\\p{L}[,.]?\\s)[ÖöÄä](?=[,.]\\s+\\p{L}{2})"
            }
        }

        let result = paragraphs.map { paragraph in
            collapseRepeats(in: drop(fillers, from: paragraph, keeping: phrases), keeping: phrases)
                .trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        // Someone who said only "um" still gets what they said, not a "no speech" error.
        return result.isEmpty ? paragraphs : result
    }

    private static func drop(_ fillers: String, from text: String, keeping phrases: [String]) -> String {
        let pattern = "(,?)\\s*\(wordStart)(?:(?:\(fillers))\(wordEnd)[,.!?…]*\\s*)+"
        return replaceMatches(of: pattern, in: text, keeping: phrases) { result, range, groups in
            let head = result[..<range.lowerBound]
            let atStart = head.allSatisfy(\.isWhitespace)
            let startsSentence = atStart || (head.last { !$0.isWhitespace }.map { ".!?".contains($0) } == true
                && !head.trimmingCharacters(in: .whitespaces).hasSuffix("..."))
            let atEnd = range.upperBound == result.endIndex
            // "um..." is a pause, not the end of a sentence.
            let sentenceEnd = result[range].replacingOccurrences(of: "...", with: "").last { ".?!".contains($0) }

            let wordBefore = head.split(whereSeparator: \.isWhitespace).last?.lowercased() ?? ""
            let keepsComma = !groups[0].isEmpty && !atEnd && !neverBeforeComma.contains(wordBefore)

            // One mark survives: the end of a sentence, or else the comma that stood before the filler.
            var mark = ""
            if !startsSentence { mark = sentenceEnd.map(String.init) ?? (keepsComma ? "," : "") }
            var rest = String(result[range.upperBound...])
            let nextWord = rest.prefix(while: \.isLetter)
            if startsSentence || sentenceEnd != nil, let first = nextWord.first, nextWord.allSatisfy(\.isLowercase) {
                rest = first.uppercased() + rest.dropFirst()
            }
            result = head + mark + (atStart || atEnd ? "" : " ") + rest
        }
    }

    /// A false start is said again and then goes on: "I don't I don't know". Repeats that are meant stay: ones that end
    /// the sentence ("one two one two."), a single word ("no no no no") and chains ("week after week after week").
    private static func collapseRepeats(in text: String, keeping phrases: [String]) -> String {
        let word = "[\\p{L}'’]+"
        let pattern = "(?i)\(wordStart)(\(word)(?:\\s+\(word)){1,3}?)(?:\\s+\\1)+(?=\\s+(\(word)))"
        return replaceMatches(of: pattern, in: text, keeping: phrases) { result, range, groups in
            let words = groups[0].lowercased().split(whereSeparator: \.isWhitespace)
            guard Set(words).count > 1, words[0] != groups[1].lowercased() else { return }
            result.replaceSubrange(range, with: groups[0])
        }
    }

    /// Runs `edit` on every match, last one first so earlier ranges stay valid. Skips matches inside `phrases`.
    private static func replaceMatches(
        of pattern: String, in text: String, keeping phrases: [String],
        edit: (_ result: inout String, _ range: Range<String.Index>, _ groups: [String]) -> Void
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let kept = phrases.flatMap { phrase -> [Range<String.Index>] in
            var found: [Range<String.Index>] = []
            while let next = text.range(of: phrase, options: .caseInsensitive,
                                        range: (found.last?.upperBound ?? text.startIndex)..<text.endIndex) { found.append(next) }
            return found
        }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let original = Range(match.range, in: text), !kept.contains(where: { $0.overlaps(original) }),
                  let range = Range(match.range, in: result) else { continue }
            edit(&result, range, (1..<match.numberOfRanges).map { group in
                Range(match.range(at: group), in: text).map { String(text[$0]) } ?? ""
            })
        }
        return result
    }

    private struct Languages {
        let mayHaveWordUm: Bool
        let isFinnish: Bool

        init(of text: String) {
            let recognizer = NLLanguageRecognizer()
            // Without "um" itself, which would pull English towards Portuguese.
            recognizer.processString(text.replacingOccurrences(of: "\\b[Uu]m\\b", with: "", options: .regularExpression))
            let guesses = recognizer.languageHypotheses(withMaximum: 5)
            // "um" is a word in these ("um 8 Uhr", "um café"), so even a weak guess keeps it. Slovenian is reported as Czech.
            // No guess at all ("Um 8.") keeps it too.
            mayHaveWordUm = guesses.isEmpty || [.german, .portuguese, .croatian, .slovak, .czech].contains { (guesses[$0] ?? 0) > 0.1 }
            isFinnish = (guesses[.finnish] ?? 0) > 0.5
        }
    }

    /// "öö" is a Finnish hesitation but Estonian for "night", and macOS reports Estonian text as Finnish.
    private static let isFinnishMac = Locale.preferredLanguages.contains { $0.hasPrefix("fi") || $0.hasSuffix("-FI") }
}
