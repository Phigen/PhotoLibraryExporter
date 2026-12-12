import Foundation
import UserNotifications
import AppKit

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private let categoryIdentifier = "EXPORT_COMPLETE_CATEGORY"
    private let openActionIdentifier = "OPEN_FINDER_ACTION"
    private let folderURLKey = "destinationFolderPath"

    private override init() {
        super.init()

        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let openAction = UNNotificationAction(
            identifier: openActionIdentifier,
            title: "Ouvrir le dossier dans le Finder",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [openAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error {
                NSLog("Erreur autorisation notifications : %@", error.localizedDescription)
            } else if !granted {
                NSLog("Notifications non autorisées.")
            }
        }
    }

    func sendExportFinishedNotification(exportedCount: Int, destinationURL: URL) {
        let content = UNMutableNotificationContent()
        content.title = "Exportation terminée"
        content.body = "\(exportedCount) médias ont été sauvegardés avec succès."
        content.sound = .default
        content.categoryIdentifier = categoryIdentifier
        content.userInfo = [folderURLKey: destinationURL.path]

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                NSLog("Erreur notification : %@", error.localizedDescription)
            }
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if let path = info[folderURLKey] as? String {
            let folderURL = URL(fileURLWithPath: path)
            DispatchQueue.main.async {
                NSWorkspace.shared.activateFileViewerSelecting([folderURL])
            }
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
