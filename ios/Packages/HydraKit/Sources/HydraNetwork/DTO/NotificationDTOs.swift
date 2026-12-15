import Foundation

public struct NotificationsPageDTO: Decodable, Sendable {
    public let notifications: [NotificationDTO]?
    public let pagination: NotificationsPaginationDTO?

    public init(notifications: [NotificationDTO]? = nil, pagination: NotificationsPaginationDTO? = nil) {
        self.notifications = notifications
        self.pagination = pagination
    }
}

public struct NotificationsPaginationDTO: Decodable, Sendable {
    public let total: Int?
    public let take: Int?
    public let skip: Int?
    public let hasMore: Bool?

    public init(total: Int? = nil, take: Int? = nil, skip: Int? = nil, hasMore: Bool? = nil) {
        self.total = total
        self.take = take
        self.skip = skip
        self.hasMore = hasMore
    }
}

public struct NotificationDTO: Decodable, Sendable {
    public let id: String
    public let type: String
    public let variables: JSONObject?
    public let pictureUrl: String?
    public let url: String?
    public let isRead: Bool?
    public let createdAt: String?

    public init(
        id: String,
        type: String,
        variables: JSONObject? = nil,
        pictureUrl: String? = nil,
        url: String? = nil,
        isRead: Bool? = nil,
        createdAt: String? = nil
    ) {
        self.id = id
        self.type = type
        self.variables = variables
        self.pictureUrl = pictureUrl
        self.url = url
        self.isRead = isRead
        self.createdAt = createdAt
    }
}

public struct NotificationCountDTO: Decodable, Sendable {
    public let count: Int?

    public init(count: Int? = nil) {
        self.count = count
    }
}

public struct MarkNotificationReadDTO: Codable, Sendable {
    public let id: String

    public init(id: String) {
        self.id = id
    }
}
