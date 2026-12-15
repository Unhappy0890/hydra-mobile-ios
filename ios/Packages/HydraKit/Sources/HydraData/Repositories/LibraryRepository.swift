import Foundation
import HydraModel

/// Your library, collections, favourites, hidden games, adding and removing games.
/// Port of Android's `LibraryRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol LibraryRepository: Sendable {}
