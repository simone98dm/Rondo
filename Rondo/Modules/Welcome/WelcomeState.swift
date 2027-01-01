import Foundation

/// Progress of the first-launch wizard. Saved at every step, because macOS may quit and reopen
/// Rondo when a permission is granted.
@Observable
final class WelcomeState {
    enum Step: Int, CaseIterable {
        case welcome, features, permissions, finish

        var forwardTitle: String {
            switch self {
            case .welcome: "Get started"
            case .features, .permissions: "Continue"
            case .finish: "Let's go"
            }
        }
    }

    private static let stepKey = "rondo.welcome.step"
    private static let doneKey = "rondo.welcome.done"

    private(set) var step: Step { didSet { defaults.set(step.rawValue, forKey: Self.stepKey) } }
    private(set) var isDone: Bool { didSet { defaults.set(isDone, forKey: Self.doneKey) } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        step = Step(rawValue: defaults.integer(forKey: Self.stepKey)) ?? .welcome
        isDone = defaults.bool(forKey: Self.doneKey)
    }

    func next() { step = Step(rawValue: step.rawValue + 1) ?? step }
    func back() { step = Step(rawValue: step.rawValue - 1) ?? step }

    func finish() {
        isDone = true
        step = .welcome
    }
}
