import SwiftUI

/// The app's tabs. Each keeps its own navigation stack.
enum AppTab: Hashable, CaseIterable {
    case home, calculator, aiDesign, profile
}

/// Root of the app: a tab bar with the main page, the calculator, the AI design and the profile.
/// Every tab has its own stack; links, push notifications and the menu go through `open(_:)`, which
/// switches to a tab for its own screen and otherwise pushes onto the current tab.
struct HomeView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @ObservedObject private var push = PushNotifications.shared
    @State private var selectedTab: AppTab = .home
    @State private var paths: [AppTab: [AppRoute]] = [:]
    @State private var isShowingLogin = false
    /// Where to go after the login sheet signs the user in (the profile when nil).
    @State private var destinationAfterSignIn: AppRoute?
    @State private var webPage: WebPage?
    /// Face ID is asked for once on launch; after that only the profile tab's button asks again.
    @State private var didPromptBiometricUnlock = false
    @State private var isOfferingBiometricUnlock = false
    /// Waits for the phone confirmation to finish before Face ID is offered.
    @State private var isBiometricOfferPending = false
    @State private var isShowingAccountVerification = false

    var body: some View {
        TabView(selection: tabSelection) {
            stack(.home) {
                MainPageView(open: open, signIn: { selectedTab = .profile })
            }
            .tabItem { Label("მთავარი", systemImage: "house") }
            .tag(AppTab.home)

            stack(.calculator) {
                CalculatorView()
            }
            .tabItem { Label("კალკულატორი", systemImage: "plus.forwardslash.minus") }
            .tag(AppTab.calculator)

            stack(.aiDesign) {
                AIDesignView()
            }
            .tabItem { Label("AI დიზაინი", systemImage: "wand.and.stars") }
            .tag(AppTab.aiDesign)

            stack(.profile) {
                if auth.currentUser != nil {
                    ProfileView()
                } else if auth.state == .locked {
                    BiometricUnlockView()
                } else {
                    LoginView()
                }
            }
            .tabItem { Label("პროფილი", systemImage: "person.crop.circle") }
            .tag(AppTab.profile)
        }
        .environment(\.appNavigation, AppNavigation(
            open: open,
            signIn: { destination in showSignIn(then: destination) },
            goHome: {
                paths[.home] = []
                selectedTab = .home
            }
        ))
        // renovatori.ge pages the app has (e.g. links in FAQ answers) open as app screens; other web links
        // stay in the in-app browser; phone and email links go to the system.
        .environment(\.openURL, OpenURLAction { url in
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
                return .systemAction
            }
            if let route = AppRoute(siteURL: url) {
                open(route)
                return .handled
            }
            // WhatsApp chats open in the WhatsApp app (its universal link), not in the in-app browser.
            if let host = url.host()?.lowercased(), host == "wa.me" || host.hasSuffix("whatsapp.com") {
                return .systemAction
            }
            webPage = WebPage(url: url)
            return .handled
        })
        .fullScreenCover(item: $webPage) { page in
            SafariView(url: page.url)
                .ignoresSafeArea()
        }
        // A tapped push notification opens its screen (e.g. the project a history entry was added to).
        .onChange(of: push.pendingRoute, initial: true) { _, route in
            guard let route else { return }
            show(route)
            push.pendingRoute = nil
        }
        // renovatori.ge links (Universal Links, Safari's "open in app" banner) open the same page here.
        #if DEBUG
        // For App Store screenshots: `-screenshotURL https://renovatori.ge/prices` opens that page on launch.
        .task {
            let arguments = ProcessInfo.processInfo.arguments
            if let index = arguments.firstIndex(of: "-screenshotURL"), index + 1 < arguments.count,
               let url = URL(string: arguments[index + 1]), let route = AppRoute(siteURL: url) {
                show(route)
            }
        }
        #endif
        .onOpenURL { url in
            if let route = AppRoute(siteURL: url) {
                show(route)
            } else {
                paths[.home] = []
                selectedTab = .home
            }
        }
        .sheet(isPresented: $isShowingLogin, onDismiss: { destinationAfterSignIn = nil }) {
            NavigationStack {
                LoginView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("დახურვა") { isShowingLogin = false }
                        }
                    }
            }
        }
        // A session kept behind Face ID opens with it as soon as the app starts.
        .onChange(of: auth.state, initial: true) { _, state in
            guard state == .locked, !didPromptBiometricUnlock else { return }
            didPromptBiometricUnlock = true
            Task { await auth.unlockWithBiometrics() }
        }
        // A signed-in account without a confirmed phone confirms it first, like on the website.
        // The short wait lets the login sheet close before the confirmation covers the app.
        .onChange(of: auth.currentUser?.isPhoneVerified, initial: true) { _, isPhoneVerified in
            guard isPhoneVerified == false, !isShowingAccountVerification else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(isShowingLogin ? 700 : 0))
                if auth.currentUser?.isPhoneVerified == false {
                    isShowingAccountVerification = true
                }
            }
        }
        .fullScreenCover(isPresented: $isShowingAccountVerification, onDismiss: {
            if isBiometricOfferPending, auth.currentUser != nil {
                isOfferingBiometricUnlock = true
            }
            isBiometricOfferPending = false
        }) {
            AccountVerificationFlow()
        }
        // After a password or SMS sign-in, offer Face ID once; the short wait lets the login sheet
        // close first. With the phone still to confirm, the offer waits until that is done.
        .onChange(of: auth.shouldOfferBiometricUnlock) { _, shouldOffer in
            guard shouldOffer else { return }
            auth.shouldOfferBiometricUnlock = false
            guard auth.currentUser?.isPhoneVerified != false else {
                isBiometricOfferPending = true
                return
            }
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                isOfferingBiometricUnlock = true
            }
        }
        .alert(
            biometricOfferTitle,
            isPresented: $isOfferingBiometricUnlock
        ) {
            Button("ჩართვა") {
                Task { await auth.setBiometricUnlock(enabled: true) }
            }
            Button("არა, მადლობა", role: .cancel) {}
        } message: {
            Text("შემდეგ ჯერზე ანგარიში პაროლის გარეშე გაიხსნება. ამის შეცვლა პროფილში შეგიძლიათ.")
        }
        .onChange(of: auth.currentUser?.id) { oldID, newID in
            if newID != nil, oldID == nil {
                if isShowingLogin {
                    // Logged in from the sheet: close it and continue where the user was headed.
                    let destination = destinationAfterSignIn ?? .profile
                    isShowingLogin = false
                    // The screen that asked for sign-in may already be on top (e.g. the booking form).
                    if currentPath.last != destination {
                        open(destination)
                    }
                } else {
                    // Logged in on the profile tab: leave the sign-up screens, the tab now shows the profile.
                    paths[.profile] = []
                }
            } else if newID == nil {
                // Logged out (or the session expired): leave the screens that need an account.
                for tab in AppTab.allCases {
                    paths[tab]?.removeAll(where: \.requiresAccount)
                }
            }
        }
    }
}

