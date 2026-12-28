import CloudKit
import UIKit
import WidgetKit

/// Quiet wake-ups from iCloud, when the other phone logs something.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if CloudSync.isOn { application.registerForRemoteNotifications() }
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler done: @escaping (UIBackgroundFetchResult) -> Void) {
        Task {
            let log = BottleLog.shared
            let bottles = log.bottles, extras = log.extras, also = log.also
            await CloudSync.run()
            let changed = log.bottles != bottles || log.extras != extras || log.also != also
            if changed { WidgetCenter.shared.reloadAllTimelines() }
            done(changed ? .newData : .noData)
        }
    }
}

/// Someone opened a shared link on this phone.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let invitation = options.cloudKitShareMetadata { accept(invitation) }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        accept(metadata)
    }

    private func accept(_ invitation: CKShare.Metadata) {
        Task {
            guard let list = CloudKitList() else { return }
            try? await list.join(invitation)
            await CloudSync.run()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
