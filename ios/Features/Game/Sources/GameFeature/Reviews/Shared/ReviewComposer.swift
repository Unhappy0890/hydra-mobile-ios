import Foundation
import Observation

/// Review form draft; `isOpen` drives the sheet.
struct ReviewDraft: Sendable, Hashable {
    var isOpen = false
    var score = 0
    var text = ""
    var isSubmitting = false

    var canSubmit: Bool {
        (1...5).contains(score) && !text.allSatisfy(\.isWhitespace) && !isSubmitting
    }
}

/// Review form state shared by the game page and the reviews page.
@MainActor @Observable
final class ReviewComposer {
    static let maxReviewLength = 1000

    private(set) var draft = ReviewDraft()

    init() {}

    func open(score: Int = 0) {
        draft.isOpen = true
        draft.score = score
    }

    func setScore(_ score: Int) {
        draft.score = score
    }

    func setText(_ text: String) {
        draft.text = Self.clamped(text)
    }

    func dismiss() {
        draft.isOpen = false
    }

    /// Posts the draft with `post`; clears it once posted, keeps it for another try otherwise. Nil
    /// when it wasn't sent.
    func submit(_ post: @MainActor (_ score: Int, _ text: String) async throws -> Bool) async rethrows -> Bool? {
        let current = draft
        guard current.canSubmit else { return nil }
        draft.isSubmitting = true
        let posted: Bool
        do {
            posted = try await post(current.score, current.text.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            draft.isSubmitting = false
            throw error
        }
        draft.isSubmitting = false
        if posted { draft = ReviewDraft() }
        return posted
    }

    /// Kotlin's `take(MAX_REVIEW_LENGTH)` counts UTF-16 units, as the API does; this keeps whole
    /// characters so an emoji is never cut in half.
    static func clamped(_ text: String) -> String {
        guard text.utf16.count > maxReviewLength else { return text }
        var units = 0
        var end = text.startIndex
        for index in text.indices {
            let next = text.index(after: index)
            let width = text.utf16.distance(from: index, to: next)
            if units + width > maxReviewLength { break }
            units += width
            end = next
        }
        return String(text[..<end])
    }

    /// The counter's length: UTF-16 units, Kotlin's `String.length`.
    static func length(of text: String) -> Int { text.utf16.count }
}
