import UIKit
import UserNotifications
import os
import HydraData
import HydraShared
import HydraUI

/// UIKit's side of the app: launch, the APNs token, and notifications shown or tapped. Android's
/// `HydraApplication.onCreate` (start push, analytics and the foreground tracker),
/// `HydraMessagingService` and `MainActivity.openPush`.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private static let logger = Logger(subsystem: "gg.hydralauncher.mobile", category: "Push")

    private var services: AppServices { .shared }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Before launch finishes, or the tap that launched the app is never delivered.
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().setNotificationCategories([.chatMessage])
        services.start()
        #if DEBUG
        openLaunchArgumentPush()
        #endif
        return true
    }

    #if DEBUG
    /// `-HydraOpenPush '<APNs payload JSON>'` (Debug only) opens the app as if that push was
    /// tapped, to check where a payload leads without a device or a notification permission.
    /// Read from the arguments themselves: `UserDefaults` takes a `{…}` value for a property list and drops it.
    private func openLaunchArgumentPush() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-HydraOpenPush"), arguments.indices.contains(flag + 1),
              let userInfo = try? JSONSerialization.jsonObject(with: Data(arguments[flag + 1].utf8)) as? [String: Any] else { return }
        services.pushCenter.open(PushMessage.data(userInfo: userInfo))
    }
    #endif

    /// Portrait, except while a full-screen player unlocks rotation (`OrientationLock`).
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.supported(for: window?.traitCollection.userInterfaceIdiom ?? UIDevice.current.userInterfaceIdiom)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        services.pushRegistrar.didRegister(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        services.pushRegistrar.didFailToRegister(error: error)
    }

    // MARK: UNUserNotificationCenterDelegate

    /// A push arrived while Hydra is on screen. Android shows nothing then.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        guard notification.request.trigger is UNPushNotificationTrigger else { return services.pushNotifier.localPresentation() }
        let data = PushMessage.data(userInfo: notification.request.content.userInfo)
        Self.logger.debug("Push in the foreground, not shown: \(data[PushMessage.kind] ?? "?", privacy: .public)")
        return services.pushNotifier.foregroundPresentation()
    }

    /// A notification was tapped. Android's `PushIntents.contentIntent` → `MainActivity.openPush`.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        let data = PushMessage.data(userInfo: request.content.userInfo)
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            services.pushCenter.open(data)
        } else if response.actionIdentifier == ChatPush.replyAction, let reply = response as? UNTextInputNotificationResponse {
            await keepingAwake {
                await services.chatReplies.send(reply.userText, to: ShownPush(id: request.identifier, data: data))
            }
        }
    }

    private func keepingAwake(_ work: () async -> Void) async {
        var assertion = UIBackgroundTaskIdentifier.invalid
        func release() {
            UIApplication.shared.endBackgroundTask(assertion)
            assertion = .invalid
        }
        assertion = UIApplication.shared.beginBackgroundTask { release() }
        await work()
        release()
    }
}
