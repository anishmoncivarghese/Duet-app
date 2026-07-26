import Foundation

/// Wraps the *plaintext* preview metadata that gets encrypted into Message.ciphertext
/// for voice and photo messages. Text messages encrypt the UTF-8 bytes directly.
///
/// Encoded format is JSON for forward-compatibility — payloads are tiny (<2KB).

struct VoicePreviewMeta: Codable, Equatable, Sendable {
    var durationSeconds: Double
    var waveform: Data            // ~32 amplitude samples (0-255)

    func encoded() throws -> Data { try JSONEncoder().encode(self) }
    init(decoded data: Data) throws { self = try JSONDecoder().decode(Self.self, from: data) }
    init(durationSeconds: Double, waveform: Data) {
        self.durationSeconds = durationSeconds
        self.waveform = waveform
    }
}

struct PhotoPreviewMeta: Codable, Equatable, Sendable {
    var width: Int
    var height: Int
    var thumbnailJPEG: Data       // small JPEG (~256-2048 bytes), used by NSE if needed

    func encoded() throws -> Data { try JSONEncoder().encode(self) }
    init(decoded data: Data) throws { self = try JSONDecoder().decode(Self.self, from: data) }
    init(width: Int, height: Int, thumbnailJPEG: Data) {
        self.width = width
        self.height = height
        self.thumbnailJPEG = thumbnailJPEG
    }
}
