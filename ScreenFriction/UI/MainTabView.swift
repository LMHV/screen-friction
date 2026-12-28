import SwiftUI

public enum MainTab: Hashable, Sendable {
    case today
    case rules
    case metrics
    case settings
}

public struct MainTabView: View {
    public let router: FrictionRouter

    @State private var selectedTab: MainTab = .today

    public init(router: FrictionRouter = .shared) {
        self.router = router
    }

    public var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Hoy", systemImage: "hourglass", value: MainTab.today) {
                TodayView(router: router)
            }

            Tab("Reglas", systemImage: "slider.horizontal.3", value: MainTab.rules) {
                RulesView(router: router) {
                    selectedTab = .settings
                }
            }

            Tab("Métricas", systemImage: "chart.bar.xaxis", value: MainTab.metrics) {
                MetricsView(router: router)
            }

            Tab("Ajustes", systemImage: "gearshape", value: MainTab.settings) {
                SettingsView(router: router)
            }
        }
        .tint(ThresholdTheme.accentSage)
    }
}
