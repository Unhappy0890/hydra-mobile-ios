import Foundation

/// Android's `PreferencesOnboardingRepository`: one flag in the `hydra_app` preferences.
public final class PreferencesOnboardingRepository: OnboardingRepository {
    private static let keyCompleted = "hydra_app.onboarding_completed"

    private let store: any KeyValueStore
    private let state: ValueBroadcast<Bool>

    public init(store: any KeyValueStore) {
        self.store = store
        state = ValueBroadcast(store.bool(forKey: Self.keyCompleted) ?? false)
    }

    public var completed: AsyncStream<Bool> { state.stream() }

    public func complete() async {
        setCompleted(true)
    }

    public func reset() async {
        setCompleted(false)
    }

    /// Written before it's published, like Android's `commit()` then `value =`.
    private func setCompleted(_ completed: Bool) {
        state.update { value in
            store.set(completed, forKey: Self.keyCompleted)
            value = completed
        }
    }
}
