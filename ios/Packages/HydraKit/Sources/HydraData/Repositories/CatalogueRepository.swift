import Foundation
import HydraModel

/// Featured, catalogue lists, search, game details, reviews, achievements, similar games.
/// Port of Android's `CatalogueRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol CatalogueRepository: Sendable {}
