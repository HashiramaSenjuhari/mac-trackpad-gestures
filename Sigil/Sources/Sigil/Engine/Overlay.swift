import AppKit
import SwiftUI
import SigilCore

/// Full-screen, click-through panel that hosts the glowing ink.
final class OverlayController {
    static let shared = OverlayController()

    private var panel: NSPanel?
    private var pending: DispatchWorkItem?
    private var token = 0

    private init() {}

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: InkOverlayView(engine: DrawingEngine.shared,
                                                             live: DrawingEngine.shared.live,
                                                             store: GestureStore.shared))
        hosting.sizingOptions = []
        p.contentView = hosting
        return p
    }

    private func targetScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    private func setAlphaNow(_ value: CGFloat) {
        guard let panel = panel else { return }
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        panel.animator().alphaValue = value
        NSAnimationContext.endGrouping()
        panel.alphaValue = value
    }

    func show() {
        pending?.cancel()
        pending = nil
        token += 1
        let p = panel ?? makePanel()
        panel = p
        if let screen = targetScreen() {
            p.setFrame(screen.frame, display: true)
        }
        setAlphaNow(1)
        p.orderFrontRegardless()
    }

    func finish(after delay: Double, _ done: @escaping () -> Void) {
        pending?.cancel()
        token += 1
        let myToken = token
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, self.token == myToken else { return }
            self.pending = nil
            guard let panel = self.panel, panel.isVisible else { done(); return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                guard let self = self, self.token == myToken else { return }
                panel.orderOut(nil)
                panel.alphaValue = 1
                done()
            })
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay), execute: work)
    }

    func hide() {
        pending?.cancel()
        pending = nil
        token += 1
        guard let panel = panel else { return }
        panel.orderOut(nil)
        setAlphaNow(1)
    }
}
