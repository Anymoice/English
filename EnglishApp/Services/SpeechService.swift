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

enum DialogueSpeakerRole: Sendable {
    case narrator
    case male
    case female
    case questionPrompt

    static func classify(speakerTag: String?, rawText: String = "") -> DialogueSpeakerRole {
        let up = (speakerTag ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if up.isEmpty {
            let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if trimmed.hasPrefix("QUESTION") || trimmed.hasPrefix("QUESTIONS ") {
                return .questionPrompt
            }
            return .narrator
        }
        if up == "M" || up.hasPrefix("MAN") || up.contains("MALE") || up.contains("FATHER")
            || up.contains("TUTOR") || up.contains("PROFESSOR") || up.contains("MANAGER")
            || up.contains("OFFICER") || up.HasSuffixOddSpeaker {
            return .male
        }
        if up == "W" || up.hasPrefix("WOMAN") || up.contains("FEMALE") || up.contains("MOTHER")
            || up.contains("STUDENT") || up.contains("RECEPTIONIST") || up.contains("ADVISOR")
            || up.HasSuffixEvenSpeaker {
            return .female
        }
        if up.hasPrefix("Q") || up.contains("NARRATOR") || up.contains("PRESENTER") {
            return .questionPrompt
        }
        // Deterministic hash split for named speakers (e.g. JACK vs SARAH)
        let sum = up.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return sum.isMultiple(of: 2) ? .female : .male
    }
}

private extension String {
    var HasSuffixOddSpeaker: Bool {
        hasSuffix(" 1") || hasSuffix(" A")
    }
    var HasSuffixEvenSpeaker: Bool {
        hasSuffix(" 2") || hasSuffix(" B")
    }
}

@MainActor
@Observable
final class SpeechService {
    static let shared = SpeechService()

    private let synthesizer = AVSpeechSynthesizer()
    var lastSpokenText: String = ""

    private init() {}

    nonisolated static func voiceProfile(
        for role: DialogueSpeakerRole,
        accent: PronunciationAccent
    ) -> (voice: AVSpeechSynthesisVoice?, pitch: Float, baseRate: Float) {
        let lang = accent.bcp47Language
        let allVoices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased().hasPrefix(lang.lowercased()) || $0.language.lowercased().hasPrefix("en")
        }
        let matchingLang = allVoices.filter { $0.language.lowercased() == lang.lowercased() }
        let pool = matchingLang.isEmpty ? allVoices : matchingLang

        let maleVoice = pool.first(where: { $0.gender == .male })
        let femaleVoice = pool.first(where: { $0.gender == .female })
        let fallbackVoice = AVSpeechSynthesisVoice(language: lang) ?? AVSpeechSynthesisVoice(language: "en-US")

        switch role {
        case .male:
            if let maleVoice {
                return (maleVoice, 0.96, 0.47)
            }
            return (fallbackVoice, 0.89, 0.46)
        case .female:
            if let femaleVoice {
                return (femaleVoice, 1.04, 0.48)
            }
            return (fallbackVoice, 1.11, 0.48)
        case .questionPrompt:
            return (maleVoice ?? femaleVoice ?? fallbackVoice, 0.98, 0.45)
        case .narrator:
            return (femaleVoice ?? maleVoice ?? fallbackVoice, 1.0, 0.47)
        }
    }

    nonisolated static func cleanSpokenText(_ rawText: String) -> String {
        rawText
            .replacingOccurrences(of: "...", with: " ")
            .replacingOccurrences(of: "_{2,}", with: " blank ", options: .regularExpression)
            .replacingOccurrences(of: "sb.", with: "somebody")
            .replacingOccurrences(of: "sth.", with: "something")
            .replacingOccurrences(of: "/", with: " or ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func speak(_ rawText: String, accent: PronunciationAccent, speakerTag: String? = nil) {
        let cleaned = Self.cleanSpokenText(rawText)
        guard !cleaned.isEmpty else { return }

        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let role = DialogueSpeakerRole.classify(speakerTag: speakerTag, rawText: cleaned)
        let profile = Self.voiceProfile(for: role, accent: accent)
        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = profile.voice
        utterance.rate = profile.baseRate
        utterance.pitchMultiplier = profile.pitch
        lastSpokenText = cleaned
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}
