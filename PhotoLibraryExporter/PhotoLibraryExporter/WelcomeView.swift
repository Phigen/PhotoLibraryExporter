import SwiftUI
import Photos
import Carbon

struct WelcomeView: View {
    @AppStorage("hasSeenWelcomeV3") private var hasSeenWelcomeV3: Bool = false
    @Environment(\.dismiss) private var dismiss
    
    @State private var photoStatus: PHAuthorizationStatus = .notDetermined
    @State private var automationGranted: Bool = false
    @State private var isCheckingAutomation: Bool = false
    
    var body: some View {
        VStack(spacing: 0) {
            // En-tête
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                
                Text("Bienvenue dans PhotoSuite")
                    .font(.title.bold())
                
                Text("Version 3.2 — Configurez les accès nécessaires pour gérer, trier et nettoyer votre photothèque Apple Photos.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            .padding(.top, 28)
            .padding(.bottom, 22)
            
            Divider()
            
            // Liste des permissions
            VStack(spacing: 14) {
                PermissionRow(
                    icon: "photo.on.rectangle.angled",
                    iconColor: .blue,
                    title: "Photothèque Apple Photos",
                    description: "Requis pour lire vos albums, importer des fichiers et détecter les doublons ou photos orphelines.",
                    isGranted: isPhotoAuthorized,
                    buttonTitle: photoButtonTitle,
                    action: handlePhotoPermission
                )
                
                PermissionRow(
                    icon: "applescript",
                    iconColor: .purple,
                    title: "Automatisation (Apple Photos)",
                    description: "Requis pour modifier les dates à la seconde près et renommer les titres par lots via AppleScript.",
                    isGranted: automationGranted,
                    buttonTitle: automationGranted ? "Autorisé" : "Tester / Autoriser",
                    isLoading: isCheckingAutomation,
                    action: { checkAutomationPermission(promptUser: true) }
                )
            }
            .padding(24)
            
            Spacer()
            Divider()
            
            // Barre du bas
            HStack {
                Button("Actualiser") {
                    refreshAllPermissions()
                }
                .buttonStyle(.link)
                
                Spacer()
                
                if !allPermissionsGranted {
                    Text("Vous pourrez modifier ces accès plus tard dans Réglages Système.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 8)
                }
                
                Button(allPermissionsGranted ? "Commencer" : "Continuer quand même") {
                    hasSeenWelcomeV3 = true
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 560, height: 442)
        .onAppear {
            refreshAllPermissions()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshAllPermissions()
        }
    }
    
    // MARK: - États calculés
    
    private var isPhotoAuthorized: Bool {
        photoStatus == .authorized || photoStatus == .limited
    }
    
    private var allPermissionsGranted: Bool {
        isPhotoAuthorized && automationGranted
    }
    
    private var photoButtonTitle: String {
        switch photoStatus {
        case .authorized, .limited: return "Autorisé"
        case .notDetermined: return "Autoriser"
        case .denied, .restricted: return "Ouvrir Réglages"
        @unknown default: return "Vérifier"
        }
    }
    
    // MARK: - Vérification des permissions
    
    private func refreshAllPermissions() {
        photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        checkAutomationPermission(promptUser: false)
    }
    
    private func handlePhotoPermission() {
        switch photoStatus {
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                DispatchQueue.main.async {
                    self.photoStatus = newStatus
                }
            }
        case .denied, .restricted:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }
    
    private func checkAutomationPermission(promptUser: Bool) {
        isCheckingAutomation = true
        
        DispatchQueue.global(qos: .userInitiated).async {
            let isPhotosRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Photos").isEmpty
            
            // Si l'utilisateur a cliqué sur "Tester / Autoriser" OU si Photos est déjà ouvert,
            // on teste directement via NSAppleScript (fiable à 100 % sur macOS 14+)
            if promptUser || isPhotosRunning {
                var errorDict: NSDictionary?
                let script = NSAppleScript(source: "tell application \"Photos\" to get name")
                let result = script?.executeAndReturnError(&errorDict)
                
                DispatchQueue.main.async {
                    self.isCheckingAutomation = false
                    if result != nil {
                        self.automationGranted = true
                    } else {
                        self.automationGranted = false
                        if promptUser,
                           let errorNumber = errorDict?[NSAppleScript.errorNumber] as? Int,
                           errorNumber == -1743,
                           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            } else {
                // Si Photos est fermé et qu'on ne veut pas le lancer automatiquement au démarrage :
                // on interroge le cache système TCC
                let targetDesc = NSAppleEventDescriptor(bundleIdentifier: "com.apple.Photos")
                let status = AEDeterminePermissionToAutomateTarget(
                    targetDesc.aeDesc,
                    typeWildCard,
                    typeWildCard,
                    false
                )
                
                DispatchQueue.main.async {
                    self.isCheckingAutomation = false
                    // Note : si status == -600 (Photos fermé), on garde l'état actuel s'il était déjà vert
                    if status == noErr {
                        self.automationGranted = true
                    } else if status == errAEEventNotPermitted {
                        self.automationGranted = false
                    }
                }
            }
        }
    }
}

// MARK: - Ligne de permission réutilisable

private struct PermissionRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let description: String
    let isGranted: Bool
    let buttonTitle: String
    var isLoading: Bool = false
    let action: () -> Void
    
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconColor.opacity(0.14))
                    .frame(width: 42, height: 42)
                
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(iconColor)
            }
            
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.headline)
                    
                    Image(systemName: isGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(isGranted ? .green : .orange)
                        .font(.subheadline)
                }
                
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            Spacer()
            
            if isGranted {
                Label("Prêt", systemImage: "checkmark")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.green.opacity(0.12), in: Capsule())
            } else {
                Button(action: action) {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 70)
                    } else {
                        Text(buttonTitle)
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}
