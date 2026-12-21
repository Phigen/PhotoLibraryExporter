import SwiftUI
import AppKit
import SwiftUI
import AppKit
import Combine

@MainActor
final class AppCommandState: ObservableObject {
    @Published var selectedTab: AppTab = .importer
    @Published var showWelcomeSheet: Bool = false
    
    // Déclencheurs d'actions rapides vers DiagnosticContentView
    @Published var triggerDiagnosticScan: UUID = UUID()
    @Published var triggerDiagnosticCSVExport: UUID = UUID()
    @Published var canExportDiagnosticCSV: Bool = false
}

@main
struct PhotoLibraryExporterApp: App {
    @Environment(\.openWindow) private var openWindow
    @StateObject private var commandState = AppCommandState()
    
    var body: some Scene {
        WindowGroup("PhotoSuite") {
            MainContainerView()
                .environmentObject(commandState)
                .onAppear {
                    NotificationManager.shared.requestAuthorization()
                }
        }
        .windowToolbarStyle(.unified)
        .commands {
            // Conserve votre fenêtre "À propos de PhotoSuite" et ajoute l'accès aux permissions
            CommandGroup(replacing: .appInfo) {
                Button("À propos de PhotoSuite") {
                    openWindow(id: "about")
                }
                
                Divider()
                
                Button("Vérifier les permissions...") {
                    commandState.showWelcomeSheet = true
                }
            }
            
            // Évite l'ouverture de fenêtres multiples avec ⌘N
            CommandGroup(replacing: .newItem) { }
            
            // Menu dédié : Navigation
            CommandMenu("Navigation") {
                Button("Importation") {
                    withAnimation(.snappy(duration: 0.2)) {
                        commandState.selectedTab = .importer
                    }
                }
                .keyboardShortcut("1", modifiers: .command)
                
                Button("Dates & Titres") {
                    withAnimation(.snappy(duration: 0.2)) {
                        commandState.selectedTab = .chrono
                    }
                }
                .keyboardShortcut("2", modifiers: .command)
                
                Button("Exportation") {
                    withAnimation(.snappy(duration: 0.2)) {
                        commandState.selectedTab = .exporter
                    }
                }
                .keyboardShortcut("3", modifiers: .command)
                
                Button("Diagnostic") {
                    withAnimation(.snappy(duration: 0.2)) {
                        commandState.selectedTab = .diagnostic
                    }
                }
                .keyboardShortcut("4", modifiers: .command)
            }
            
            // Menu dédié : Actions rapides
            CommandMenu("Actions") {
                Button("Ouvrir Apple Photos") {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Photos") {
                        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                    }
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                
                Divider()
                
                Button("Lancer l'analyse Diagnostic") {
                    commandState.selectedTab = .diagnostic
                    commandState.triggerDiagnosticScan = UUID()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                
                Button("Exporter le rapport d'audit CSV...") {
                    commandState.selectedTab = .diagnostic
                    commandState.triggerDiagnosticCSVExport = UUID()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!commandState.canExportDiagnosticCSV)
            }
        }
        
        Window("À propos", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
    }

}
