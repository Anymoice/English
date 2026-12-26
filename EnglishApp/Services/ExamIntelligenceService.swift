import Foundation
import SwiftUI
import Observation
import AVFoundation
#if canImport(Speech)
import Speech
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - 1. Automatic Exam Sentence Grammar Pattern Detector (Links to 36-Chapter Compendium)

struct DetectedGrammarPoint: Identifiable, Hashable, Sendable {
    let topicId: String
    let code: String
    let shortLabel: String

    var id: String { topicId }
}

enum GrammarPatternDetector {
    private static let rules: [(topicId: String, code: String, label: String, pattern: String)] = [
        ("g10_1", "10.1", "虚拟语气", "(?i)\\b(?:were\\s+to\\s+[a-z]+|had\\s+(?:not\\s+)?[a-z]+(?:ed|en)\\b[^.?!]{2,60}\\b(?:would|could|might)\\s+have|(?:insist|suggest|demand|recommend|require|propose)s?\\s+that\\b|as\\s+(?:if|though)\\b|it\\s+is\\s+(?:high\\s+)?time\\b)"),
        ("g10_2", "10.2", "倒装与强调", "(?i)(?:(?:^|[.;]\\s*)(?:not\\s+only|never|seldom|rarely|hardly|scarcely|barely|little|no\\s+sooner|only\\s+(?:by|when|if|after|then|in))\\s+(?:do|does|did|is|are|was|were|have|has|had|can|could|will|would|should)\\b|\\bit\\s+(?:is|was)\\s+[^.?!]{3,55}\\b(?:that|who)\\b)"),
        ("g06_3", "06.3", "情态+完成时", "(?i)\\b(?:could|should|would|might|must|needn't|cannot)\\s+(?:not\\s+)?have\\s+[a-z]+(?:ed|en|n|t)\\b"),
        ("g07_3", "07.3", "独立主格", "(?i)(?:\\bwith\\s+(?:the\\s+|their\\s+|its\\s+|his\\s+|her\\s+)?[a-z]+\\s+[a-z]+(?:ing|ed|en)\\b|,[\\s]+[a-z]+\\s+(?:being|having\\s+been|permitting|considered|included)\\b)"),
        ("g08_3", "08.3", "定语从句进阶", "(?i)(?:,\\s*(?:which|who|whom|whose|where|when)\\b|\\b(?:in|on|at|by|through|for|with|from|of|to|beyond|without)\\s+(?:which|whom)\\b|\\bwhose\\s+[a-z]+)"),
        ("g08_2", "08.2", "同位语从句", "(?i)\\bthe\\s+(?:fact|idea|notion|belief|view|claim|argument|assumption|evidence|possibility|likelihood|hope|fear|news)\\s+that\\b"),
        ("g08_1", "08.1", "名词性从句", "(?i)(?:(?:^|[,;:]\\s*)(?:what|whatever|whoever|whether|how\\s+much|how\\s+many)\\s+[a-z]+|\\b(?:prove|indicate|demonstrate|suggest|reveal|argue|believe|realize|wonder)s?\\s+(?:that|whether|what|how|why)\\b)"),
        ("g09_2", "09.2", "让步与对比", "(?i)(?:(?:^|[,;]\\s*)(?:while|whereas|although|albeit|even\\s+though|despite\\s+the\\s+fact)\\b|\\b[a-z]+\\s+as\\s+(?:it|they|he|she|we)\\s+(?:may|might|is|are|was|were|seem)\\b)"),
        ("g03_1", "03.1", "高阶比较结构", "(?i)(?:\\bthe\\s+more\\b[^.?!]{3,60}\\bthe\\s+(?:more|less|fewer|better|greater)\\b|\\bno\\s+(?:more|less)\\s+[^.?!]{2,35}\\bthan\\b|\\bnot\\s+so\\s+much\\b[^.?!]{2,40}\\bas\\b)"),
        ("g12_2", "12.2", "破折号/分号解构", "(?:—[^—]{8,120}—|;\\s+[a-z])")
    ]

    static func detect(in sentence: String) -> [DetectedGrammarPoint] {
        let clean = sentence.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 25 else { return [] }
        var hits: [DetectedGrammarPoint] = []
        for rule in rules {
            if clean.range(of: rule.pattern, options: .regularExpression) != nil {
                hits.append(DetectedGrammarPoint(topicId: rule.topicId, code: rule.code, shortLabel: rule.label))
                if hits.count >= 3 { break }
            }
        }
        let wordCount = clean.split { $0.isWhitespace }.count
        if wordCount >= 34 && !hits.contains(where: { $0.topicId == "g10_3" }) && hits.count < 4 {
            hits.append(DetectedGrammarPoint(topicId: "g10_3", code: "10.3", shortLabel: "长难句剥洋葱"))
        }
        return hits
    }
}

