import Foundation
import AVFoundation
import Observation

enum PronunciationAccent: String, Codable, CaseIterable, Identifiable, Sendable {
    case uk = "英音 UK"
    case us = "美音 US"

    var id: String { rawValue }

    var bcp47Language: String {
        switch self {
        case .uk: return "en-GB"
        case .us: return "en-US"
        }
    }

    var shortLabel: String {
        switch self {
        case .uk: return "英音"
        case .us: return "美音"
        }
    }
}

@MainActor
@Observable
final class SpeechService {
    static let shared = SpeechService()

    private let synthesizer = AVSpeechSynthesizer()
    var lastSpokenText: String = ""

    private init() {}

    func speak(_ rawText: String, accent: PronunciationAccent) {
        let cleaned = rawText
            .replacingOccurrences(of: "...", with: " ")
            .replacingOccurrences(of: "sb.", with: "somebody")
            .replacingOccurrences(of: "sth.", with: "something")
            .replacingOccurrences(of: "/", with: " or ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }

        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = AVSpeechSynthesisVoice(language: accent.bcp47Language)
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.47
        utterance.pitchMultiplier = 1.0
        lastSpokenText = cleaned
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}
