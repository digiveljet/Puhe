import FluidAudio
import Foundation

/// Starts a new paragraph where the speaker finished a sentence and then paused.
enum Paragraphs {
    /// Seconds from the last spoken syllable to the next word. Sentences without a pause measured 0.4–1.0 s.
    static let pause: TimeInterval = 2.5

    static func split(_ text: String, timings: [TokenTiming]) -> [String] {
        var paragraphs: [[String]] = [[]]
        var hesitations: [String] = []
        var lastSpoken: TimeInterval?
        for word in words(from: timings) {
            // "Done. (pause) Um, (pause) next": the pause runs through the "um", which belongs to what follows.
            if FillerWords.isHesitation(word.text) {
                hesitations.append(word.text)
                continue
            }
            // A sentence is over only if its last real word says so; "um..." and "öö." are the model guessing at a pause.
            if let lastSpoken, word.start - lastSpoken >= pause, let end = paragraphs[paragraphs.count - 1].last,
               end.last.map({ ".?!".contains($0) }) == true, !end.hasSuffix("...") {
                paragraphs.append([])
            }
            paragraphs[paragraphs.count - 1] += hesitations + [word.text]
            hesitations = []
            lastSpoken = word.lastSyllable
        }
        paragraphs[paragraphs.count - 1] += hesitations
        let result = paragraphs.map { $0.joined(separator: " ") }
        // The timings must spell exactly the transcription, or the split could change what was said.
        return result.joined(separator: " ") == text ? result : [text]
    }

    private struct Word {
        var text: String
        let start: TimeInterval
        /// Not the end of the word: the model writes a full stop only when the next sentence starts, which hides the pause.
        var lastSyllable: TimeInterval
    }

    private static func words(from timings: [TokenTiming]) -> [Word] {
        var words: [Word] = []
        for timing in timings {
            // SentencePiece marks the start of a word with "\u{2581}" or a space.
            let token = timing.token.replacingOccurrences(of: "\u{2581}", with: " ")
            if token.hasPrefix(" ") || words.isEmpty {
                words.append(Word(text: "", start: timing.startTime, lastSyllable: timing.startTime))
            }
            words[words.count - 1].text += token.trimmingCharacters(in: .whitespaces)
            if token.contains(where: { $0.isLetter || $0.isNumber }) { words[words.count - 1].lastSyllable = timing.startTime }
        }
        return words
    }
}
