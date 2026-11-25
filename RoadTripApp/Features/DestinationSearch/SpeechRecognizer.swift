//
//  SpeechRecognizer.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 11/25/26.
//

import AVFoundation
import Observation
import Speech

// Turns what the user says into search text. Stops by itself after a pause,
// so one tap is enough.
@MainActor
@Observable
final class SpeechRecognizer {
    private(set) var isListening = false
    private(set) var errorMessage: String?

    // A short pause means the user is done talking; the cap stops a mic left open.
    static let pauseLimit: Duration = .seconds(2)
    static let timeLimit: Duration = .seconds(15)

    private let recognizer = SFSpeechRecognizer()
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var pauseTimer: Task<Void, Never>?
    private var timeLimitTimer: Task<Void, Never>?

    // Calls `onText` with the whole transcript so far, each time it changes.
    func start(onText: @escaping (String) -> Void) async {
        guard !isListening else { return }
        errorMessage = nil

        guard await Self.hasPermission() else {
            errorMessage = "Turn on Microphone and Speech Recognition for RoadTrip in Settings."
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            errorMessage = "Voice search isn't available right now. Try typing instead."
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = false
        // iOS picks on-device or Apple's servers; forcing on-device failed when its model wasn't ready.

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            Self.installTap(on: audioEngine.inputNode, feeding: request)
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            audioEngine.inputNode.removeTap(onBus: 0)
            errorMessage = "Couldn't start the microphone. Try typing instead."
            return
        }

        self.request = request
        isListening = true
        var heardSomething = false
        task = Self.recognize(request, with: recognizer) { [weak self] text, isFinal, failed in
            guard let self, self.isListening else { return }
            if let text, !text.isEmpty {
                heardSomething = true
                onText(text)
                self.waitForPause()
            }
            if isFinal || failed {
                self.stop()
                // Keep what was heard; otherwise say so instead of just going quiet.
                if failed && !heardSomething {
                    self.errorMessage = "Didn't catch that. Tap the mic and try again."
                }
            }
        }
        timeLimitTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.timeLimit)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        pauseTimer?.cancel()
        timeLimitTimer?.cancel()
        pauseTimer = nil
        timeLimitTimer = nil
        guard isListening else { return }
        isListening = false
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func waitForPause() {
        pauseTimer?.cancel()
        pauseTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.pauseLimit)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    private static func hasPermission() async -> Bool {
        guard await AVAudioApplication.requestRecordPermission() else { return false }
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        return status == .authorized
    }

    // Kept off the main actor: the audio tap runs on an audio thread.
    private nonisolated static func installTap(on input: AVAudioInputNode,
                                               feeding request: SFSpeechAudioBufferRecognitionRequest) {
        // nil uses the hardware's own format; asking for one can mismatch (seen in the Simulator).
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            request.append(buffer)
        }
    }

    // Results arrive on a background queue; hand them back on the main actor.
    private nonisolated static func recognize(
        _ request: SFSpeechAudioBufferRecognitionRequest,
        with recognizer: SFSpeechRecognizer,
        onResult: @escaping @MainActor (String?, Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in onResult(text, isFinal, failed) }
        }
    }
}
