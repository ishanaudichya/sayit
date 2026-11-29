import AppKit
import Observation
import OSLog

/// Central state machine: idle → recording (Fn down) → finishing (Fn up) → inserted → idle.
@MainActor
@Observable
final class AppController {
    static let shared = AppController()

    enum Status: Equatable {
        case idle
        case recording
        case finishing
        case inserted
        case error(String)
    }

    enum SpeechAssets: Equatable {
        case preparing
        case ready(String)
        case failed(String)
    }

    var status: Status = .idle
    var audioLevel: Float = 0
    var liveTranscript: String = ""
    /// Double-tap Fn locks recording on until the next Fn tap.
    private(set) var handsFree = false
    private(set) var speechAssets: SpeechAssets = .preparing
    let permissions = PermissionsModel()

    private let hotkey = HotkeyMonitor()
    private let audio = AudioEngineController()
    private let inserter = TextInserter()
    private let bubble = BubbleWindowController()
    private var transcriber: DictationTranscriber?
    private var setupTask: Task<Void, Never>?
    private var assetPreparation: Task<Void, Never>?
    private var feedbackResetTask: Task<Void, Never>?
    private var recordingStartedAt: Date?
    private var recordingSignpostID: OSSignpostID?
    private var watchdog: Timer?
    private var lastFnDown: Date?
    private var insertionTarget: TextInserter.Target?
    private var escMonitors: [Any] = []

    /// Hard cap so a stuck session can never hold the mic open indefinitely.
    private static let maxRecordingSeconds: TimeInterval = 120
    private static let signposter = OSSignposter(subsystem: "dev.ishan.sayit", category: "Dictation")
    private static let timingLog = Logger(subsystem: "dev.ishan.sayit", category: "DictationTiming")

    func start() {
        UserDefaults.standard.register(defaults: [
            "soundsEnabled": true,
            "hapticsEnabled": true,
            "smartFormattingEnabled": SmartFormatter.defaultEnabled,
            "matchToneEnabled": true,
            "punctuationMode": "auto",
        ])
        Appearance.applyStored()
        _ = Store.shared // load history + dictionary
        if UserDefaults.standard.bool(forKey: "smartFormattingEnabled") {
            SmartFormatter.shared.prewarm()
        }
        prepareSpeechAssets()
        audio.onLevel = { [weak self] level in
            Task { @MainActor in self?.audioLevel = level }
        }
        hotkey.onFnDown = { [weak self] in self?.fnDown() }
        hotkey.onFnUp = { [weak self] in self?.fnUp() }
        hotkey.onCancel = { [weak self] in self?.cancelDictation() }
        refreshPermissions()
    }

    func refreshPermissions() {
        permissions.refresh()
        hotkey.setEnabled(permissions.canArmShortcut)
        if permissions.canArmShortcut {
            bubble.prepare()
            _ = SoundPlayer.shared
        } else if case .recording = status {
            cancelDictation()
        }
    }