// MARK: - 2. Offline Key-Phrase Scoring Evaluator & Optional AI Writing/Translation Critique

struct KeyPhraseCheckResult: Sendable {
    let hitPhrases: [String]
    let missedPhrases: [String]

    var totalTracked: Int { hitPhrases.count + missedPhrases.count }
    var coveragePercentage: Int {
        guard totalTracked > 0 else { return 0 }
        return Int((Double(hitPhrases.count) / Double(totalTracked) * 100.0).rounded())
    }
}

enum WritingKeyPhraseEvaluator {
    private static let stopWords: Set<String> = [
        "there", "their", "these", "those", "which", "where", "while", "about", "after",
        "before", "under", "between", "through", "should", "would", "could", "might",
        "people", "person", "things", "other", "another", "first", "second", "third",
        "because", "however", "therefore", "moreover", "furthermore", "although", "though",
        "essay", "write", "words", "passage", "paragraph", "according", "directions",
        "chinese", "english", "translate", "translation", "model", "sample", "answer"
    ]

    static func extractTargetExpressions(from explanation: String) -> [String] {
        var candidates: [String] = []
        var seen = Set<String>()

        func addCandidate(_ raw: String) {
            let trimmed = raw
                .trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let low = trimmed.lowercased()
            guard low.count >= 5,
                  low.contains(where: { $0.isASCII && $0.isLetter }),
                  !stopWords.contains(low),
                  !seen.contains(low) else { return }
            seen.insert(low)
            candidates.append(trimmed)
        }

        // 1. Extract explicit quoted or bulleted English collocations in analysis (e.g. “clamp down on”, `sustainable development`)
        let quotePattern = "(?:[“\"`'])([A-Za-z][A-Za-z\\s\\-]{4,32}[A-Za-z])(?:[”\"`'])"
        if let regex = try? NSRegularExpression(pattern: quotePattern) {
            let ns = explanation as NSString
            for m in regex.matches(in: explanation, range: NSRange(location: 0, length: ns.length)) {
                let phrase = ns.substring(with: m.range(at: 1))
                if phrase.split(separator: " ").count <= 4 {
                    addCandidate(phrase)
                }
            }
        }

        // 2. Extract high-value academic words (>= 7 letters) from reference translation / model essay section
        let asciiWords = explanation
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 7 && $0.allSatisfy(\.isASCII) }
        for w in asciiWords {
            addCandidate(w)
            if candidates.count >= 12 { break }
        }

        return Array(candidates.prefix(10))
    }

    static func evaluate(draft: String, explanation: String) -> KeyPhraseCheckResult {
        let targets = extractTargetExpressions(from: explanation)
        let lowerDraft = draft.lowercased()
        var hits: [String] = []
        var missed: [String] = []

        for item in targets {
            let low = item.lowercased()
            let stem = low.count >= 7 ? String(low.dropLast(2)) : low
            if lowerDraft.contains(low) || (stem.count >= 5 && lowerDraft.contains(stem)) {
                hits.append(item)
            } else {
                missed.append(item)
            }
        }
        return KeyPhraseCheckResult(hitPhrases: hits, missedPhrases: missed)
    }
}

@MainActor
@Observable
final class WritingAICritiqueController {
    static let endpointKey = "English.aiCritiqueEndpoint.v1"
    static let modelKey = "English.aiCritiqueModel.v1"
    static let apiKeyKey = "English.aiCritiqueApiKey.v1"

    var endpointURL: String
    var modelName: String
    var apiKey: String
    var isRequesting: Bool = false
    var critiqueByDocQuestion: [String: String] = [:]
    var errorMessage: String?

    init() {
        self.endpointURL = UserDefaults.standard.string(forKey: Self.endpointKey) ?? "http://localhost:11434/v1/chat/completions"
        self.modelName = UserDefaults.standard.string(forKey: Self.modelKey) ?? "qwen2.5:7b"
        self.apiKey = UserDefaults.standard.string(forKey: Self.apiKeyKey) ?? ""
    }

