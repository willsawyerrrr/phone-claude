import SwiftUI

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Log.info("Launched", attributes: ["background": .bool(application.applicationState == .background)])
        _ = AppModel.shared
        return true
    }
}

@main
struct PhoneClaudeApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Telemetry.bootstrap(namespace: "phone-claude", service: "ios")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: AppModel.shared.registerIfEnabled()
            case .background: AppModel.shared.suspendIfBackground()
            default: break
            }
        }
    }
}
