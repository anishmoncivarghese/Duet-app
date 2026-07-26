import AVFoundation
import Foundation
import Speech

@MainActor
@Observable
final class SpeechToTextService {
    enum State {
        case idle
        case recording
        case unavailable
        case permissionDenied
    }

    private(set) var state: State = .idle
    private(set) var errorMessage: String?
    /// Live partial transcript — updates word-by-word while recording.
    private(set) var liveTranscript: String = ""
    /// Elapsed recording seconds — used to show countdown toward the 60s on-device limit.
    private(set) var recordingSeconds: Int = 0

    static let maxRecordingSeconds = 60

    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var silenceTimer: Timer?
    private var countdownTimer: Timer?
    private var interruptionObserver: NSObjectProtocol?
    private var latestTranscript: String = ""
    private var pendingTranscriptCallback: ((String) -> Void)?
    private let silenceThreshold: TimeInterval = 20
    /// Text committed from previous recognition windows (on-device STT silently restarts
    /// after ~30s of audio). We detect a window reset by watching for the result text
    /// to shorten, then prepend the committed text so nothing is lost.
    private var committedText: String = ""
    private var latestSegmentText: String = ""

    var isAvailable: Bool {
        guard let rec = SFSpeechRecognizer(locale: .current) else { return false }
        return rec.isAvailable
    }

    func requestPermissions() async -> Bool {
        let speechStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard speechStatus == .authorized else {
            state = .permissionDenied
            return false
        }
        let micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        if micStatus == .notDetermined {
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            if !granted { state = .permissionDenied; return false }
        } else if micStatus != .authorized {
            state = .permissionDenied
            return false
        }
        return true
    }

    func startRecording(onTranscript: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
        guard isAvailable else { state = .unavailable; return }

        guard let rec = SFSpeechRecognizer(locale: .current) else {
            state = .unavailable
            return
        }
        rec.defaultTaskHint = .dictation
        recognizer = rec
        latestTranscript = ""
        liveTranscript = ""
        committedText = ""
        latestSegmentText = ""
        recordingSeconds = 0
        pendingTranscriptCallback = onTranscript

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }

        recognitionTask = rec.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    let text = result.bestTranscription.formattedString
                    // Detect a true recognizer window reset vs a small correction:
                    // - Window reset: new text is shorter AND its first 10 chars are
                    //   completely different from the old text → commit old segment.
                    // - Correction: new text is shorter but shares the same opening
                    //   (e.g. "John" corrected to "Jan") → just update in place.
                    if !self.latestSegmentText.isEmpty && text.count < self.latestSegmentText.count {
                        let checkLen = min(10, text.count)
                        let samePrefix = checkLen > 0 &&
                            self.latestSegmentText.prefix(checkLen) == text.prefix(checkLen)
                        if !samePrefix {
                            // True window reset — commit previous segment
                            self.committedText = self.committedText.isEmpty
                                ? self.latestSegmentText
                                : self.committedText + " " + self.latestSegmentText
                        }
                    }
                    self.latestSegmentText = text
                    let full = self.committedText.isEmpty ? text : self.committedText + " " + text
                    self.latestTranscript = full
                    self.liveTranscript = full
                    self.resetSilenceTimer()
                }
                // code 203 = "no speech detected" — not an error
                if let error, (error as NSError).code != 203 {
                    self.stopRecording()
                    onError(error.localizedDescription)
                }
            }
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
            engine.prepare()
            try engine.start()
        } catch {
            onError(error.localizedDescription)
            return
        }

        audioEngine = engine
        recognitionRequest = request
        state = .recording

        // Auto-stop after silence
        resetSilenceTimer()

        // Elapsed-time ticker (fires every second for countdown display)
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.state == .recording else { return }
                self.recordingSeconds += 1
                // Hard stop at 60s — on-device limit
                if self.recordingSeconds >= Self.maxRecordingSeconds {
                    self.stopRecording()
                }
            }
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.stopRecording() }
        }
    }

    /// Stops recording and delivers any captured transcript to the caller.
    func stopRecording() {
        // Cancel timers first
        silenceTimer?.invalidate(); silenceTimer = nil
        countdownTimer?.invalidate(); countdownTimer = nil

        // End audio input so SFSpeechRecognizer finalises
        recognitionRequest?.endAudio()
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionTask?.cancel()

        // Deliver transcript to caller (whether stopped manually or by timer)
        if !latestTranscript.isEmpty {
            let cb = pendingTranscriptCallback
            pendingTranscriptCallback = nil
            cb?(latestTranscript)
        } else {
            pendingTranscriptCallback = nil
        }

        // Remove interruption observer
        if let token = interruptionObserver {
            NotificationCenter.default.removeObserver(token)
            interruptionObserver = nil
        }

        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        recognizer = nil
        latestTranscript = ""
        liveTranscript = ""
        committedText = ""
        latestSegmentText = ""
        recordingSeconds = 0
        try? AVAudioSession.sharedInstance().setActive(false)
        state = .idle
    }

    private func resetSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: silenceThreshold, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in self?.stopRecording() }
        }
    }
}