    var isConfigured: Bool {
        !endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func saveConfig(endpoint: String, model: String, key: String) {
        self.endpointURL = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        self.modelName = model.trimmingCharacters(in: .whitespacesAndNewlines)
        self.apiKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(self.endpointURL, forKey: Self.endpointKey)
        UserDefaults.standard.set(self.modelName, forKey: Self.modelKey)
        UserDefaults.standard.set(self.apiKey, forKey: Self.apiKeyKey)
    }

    func requestCritique(
        cacheKey: String,
        examTitle: String,
        promptText: String,
        userDraft: String,
        referenceText: String
    ) async {
        let cleanDraft = userDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanDraft.isEmpty else {
            errorMessage = "请先在输入框中写下你的英文草稿，再发起精批。"
            return
        }
        guard let url = URL(string: endpointURL) else {
            errorMessage = "AI 接口地址格式无效，请在「我的 → 写译智能精批配置」中检查。"
            return
        }

        isRequesting = true
        errorMessage = nil
        defer { isRequesting = false }

        let sysPrompt = "你是一位严谨的雅思/四六级/考研英语阅卷官。请用简洁中文按四维标准（切题与完成度、连贯与衔接、词汇准确与亮点、句法多样性与语法纠错）批改考生草稿，给出预估分档、3处具体句子升格改写，禁止空泛客套。"
        let usrPrompt = """
        【试卷题目】\(examTitle)
        【题干要求】\(promptText.prefix(700))
        【标准参考】\(referenceText.prefix(900))
        【考生作答】\(cleanDraft)
        """

        let bodyObj: [String: Any] = [
            "model": modelName,
            "messages": [
                ["role": "system", "content": sysPrompt],
                ["role": "user", "content": usrPrompt]
            ],
            "temperature": 0.3
        ]

        do {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 45
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if !apiKey.isEmpty {
                req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            }
            req.httpBody = try JSONSerialization.data(withJSONObject: bodyObj)

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                errorMessage = "连接精批接口失败（请确认本地 Ollama 已启动或 API Key 有效）。"
                return
            }
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let content = msg["content"] as? String {
                critiqueByDocQuestion[cacheKey] = content.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                errorMessage = "接口返回格式未识别，请使用兼容 OpenAI /v1/chat/completions 的端点。"
            }
        } catch {
            errorMessage = "无法连接精批服务：\(error.localizedDescription)"
        }
    }
}

// MARK: - 3. IELTS Speaking 1m Prep Timer + 2m Native Local Recorder & Playback

enum SpeakingStudioPhase: Equatable {
    case idle
    case preparing(remainingSeconds: Int)
    case recording(elapsedSeconds: Int)
    case recorded(durationSeconds: Int)
}

struct SpeakingASRDiagnostics: Codable, Equatable, Sendable {
    let transcript: String
    let wordCount: Int
    let wpm: Int
    let fillerSummary: String
    let uniqueLexicalPct: Int
    let fluencyBadge: String

    static func evaluate(transcript: String, durationSeconds: Int) -> SpeakingASRDiagnostics {
        let clean = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = clean
            .lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }
        let count = tokens.count
        let dur = max(5, durationSeconds)
        let wpm = Int((Double(count) / Double(dur) * 60.0).rounded())
        let uniqueCount = Set(tokens).count
        let uniquePct = count > 0 ? Int((Double(uniqueCount) / Double(count) * 100.0).rounded()) : 0

        let singleFillers = ["um", "uh", "erm", "er", "like", "actually", "basically", "literally"]
        var fillerHits: [(String, Int)] = []
        for f in singleFillers {
            let c = tokens.filter { $0 == f }.count
            if c > 0 { fillerHits.append((f, c)) }
        }
        let lowFull = " " + tokens.joined(separator: " ") + " "
        let youKnowCount = max(0, lowFull.components(separatedBy: " you know ").count - 1)
        if youKnowCount > 0 { fillerHits.append(("you know", youKnowCount)) }

        let fillerStr = fillerHits.isEmpty
            ? "零明显口头禅停顿"
            : "口头禅：" + fillerHits.map { "\($0.0)×\($0.1)" }.joined(separator: " · ")

        let badge: String
        if wpm >= 122 && wpm <= 160 {
            badge = "语速达标 (Band 7+ 理想区间 125–155 WPM)"
        } else if wpm < 122 {
            badge = "语速偏慢 (建议减少句中犹豫停顿，向 130 WPM 靠拢)"
        } else {
            badge = "语速偏快 (注意重弱读节奏与句尾清晰收音)"
        }

        return SpeakingASRDiagnostics(
            transcript: clean,
            wordCount: count,
            wpm: wpm,
            fillerSummary: fillerStr,
            uniqueLexicalPct: uniquePct,
            fluencyBadge: badge
        )
    }
}

@MainActor
@Observable
final class SpeakingRecorderController {
    var phase: SpeakingStudioPhase = .idle
    var isPlayingBack: Bool = false
    var activeKey: String = ""
    var statusToast: String?
    var isTranscribing: Bool = false
    var diagnostics: SpeakingASRDiagnostics?

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?

