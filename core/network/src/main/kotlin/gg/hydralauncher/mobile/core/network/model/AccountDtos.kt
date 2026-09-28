package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

/*
 * Wire models for the signed-in user's endpoints (`/profile/…`), the same ones the desktop
 * launcher syncs with. Ids are Hydra's 8-character encoded ids; a user's id is also their
 * friend code.
 */

@Serializable
data class MeDto(
    val id: String,
    val username: String = "",
    val displayName: String,
    val profileImageUrl: String? = null,
    val backgroundImageUrl: String? = null,
    val bio: String = "",
    val profileVisibility: String = "PUBLIC",
    val language: String? = null,
    val subscription: SubscriptionDto? = null,
)

@Serializable
data class SubscriptionDto(
    val status: String? = null,
    /** ISO instant; the plan is active while it's in the future. */
    val expiresAt: String? = null,
    val plan: PlanDto? = null,
)

@Serializable
data class PlanDto(val type: String? = null)

/** Only the given fields change; nulls are left out of the request. */
@Serializable
data class UpdateProfileRequestDto(
    val profileVisibility: String? = null,
)

/** An entry of `GET /profile/games`, which answers with a bare array. */
@Serializable
data class LibraryGameDto(
    val objectId: String,
    val shop: String,
    val title: String = "",
    /** `hydra` for games played through the launcher, `steam` for imported ones. */
    val source: String? = null,
    val iconUrl: String? = null,
    val libraryHeroImageUrl: String? = null,
    val libraryImageUrl: String? = null,
    val logoImageUrl: String? = null,
    val coverImageUrl: String? = null,
    val customLibraryImageUrl: String? = null,
    val customLibraryHeroImageUrl: String? = null,
    val playTimeInSeconds: Long = 0,
    val lastTimePlayed: String? = null,
    val achievementCount: Int = 0,
    val unlockedAchievementCount: Int = 0,
    val isFavorite: Boolean = false,
    val collectionIds: List<String> = emptyList(),
)

@Serializable
data class CollectionDto(
    val id: String,
    val name: String,
    val gamesCount: Int = 0,
)

@Serializable
data class CreateCollectionRequestDto(val name: String)

/** Replaces the game's whole set of collections; empty clears it. */
@Serializable
data class SetCollectionsRequestDto(val collectionIds: List<String>)

/** `id` is the other user's id, not the request's. */
@Serializable
data class FriendRequestDto(
    val id: String,
    val displayName: String,
    val profileImageUrl: String? = null,
    val createdAt: String? = null,
    /** `SENT` or `RECEIVED`. */
    val type: String,
)

@Serializable
data class SendFriendRequestDto(val friendCode: String)

/** `ACCEPTED` or `REFUSED`; only valid for requests you received. */
@Serializable
data class AnswerFriendRequestDto(val requestState: String)

/** [score] is 1–5 stars, like the desktop's review form. */
@Serializable
data class CreateReviewRequestDto(
    val reviewHtml: String,
    val score: Int,
)

/** One of your unlocked achievements (`GET /users/{id}/games/achievements`). */
@Serializable
data class UnlockedAchievementDto(
    val name: String,
    /** Epoch millis. */
    val unlockTime: Long? = null,
)
