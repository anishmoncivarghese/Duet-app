@testable import Duet
import Foundation
import Testing

@MainActor
struct EditMyNameViewTests {
    @Test func saveState_idleAtInit() {
        let v = EditMyNameViewModel()
        if case .idle = v.saveState { } else { Issue.record("expected .idle, got \(v.saveState)") }
    }

    @Test func recordOk_transitionsToSavedOK() {
        let v = EditMyNameViewModel()
        v.recordResult(.ok)
        if case .savedOK = v.saveState { } else { Issue.record("expected .savedOK, got \(v.saveState)") }
    }

    @Test func recordCloudFailed_transitionsToCloudFailed() {
        struct DummyError: Error {}
        let v = EditMyNameViewModel()
        v.recordResult(.cloudFailed(DummyError()))
        if case .cloudFailed = v.saveState { } else {
            Issue.record("expected .cloudFailed, got \(v.saveState)")
        }
    }

    @Test func beginSave_transitionsToSaving() {
        let v = EditMyNameViewModel()
        v.beginSave()
        if case .saving = v.saveState { } else { Issue.record("expected .saving, got \(v.saveState)") }
    }

    @Test func resetToIdle_clearsErrorState() {
        struct DummyError: Error {}
        let v = EditMyNameViewModel()
        v.recordResult(.cloudFailed(DummyError()))
        v.resetToIdle()
        if case .idle = v.saveState { } else { Issue.record("expected .idle after reset, got \(v.saveState)") }
    }

    @Test func recordShareNotFound_transitionsToShareNotFound() {
        let v = EditMyNameViewModel()
        v.recordResult(.shareNotFound)
        if case .shareNotFound = v.saveState { } else {
            Issue.record("expected .shareNotFound, got \(v.saveState)")
        }
    }

    @Test func recordOffline_transitionsToOffline() {
        let v = EditMyNameViewModel()
        v.recordResult(.offline)
        if case .offline = v.saveState { } else {
            Issue.record("expected .offline, got \(v.saveState)")
        }
    }

    @Test func isFailed_trueForAllErrorStates() {
        struct DummyError: Error {}
        let v = EditMyNameViewModel()
        #expect(!v.isFailed)
        v.recordResult(.shareNotFound)
        #expect(v.isFailed)
        v.recordResult(.offline)
        #expect(v.isFailed)
        v.recordResult(.cloudFailed(DummyError()))
        #expect(v.isFailed)
        v.recordResult(.ok)
        #expect(!v.isFailed)
    }
}
