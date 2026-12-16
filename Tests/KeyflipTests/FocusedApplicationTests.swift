import ApplicationServices
import Testing
@testable import Keyflip

@Test func recoverApplicationWhenSystemAXReportsNoValue() {
    let result = FocusedApplication.resolve(readSystem: { (.noValue, nil) }, findFocusedPID: { 123 })
    guard case .found = result else {
        Issue.record("Expected the frontmost application despite the missing system AX focus")
        return
    }
}

@Test func keepApplicationReportedBySystemAX() {
    let original = AXUIElementCreateApplication(123)
    let result = FocusedApplication.resolve(readSystem: { (.success, original) }, findFocusedPID: { nil })
    guard case .found = result else { Issue.record("Expected application"); return }
}

@Test func missingPermissionRemainsUnavailableEvenWithAKnownPID() {
    let result = FocusedApplication.resolve(readSystem: { (.apiDisabled, nil) }, findFocusedPID: { 123 })
    guard case .unavailable = result else { Issue.record("Expected unavailable"); return }
}

@Test func absentFrontmostApplicationRemainsMissing() {
    let result = FocusedApplication.resolve(readSystem: { (.noValue, nil) }, findFocusedPID: { nil })
    guard case .missing = result else { Issue.record("Expected missing"); return }
}