    private func recordingURL(for key: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("English/SpeakingRecordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = key.replacingOccurrences(of: "[^A-Za-z0-9_\\-]", with: "_", options: .regularExpression)
        return dir.appendingPathComponent("\(safe).m4a")
    }

    private func diagnosticsSidecarURL(for key: String) -> URL {
        recordingURL(for: key).deletingPathExtension().appendingPathExtension("asr.json")
    }

    func syncKey(_ key: String) {
        guard activeKey != key else { return }
        stopAll()
        activeKey = key
        statusToast = nil
        let url = recordingURL(for: key)
        if FileManager.default.fileExists(atPath: url.path),
           let av = try? AVAudioPlayer(contentsOf: url) {
            phase = .recorded(durationSeconds: max(1, Int(av.duration.rounded())))
            if let data = try? Data(contentsOf: diagnosticsSidecarURL(for: key)),
               let saved = try? JSONDecoder().decode(SpeakingASRDiagnostics.self, from: data) {
                diagnostics = saved
            } else {
                diagnostics = nil
            }
        } else {
            phase = .idle
            diagnostics = nil
        }
    }

    func runOfflineASRDiagnostics(for key: String, accent: PronunciationAccent) {
        #if canImport(Speech)
        let url = recordingURL(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else {
            statusToast = "未找到本地口语录音文件"
            return
        }
        let durSec: Int = {
            if case .recorded(let s) = phase { return max(1, s) }
            if let av = try? AVAudioPlayer(contentsOf: url) { return max(1, Int(av.duration.rounded())) }
            return 30
        }()
        isTranscribing = true
        statusToast = nil
        SFSpeechRecognizer.requestAuthorization { authStatus in
            Task { @MainActor in
                guard authStatus == .authorized else {
                    self.isTranscribing = false
                    self.statusToast = "请在系统设置中开启「语音识别」权限以使用本地离线口语转写诊断"
                    return
                }
                let localeId = (accent == .uk) ? "en-GB" : "en-US"
                guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeId)) ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
                      recognizer.isAvailable else {
                    self.isTranscribing = false
                    self.statusToast = "当前系统语音识别引擎暂不可用"
                    return
                }
                let req = SFSpeechURLRecognitionRequest(url: url)
                if recognizer.supportsOnDeviceRecognition {
                    req.requiresOnDeviceRecognition = true
                }
                req.shouldReportPartialResults = false
                recognizer.recognitionTask(with: req) { result, error in
                    Task { @MainActor in
                        if let result, result.isFinal {
                            let text = result.bestTranscription.formattedString
                            let diag = SpeakingASRDiagnostics.evaluate(transcript: text, durationSeconds: durSec)
                            self.diagnostics = diag
                            if let encoded = try? JSONEncoder().encode(diag) {
                                try? encoded.write(to: self.diagnosticsSidecarURL(for: key), options: .atomic)
                            }
                            self.isTranscribing = false
                        } else if let error {
                            self.isTranscribing = false
                            self.statusToast = "语音转写未检出清晰英文语音（\(error.localizedDescription)）"
                        }
                    }
                }
            }
        }
        #else
        statusToast = "当前平台不支持 Speech 离线转写框架"
        #endif
    }

    func startOneMinutePrep() {
        stopAll()
        phase = .preparing(remainingSeconds: 60)
    }

    func startRecording(for key: String) {
        stopAll()
        activeKey = key
        let url = recordingURL(for: key)
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 22_050,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
        ]
        do {
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.prepareToPlay_compat()
            if rec.record() {
                self.recorder = rec
                self.phase = .recording(elapsedSeconds: 0)
            } else {
                self.statusToast = "请在系统设置中允许麦克风权限以录制口语回答"
            }
        } catch {
            self.statusToast = "启动录音失败：\(error.localizedDescription)"
        }
    }

    func finishRecording() {
        let elapsed: Int
        if case .recording(let sec) = phase {
            elapsed = max(1, sec)
        } else {
            elapsed = 1
        }
        recorder?.stop()
        recorder = nil
        phase = .recorded(durationSeconds: elapsed)
    }

    func togglePlayback(for key: String) {
        if isPlayingBack {
            player?.stop()
            isPlayingBack = false
            return
        }
        let url = recordingURL(for: key)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        if let av = try? AVAudioPlayer(contentsOf: url) {
            av.prepareToPlay()
            av.play()
            self.player = av
            self.isPlayingBack = true
        }
    }

    func tickEverySecond(for key: String) {
        if isPlayingBack, let player, !player.isPlaying {
            isPlayingBack = false
        }
        switch phase {
        case .preparing(let rem):
            if rem > 1 {
                phase = .preparing(remainingSeconds: rem - 1)
            } else {
                startRecording(for: key)
            }
        case .recording(let el):
            if el >= 120 {
                finishRecording()
            } else {
                phase = .recording(elapsedSeconds: el + 1)
            }
        case .idle, .recorded:
            break
        }
    }

    func stopAll() {
        recorder?.stop()
        recorder = nil
        player?.stop()
        player = nil
        isPlayingBack = false
    }
}

private extension AVAudioRecorder {
    func prepareToPlay_compat() {
        _ = self.prepareToRecord()
    }
}

