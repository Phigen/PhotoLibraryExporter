import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case importer = "Importation"
    case chrono = "Dates & Titres"
    case exporter = "Exportation"
    case diagnostic = "Diagnostic"
    
    var id: String { self.rawValue }
    
    var icon: String {
        switch self {
        case .importer: return "square.and.arrow.down.on.square"
        case .chrono: return "calendar.badge.clock"
        case .exporter: return "square.and.arrow.up.on.square"
        case .diagnostic: return "stethoscope"
        }
    }
}

struct MainContainerView: View {
    @AppStorage("hasSeenWelcomeV3") private var hasSeenWelcomeV3: Bool = false
    @EnvironmentObject var commandState: AppCommandState
    
    var body: some View {
        ZStack {
            ImportContentView()
                .opacity(commandState.selectedTab == .importer ? 1 : 0)
                .allowsHitTesting(commandState.selectedTab == .importer)
                .accessibilityHidden(commandState.selectedTab != .importer)
            
            ChronoContentView()
                .opacity(commandState.selectedTab == .chrono ? 1 : 0)
                .allowsHitTesting(commandState.selectedTab == .chrono)
                .accessibilityHidden(commandState.selectedTab != .chrono)

            ContentView()
                .opacity(commandState.selectedTab == .exporter ? 1 : 0)
                .allowsHitTesting(commandState.selectedTab == .exporter)
                .accessibilityHidden(commandState.selectedTab != .exporter)
            
            DiagnosticContentView()
                .opacity(commandState.selectedTab == .diagnostic ? 1 : 0)
                .allowsHitTesting(commandState.selectedTab == .diagnostic)
                .accessibilityHidden(commandState.selectedTab != .diagnostic)
        }
        .frame(minWidth: 1060, minHeight: 650)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 4) {
                    ForEach(AppTab.allCases) { tab in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                commandState.selectedTab = tab
                            }
                        } label: {
                            Label(tab.rawValue, systemImage: tab.icon)
                                .labelStyle(.titleAndIcon)
                                .font(.subheadline.weight(commandState.selectedTab == tab ? .semibold : .regular))
                                .foregroundStyle(commandState.selectedTab == tab ? .primary : .secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(
                                    commandState.selectedTab == tab ? Color.accentColor.opacity(0.22) : Color.clear,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(.quaternary.opacity(0.5), in: Capsule())
            }
            
            // Bouton discret à droite pour rouvrir l'écran de bienvenue / vérifier les accès
            ToolbarItem(placement: .automatic) {
                Button {
                    commandState.showWelcomeSheet = true
                } label: {
                    Image(systemName: "checkmark.shield")
                        .help("Vérifier les permissions Photos et Automatisation")
                }
            }
        }
        .task {
            if !hasSeenWelcomeV3 {
                try? await Task.sleep(for: .milliseconds(400))
                commandState.showWelcomeSheet = true
            }
        }
        .sheet(isPresented: $commandState.showWelcomeSheet) {
            WelcomeView()
        }
    }
}
