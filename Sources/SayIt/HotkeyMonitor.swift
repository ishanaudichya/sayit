import AppKit
import Carbon.HIToolbox
import CoreGraphics

/// Samples only the Fn modifier in the scoped mode. Earlier releases use AppKit's event monitors.
@MainActor
final class HotkeyMonitor {
    var onFnDown: (() -> Void)?
    var onFnUp: (() -> Void)?
    var onCancel: (() -> Void)?
    var tracksCancellation = false

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var modifierTimer: Timer?
    private var fnIsDown = false
    private var isEnabled = false

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        guard enabled else {
            stop()
            return
        }
        if PermissionsModel.usesScopedAppAccess {
            startModifierSampling()
            return
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handle(event)
            return event
        }
    }

    private func stop() {
        modifierTimer?.invalidate()
        modifierTimer = nil
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        fnIsDown = false
    }

    private func handle(_ event: NSEvent) {
        // Only react to the Fn key itself, not other modifiers.
        guard event.keyCode == UInt16(kVK_Function) else { return }
        updateFnState(event.modifierFlags.contains(.function))
    }

    private func startModifierSampling() {
        fnIsDown = NSEvent.modifierFlags.contains(.function)
        let timer = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sampleModifiers()
            }
        }
        timer.tolerance = 0.003
        RunLoop.main.add(timer, forMode: .common)
        modifierTimer = timer
    }

    private func sampleModifiers() {
        let down = NSEvent.modifierFlags.contains(.function)
        if tracksCancellation && CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(kVK_Escape)) {
            fnIsDown = down
            onCancel?()
            return
        }
        updateFnState(down)
    }

    private func updateFnState(_ down: Bool) {
        guard down != fnIsDown else { return }
        fnIsDown = down
        if down {
            onFnDown?()
        } else {
            onFnUp?()
        }
    }
}
