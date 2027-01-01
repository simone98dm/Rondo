import Foundation
import IOKit.pwr_mgt

/// Keeps the Mac (and optionally the display) awake with an IOKit power assertion.
@Observable
final class PreventSleepService {
    enum Duration: Int, CaseIterable, Identifiable {
        case untilTurnedOff = 0, fifteenMinutes = 900, oneHour = 3600, twoHours = 7200

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .untilTurnedOff: "Until turned off"
            case .fifteenMinutes: "15 minutes"
            case .oneHour: "1 hour"
            case .twoHours: "2 hours"
            }
        }

        /// Compact label for the popover's segmented control.
        var shortTitle: String {
            switch self {
            case .untilTurnedOff: "On"
            case .fifteenMinutes: "15m"
            case .oneHour: "1h"
            case .twoHours: "2h"
            }
        }

        /// nil: no end.
        var seconds: TimeInterval? { self == .untilTurnedOff ? nil : TimeInterval(rawValue) }
    }

    static let displayKey = "rondo.preventSleep.display"
    static let durationKey = "rondo.preventSleep.duration"
    static let assertionName = "Rondo: Prevent Sleep"

    // ponytail: isEnabled is not persisted — a forgotten "never sleep" surviving relaunch drains batteries
    private(set) var isEnabled = false
    private(set) var endsAt: Date?

    /// true: display stays on too. false: only the Mac stays awake.
    var keepsDisplayAwake: Bool {
        didSet {
            defaults.set(keepsDisplayAwake, forKey: Self.displayKey)
            if isEnabled { recreateAssertion() }
        }
    }
    var duration: Duration {
        didSet { defaults.set(duration.rawValue, forKey: Self.durationKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var assertionID: IOPMAssertionID = 0
    @ObservationIgnored private var timer: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keepsDisplayAwake = defaults.object(forKey: Self.displayKey) as? Bool ?? true
        duration = Duration(rawValue: defaults.integer(forKey: Self.durationKey)) ?? .untilTurnedOff
    }

    func setEnabled(_ value: Bool) {
        guard value != isEnabled else { return }
        if value {
            isEnabled = createAssertion()
            guard isEnabled else { return }
            scheduleEnd(after: duration.seconds)
        } else {
            releaseAssertion()
            timer?.cancel()
            timer = nil
            endsAt = nil
            isEnabled = false
        }
    }

    /// Stays awake for `newDuration` from now, restarting the countdown if already on. nil turns it off.
    func stayAwake(for newDuration: Duration?) {
        guard let newDuration else { setEnabled(false); return }
        duration = newDuration
        guard isEnabled else { setEnabled(true); return }
        scheduleEnd(after: newDuration.seconds)
    }

    /// Ends after `seconds` (nil: never). Internal so tests can use short timeouts.
    func scheduleEnd(after seconds: TimeInterval?) {
        timer?.cancel()
        guard let seconds else { endsAt = nil; return }
        endsAt = Date().addingTimeInterval(seconds)
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.setEnabled(false)
        }
    }

    /// Whether Rondo currently holds its assertion (read back from IOKit).
    var hasActiveAssertion: Bool {
        var assertions: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&assertions) == kIOReturnSuccess,
            let byProcess = assertions?.takeRetainedValue() as? [NSNumber: [[String: Any]]],
            let mine = byProcess[NSNumber(value: getpid())]
        else { return false }
        return mine.contains { ($0[kIOPMAssertionNameKey] as? String) == Self.assertionName }
    }

    private func createAssertion() -> Bool {
        let type = keepsDisplayAwake ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        return IOPMAssertionCreateWithName(
            type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
            Self.assertionName as CFString, &assertionID) == kIOReturnSuccess
    }

    private func releaseAssertion() {
        guard assertionID != 0 else { return }
        IOPMAssertionRelease(assertionID)
        assertionID = 0
    }

    private func recreateAssertion() {
        releaseAssertion()
        isEnabled = createAssertion()
    }
}