extension HomeView {
    private var biometricOfferTitle: String {
        let kind = BiometricAuth.availableKind?.title ?? "Face ID"
        return L("ჩავრთოთ \(kind)-ით შესვლა?")
    }

    /// Tapping the selected tab again goes back to its first screen, as in system apps.
    private var tabSelection: Binding<AppTab> {
        Binding {
            selectedTab
        } set: { tab in
            if tab == selectedTab {
                paths[tab] = []
            }
            selectedTab = tab
        }
    }

    private var currentPath: [AppRoute] {
        paths[selectedTab] ?? []
    }

    private func path(for tab: AppTab) -> Binding<[AppRoute]> {
        Binding {
            paths[tab] ?? []
        } set: { newValue in
            paths[tab] = newValue
        }
    }

    /// One tab's navigation stack, with every app screen as a destination and the admin's
    /// floating "ხარჯები" button above the tab bar.
    private func stack<Root: View>(_ tab: AppTab, @ViewBuilder root: () -> Root) -> some View {
        NavigationStack(path: path(for: tab)) {
            root()
                .navigationDestination(for: AppRoute.self) { route in
                    destination(route)
                }
        }
        // The web's admin quick action (`components/quick-actions`).
        .overlay(alignment: .bottomTrailing) {
            if auth.currentUser?.isAdmin == true, !hidesQuickAction(on: tab) {
                Button(action: openExpenses) {
                    Label("ხარჯები", systemImage: "banknote")
                        .font(.subheadline.bold())
                }
                .primaryButtonStyle()
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .shadow(radius: 6, y: 3)
                .padding(20)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.default, value: paths[tab])
    }

    /// The floating "ხარჯები" button is hidden on the expense screens, which already lead to the
    /// expenses, and on screens with their own buttons at the bottom it would cover.
    private func hidesQuickAction(on tab: AppTab) -> Bool {
        guard let top = paths[tab]?.last else {
            return tab == .calculator || tab == .aiDesign
        }
        switch top {
        case .expenses, .expenseDetail, .calculator, .aiDesign: return true
        default: return false
        }
    }

    /// Opens a screen: the calculator, the AI design and the profile are tabs; everything else is
    /// pushed onto the current tab.
    private func open(_ route: AppRoute) {
        switch route {
        case .calculator:
            selectedTab = .calculator
        case .aiDesign:
            selectedTab = .aiDesign
        case .profile:
            selectedTab = .profile
        default:
            paths[selectedTab, default: []].append(route)
        }
    }

    /// Shows a screen from outside the app (a link or a notification) on a fresh stack.
    private func show(_ route: AppRoute) {
        switch route {
        case .calculator, .aiDesign, .profile:
            open(route)
        default:
            paths[.home] = [route]
            selectedTab = .home
        }
    }

    /// Goes back to the expenses list when it is already open further down the stack, otherwise pushes it.
    private func openExpenses() {
        var path = currentPath
        if let index = path.lastIndex(of: .expenses) {
            path.removeSubrange(path.index(after: index)...)
        } else {
            path.append(.expenses)
        }
        paths[selectedTab] = path
    }

    private func showSignIn(then destination: AppRoute?) {
        destinationAfterSignIn = destination
        isShowingLogin = true
    }

    @ViewBuilder
    private func destination(_ route: AppRoute) -> some View {
        switch route {
        case .about:
            AboutView { open(.prices) }
        case .prices:
            PricesView()
        case .faq:
            FAQView()
        case .profile:
            ProfileView()
        case .projects:
            ProjectsListView()
        case .project(let id):
            ProjectDetailView(id: id)
        case .blog:
            BlogListView()
        case .blogPost(let id):
            BlogDetailView(id: id)
        case .calculator:
            CalculatorView()
        case .calculatorResult(let submission):
            CalculatorResultView(submission: submission)
        case .consultation:
            ConsultationView()
        case .consultationOrder(let consultationType):
            ConsultationOrderView(consultationType: consultationType)
        case .contact:
            ContactView()
        case .remoteRenovation:
            RemoteRenovationView()
        case .callRequest:
            CallRequestView()
        case .emailVerification:
            EmailVerificationView()
        case .passwordChange:
            PasswordChangeView()
        case .twoFactorSettings:
            TwoFactorSettingsView()
        case .accountDeletion:
            AccountDeletionView()
        case .myProjects:
            MyProjectsView()
        case .expenses:
            ExpensesListView()
        case .expenseDetail(let id):
            ExpenseDetailView(id: id)
        case .aiDesign:
            AIDesignView()
        case .myAIDesigns:
            MyAIDesignsView()
        }
    }
}

/// Main page of renovatori.ge (`views/pages/main-page/main-page.pug`), built from standard SwiftUI components.
private struct MainPageView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.appNavigation) private var navigation
    let open: (AppRoute) -> Void
    let signIn: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                VStack(spacing: 16) {
                    ContactBar()
                    QuickStartView(open: open)
                    AIDesignBanner { open(.aiDesign) }
                        .padding(.horizontal)
                }
                ServicesSection()
                ProjectsSection()
                PricesSection()
                TeamSection()
                BlogsSection()
                FAQSection()
                FooterView()
            }
            .padding(.bottom, 16)
        }
        // Hidden behind the principal toolbar item; it names the back button on subpages.
        .navigationTitle("მთავარი")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    navigation.goHome()
                } label: {
                    Image(resource: "favicon")
                        .resizable()
                        .frame(width: 32, height: 32)
                }
            }
            ToolbarItem(placement: .principal) {
                Text("რენოვატორი")
                    .font(.headline)
            }
            ToolbarItem(placement: .topBarTrailing) {
                MainMenu(
                    isSignedIn: auth.currentUser != nil,
                    isStaff: auth.currentUser?.isStaff == true,
                    open: open,
                    signIn: signIn
                )
            }
        }
    }
}

