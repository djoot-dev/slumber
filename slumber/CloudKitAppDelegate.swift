import CloudKit
import UIKit
import UserNotifications

/// Bridges UIKit lifecycle callbacks for accepting CloudKit share invitations (both warm and cold launches),
/// registering for silent CloudKit remote notifications, and handling local sleep-window notification actions.
final class SlumberAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let notificationCenter = UNUserNotificationCenter.current()
        notificationCenter.delegate = self
        SleepNotificationManager.shared.registerCategories()
        application.registerForRemoteNotifications()
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        notification.request.content.sound != nil ? [.banner, .list, .sound] : [.banner, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await SleepNotificationManager.shared.handleNotificationResponse(response)
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SlumberSceneDelegate.self
        return config
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        if CKNotification(fromRemoteNotificationDictionary: userInfo) != nil {
            await CloudKitSyncManager.shared.handleRemoteNotification()
            return .newData
        }
        return .noData
    }
}

final class SlumberSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        if let shareMetadata = connectionOptions.cloudKitShareMetadata {
            Task { @MainActor in
                await CloudKitSyncManager.shared.acceptShare(metadata: shareMetadata)
            }
        }
    }

    func windowScene(
        _ windowScene: UIWindowScene,
        userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata
    ) {
        Task { @MainActor in
            await CloudKitSyncManager.shared.acceptShare(metadata: cloudKitShareMetadata)
        }
    }
}
