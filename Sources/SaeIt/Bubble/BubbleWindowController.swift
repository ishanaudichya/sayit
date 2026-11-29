import AppKit
import SwiftUI

/// A borderless, non-activating floating panel at the bottom-center of the
/// screen the user is working on. Never steals focus from the target app.
@MainActor
final class BubbleWindowController {
    static let dismissDuration: TimeInterval = 0.10

    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?
    private var visibilityRevision = 0

    func prepare() {
        _ = ensurePanel()
    }

    func show() {
        visibilityRevision += 1
        hideWorkItem?.cancel()
        hideWorkItem = nil

        let panel = ensurePanel()
        position(panel)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func hide(after delay: TimeInterval = 0) {
        visibilityRevision += 1
        let revision = visibilityRevision
        hideWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.visibilityRevision == revision, let panel = self.panel else { return }
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                panel.orderOut(nil)
                return
            }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = Self.dismissDuration
                panel.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    guard self.visibilityRevision == revision else { return }
                    panel.orderOut(nil)
                }
            })
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        // The panel is larger than the pill so its soft shadow has room to
        // render — a tight frame clips the shadow into visible square edges.
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 88),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        // High level + fullScreenAuxiliary so the pill shows over full-screen
        // apps, not just regular windows.
        panel.level = .screenSaver
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(
            rootView: BubbleView().environment(AppController.shared)
        )
        self.panel = panel
        return panel
    }

    private func position(_ panel: NSPanel) {
        // Prefer the screen the mouse is on — that's where the user is working.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }
        // In full screen, visibleFrame can equal the whole display; the pill
        // still sits a comfortable margin above the bottom edge.
        let frame = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(
            x: frame.midX - size.width / 2,
            y: frame.minY + 12
        ))
    }
}
