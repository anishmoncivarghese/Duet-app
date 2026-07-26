import AVFoundation
import Foundation
import SwiftUI

@MainActor
@Observable
final class VoiceNoteRecorder {
    private var recorder: AVAudioRecorder?
    private(set) var isRecording = false
    private(set) var samples: [Float] = []
    private(set) var fileURL: URL?
    private var samplerTask: Task<Void, Never>?

    func start() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.duckOthers])
        try session.setActive(true)
        let url = FileManager.default.temporaryDirectory
            .appending(path: "vn-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
        ]
        let newRecorder = try AVAudioRecorder(url: url, settings: settings)
        newRecorder.isMeteringEnabled = true
        newRecorder.record()
        recorder = newRecorder
        fileURL = url
        isRecording = true
        samples = []
        samplerTask = Task { [weak self] in
            while !Task.isCancelled, await (self?.isRecording ?? false) {
                await self?.appendSample()
                try? await Task.sleep(nanoseconds: 33_000_000) // ~30Hz
            }
        }
    }

    private func appendSample() {
        recorder?.updateMeters()
        let level = recorder?.averagePower(forChannel: 0) ?? -160
        let normalized = max(0, min(1, (level + 60) / 60))
        samples.append(Float(normalized))
    }

    func stop() -> (url: URL, duration: Double, waveform: Data)? {
        recorder?.stop()
        samplerTask?.cancel(); samplerTask = nil
        let duration = recorder?.currentTime ?? 0
        defer {
            recorder = nil
            isRecording = false
        }
        guard let url = fileURL else { return nil }
        let downsampled = downsample(samples, to: 32)
        let waveform = Data(downsampled.map { UInt8(min(255, Int($0 * 255))) })
        return (url, duration, waveform)
    }

    func cancel() {
        recorder?.stop()
        samplerTask?.cancel(); samplerTask = nil
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
        recorder = nil
        isRecording = false
        fileURL = nil
        samples = []
    }

    private func downsample(_ values: [Float], to count: Int) -> [Float] {
        guard !values.isEmpty else { return Array(repeating: 0, count: count) }
        let bucket = max(1, values.count / count)
        var out: [Float] = []
        var index = 0
        while index < values.count, out.count < count {
            let end = min(index + bucket, values.count)
            let avg = values[index..<end].reduce(0, +) / Float(end - index)
            out.append(avg); index = end
        }
        while out.count < count { out.append(0) }
        return out
    }
}
