import Foundation
import Synchronization

/// The game page's view models observe their streams for as long as they live, like Android's
/// `viewModelScope`: a pushed subpage doesn't stop them, so coming back shows the page as it was
/// instead of reloading it. The tasks hold their view model weakly; dropping the view model (the
/// screen leaves the stack) cancels them.
final class ViewModelTasks: Sendable {
    private let tasks = Mutex<[Task<Void, Never>]>([])

    init() {}

    func add(_ task: Task<Void, Never>) {
        tasks.withLock { tasks in
            tasks.removeAll { $0.isCancelled }
            tasks.append(task)
        }
    }

    /// Waits for every task added so far; tests use it with streams that finish.
    func settle() async {
        for task in tasks.withLock({ $0 }) { await task.value }
    }

    deinit {
        tasks.withLock { tasks in tasks.forEach { $0.cancel() } }
    }
}
