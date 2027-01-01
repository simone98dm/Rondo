import Foundation
import Testing

@testable import Rondo

@MainActor
struct WelcomeTests {
    @Test func stepsMoveForwardAndBackWithinBounds() {
        let state = WelcomeState(defaults: makeDefaults())
        state.back()
        #expect(state.step == .welcome)
        let titles = WelcomeState.Step.allCases.map { step in
            #expect(state.step == step)
            defer { state.next() }
            return state.step.forwardTitle
        }
        #expect(titles == ["Get started", "Continue", "Continue", "Let's go"])
        #expect(state.step == .finish)
        state.back()
        #expect(state.step == .permissions)
    }

    /// macOS can quit and reopen Rondo when a permission is granted.
    @Test func resumesAtTheSameStepAfterARelaunch() {
        let defaults = makeDefaults()
        let state = WelcomeState(defaults: defaults)
        state.next()
        state.next()
        let relaunched = WelcomeState(defaults: defaults)
        #expect(relaunched.step == .permissions && !relaunched.isDone)
    }

    @Test func finishedWizardStaysClosedAndRestartsFromTheBeginning() {
        let defaults = makeDefaults()
        let state = WelcomeState(defaults: defaults)
        state.next()
        state.finish()
        let relaunched = WelcomeState(defaults: defaults)
        #expect(relaunched.isDone && relaunched.step == .welcome)
    }

    @Test func requestingAPermissionAsksMacOSThenOpensItsPane() {
        var events: [String] = []
        let center = PermissionCenter(
            checker: .init(
                accessibility: { false }, screenRecording: { false },
                request: { events.append("ask \($0)") }, openSettings: { events.append("open \($0)") }))
        center.request(.accessibility)
        center.request(.fullDiskAccess)
        #expect(events == ["ask accessibility", "open accessibility", "ask fullDiskAccess", "open fullDiskAccess"])
    }
}
