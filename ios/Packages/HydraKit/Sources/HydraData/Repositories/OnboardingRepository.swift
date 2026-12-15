import Foundation
import HydraModel

/// Whether onboarding was completed, and its covers.
/// Port of Android's `OnboardingRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol OnboardingRepository: Sendable {}
