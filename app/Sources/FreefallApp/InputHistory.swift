import Foundation

/// Up/Down navigation for the ask field. The snapshot is taken on the first
/// Up so a task arriving while the user browses cannot shift the list under
/// their keys. The draft typed before browsing is restored after the newest
/// history entry.
struct InputHistory: Equatable {
    private(set) var entries: [String] = []
    private(set) var index: Int?
    private(set) var savedDraft = ""

    var isBrowsing: Bool { index != nil }

    /// Previous requests, newest first. Task titles are trimmed, empty titles
    /// are ignored, and an exact repeat appears once at its newest position.
    static func entries(from tasks: [TaskRecord]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for task in tasks {
            let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, seen.insert(title).inserted else { continue }
            out.append(title)
        }
        return out
    }

    /// Older request, or nil when there is no history or already at the oldest.
    mutating func previous(from draft: String, entries candidates: [String]) -> String? {
        if index == nil {
            guard !candidates.isEmpty else { return nil }
            entries = candidates
            savedDraft = draft
            index = 0
            return entries[0]
        }
        guard let i = index, i + 1 < entries.count else { return nil }
        index = i + 1
        return entries[i + 1]
    }

    /// Newer request, then the original draft after the newest entry.
    mutating func next() -> String? {
        guard let i = index else { return nil }
        if i > 0 {
            index = i - 1
            return entries[i - 1]
        }
        let draft = savedDraft
        reset()
        return draft
    }

    mutating func reset() {
        entries = []
        index = nil
        savedDraft = ""
    }
}
