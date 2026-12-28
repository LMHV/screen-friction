import SwiftUI

@main
struct ScreenFrictionApp: App {
    @State private var router = FrictionRouter.shared
    @State private var selectedTab: MainTab = .today
    @Environment(\.scenePhase) private var scenePhase

    init() {
        ScreenFrictionNotificationDelegate.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            let _ = router.configRevision
            let appearance = router.currentConfig().appearance

            Group {
                if let session = router.activeSession {
                    PauseView(session: session, router: router)
                        .id(session.id)
                } else {
                    MainTabView(router: router, selectedTab: $selectedTab)
                }
            }
            .preferredColorScheme(appearance.colorScheme)
            .statusBarHidden(false)
            .onOpenURL { url in
                router.handleDeepLink(url)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    router.handleSceneBackground()
                }
            }
        }
    }
}
