import AppKit
import Foundation

/// Daily check of the latest GitHub release (published by scripts/release.sh as tag vX.Y.Z).
@Observable
final class UpdateChecker {
    private enum Key {
        static let enabled = "rondo.checkUpdates"
        static let lastCheck = "rondo.lastUpdateCheck"
    }

    static let latestReleaseURL = URL(string: "https://api.github.com/repos/simone98dm/rondo/releases/latest")!
    static let releasePageURL = URL(string: "https://github.com/simone98dm/rondo/releases/latest")!
    static let checkInterval: TimeInterval = 24 * 60 * 60
    /// How often we look whether a check is due; survives sleep better than one 24 h timer.
    private static let pollInterval: TimeInterval = 60 * 60

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var timer: Timer?

    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Key.enabled)
            isEnabled ? start() : stop()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Key.enabled) as? Bool ?? true
    }

    func start() {
        guard isEnabled, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        checkIfDue()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        defaults.removeObject(forKey: Key.lastCheck)
        isEnabled = true
    }

    private func checkIfDue() {
        let last = defaults.object(forKey: Key.lastCheck) as? Date ?? .distantPast
        guard isEnabled, Date().timeIntervalSince(last) >= Self.checkInterval else { return }
        Task { await check() }
    }

    /// Menu "Check for Updates…": runs now, ignores the daily switch and always reports the outcome.
    func checkNow() {
        Task { await check(isUserInitiated: true) }
    }

    private func check(isUserInitiated: Bool = false) async {
        do {
            var request = URLRequest(url: Self.latestReleaseURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                NSLog("%@", "Rondo: update check got HTTP \(status)")
                if isUserInitiated { inform("Couldn't check for updates", "GitHub answered with HTTP \(status). Try again later.") }
                return
            }
            let release = try JSONDecoder().decode(Release.self, from: data)
            defaults.set(Date(), forKey: Key.lastCheck)
            let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
            if (isEnabled || isUserInitiated), Self.isNewer(release.tagName, than: current) {
                offer(release)
            } else if isUserInitiated {
                inform("Rondo is up to date", "You're running version \(current), the latest available.")
            }
        } catch {
            // offline or GitHub down: lastCheck stays old, so the next poll retries
            NSLog("%@", "Rondo: update check failed: \(error)")
            if isUserInitiated { inform("Couldn't check for updates", error.localizedDescription) }
        }
    }

    private func inform(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        NSApp.activate()
        alert.runModal()
    }

    private func offer(_ release: Release) {
        let alert = NSAlert()
        alert.messageText = "A new version of Rondo is available"
        alert.informativeText = "\(release.tagName) is out. Open the release page to download it."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(Self.releasePageURL) }
    }

    /// Compares dotted versions numerically; a leading "v" is ignored ("v2.10.0" > "2.9.1").
    nonisolated static func isNewer(_ remote: String, than local: String) -> Bool {
        func parts(_ version: String) -> [Int] {
            version.trimmingCharacters(in: CharacterSet(charactersIn: "vV")).split(separator: ".").map { Int($0) ?? 0 }
        }
        let (r, l) = (parts(remote), parts(local))
        for i in 0..<max(r.count, l.count) {
            let (a, b) = (i < r.count ? r[i] : 0, i < l.count ? l[i] : 0)
            if a != b { return a > b }
        }
        return false
    }

    private struct Release: Decodable {
        let tagName: String
        enum CodingKeys: String, CodingKey { case tagName = "tag_name" }
    }
}
