import SwiftUI

// Registers this device for real Apple push (delivery even when the app is fully closed) —
// everything else in the notifications system already works without this via the live socket.
// Inactive server-side until APNS_* keys are added to the API's .env (see .env.example); the
// device token is still collected and posted so it's ready the moment that happens.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { try? await APIClient.shared.registerDeviceToken(token) }
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Expected on the Simulator (no real APNs capability) and until Push Notifications
        // entitlements/credentials are fully set up — the rest of the app is unaffected.
    }
}

@main
struct JitoGatiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var session = Session()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPrivacyScreen = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if session.isLoggedIn {
                        RootTabView()
                    } else {
                        LoginView()
                    }
                }
                .environmentObject(session)
                .preferredColorScheme(.light)   // premium navy theme
                .tint(AppTheme.forest)
                .onAppear { NotificationManager.shared.requestAuthorization() }

                // Covers member data the instant the app isn't active — both the iOS App
                // Switcher snapshot and a quick glance while switching apps would otherwise
                // show whatever screen was open, logged in or not.
                if showPrivacyScreen {
                    privacyScreen.transition(.opacity)
                }
            }
            .onChange(of: scenePhase) { newPhase in
                withAnimation(.easeInOut(duration: 0.15)) { showPrivacyScreen = newPhase != .active }
            }
        }
    }

    private var privacyScreen: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            Image("GatiLogo").resizable().scaledToFit().frame(width: 120)
        }
        .ignoresSafeArea()
    }
}
