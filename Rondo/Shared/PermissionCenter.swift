import AppKit
import ApplicationServices

/// Tracks the privacy permissions Rondo needs and notices when the user grants or revokes them,
/// so features start without a relaunch.
@Observable
final class PermissionCenter {
    struct Checker {
        var accessibility: () -> Bool
        var screenRecording: () -> Bool
        var fullDiskAccess: () -> Bool = { false }
        /// Shows macOS's own prompt, which also adds Rondo to the list in System Settings.
        var request: (Pane) -> Void = { _ in }
        var openSettings: (Pane) -> Void = { _ in }

        /// `kAXTrustedCheckOptionPrompt`, whose global isn't concurrency-safe in Swift.
        private static let axPromptKey = "AXTrustedCheckOptionPrompt"

        static let live = Checker(
            accessibility: { AXIsProcessTrusted() },
            screenRecording: { CGPreflightScreenCaptureAccess() },
            // only listable with Full Disk Access; Mole runs as Rondo's child, so it inherits the grant
            fullDiskAccess: { (try? FileManager.default.contentsOfDirectory(atPath: NSHomeDirectory() + "/.Trash")) != nil },
            request: { pane in
                switch pane {
                case .accessibility: AXIsProcessTrustedWithOptions([axPromptKey: true] as CFDictionary)
                case .screenRecording: CGRequestScreenCaptureAccess()
                case .fullDiskAccess: break  // no prompt exists; trying to read the Trash is what lists Rondo
                }
            },
            openSettings: { PermissionCenter.openSettings($0) }
        )
    }

    static let pollInterval: TimeInterval = 2

    private(set) var isAccessibilityGranted: Bool
    private(set) var isScreenRecordingGranted: Bool
    private(set) var isFullDiskAccessGranted: Bool

    @ObservationIgnored private let checker: Checker
    @ObservationIgnored private var listeners: [(PermissionCenter) -> Void] = []
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var activationObserver: NSObjectProtocol?

    init(checker: Checker = .live) {
        self.checker = checker
        isAccessibilityGranted = checker.accessibility()
        isScreenRecordingGranted = checker.screenRecording()
        isFullDiskAccessGranted = checker.fullDiskAccess()
    }

    var allGranted: Bool { isAccessibilityGranted && isScreenRecordingGranted }

    /// Called once now and again whenever a permission changes.
    func observe(_ listener: @escaping (PermissionCenter) -> Void) {
        listeners.append(listener)
        listener(self)
    }

    /// How many are missing, optional ones included.
    var missingCount: Int { [isAccessibilityGranted, isScreenRecordingGranted, isFullDiskAccessGranted].count { !$0 } }

    func refresh() {
        isFullDiskAccessGranted = checker.fullDiskAccess()
        let accessibility = checker.accessibility()
        let screenRecording = checker.screenRecording()
        guard accessibility != isAccessibilityGranted || screenRecording != isScreenRecordingGranted else { return }
        isAccessibilityGranted = accessibility
        isScreenRecordingGranted = screenRecording
        listeners.forEach { $0(self) }
    }

    /// Re-checks on app activation, and polls only while Accessibility is missing (the call is cheap).
    func startMonitoring() {
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isAccessibilityGranted else { return }
                self.refresh()
            }
        }
    }

    /// Asks for a permission. macOS shows its prompt only once for some of them, so the pane opens too.
    func request(_ pane: Pane) {
        checker.request(pane)
        checker.openSettings(pane)
    }

    static func openSettings(_ pane: Pane) {
        NSWorkspace.shared.open(pane.url)
    }

    enum Pane: String {
        case accessibility = "Privacy_Accessibility"
        case screenRecording = "Privacy_ScreenCapture"
        case fullDiskAccess = "Privacy_AllFiles"

        var url: URL { URL(string: "x-apple.systempreferences:com.apple.preference.security?\(rawValue)")! }
    }
}