// MARK: - 4. Widget Shared Snapshot & NSUbiquitousKeyValueStore Real-Time Bridge

struct EnglishWidgetSharedPayload: Codable, Sendable {
    let updatedAt: Date
    let targetGoalTitle: String
    let daysUntilExam: Int?
    let todayActivity: Int
    let dailyGoal: Int
    let activeDays: Int
    let featuredLemma: String
    let featuredPhonetic: String
    let featuredDefinition: String
    let featuredClozeSentence: String
    let featuredSourceBadge: String
    let recent28Heatmap: [Int]
}

enum WidgetAndKVSSyncBridge {
    static let appGroupSuite = "group.com.anymoice.english"
    static let widgetPayloadKey = "English.widgetPayload.v1"
    static let kvsSnapshotKey = "English.kvsLightweightSync.v1"

    struct KVSLightweightRecord: Codable, Sendable {
        let updatedAt: Date
        let activeWordBookId: String
        let dailyWordGoal: Int
        let targetGoalRaw: String
        let dailyActivityCounts: [String: Int]
        let bookmarkedQuestionKeys: [String]
        let dismissedWrongQuestionKeys: [String]
    }

    @MainActor
    static func publishFromDataStore(_ store: EnglishDataStore) {
        // 1. Build Widget Payload (stored in both standard & App Group UserDefaults)
        let cal = Calendar.current
        let today = Date()
        let heat28: [Int] = (0..<28).reversed().map { off in
            guard let d = cal.date(byAdding: .day, value: -off, to: today) else { return 0 }
            return store.dailyActivityCounts[EnglishDataStore.dayKey(for: d)] ?? 0
        }
        let daysLeft: Int? = store.examCountdownDate.map { target in
            max(0, cal.dateComponents([.day], from: cal.startOfDay(for: today), to: cal.startOfDay(for: target)).day ?? 0)
        }

        let sampleWord = store.collectedWords.first
        let lemma = sampleWord?.lemma ?? "resilience"
        let phonetic = sampleWord?.phonetic ?? "/rɪˈzɪliəns/"
        let definition = sampleWord?.briefDefinition ?? "n. 韧性；恢复力；适应逆境的能力"
        let rawSent = sampleWord?.occurrences.first?.sentenceText
            ?? "Psychological resilience enables individuals to adapt constructively to unexpected academic challenges."
        let source = sampleWord?.occurrences.first?.sourceTitle ?? "剑雅与考研高频学术核心词"
        let masked = rawSent.replacingOccurrences(
            of: "(?i)\\b" + NSRegularExpression.escapedPattern(for: String(lemma.prefix(max(3, lemma.count - 1)))) + "[a-z]*",
            with: "______",
            options: .regularExpression
        )

        let payload = EnglishWidgetSharedPayload(
            updatedAt: today,
            targetGoalTitle: store.targetGoal.rawValue,
            daysUntilExam: daysLeft,
            todayActivity: store.todayActivityCount,
            dailyGoal: store.dailyWordGoal,
            activeDays: store.activeStudyDaysCount,
            featuredLemma: lemma,
            featuredPhonetic: phonetic,
            featuredDefinition: definition,
            featuredClozeSentence: masked.replacingOccurrences(of: "\n", with: " "),
            featuredSourceBadge: source,
            recent28Heatmap: heat28
        )

        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: widgetPayloadKey)
            UserDefaults(suiteName: appGroupSuite)?.set(data, forKey: widgetPayloadKey)
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }

        // 2. Push lightweight real-time state to NSUbiquitousKeyValueStore
        let kvsRec = KVSLightweightRecord(
            updatedAt: store.preferencesUpdatedAt,
            activeWordBookId: store.activeWordBookId,
            dailyWordGoal: store.dailyWordGoal,
            targetGoalRaw: store.targetGoal.rawValue,
            dailyActivityCounts: Dictionary(uniqueKeysWithValues: store.dailyActivityCounts.suffix(60)),
            bookmarkedQuestionKeys: Array(store.bookmarkedQuestionKeys.prefix(300)),
            dismissedWrongQuestionKeys: Array(store.dismissedWrongQuestionKeys.prefix(300))
        )
        if let kvsData = try? JSONEncoder().encode(kvsRec) {
            NSUbiquitousKeyValueStore.default.set(kvsData, forKey: kvsSnapshotKey)
        }
    }

    @MainActor
    static func pullFromKVSIfNeeded(into store: EnglishDataStore) {
        guard let data = NSUbiquitousKeyValueStore.default.data(forKey: kvsSnapshotKey),
              let rec = try? JSONDecoder().decode(KVSLightweightRecord.self, from: data) else {
            return
        }
        var changed = false
        for (day, val) in rec.dailyActivityCounts {
            let cur = store.dailyActivityCounts[day] ?? 0
            if val > cur {
                store.dailyActivityCounts[day] = val
                changed = true
            }
        }
        let beforeBM = store.bookmarkedQuestionKeys.count
        store.bookmarkedQuestionKeys.formUnion(rec.bookmarkedQuestionKeys)
        if store.bookmarkedQuestionKeys.count != beforeBM { changed = true }

        let beforeDM = store.dismissedWrongQuestionKeys.count
        store.dismissedWrongQuestionKeys.formUnion(rec.dismissedWrongQuestionKeys)
        if store.dismissedWrongQuestionKeys.count != beforeDM { changed = true }

        if changed {
            store.saveToDisk(pushToCloud: false)
        }
    }
}

