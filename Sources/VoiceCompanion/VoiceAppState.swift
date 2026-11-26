import AppKit
import AVFoundation
import Foundation

enum VoicePhase: Equatable {
    case loadingModel
    case ready
    case requestingMicrophone
    case recording
    case finalizing
    case needsAccessibility
    case needsShortcutAccess
    case needsModel
    case error(String)

    var statusText: String {
        switch self {
        case .loadingModel:
            return "Loading local model"
        case .ready:
            return "Ready — Option + Space"
        case .requestingMicrophone:
            return "Waiting for microphone access"
        case .recording:
            return "Recording — Option + Space to stop"
        case .finalizing:
            return "Transcribing locally"
        case .needsAccessibility:
            return "Accessibility permission needed"
        case .needsShortcutAccess:
            return "Global shortcut permission needed"
        case .needsModel:
            return "Local model not found"
        case let .error(message):
            return message
        }
    }

    var menuIcon: String {
        switch self {
        case .recording:
            return "mic.fill"
        case .requestingMicrophone, .finalizing:
            return "ellipsis.circle.fill"
        case .ready:
            return "waveform"
        case .error, .needsAccessibility, .needsShortcutAccess, .needsModel:
            return "exclamationmark.triangle.fill"
        case .loadingModel:
            return "hourglass"
        }
    }
}

@MainActor
final class VoiceAppState: ObservableObject {
    private static let setupDismissedKey = "VoiceCompanion.didDismissSetup"

    @Published private(set) var phase: VoicePhase = .loadingModel
    @Published private(set) var isAccessibilityTrusted = false
    @Published private(set) var isGlobalShortcutActive = false
    @Published private(set) var isMicrophoneAuthorized = false
    @Published private(set) var history: [TranscriptRecord] = []
    @Published private(set) var mostRecentTranscript = ""
    @Published private(set) var isReadingAloud = false
    @Published private(set) var audioRetentionEnabled = false

    private let audioRecorder = AudioRecorder()
    private let whisperEngine: WhisperEngine
    private let rollingTranscriber: RollingTranscriptCoordinator
    private let hotkey = OptionSpaceHotkey()
    private let overlay = OverlayController()
    private let textDeliverer = TextDeliverer()
    private let textToSpeech: TextToSpeechService
    private let historyStore = HistoryStore()
    private let audioRetentionStore = AudioRetentionStore()
    private var recordingTarget: FocusedTextTarget?
    private var modelReady = false
    private var rollingTimer: Timer?
    private lazy var setupWindowController = SetupWindowController(state: self) {
        UserDefaults.standard.set(true, forKey: Self.setupDismissedKey)
    }

    init() {
        let engine = WhisperEngine()
        let textToSpeech = TextToSpeechService()
        whisperEngine = engine
        rollingTranscriber = RollingTranscriptCoordinator(engine: engine)
        self.textToSpeech = textToSpeech
        history = historyStore.load()
        audioRetentionEnabled = audioRetentionStore.isEnabled
        hotkey.onToggle = { [weak self] in
            self?.toggleRecording()
        }
        textToSpeech.onSpeakingChanged = { [weak self] speaking in
            self?.isReadingAloud = speaking
            if !speaking {
                self?.overlay.hide()
            }
        }
        refreshPermissions(requestPrompt: false)
        loadModel()
        DispatchQueue.main.async { [weak self] in
            self?.showSetupWindowIfNeeded()
        }
    }

    var isRecording: Bool {
        phase == .recording
    }

    var isStartingRecording: Bool {
        phase == .requestingMicrophone
    }

    var isFinalizing: Bool {
        phase == .finalizing
    }

    func refreshPermissions(requestPrompt: Bool = false) {
        if requestPrompt {
            isAccessibilityTrusted = OptionSpaceHotkey.requestAccessibilityTrust()
        } else {
            isAccessibilityTrusted = OptionSpaceHotkey.accessibilityIsTrusted
        }

        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            isMicrophoneAuthorized = true
        default:
            isMicrophoneAuthorized = false
        }