    func prepareSpeechAssets() {
        guard assetPreparation == nil else { return }
        speechAssets = .preparing
        assetPreparation = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            defer { self.assetPreparation = nil }
            do {
                let locale = try await DictationTranscriber.prepareAssets()
                let identifier = locale.identifier(.bcp47)
                let label = Locale.current.localizedString(forIdentifier: identifier) ?? identifier
                self.speechAssets = .ready(label)
            } catch {
                let message = (error as? SaeItError)?.errorDescription
                    ?? "Connect to the internet and retry the language download."
                self.speechAssets = .failed(message)
                NSLog("SaeIt: speech asset preparation failed: \(error)")
            }
        }
    }

    private func fnDown() {
        refreshPermissions()
        guard permissions.canArmShortcut else { return }
        switch status {
        case .recording:
            // In hands-free mode, a tap ends the dictation.
            if handsFree { endDictation() }
            return
        case .finishing:
            return
        case .idle, .inserted, .error:
            break
        }
        switch speechAssets {
        case .preparing:
            bubble.show()
            showFeedback(.error("Preparing the speech model"), sound: .error, for: 1.6)
            return
        case .failed:
            bubble.show()
            showFeedback(.error("Open SaeIt to retry speech setup"), sound: .error, for: 1.6)
            return
        case .ready: break
        }
        let target: TextInserter.Target
        do {
            target = try inserter.captureTarget()
        } catch TextInserter.InsertError.applicationAccessRequired(let name) {
            bubble.show()
            let message = PermissionsModel.usesScopedAppAccess
                ? "Add \(name) in Choose Apps"
                : "Allow Accessibility in System Settings"
            showFeedback(.error(message), sound: .error, for: 1.6)
            return
        } catch {
            bubble.show()
            showFeedback(.error("Focus a text field and try again"), sound: .error, for: 1.6)
            return
        }
        let now = Date()
        if let last = lastFnDown, now.timeIntervalSince(last) < 0.4 {
            handsFree = true
        }
        lastFnDown = now
        beginDictation(target: target)
    }

    private func fnUp() {
        guard !handsFree else { return }
        endDictation(fnReleasedAt: .now)
    }

    private func beginDictation(target: TextInserter.Target) {
        feedbackResetTask?.cancel()
        feedbackResetTask = nil
        let signpostID = Self.signposter.makeSignpostID()
        recordingSignpostID = signpostID
        Self.signposter.emitEvent("Shortcut pressed", id: signpostID)
        status = .recording
        liveTranscript = ""
        audioLevel = 0
        recordingStartedAt = Date()
        insertionTarget = target
        // Feedback first — the flick must land the instant the key goes down.
        SoundPlayer.shared.play(.start)
        SoundPlayer.shared.haptic(.generic)
        bubble.show()
        startWatchdog()
        installEscMonitor()

        let transcriber = DictationTranscriber()
        self.transcriber = transcriber
        setupTask = Task { [weak self, transcriber] in
            guard let self else { return }
            do {
                try await transcriber.start { [weak self, weak transcriber] text in
                    guard let self, let transcriber else { return }
                    Task { @MainActor in
                        guard self.transcriber === transcriber else { return }
                        if self.liveTranscript.isEmpty && !text.isEmpty {
                            Self.signposter.emitEvent("First transcript", id: signpostID)
                        }
                        self.liveTranscript = text
                    }
                }
                guard self.transcriber === transcriber, case .recording = self.status else { return }
                try self.audio.start { buffer in
                    transcriber.enqueue(buffer)
                }
                Self.signposter.emitEvent("Microphone ready", id: signpostID)
            } catch {
                guard self.transcriber === transcriber, case .recording = self.status else { return }
                let message = (error as? SaeItError)?.errorDescription ?? "Couldn't start dictation"
                self.failDictation(message)
                NSLog("SaeIt: dictation setup failed: \(error)")
            }
        }
    }

    /// Esc while recording throws the dictation away — nothing is pasted.
    private func cancelDictation() {
        guard case .recording = status else { return }
        stopWatchdog()
        removeEscMonitor()
        handsFree = false
        audio.stop()
        setupTask?.cancel()
        setupTask = nil
        transcriber?.cancel()
        transcriber = nil
        insertionTarget = nil
        SoundPlayer.shared.play(.stop)
        status = .idle
        bubble.hide()
    }

    private func endDictation(fnReleasedAt: Date? = nil) {
        guard case .recording = status else { return }
        let signpostID = recordingSignpostID ?? .exclusive
        Self.signposter.emitEvent("Recording ended", id: signpostID)
        let releaseEpochMs = fnReleasedAt.map { Int64($0.timeIntervalSince1970 * 1_000) }
        if let releaseEpochMs {
            Self.timingLog.info("fnReleaseEpochMs=\(releaseEpochMs, privacy: .public)")
        }
        status = .finishing
        stopWatchdog()
        removeEscMonitor()
        handsFree = false
        SoundPlayer.shared.play(.stop)
        SoundPlayer.shared.haptic(.levelChange)
        audio.stop()

        let transcriber = self.transcriber
        let setupTask = self.setupTask
        let startedAt = self.recordingStartedAt
        let insertionTarget = self.insertionTarget
        self.insertionTarget = nil
        let duration = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        let bestEffort = liveTranscript
        Task { @MainActor [weak self] in
            // Bounded waits everywhere: a hung analyzer must never wedge the
            // app in "finishing" with the UI animating forever.
            var text = bestEffort
            let setupSettled = await withTimeout(seconds: 2.5) {
                await setupTask?.value
                return true
            } ?? false
            if setupSettled {
                let finalized = await withTimeout(seconds: 3.0) { () -> String in
                    (try? await transcriber?.finish()) ?? bestEffort
                }
                if let finalized {
                    text = finalized
                } else {
                    NSLog("SaeIt: finalize timed out, using live transcript")
                    transcriber?.cancel()
                }
            } else {
                NSLog("SaeIt: setup never settled, abandoning session")
                setupTask?.cancel()
                transcriber?.cancel()
            }
            guard let self else { return }
            Self.signposter.emitEvent("Transcription finished", id: signpostID)
            self.transcriber = nil
            self.setupTask = nil

            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let tooShort = startedAt.map { Date().timeIntervalSince($0) < 0.3 } ?? false
            if trimmed.isEmpty || tooShort {
                self.bubble.hide()
                self.status = .idle
                return
            }

            // Deterministic rules first (spoken punctuation, dictionary
            // replacements), then smart formatting inside a bounded time
            // slice — raw text pastes if the model is slow or unavailable.
            var processed = trimmed
            if PunctuationMode.current == .spoken {
                processed = TextRules.applySpokenPunctuation(processed)
            }
            processed = Store.shared.applyReplacements(to: processed)
            var finalText = processed
            let budget = min(1.2 + Double(processed.split { $0.isWhitespace }.count) * 0.03, 2.5)
            let toneApp = UserDefaults.standard.bool(forKey: "matchToneEnabled")
                ? insertionTarget?.application.localizedName : nil
            if let cleaned = await SmartFormatter.shared.clean(processed, timeout: budget, appName: toneApp) {
                finalText = cleaned
            }

            do {
                guard let insertionTarget else { throw TextInserter.InsertError.targetUnavailable }
                try await self.inserter.insert(finalText, into: insertionTarget)
                Self.signposter.emitEvent("Paste event sent", id: signpostID)
                if let releaseEpochMs {
                    let pasteEpochMs = Int64(Date.now.timeIntervalSince1970 * 1_000)
                    Self.timingLog.info("fnReleaseEpochMs=\(releaseEpochMs, privacy: .public) pasteRequestedEpochMs=\(pasteEpochMs, privacy: .public)")
                }
                Store.shared.addRecord(
                    raw: trimmed,
                    text: finalText,
                    duration: duration
                )
                self.showFeedback(.inserted, sound: .success, for: 0.45)
            } catch TextInserter.InsertError.secureInput {
                self.showFeedback(.error("Secure field — copied to clipboard"), sound: .error, for: 1.6)
            } catch TextInserter.InsertError.applicationAccessRequired {
                Store.shared.addRecord(raw: trimmed, text: finalText, duration: duration)
                self.showFeedback(.error("App access unavailable — saved to history"), sound: .error, for: 1.6)
            } catch TextInserter.InsertError.focusChanged {
                Store.shared.addRecord(raw: trimmed, text: finalText, duration: duration)
                self.showFeedback(.error("Focus changed — saved to history"), sound: .error, for: 1.6)
            } catch TextInserter.InsertError.clipboardChanged {
                Store.shared.addRecord(raw: trimmed, text: finalText, duration: duration)
                self.showFeedback(.error("Clipboard changed — saved to history"), sound: .error, for: 1.6)
            } catch {
                Store.shared.addRecord(raw: trimmed, text: finalText, duration: duration)
                self.showFeedback(.error("Couldn't insert — saved to history"), sound: .error, for: 1.6)
            }
        }
    }

    private func startWatchdog() {
        stopWatchdog()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.watchdogTick()
            }
        }
    }

    private func stopWatchdog() {
        watchdog?.invalidate()
        watchdog = nil
    }

    /// Recovers from a missed Fn-release event or a runaway session.
    private func watchdogTick() {
        guard case .recording = status else {
            stopWatchdog()
            return
        }
        let missedRelease = !handsFree && !NSEvent.modifierFlags.contains(.function)
        let tooLong = recordingStartedAt.map {
            Date().timeIntervalSince($0) > Self.maxRecordingSeconds
        } ?? false
        if missedRelease || tooLong {
            NSLog("SaeIt: watchdog ended dictation (missedRelease=\(missedRelease), tooLong=\(tooLong))")
            endDictation()
        }
    }

    private func installEscMonitor() {
        removeEscMonitor()
        if PermissionsModel.usesScopedAppAccess {
            hotkey.tracksCancellation = true
            return
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == 53 else { return }
            self?.cancelDictation()
        }) {
            escMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == 53, case .recording = self?.status else { return event }
            self?.cancelDictation()
            return nil
        }) {
            escMonitors.append(local)
        }
    }

    private func removeEscMonitor() {
        hotkey.tracksCancellation = false
        for monitor in escMonitors {
            NSEvent.removeMonitor(monitor)
        }
        escMonitors.removeAll()
    }

    private func failDictation(_ message: String) {
        stopWatchdog()
        removeEscMonitor()
        handsFree = false
        audio.stop()
        setupTask = nil
        transcriber?.cancel()
        transcriber = nil
        insertionTarget = nil
        showFeedback(.error(message), sound: .error, for: 1.6)
    }

    private func showFeedback(_ result: Status, sound: SoundPlayer.Effect, for duration: TimeInterval) {
        feedbackResetTask?.cancel()
        status = result
        SoundPlayer.shared.play(sound)
        bubble.hide(after: duration)
        feedbackResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration + BubbleWindowController.dismissDuration))
            guard !Task.isCancelled else { return }
            self?.status = .idle
            self?.feedbackResetTask = nil
        }
    }
}

/// Runs `operation`, returning nil if it doesn't complete within `seconds`.
func withTimeout<T: Sendable>(
    seconds: Double,
    _ operation: @escaping @Sendable () async -> T
) async -> T? {
    await withTaskGroup(of: T?.self) { group in
        group.addTask {
            await operation()
        }
        group.addTask {
            try? await Task.sleep(for: .seconds(seconds))
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}