// MARK: - 5. Item 5: Sentence-by-Sentence Listening Dictation Studio ("精听听写舱")

struct DictationTokenDiff: Identifiable, Equatable, Sendable {
    enum Status: String, Sendable {
        case matched
        case grammarSlip
        case missing
        case extra
    }

    let id: String
    let token: String
    let typedNote: String?
    let status: Status
}

@MainActor
@Observable
final class ListeningDictationController {
    var isExpanded: Bool = false
    var currentSentenceIndex: Int = 0
    var userInput: String = ""
    var showFirstLetterHint: Bool = false
    var isEvaluated: Bool = false
    var diffs: [DictationTokenDiff] = []
    var accuracyPct: Int = 0
    var diagnosticSummary: String = ""

    private static let weakFunctionWords: Set<String> = [
        "a", "an", "the", "in", "on", "at", "to", "of", "for", "by", "with", "as", "and", "or", "that", "are", "was", "were", "have", "has", "had"
    ]

    static func practiceSentences(in document: ArticleDocument) -> [ArticleSentence] {
        let timestamped = document.paragraphs.flatMap(\.sentences).filter {
            $0.audioStart != nil && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if !timestamped.isEmpty { return timestamped }
        return document.paragraphs.flatMap(\.sentences).filter {
            $0.text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 12
        }
    }

    static func maskedFirstLetterHint(for rawText: String) -> String {
        rawText
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ")
            .map { sub -> String in
                let chars = Array(sub)
                guard let firstLetterIdx = chars.firstIndex(where: \.isLetter) else { return String(sub) }
                return chars.enumerated().map { idx, ch in
                    if idx <= firstLetterIdx || !ch.isLetter { return String(ch) }
                    return "_"
                }.joined()
            }
            .joined(separator: " ")
    }

    private static func cleanWord(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
    }

    private static func isSameStemInflection(_ a: String, _ b: String) -> Bool {
        guard a != b, min(a.count, b.count) >= 4 else { return false }
        func stem(_ w: String) -> String {
            if w.hasSuffix("ies") && w.count > 4 { return String(w.dropLast(3)) + "y" }
            if w.hasSuffix("ied") && w.count > 4 { return String(w.dropLast(3)) + "y" }
            if w.hasSuffix("ing") && w.count > 5 { return String(w.dropLast(3)) }
            if w.hasSuffix("ed") && w.count > 4 { return String(w.dropLast(2)) }
            if w.hasSuffix("es") && w.count > 4 { return String(w.dropLast(2)) }
            if w.hasSuffix("s") && w.count > 3 { return String(w.dropLast(1)) }
            if w.hasSuffix("d") && w.count > 4 { return String(w.dropLast(1)) }
            return w
        }
        let sa = stem(a)
        let sb = stem(b)
        return sa == sb || sa.hasPrefix(sb) || sb.hasPrefix(sa)
    }

    static func evaluate(expectedText: String, typedText: String) -> (diffs: [DictationTokenDiff], accuracyPct: Int, summary: String) {
        let expDisplay = expectedText
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ")
            .map(String.init)
            .filter { !cleanWord($0).isEmpty }
        let usrDisplay = typedText
            .replacingOccurrences(of: "\n", with: " ")
            .split(separator: " ")
            .map(String.init)
            .filter { !cleanWord($0).isEmpty }

        let expNorm = expDisplay.map(cleanWord)
        let usrNorm = usrDisplay.map(cleanWord)
        let n = expNorm.count
        let m = usrNorm.count
        guard n > 0 else { return ([], 100, "本句为空") }

        // LCS table with stem-equivalence awareness
        var dp = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    if expNorm[i] == usrNorm[j] || isSameStemInflection(expNorm[i], usrNorm[j]) {
                        dp[i][j] = 1 + dp[i + 1][j + 1]
                    } else {
                        dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                    }
                }
            }
        }

        var out: [DictationTokenDiff] = []
        var exactMatches = 0
        var endingSlips = 0
        var functionMisses = 0
        var i = 0, j = 0, k = 0

        while i < n && j < m {
            if expNorm[i] == usrNorm[j] {
                exactMatches += 1
                out.append(DictationTokenDiff(id: "d_\(k)", token: expDisplay[i], typedNote: nil, status: .matched))
                i += 1; j += 1; k += 1
            } else if isSameStemInflection(expNorm[i], usrNorm[j]) && dp[i][j] == 1 + dp[i + 1][j + 1] {
                endingSlips += 1
                out.append(DictationTokenDiff(id: "d_\(k)", token: expDisplay[i], typedNote: usrDisplay[j], status: .grammarSlip))
                i += 1; j += 1; k += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                let isWeak = weakFunctionWords.contains(expNorm[i])
                if isWeak { functionMisses += 1 }
                out.append(DictationTokenDiff(id: "d_\(k)", token: expDisplay[i], typedNote: nil, status: isWeak ? .grammarSlip : .missing))
                i += 1; k += 1
            } else {
                out.append(DictationTokenDiff(id: "d_\(k)", token: usrDisplay[j], typedNote: nil, status: .extra))
                j += 1; k += 1
            }
        }
        while i < n {
            let isWeak = weakFunctionWords.contains(expNorm[i])
            if isWeak { functionMisses += 1 }
            out.append(DictationTokenDiff(id: "d_\(k)", token: expDisplay[i], typedNote: nil, status: isWeak ? .grammarSlip : .missing))
            i += 1; k += 1
        }
        while j < m {
            out.append(DictationTokenDiff(id: "d_\(k)", token: usrDisplay[j], typedNote: nil, status: .extra))
            j += 1; k += 1
        }

        let pct = Int((Double(exactMatches) / Double(max(1, n)) * 100.0).rounded())
        var notes: [String] = []
        if endingSlips > 0 { notes.append("词尾单复数/时态偏差 \(endingSlips) 处") }
        if functionMisses > 0 { notes.append("弱读冠词/介词漏听 \(functionMisses) 处") }
        if notes.isEmpty {
            notes.append(pct == 100 ? "全句零误差精准捕获" : "重点复听高亮漏词连读处")
        }
        return (out, pct, notes.joined(separator: " · "))
    }

    func checkAgainst(sentence: ArticleSentence) {
        let res = Self.evaluate(expectedText: sentence.text, typedText: userInput)
        self.diffs = res.diffs
        self.accuracyPct = res.accuracyPct
        self.diagnosticSummary = res.summary
        self.isEvaluated = true
    }

    func selectSentence(index: Int, total: Int) {
        guard total > 0 else { return }
        currentSentenceIndex = min(max(0, index), total - 1)
        userInput = ""
        isEvaluated = false
        diffs = []
    }
}

