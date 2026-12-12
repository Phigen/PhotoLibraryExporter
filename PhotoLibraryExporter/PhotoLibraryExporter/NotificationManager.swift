//
//  NotificationManager.swift
//  PhotoLibraryExporter
//
//  Created by phigen on 12/12/2026.
//


import Foundation
import UserNotifications
import AppKit

class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    private var lastExportFolderURL: URL?

    override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        // Définition du bouton d'action dans la bannière
        let openAction = UNNotificationAction(
            identifier: "OPEN_FINDER_ACTION",
            title: "Ouvrir le dossier dans le Finder",
            options: [.foreground]
        )

        let category = UNNotificationCategory(
            identifier: "EXPORT_COMPLETE_CATEGORY",
            actions: [openAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([category])
    }

    // Demander l'autorisation au lancement de l'application
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    // Envoyer la notification à la fin de l'export
    func sendExportFinishedNotification(exportedCount: Int, destinationURL: URL) {
        self.lastExportFolderURL = destinationURL

        let content = UNMutableNotificationContent()
        content.title = "Exportation terminée"
        content.body = "\(exportedCount) médias ont été sauvegardés avec succès."
        content.sound = .default
        content.categoryIdentifier = "EXPORT_COMPLETE_CATEGORY"

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil // Affichage immédiat
        )

        UNUserNotificationCenter.current().add(request)
    }

    // Réagir au clic sur la notification ou sur le bouton
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let folderURL = lastExportFolderURL {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: folderURL.path)
        }
        completionHandler()
    }
    
    // Afficher la bannière même si l'application est au premier plan
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
