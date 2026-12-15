import SwiftUI

@main
struct PhotoLibraryExporterApp: App {
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("PhotoSuite") {
            MainContainerView()
                .onAppear {
                    NotificationManager.shared.requestAuthorization()
                }
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("À propos de PhotoSuite") {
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
