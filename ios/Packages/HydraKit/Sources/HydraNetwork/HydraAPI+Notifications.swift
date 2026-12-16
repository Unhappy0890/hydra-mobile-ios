import Foundation

// Notifications endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func registerPushToken(request: RegisterPushTokenRequestDTO) async throws {
        try await client.send(HTTPRequest.json(.put, "profile/push-token", body: request))
    }

    public func notifications(take: Int, skip: Int, filter: String? = nil) async throws -> NotificationsPageDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/notifications",
                query: .query(.q("take", take), .q("skip", skip), .q("filter", filter))
            )
        )
    }

    public func notificationCount() async throws -> NotificationCountDTO {
        try await client.decode(HTTPRequest(.get, "profile/notifications/count"))
    }

    public func markNotificationRead(id: String, request: MarkNotificationReadDTO) async throws {
        try await client.send(
            HTTPRequest.json(.patch, "profile/notifications/\(id.pathSegment)/read", body: request)
        )
    }

    public func markAllNotificationsRead() async throws {
        try await client.send(HTTPRequest(.patch, "profile/notifications/all/read"))
    }

    public func deleteNotification(id: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/notifications/\(id.pathSegment)"))
    }

    public func deleteAllNotifications() async throws {
        try await client.send(HTTPRequest(.delete, "profile/notifications/all"))
    }
}
