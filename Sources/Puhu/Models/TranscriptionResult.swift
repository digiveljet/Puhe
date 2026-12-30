import Foundation

struct TranscriptionResult: Identifiable, Codable {
    let id: UUID
    let text: String
    let timestamp: Date
    let audioDuration: Double
    let processingTime: Double

    init(text: String, audioDuration: Double = 0, processingTime: Double = 0) {
        self.id = UUID()
        self.text = text
        self.timestamp = Date()
        self.audioDuration = audioDuration
        self.processingTime = processingTime
    }
}
