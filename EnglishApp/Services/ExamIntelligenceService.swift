import Foundation
import SwiftUI
import Observation
import AVFoundation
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

@MainActor
@Observable
final class SpeakingRecorderController {
    var phase: SpeakingStudioPhase = .idle
    var isPlayingBack: Bool = false
    var activeKey: String = ""
    var statusToast: String?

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

    func syncKey(_ key: String) {
        guard activeKey != key else { return }
        stopAll()
        activeKey = key
        let url = recordingURL(for: key)
        if FileManager.default.fileExists(atPath: url.path),
           let av = try? AVAudioPlayer(contentsOf: url) {
            phase = .recorded(durationSeconds: max(1, Int(av.duration.rounded())))
        } else {
            phase = .idle
        }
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
