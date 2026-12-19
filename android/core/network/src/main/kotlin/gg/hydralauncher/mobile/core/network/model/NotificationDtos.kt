package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject

@Serializable
data class NotificationsPageDto(
    val notifications: List<NotificationDto> = emptyList(),
    val pagination: NotificationsPaginationDto = NotificationsPaginationDto(),
)

@Serializable
data class NotificationsPaginationDto(
    val total: Int = 0,
    val take: Int = 0,
    val skip: Int = 0,
    val hasMore: Boolean = false,
)

@Serializable
data class NotificationDto(
    val id: String,
    val type: String,
    val variables: JsonObject = JsonObject(emptyMap()),
    val pictureUrl: String? = null,
    val url: String? = null,
    val isRead: Boolean = false,
    val createdAt: String = "",
)

@Serializable
data class NotificationCountDto(val count: Int = 0)

@Serializable
data class MarkNotificationReadDto(val id: String)
