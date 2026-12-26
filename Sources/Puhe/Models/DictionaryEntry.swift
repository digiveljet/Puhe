import Foundation

/// A word or phrase Puhe should write exactly as the user typed it.
struct DictionaryEntry: Identifiable, Codable, Equatable {
    var id = UUID()
    var written = ""
    /// Optional: what comes out instead when a similar real word wins ("Superbase" for "Supabase").
    var heard = ""

    var isBlank: Bool { Self.clean(written).isEmpty && Self.clean(heard).isEmpty }

    /// Precomposed, because text pasted from Finder or a PDF can hold "ä" as two characters and the model writes one.
    fileprivate static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
    }
}

extension [DictionaryEntry] {
    /// Words for the speech model to listen for. Addresses, links and long text are left out: they are typed
    /// for the user, not spoken, so listening for them could only pull other words off course.
    var words: [String] {
        map { DictionaryEntry.clean($0.written) }.filter { word in
            !word.isEmpty && !word.contains(where: { "@/".contains($0) }) && word.split(separator: " ").count <= 4
        }
    }

    /// Everything the user typed, as it may appear in a transcription.
    var phrases: [String] {
        flatMap { [DictionaryEntry.clean($0.heard), DictionaryEntry.clean($0.written)] }.filter { !$0.isEmpty }
    }

    /// Writes every entry the user's way: replaces what was heard and fixes the case of the word itself.
    /// One pass, whole words only, longest match first, so entries never rewrite each other's result.
    func apply(to text: String) -> String {
        let entries = map { (heard: DictionaryEntry.clean($0.heard), written: DictionaryEntry.clean($0.written)) }
            .filter { !$0.written.isEmpty }
        // "IT" or "US" must not capitalise every "it" and "us".
        let fixesCase = entries.filter { !($0.written.count <= 3 && $0.written.allSatisfy(\.isUppercase)) }
        // On a tie the replacement the user typed comes before fixing case; sorting keeps that order.
        let rules = (entries.filter { !$0.heard.isEmpty }.map { (find: $0.heard, write: $0.written, replaces: true) }
            + fixesCase.map { (find: $0.written, write: $0.written, replaces: false) })
            .sorted { $0.find.count > $1.find.count }
        guard !rules.isEmpty else { return text }

        let groups = rules.map { rule in
            "(" + rule.find.split(whereSeparator: \.isWhitespace)
                .map { NSRegularExpression.escapedPattern(for: String($0)) }
                .joined(separator: "\\s+") + ")"
        }
        let pattern = "(?<![\\p{L}\\p{N}])(?:\(groups.joined(separator: "|")))(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return text }

        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: result),
                  let index = rules.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound })
            else { continue }
            let rule = rules[index]
            let before = result[..<range.lowerBound].last { !$0.isWhitespace }
            // The model ends even a lone phrase with a full stop, which would break a pasted address.
            if rule.replaces, before == nil, DictionaryEntry.clean(String(result[range.upperBound...])) == "." {
                return rule.write
            }
            let startsSentence = before.map { ".!?…".contains($0) } ?? true
            result.replaceSubrange(range, with: startsSentence
                ? Self.keepingCapital(of: String(result[range]), in: rule.write) : rule.write)
        }
        return result
    }

    /// An ordinary lowercase word keeps the capital that starts a sentence; "iPhone", "npm" for "NPM" and addresses don't.
    private static func keepingCapital(of found: String, in word: String) -> String {
        guard found.first?.isUppercase == true, found != found.uppercased(),
              word.allSatisfy({ $0.isLowercase || " -".contains($0) }) else { return word }
        return word.prefix(1).uppercased() + word.dropFirst()
    }
}
