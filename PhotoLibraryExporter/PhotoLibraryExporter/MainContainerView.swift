import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case chrono = "Dates & Titres"
    case exporter = "Exportation"
    
    var id: String { self.rawValue }
    
    var icon: String {
        switch self {
        case .chrono: return "calendar.badge.clock"
        case .exporter: return "square.and.arrow.up.on.square"
        }
    }
}

struct MainContainerView: View {
    // Onglet actif par défaut (peut être changé librement)
    @State private var selectedTab: AppTab = .chrono
    
    var body: some View {
         ZStack {
             ChronoContentView()
                 .opacity(selectedTab == .chrono ? 1 : 0)
                 .allowsHitTesting(selectedTab == .chrono)
                 .accessibilityHidden(selectedTab != .chrono)

             ContentView()
                 .opacity(selectedTab == .exporter ? 1 : 0)
                 .allowsHitTesting(selectedTab == .exporter)
                 .accessibilityHidden(selectedTab != .exporter)
         }
         .frame(minWidth: 1020, minHeight: 650)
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
