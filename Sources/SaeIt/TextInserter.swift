import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// Inserts text at the cursor of the frontmost app via a clipboard swap +
/// synthesized ⌘V, then restores the previous clipboard contents.
@MainActor
final class TextInserter {
    struct Target {
        let application: NSRunningApplication
        fileprivate let focus: Focus

        fileprivate enum Focus {
            case local(NSResponder)
            case remote(CFTypeRef)
        }
    }

    enum InsertError: Error {
        case targetUnavailable
        case applicationAccessRequired(String)
        case focusChanged
        case secureInput
        case clipboardChanged
        case pasteUnavailable
    }

    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private var pendingRestore: (changeCount: Int, originalItems: [NSPasteboardItem])?

    func captureTarget() throws -> Target {
        guard let application = NSWorkspace.shared.frontmostApplication else {
            throw InsertError.targetUnavailable
        }
        if application.processIdentifier == NSRunningApplication.current.processIdentifier {
            guard let responder = NSApp.keyWindow?.firstResponder else { throw InsertError.targetUnavailable }
            return Target(application: application, focus: .local(responder))
        }
        return Target(application: application, focus: .remote(try focusedElement(in: application)))
    }

    private func focusedElement(in application: NSRunningApplication) throws -> CFTypeRef {
        let element = AXUIElementCreateApplication(application.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.25)
        var focused: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused)
        if result == .apiDisabled || result == .notImplemented || result == .failure {
            throw InsertError.applicationAccessRequired(application.localizedName ?? "this app")
        }
        guard result == .success, let focused else { throw InsertError.targetUnavailable }
        return focused
    }

    private func validate(_ target: Target) throws {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.application.processIdentifier,
              !target.application.isTerminated else { throw InsertError.focusChanged }
        switch target.focus {
        case .local(let responder):
            guard NSApp.keyWindow?.firstResponder === responder else { throw InsertError.focusChanged }
        case .remote(let original):
            let focused = try focusedElement(in: target.application)
            guard CFEqual(original, focused) else { throw InsertError.focusChanged }
        }
    }

    func insert(_ text: String, into target: Target) async throws {
        try validate(target)
        let pasteboard = NSPasteboard.general

        if IsSecureEventInputEnabled() {
            // Password fields block synthetic keystrokes. Leave the text on
            // the clipboard so the user can paste manually if they want.
            pendingRestore = nil
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            throw InsertError.secureInput
        }

        let saved: [NSPasteboardItem]
        if let pendingRestore, pendingRestore.changeCount == pasteboard.changeCount {
            saved = pendingRestore.originalItems
        } else {
            saved = (pasteboard.pasteboardItems ?? []).map { item in
                let copy = NSPasteboardItem()
                for type in item.types {
                    if let data = item.data(forType: type) {
                        copy.setData(data, forType: type)
                    }
                }
                return copy
            }
        }

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // Hint clipboard managers not to record this transient write.
        pasteboard.setString("", forType: Self.transientType)
        let changeCount = pasteboard.changeCount
        pendingRestore = (changeCount, saved)

        // Restore whatever was on the clipboard before.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.pendingRestore?.changeCount == changeCount else { return }
            self.pendingRestore = nil
            guard pasteboard.changeCount == changeCount else { return }
            pasteboard.clearContents()
            if !saved.isEmpty {
                pasteboard.writeObjects(saved)
            }
        }

        // Let the target app observe the new clipboard before sending paste.
        try await Task.sleep(for: .milliseconds(60))
        try validate(target)
        guard pasteboard.changeCount == changeCount else { throw InsertError.clipboardChanged }
        switch target.focus {
        case .local:
            guard NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) else {
                throw InsertError.pasteUnavailable
            }
        case .remote:
            try Self.postCommandV(to: target.application.processIdentifier)
        }
    }

    private static func postCommandV(to pid: pid_t) throws {
        let source = CGEventSource(stateID: .combinedSessionState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
            throw InsertError.pasteUnavailable
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.postToPid(pid)
        keyUp.postToPid(pid)
    }
}
