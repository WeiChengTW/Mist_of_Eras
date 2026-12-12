import AVFoundation
import Foundation
import MistCore
import os

/// 抵達古蹟語音導覽服務（封裝 `AVSpeechSynthesizer` 繁中 `zh-TW` 朗讀，設定 `.playback` + `.duckOthers` 溫柔壓低背景音樂）
@MainActor
public final class StorySpeechService: NSObject, ObservableObject {
    private static let autoSpeakDefaultsKey = "mist_of_eras.auto_speak_on_unlock"
    private nonisolated static let logger = Logger(subsystem: "com.mistoferas.app", category: "StorySpeechService")

    @Published public var autoSpeakOnUnlock: Bool {
        didSet {
            UserDefaults.standard.set(autoSpeakOnUnlock, forKey: Self.autoSpeakDefaultsKey)
        }
    }
    @Published public var preferredLanguage: AppLanguage = .traditionalChinese

    @Published public private(set) var isSpeaking: Bool = false
    @Published public private(set) var isPaused: Bool = false
    @Published public private(set) var speakingLandmarkID: String?

    private let synthesizer = AVSpeechSynthesizer()

    public override init() {
        self.autoSpeakOnUnlock = UserDefaults.standard.object(forKey: Self.autoSpeakDefaultsKey) as? Bool ?? false
        super.init()
        synthesizer.delegate = self
    }

    /// Speaks a landmark's title, era, summary, and optionally full story + fun fact in the active language.
    public func speak(landmark: HistoricalLandmark, includeFullStory: Bool, language: AppLanguage? = nil) {
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }

        configureAudioSessionForSpeech()

        let lang = (language ?? preferredLanguage).resolved
        let name = landmark.localizedName(for: lang)
        let eraName = landmark.era.displayName(for: lang)
        let year = landmark.localizedYearBuilt(for: lang)
        let summary = landmark.localizedSummary(for: lang)
        let full = landmark.localizedFullStory(for: lang)

        var segments: [String] = []
        switch lang {
        case .traditionalChinese, .system:
            segments.append("\(name)，\(eraName)，建於\(year)。")
        case .english:
            segments.append("\(name), \(eraName), \(year).")
        case .japanese:
            segments.append("\(name)、\(eraName)、\(year)。")
        }
        if !summary.isEmpty {
            segments.append(summary)
        }
        if includeFullStory {
            if !full.isEmpty && full != summary {
                segments.append(full)
            }
            if !landmark.funFact.isEmpty && lang == .traditionalChinese {
                segments.append("歷史檔案冷知識：\(landmark.funFact)")
            }
        }

        let script = segments.joined(separator: " ")
        guard !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let utterance = AVSpeechUtterance(string: script)
        utterance.voice = AVSpeechSynthesisVoice(language: lang.speechVoiceCode)
            ?? AVSpeechSynthesisVoice(language: lang.languageCode)
            ?? AVSpeechSynthesisVoice(language: Locale.current.identifier)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.94
        utterance.pitchMultiplier = 1.0
        utterance.postUtteranceDelay = 0.25

        speakingLandmarkID = landmark.id
        isSpeaking = true
        isPaused = false
        synthesizer.speak(utterance)
    }

    /// Toggles pause/resume for active speech playback.
    public func togglePause() {
        if isPaused {
            if synthesizer.continueSpeaking() {
                isPaused = false
                isSpeaking = true
            }
        } else if isSpeaking {
            if synthesizer.pauseSpeaking(at: .word) {
                isPaused = true
            }
        }
    }

    /// Immediately stops narration and restores ducked background audio.
    public func stop() {
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        resetPlaybackState()
    }

    private func configureAudioSessionForSpeech() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            try session.setActive(true, options: [])
        } catch {
            Self.logger.error("Failed to activate speech audio session: \(error.localizedDescription, privacy: .public)")
        }
        #endif
    }

    private func restoreAudioSessionAfterSpeech() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            Self.logger.debug("Audio session deactivation skipped: \(error.localizedDescription, privacy: .public)")
        }
        #endif
    }

    private func resetPlaybackState() {
        isSpeaking = false
        isPaused = false
        speakingLandmarkID = nil
        restoreAudioSessionAfterSpeech()
    }
}

extension StorySpeechService: AVSpeechSynthesizerDelegate {
    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.resetPlaybackState()
        }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.resetPlaybackState()
        }
    }
}
