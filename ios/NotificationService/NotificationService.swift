import Intents
import UserNotifications
import HydraShared

final class NotificationService: UNNotificationServiceExtension {
    private var delivery: NotificationDelivery?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        guard let sender = ChatSender(userInfo: request.content.userInfo) else {
            contentHandler(request.content)
            return
        }
        let delivery = NotificationDelivery(original: Self.withReply(request.content), handler: contentHandler)
        self.delivery = delivery
        Task {
            delivery.finish(with: try? await Self.conversation(delivery.original, from: sender))
        }
    }

    override func serviceExtensionTimeWillExpire() {
        delivery?.finish(with: nil)
    }

    private static func withReply(_ content: UNNotificationContent) -> UNNotificationContent {
        guard ChatPush(userInfo: content.userInfo) != nil,
              let updated = content.mutableCopy() as? UNMutableNotificationContent else { return content }
        updated.categoryIdentifier = ChatPush.category
        return updated
    }

    private static func conversation(_ content: UNNotificationContent, from sender: ChatSender) async throws -> UNNotificationContent {
        let avatar = await ChatAvatar.png(for: sender, apiURL: HydraEnvironment.current.apiURL)
        let person = INPerson(
            personHandle: INPersonHandle(value: sender.id, type: .unknown),
            nameComponents: nil,
            displayName: sender.name,
            image: avatar.map(INImage.init(imageData:)),
            contactIdentifier: nil,
            customIdentifier: sender.id
        )
        let intent = INSendMessageIntent(
            recipients: nil,
            outgoingMessageType: .outgoingMessageText,
            content: nil,
            speakableGroupName: nil,
            conversationIdentifier: sender.conversationId,
            serviceName: nil,
            sender: person,
            attachments: nil
        )
        let interaction = INInteraction(intent: intent, response: nil)
        interaction.direction = .incoming
        interaction.groupIdentifier = sender.conversationId
        try await interaction.donate()
        return try content.updating(from: intent)
    }
}
