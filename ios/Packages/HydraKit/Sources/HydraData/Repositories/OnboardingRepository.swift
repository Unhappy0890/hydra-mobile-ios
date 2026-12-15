import Foundation
import HydraModel

/// Whether this install has been through the first-entrance splash and intro pages.
/// Android's `OnboardingRepository`.
public protocol OnboardingRepository: Sendable {
    /// The current value, then every change.
    var completed: AsyncStream<Bool> { get }

    func complete() async

    /// Back to onboarding and its sign-in, e.g. after signing out.
    func reset() async
}
