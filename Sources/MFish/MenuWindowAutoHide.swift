import AppKit
import SwiftUI

/// Hides the MenuBarExtra window as soon as it stops being the focused window.
/// Sheets and child windows owned by the panel (alerts, menus) are left alone.
struct MenuWindowAutoHide: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        AutoHideView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

private final class AutoHideView: NSView {
    private var observers: [NSObjectProtocol] = []
    private weak var trackedWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        detach()
        guard let window else { return }
        trackedWindow = window
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification,
                                            object: window, queue: .main) { [weak self] _ in
            self?.windowDidResignKey()
        })
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification,
                                            object: NSApp, queue: .main) { [weak self] _ in
            self?.hide()
        })
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func windowDidResignKey() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.trackedWindow, window.isVisible else { return }
            if !NSApp.isActive { return self.hide() }
            if window.attachedSheet != nil { return }
            guard let key = NSApp.keyWindow else { return self.hide() }
            if key === window || key.parent === window || key.sheetParent === window { return }
            self.hide()
        }
    }

    private func hide() {
        guard let window = trackedWindow, window.isVisible else { return }
        window.close()
    }

    private func detach() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
    }

    deinit { detach() }
}