        if isAccessibilityTrusted {
            isGlobalShortcutActive = hotkey.start()
        } else {
            hotkey.stop()
            isGlobalShortcutActive = false
        }

        guard modelReady, phase != .requestingMicrophone, phase != .recording, phase != .finalizing else {
            return
        }

        if !isAccessibilityTrusted {
            phase = .needsAccessibility
        } else if !isGlobalShortcutActive {
            phase = .needsShortcutAccess
        } else {
            phase = .ready
        }
    }

    func requestAccessibility() {
        refreshPermissions(requestPrompt: true)
        if !isAccessibilityTrusted {
            overlay.show(.error("Enable Accessibility, then press Refresh"), hideAfter: 3)
        }
    }

    func openSetupWindow() {
        setupWindowController.show()
    }

    func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func toggleRecording() {
        switch phase {
        case .recording:
            stopRecording()
        case .requestingMicrophone, .finalizing, .loadingModel:
            return
        default:
            startRecording()
        }
    }

    func deleteAllHistory() {
        var failures: [String] = []
        do {
            try historyStore.deleteAll()
        } catch {
            failures.append(error.localizedDescription)
        }
        do {
            try audioRetentionStore.deleteAll()
        } catch {
            failures.append(error.localizedDescription)
        }

        if failures.isEmpty {
            history = []
            mostRecentTranscript = ""
        } else {
            presentError("Could not delete all local history: \(failures.joined(separator: "; "))")
        }
    }

    func setAudioRetention(enabled: Bool) {
        audioRetentionStore.isEnabled = enabled
        audioRetentionEnabled = enabled
    }

    func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func undoLastPaste() {
        if textDeliverer.undoMostRecentDelivery() {
            overlay.show(.delivered, hideAfter: 1.0)
        } else {
            overlay.show(.error("Undo is no longer available"), hideAfter: 2)
        }
    }

    func readSelectedTextAloud() {
        guard isAccessibilityTrusted else {
            requestAccessibility()
            return
        }
        guard let selectedText = SelectedTextReader.selectedText() else {
            overlay.show(.error("Select non-sensitive text first"), hideAfter: 2)
            return
        }

        textToSpeech.speak(selectedText)
        isReadingAloud = true
        overlay.show(.speaking)
    }

    func stopReadingAloud() {
        textToSpeech.stop()
        isReadingAloud = false
        overlay.hide()
    }

    private func loadModel() {
        guard let modelURL = ModelLocator.locate() else {
            modelReady = false
            phase = .needsModel
            return
        }

        phase = .loadingModel
        Task { [weak self, whisperEngine] in
            do {
                try await whisperEngine.load(modelURL: modelURL)
                self?.modelDidLoad()
            } catch {
                self?.modelDidFailToLoad(error)
            }
        }
    }

    private func modelDidLoad() {
        modelReady = true
        refreshPermissions(requestPrompt: false)
    }

    private func modelDidFailToLoad(_ error: Error) {
        modelReady = false
        presentError(error.localizedDescription)
    }

    private func showSetupWindowIfNeeded() {
        let setupWasDismissed = UserDefaults.standard.bool(forKey: Self.setupDismissedKey)
        if !setupWasDismissed || !isAccessibilityTrusted || !isMicrophoneAuthorized {
            setupWindowController.show()
        }
    }

    private func startRecording() {
        guard modelReady else {
            phase = .needsModel
            overlay.show(.error("Local model is not ready"), hideAfter: 2)
            return
        }

        guard isAccessibilityTrusted else {
            phase = .needsAccessibility
            requestAccessibility()
            return
        }

        let target = FocusedTextTarget.capture()
        if target?.isSensitive == true {
            overlay.show(.error("Protected field — dictation was not started"), hideAfter: 3)
            return
        }
        phase = .requestingMicrophone
        overlay.show(.requestingMicrophone)

        Task { [weak self] in
            guard let self else {
                return
            }

            let granted = await AudioRecorder.requestPermission()
            guard granted else {
                self.microphoneWasDenied()
                return
            }

            self.microphoneWasGranted()
            do {
                await self.rollingTranscriber.begin()
                try self.audioRecorder.start()
                self.recordingTarget = target
                self.startRollingTimer()
                self.phase = .recording
                self.overlay.show(.recording)
            } catch {
                self.presentError(error.localizedDescription)
            }
        }
    }

    private func microphoneWasGranted() {
        isMicrophoneAuthorized = true
    }

    private func microphoneWasDenied() {
        isMicrophoneAuthorized = false
        presentError(AudioRecorderError.microphoneDenied.localizedDescription)
    }

    private func stopRecording() {
        rollingTimer?.invalidate()
        rollingTimer = nil
        phase = .finalizing
        overlay.show(.finalizing)
        let target = recordingTarget
        recordingTarget = nil

        do {
            let samples = try audioRecorder.stop()
            guard samples.count >= 1_600 else {
                throw WhisperEngineError.transcriptionFailed("The recording was too short to transcribe.")
            }

            Task { [weak self, rollingTranscriber] in
                do {
                    let rawTranscript = try await rollingTranscriber.finish(samples: samples)
                    self?.handleTranscript(rawTranscript, target: target, audioSamples: samples)
                } catch {
                    self?.handleTranscriptionError(error)
                }
            }
        } catch {
            presentError(error.localizedDescription)
        }
    }

    private func handleTranscript(_ rawTranscript: String, target: FocusedTextTarget?, audioSamples: [Float]) {
        let transcript = TranscriptFormatter.format(rawTranscript)
        guard !transcript.isEmpty else {
            presentError("No speech was recognized. Please try again.")
            return
        }

        let result = textDeliverer.deliver(transcript, to: target)
        if case .blockedSensitiveField = result {
            phase = .ready
            overlay.show(.error("Sensitive field — transcript not stored or delivered"), hideAfter: 3)
            return
        }

        mostRecentTranscript = transcript
        let recordID = UUID()
        let audioFileName: String?
        if audioRetentionEnabled {
            audioFileName = try? audioRetentionStore.save(samples: audioSamples, id: recordID)
        } else {
            audioFileName = nil
        }
        let record = TranscriptRecord(id: recordID, text: transcript, audioFileName: audioFileName)
        history.insert(record, at: 0)
        do {
            try historyStore.save(history)
        } catch {
            // Delivery still succeeds even if history cannot be persisted.
        }

        switch result {
        case .pasted:
            phase = .ready
            overlay.show(.delivered, hideAfter: 1.6)
        case let .copiedForManualPaste(message):
            phase = .ready
            overlay.show(.copiedForManualPaste, hideAfter: 2.4)
            mostRecentTranscript = transcript
            _ = message
        case .blockedSensitiveField:
            phase = .ready
            overlay.show(.error("Sensitive field — transcript not delivered"), hideAfter: 3)
        }
    }

    private func handleTranscriptionError(_ error: Error) {
        presentError(error.localizedDescription)
    }

    private func startRollingTimer() {
        rollingTimer?.invalidate()
        rollingTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.phase == .recording else {
                    return
                }
                let snapshot = self.audioRecorder.snapshot()
                Task { [rollingTranscriber = self.rollingTranscriber] in
                    await rollingTranscriber.processAvailable(samples: snapshot)
                }
            }
        }
    }

    private func presentError(_ message: String) {
        phase = .error(message)
        overlay.show(.error(message), hideAfter: 3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.phase == .error(message) else {
                return
            }
            if !self.modelReady {
                self.phase = .needsModel
            } else if !self.isAccessibilityTrusted {
                self.phase = .needsAccessibility
            } else if !self.isGlobalShortcutActive {
                self.phase = .needsShortcutAccess
            } else {
                self.phase = .ready
            }
        }
    }
}
