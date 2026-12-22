import Foundation
import Testing
@testable import FreefallApp

private func task(_ id: String, _ title: String) -> TaskRecord {
    TaskRecord(id: id, title: title, state: "done", started: Date(), mode: "background")
}

@Test func inputHistoryWalksNewestToOldestAndRestoresTheDraft() {
    var h = InputHistory()
    let entries = ["third", "second", "first"]

    #expect(h.previous(from: "typing", entries: entries) == "third")
    #expect(h.previous(from: "ignored while browsing", entries: entries) == "second")
    #expect(h.previous(from: "ignored", entries: entries) == "first")
    #expect(h.previous(from: "ignored", entries: entries) == nil, "stays at the oldest entry")
    #expect(h.next() == "second")
    #expect(h.next() == "third")
    #expect(h.next() == "typing", "returns to the draft that was present before browsing")
    #expect(!h.isBrowsing)
    #expect(h.next() == nil)
}

@Test func inputHistoryTakesASnapshotAndUsesTheNewestTaskTitlesOnlyOnce() {
    let tasks = [
        task("4", "  latest  "),
        task("3", ""),
        task("2", "older"),
        task("1", "latest"),
    ]
    #expect(InputHistory.entries(from: tasks) == ["latest", "older"])

    var h = InputHistory()
    #expect(h.previous(from: "", entries: ["latest", "older"]) == "latest")
    #expect(h.previous(from: "", entries: ["a task added later"]) == "older",
            "the list does not shift while the user is browsing")
    #expect(h.next() == "latest")
    #expect(h.next() == "")
}

@Test func inputHistoryStartsOverAfterManualEditing() {
    var h = InputHistory()
    #expect(h.previous(from: "draft one", entries: ["newest"]) == "newest")
    h.reset()  // what AppState.draft.didSet does for a user edit
    #expect(h.previous(from: "draft two", entries: ["newest", "older"]) == "newest")
    #expect(h.next() == "draft two")
}

@MainActor
@Test func appStateHistoryUpAndDownDriveTheDraft() {
    let suite = "ai.freefall.input-history-tests"
    let store = UserDefaults(suiteName: suite)!
    store.removePersistentDomain(forName: suite)
    defer { store.removePersistentDomain(forName: suite) }

    let state = AppState(store: store)
    state.tasks = [task("2", "open ChatGPT"), task("1", "uninstall WeChat")]
    state.draft = "half typed"

    state.historyUp()
    #expect(state.draft == "open ChatGPT")
    state.historyUp()
    #expect(state.draft == "uninstall WeChat")
    state.historyDown()
    #expect(state.draft == "open ChatGPT")
    state.historyDown()
    #expect(state.draft == "half typed")

    state.historyUp()
    state.draft = "edited"
    state.historyUp()
    #expect(state.draft == "open ChatGPT", "editing starts again from the newest entry")
}
