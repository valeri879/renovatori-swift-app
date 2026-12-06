import SwiftUI

@main
struct RenovatoriApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @AppStorage(ThemePreference.storageKey) private var theme: ThemePreference = .system
    @AppStorage(APIEnvironment.storageKey) private var apiEnvironment: APIEnvironment = .local
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .ka
    @StateObject private var auth = AuthViewModel()
    @StateObject private var contacts = SiteContactsStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                // A new identity reloads every screen from the newly selected backend, or in the newly
                // chosen language (the server's content too, since every request carries it).
                .id("\(apiEnvironment.rawValue)-\(language.rawValue)")
                .environment(\.locale, language.locale)
                .environmentObject(auth)
                .environment(\.siteContacts, contacts.contacts)
                .task { await auth.restoreSession() }
                // Managed in the web admin; the defaults show until they load.
                .task(id: "\(apiEnvironment.rawValue)-\(language.rawValue)") { await contacts.load() }
                .onAppear { theme.apply() }
                .onChange(of: theme) { _, newValue in newValue.apply() }
                .onChange(of: apiEnvironment) { _, _ in auth.forgetSessionForEnvironmentChange() }
                .onChange(of: language) { _, newValue in
                    Task { await auth.saveLanguage(newValue) }
                }
                // Each signed-in account registers this device for its push notifications.
                .task(id: auth.currentUser?.id) {
                    if auth.currentUser != nil {
                        // SMS, emails and push notifications from the server come in the app's language.
                        await auth.saveLanguage(language)
                        await PushNotifications.shared.userDidSignIn()
                    } else {
                        PushNotifications.shared.userDidSignOut()
                    }
                }
        }
    }
}
