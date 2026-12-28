import SwiftUI

public struct MainTabView: View {
    public let router: FrictionRouter

    public init(router: FrictionRouter = .shared) {
        self.router = router
    }

    public var body: some View {
        TabView {
            Tab("Hoy", systemImage: "hourglass") {
                TodayView(router: router)
            }

            Tab("Reglas", systemImage: "slider.horizontal.3") {
                RulesView(router: router)
            }

            Tab("Métricas", systemImage: "chart.bar.xaxis") {
                MetricsView(router: router)
            }
        }
        .tint(ThresholdTheme.accentSage)
    }
}
