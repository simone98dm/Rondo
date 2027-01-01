import AppKit
import SwiftUI

/// A regular titled window hosting SwiftUI (Settings, System Monitor, Disk Clean). Rondo shows in
/// the Dock and ⌘Tab only while at least one of these is open.
final class AppWindowController: NSObject, NSWindowDelegate {
    private static var openCount = 0

    private let identifier: String
    private let title: String
    private let size: CGSize
    private let makeContent: () -> AnyView
    private let isResizable: Bool
    /// Opens in the middle of the screen every time instead of where it was last left.
    private let isCentered: Bool
    private var window: NSWindow?
    /// Called when the window closes, by its button or by code.
    var onClose: () -> Void = {}

    init(identifier: String, title: String, size: CGSize, resizable: Bool = true, centered: Bool = false, content: @escaping () -> AnyView) {
        self.identifier = identifier
        self.isResizable = resizable
        self.isCentered = centered
        self.title = title
        self.size = size
        self.makeContent = content
    }

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        let window = window ?? makeWindow()
        if !window.isVisible {
            Self.openCount += 1
            NSApp.setActivationPolicy(.regular)
            if isCentered { center(window) }
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()  // activation is only a request since macOS 14
    }

    func close() { window?.close() }

    /// Exact middle; `NSWindow.center()` sits higher and ignores the size SwiftUI is about to give.
    private func center(_ window: NSWindow) {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        if let content = window.contentView { window.setContentSize(content.fittingSize) }
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2))
    }

    func windowWillClose(_ notification: Notification) {
        Self.openCount = max(0, Self.openCount - 1)
        if Self.openCount == 0 { NSApp.setActivationPolicy(.accessory) }
        onClose()
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: isResizable
                ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
                : [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = title
        window.identifier = NSUserInterfaceItemIdentifier(identifier)
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: makeContent())
        window.delegate = self
        window.center()
        if !isCentered { window.setFrameAutosaveName("Rondo.\(identifier)") }
        self.window = window
        return window
    }
}
