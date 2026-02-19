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

// MARK: - Python JSON Protocol

struct TranscriptionRequest: Codable {
    let command: String
    let audioPath: String?

    enum CodingKeys: String, CodingKey {
        case command
        case audioPath = "audio_path"
    }

    static func transcribe(audioPath: String) -> TranscriptionRequest {
        TranscriptionRequest(command: "transcribe", audioPath: audioPath)
    }

    static var shutdown: TranscriptionRequest {
        TranscriptionRequest(command: "shutdown", audioPath: nil)
    }
}

struct TranscriptionResponse: Codable {
    let status: String
    let text: String?
    let audioDuration: Double?
    let processingTime: Double?
    let memoryMb: Int?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case status
        case text
        case audioDuration = "audio_duration"
        case processingTime = "processing_time"
        case memoryMb = "memory_mb"
        case error
    }
}