// MARK: - 6. Item 3: CET-4/6 & IELTS Fuzzy Audio Filename Matcher + Per-Paper Custom Mirror Downloader

enum CETAudioMatcherService {
    private static let audioExts: Set<String> = ["mp3", "m4a", "aac", "wav"]
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cachedDirPath: String = ""
    nonisolated(unsafe) private static var cachedSignatureMap: [String: URL] = [:]

    /// Normalizes diverse real-world CET & Cambridge IELTS audio filenames into a canonical key.
    /// Examples:
    ///   "2024年12月英语六级听力第1套.mp3" / "CET6_202412_Set1.mp3" / "cet6_2024_12_s1.mp3" -> "cet6_2024_12_s1"
    ///   "剑20_Test3_Part2.mp3" / "T3S2.mp3" (inside Cam20 folder) / "cam20_t3_l2.m4a" -> "cam20_t3_l2"
    static func canonicalSignature(from rawName: String, parentFolderHint: String = "") -> String? {
        let combined = "\(parentFolderHint)/\(rawName)".lowercased()
        let base = (rawName as NSString).deletingPathExtension.lowercased()

        // 1. Check CET-4 / CET-6 pattern
        let isCET6 = combined.contains("cet6") || combined.contains("cet-6") || combined.contains("六级")
        let isCET4 = !isCET6 && (combined.contains("cet4") || combined.contains("cet-4") || combined.contains("四级"))
        if isCET4 || isCET6 {
            let level = isCET6 ? "cet6" : "cet4"
            var yearStr: String?
            var monthInt: Int?

            if let yrMatch = combined.range(of: "20[12]\\d", options: .regularExpression) {
                yearStr = String(combined[yrMatch])
                let afterYr = String(combined[yrMatch.upperBound...])
                if afterYr.hasPrefix("12") || combined.contains("12月") || combined.contains("_12_") || combined.contains("-12-") {
                    monthInt = 12
                } else if afterYr.hasPrefix("06") || combined.contains("6月") || combined.contains("_06_") || combined.contains("-06-") || combined.contains("_6_") {
                    monthInt = 6
                } else if afterYr.hasPrefix("09") || combined.contains("9月") || combined.contains("_09_") {
                    monthInt = 9
                } else if afterYr.hasPrefix("03") || combined.contains("3月") || combined.contains("_03_") {
                    monthInt = 3
                }
            }
            guard let yr = yearStr else { return nil }
            let mo = monthInt ?? 6

            var setNum = 1
            if base.range(of: "(?:_s2|set\\s*2|第\\s*2\\s*套|第二套|[-_]2$)", options: .regularExpression) != nil {
                setNum = 2
            } else if base.range(of: "(?:_s3|set\\s*3|第\\s*3\\s*套|第三套|[-_]3$)", options: .regularExpression) != nil {
                setNum = 3
            }
            return String(format: "%@_%@_%02d_s%d", level, yr, mo, setNum)
        }

        // 2. Check Cambridge IELTS 4–21 pattern
        var bookNum: Int?
        if let m = combined.range(of: "(?:cam|cambridge[_\\s-]*ielts[_\\s-]*|ielts[_\\s-]*|剑桥雅思|剑)\\s*(0?[4-9]|1\\d|2[01])\\b", options: .regularExpression) {
            let sub = String(combined[m])
            let digits = sub.filter(\.isNumber)
            bookNum = Int(digits)
        }
        if let b = bookNum {
            var testNum: Int?
            var partNum: Int?
            if let tm = base.range(of: "(?:test\\s*|t)([1-4])", options: .regularExpression) {
                testNum = Int(String(base[tm]).filter(\.isNumber))
            } else if let tm2 = combined.range(of: "(?:test\\s*|/t)([1-4])", options: .regularExpression) {
                testNum = Int(String(combined[tm2]).filter(\.isNumber))
            }
            if let pm = base.range(of: "(?:part\\s*|section\\s*|l|s|p)([1-4])$", options: .regularExpression) {
                partNum = Int(String(base[pm]).filter(\.isNumber))
            } else if let pm2 = base.range(of: "t[1-4][lsp]([1-4])", options: .regularExpression) {
                partNum = Int(String(base[pm2]).suffix(1))
            }
            if let t = testNum, let p = partNum {
                return String(format: "cam%02d_t%d_l%d", b, t, p)
            }
        }
        return nil
    }

