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
    @State private var selectedTab: AppTab = .importer
    
    var body: some View {
        ZStack {
            ImportContentView()
                .opacity(selectedTab == .importer ? 1 : 0)
                .allowsHitTesting(selectedTab == .importer)
                .accessibilityHidden(selectedTab != .importer)
            
            ChronoContentView()
                .opacity(selectedTab == .chrono ? 1 : 0)
                .allowsHitTesting(selectedTab == .chrono)
                .accessibilityHidden(selectedTab != .chrono)

            ContentView()
                .opacity(selectedTab == .exporter ? 1 : 0)
                .allowsHitTesting(selectedTab == .exporter)
                .accessibilityHidden(selectedTab != .exporter)
            
            DiagnosticContentView()
                .opacity(selectedTab == .diagnostic ? 1 : 0)
                .allowsHitTesting(selectedTab == .diagnostic)
                .accessibilityHidden(selectedTab != .diagnostic)
        }
        .frame(minWidth: 1060, minHeight: 650)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 4) {
                    ForEach(AppTab.allCases) { tab in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                selectedTab = tab
                            }
                        } label: {
                            Label(tab.rawValue, systemImage: tab.icon)
                                .labelStyle(.titleAndIcon)
                                .font(.subheadline.weight(selectedTab == tab ? .semibold : .regular))
                                .foregroundStyle(selectedTab == tab ? .primary : .secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(
                                    selectedTab == tab ? Color.accentColor.opacity(0.22) : Color.clear,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(.quaternary.opacity(0.5), in: Capsule())
            }
        }
    }
}