/// The main page's card for the AI design: the website's "after" example with a short pitch.
private struct AIDesignBanner: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: APIConfig.imageURL("/pages/generate-design-page/assets/hero-after.webp"))
                    .frame(height: 190)
                // The photo is light, so the text area gets a strong dark fade to stay readable.
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.1), location: 0),
                        .init(color: .black.opacity(0.55), location: 0.4),
                        .init(color: .black.opacity(0.85), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                VStack(alignment: .leading, spacing: 6) {
                    Text("AI ბინის დიზაინი")
                        .font(.title2.bold())
                    Text("ატვირთეთ ოთახის ფოტო ან ბინის გეგმა და ნახეთ, როგორი იქნება რემონტის შემდეგ.")
                        .font(.subheadline)
                        .lineLimit(2)
                    Label("სცადეთ AI დიზაინი", systemImage: "wand.and.stars")
                        .font(.subheadline.bold())
                        .padding(.top, 2)
                }
                .foregroundStyle(.white)
                .padding()
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// The site's navbar links, collapsed into a toolbar menu.
/// Items with a route open an in-app screen; the rest open renovatori.ge.
/// The calculator and the AI design are tabs, so the menu leaves them out.
private struct MainMenu: View {
    let isSignedIn: Bool
    /// Admins and moderators also get the admin section (like the web's admin menu).
    let isStaff: Bool
    let open: (AppRoute) -> Void
    let signIn: () -> Void

    private var items: [NavItem] {
        MainPageData.menu.filter { $0.route != .calculator && $0.route != .aiDesign }
    }

    var body: some View {
        Menu {
            ForEach(items) { item in
                if let route = item.route {
                    Button {
                        open(route)
                    } label: {
                        Label(item.title, systemImage: item.symbol ?? "link")
                    }
                } else {
                    Link(destination: SiteInfo.page(item.path)) {
                        Label(item.title, systemImage: item.symbol ?? "link")
                    }
                }
            }
            if isStaff {
                Section("ადმინისტრირება") {
                    Button {
                        open(.expenses)
                    } label: {
                        Label("ხარჯები", systemImage: "banknote")
                    }
                }
            }
            Divider()
            if isSignedIn {
                Button {
                    open(.profile)
                } label: {
                    Label("ჩემი პროფილი", systemImage: "person.crop.circle")
                }
                Button {
                    open(.myProjects)
                } label: {
                    Label("ჩემი პროექტები", systemImage: "hammer")
                }
                Button {
                    open(.myAIDesigns)
                } label: {
                    Label("ჩემი AI პროექტები", systemImage: "wand.and.stars")
                }
            } else {
                Button(action: signIn) {
                    Label("შესვლა", systemImage: "person.crop.circle")
                }
            }
        } label: {
            Image(systemName: "line.3.horizontal")
        }
        .accessibilityLabel("მენიუ")
    }
}

#Preview {
    HomeView()
        .environmentObject(AuthViewModel())
}
