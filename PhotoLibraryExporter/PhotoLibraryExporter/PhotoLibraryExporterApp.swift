import SwiftUI

@main
struct PhotoLibraryExporterApp: App {
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear {
                    NotificationManager.shared.requestAuthorization()
                }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("À propos de PhotoLibraryExporter") {
                    openWindow(id: "about")
                }
            }
        }

        Window("À propos", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
    }
}