    static func fuzzyMatchAudioURL(requestedFilename: String, searchRoots: [URL]) -> URL? {
        guard let targetSig = canonicalSignature(from: requestedFilename) else { return nil }
        let fm = FileManager.default
        let existingRoots = searchRoots.filter { fm.fileExists(atPath: $0.path) }
        guard !existingRoots.isEmpty else { return nil }

        let cacheKey = existingRoots.map(\.path).joined(separator: "|")
        lock.lock()
        if cachedDirPath == cacheKey, let hit = cachedSignatureMap[targetSig], fm.fileExists(atPath: hit.path) {
            lock.unlock()
            return hit
        }
        lock.unlock()

        var built: [String: URL] = [:]
        for root in existingRoots {
            guard let enumerator = fm.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            for case let fileURL as URL in enumerator {
                if enumerator.level > 4 { enumerator.skipDescendants(); continue }
                guard audioExts.contains(fileURL.pathExtension.lowercased()) else { continue }
                let parentHint = fileURL.deletingLastPathComponent().path
                if let sig = canonicalSignature(from: fileURL.lastPathComponent, parentFolderHint: parentHint),
                   built[sig] == nil {
                    built[sig] = fileURL
                }
            }
        }

        lock.lock()
        cachedDirPath = cacheKey
        cachedSignatureMap = built
        lock.unlock()
        return built[targetSig]
    }

    static func invalidateCache() {
        lock.lock()
        cachedDirPath = ""
        cachedSignatureMap.removeAll()
        lock.unlock()
    }

    static func downloadAudioFromMirror(filename: String, mirrorBaseURL: String) async throws -> URL {
        let trimmedBase = mirrorBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmedBase.isEmpty,
              let remoteURL = URL(string: "\(trimmedBase)/\(filename)") else {
            throw NSError(domain: "CETAudioMatcherService", code: -1, userInfo: [NSLocalizedDescriptionKey: "请先在「我的 → 外置听力音频库挂载」填写有效的音频镜像前缀 URL"])
        }
        let (data, resp) = try await URLSession.shared.data(from: remoteURL)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode), data.count > 4_096 else {
            throw NSError(domain: "CETAudioMatcherService", code: -2, userInfo: [NSLocalizedDescriptionKey: "镜像源未找到音频 \(filename) 或返回无效文件"])
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let audioDir = appSupport.appendingPathComponent("EnglishPacks/Audio", isDirectory: true)
        try FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)
        let dest = audioDir.appendingPathComponent(filename)
        try data.write(to: dest, options: .atomic)
        invalidateCache()
        return dest
    }
}
