import AppKit
import AVFoundation
import ApplicationServices
import Observation

@MainActor
@Observable
final class PermissionsModel {
    static var usesScopedAppAccess: Bool {
        if #available(macOS 27.3, *) { return true }
        return false
    }

    private(set) var microphoneStatus: AVAuthorizationStatus = .notDetermined
    private(set) var accessibilityGranted = false
    /// System Settings → Keyboard → "Press 🌐 key to". 0 = Do Nothing (what we
    /// want). nil = unknown/not yet set explicitly.
    private(set) var fnKeyUsage: Int?

    var fnKeyConfigured: Bool { fnKeyUsage == 0 }
    var microphoneGranted: Bool { microphoneStatus == .authorized }
    var microphoneActionTitle: String? {
        switch microphoneStatus {
        case .notDetermined: "Allow Microphone"
        case .denied: "Open Settings"
        case .authorized, .restricted: nil
        @unknown default: nil
        }
    }

    var microphoneDetail: String {
        switch microphoneStatus {
        case .notDetermined, .authorized: "Capture audio only while you dictate."
        case .denied: "Turn on SaeIt in Privacy & Security → Microphone."
        case .restricted: "Microphone access is restricted on this Mac."
        @unknown default: "Microphone access is unavailable."
        }
    }

    var canArmShortcut: Bool {
        microphoneGranted && (Self.usesScopedAppAccess || accessibilityGranted)
    }

    func refresh() {
        // Only assign on change — @Observable notifies on every set, and this
        // runs on a poll timer, so unconditional writes cause needless redraws.
        let microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        if microphone != microphoneStatus { microphoneStatus = microphone }

        if !Self.usesScopedAppAccess {
            let accessibility = AXIsProcessTrusted()
            if accessibility != accessibilityGranted { accessibilityGranted = accessibility }
        }

        var usage: Int?
        if let defaults = UserDefaults(suiteName: "com.apple.HIToolbox"),
           defaults.object(forKey: "AppleFnUsageType") != nil {
            usage = defaults.integer(forKey: "AppleFnUsageType")
        }
        if usage != fnKeyUsage { fnKeyUsage = usage }
    }

    func requestMicrophone() {
        refresh()
        if microphoneStatus == .denied {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                NSWorkspace.shared.open(url)
            }
            return
        }
        guard microphoneStatus == .notDetermined else { return }
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.refresh()
            }
        }
    }

    /// macOS 27.3 routes this pane to its per-app control settings.
    func openAppControlSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
