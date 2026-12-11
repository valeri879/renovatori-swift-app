import SwiftUI

/// "AI ბინის დიზაინი" (the website's /generate-design): a room photo or a floor plan (JPG or PDF) becomes an AI
/// interior design. Accounts that may generate get the form; everyone else sees why not (sign in, confirm the
/// phone or email, blocked, daily limit used up) and the website's pre-rendered examples as a demo.
struct AIDesignView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.appNavigation) private var navigation
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.locale) private var locale
    @State private var model = AIDesignViewModel()
    @State private var isShowingHowTo = false
    @State private var isShowingPhoneVerification = false
    @State private var showsBefore = false
    /// Which of the two form steps is shown while nothing is generating.
    @State private var formStep: AIDesignStep = .file
    /// The one-time question before the first upload: may the photo and description go to OpenAI?
    @State private var isAskingOpenAIConsent = false
    @FocusState private var isPromptFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                intro
                    .id(Self.topID)
                if let config = model.config {
                    content(config)
                } else if let error = model.configError {
                    ErrorStateView(error: error) { await model.loadConfig() }
                        .frame(minHeight: 300)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding()
        }
        .onChange(of: displayedStep) { _, _ in
            withAnimation(.snappy) { proxy.scrollTo(Self.topID, anchor: .top) }
        }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("AI დიზაინი")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .keyboard) {
                HStack {
                    Spacer()
                    Button("მზადაა") { isPromptFocused = false }
                }
            }
        }
        .task {
            await model.loadConfig()
            await model.restoreLatest()
        }
        // Sign-in, sign-out, or a confirmed phone or email changes what the account may do.
        .onChange(of: accountKey) { _, _ in
            Task { await model.loadConfig() }
        }
        // Polling stops in the background; the latest job tells what happened meanwhile.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.sceneBecameActive() }
            }
        }
        .sheet(isPresented: $isShowingHowTo) {
            AIDesignHowToView()
        }
        .alert("გავუგზავნოთ ფოტო OpenAI-ს?", isPresented: $isAskingOpenAIConsent) {
            Button("ნების დართვა") {
                hasOpenAIConsent = true
                Task { await model.generate() }
            }
            Button("გაუქმება", role: .cancel) {}
        } message: {
            Text("დიზაინის შესაქმნელად ჩვენი სერვერი OpenAI-ს (აშშ) გაუგზავნის მონიშნულ არეს ან ოთახის ფოტოს და თქვენს აღწერას. მეტი ინფორმაცია კონფიდენციალურობის პოლიტიკაშია.")
        }
        .sheet(isPresented: $isShowingPhoneVerification) {
            NavigationStack {
                PhoneVerificationView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("დახურვა") { isShowingPhoneVerification = false }
                        }
                    }
            }
        }
    }

    /// Whether this account has allowed sending to OpenAI on this device; kept per account, so another
    /// person signing in here is asked again.
    private var hasOpenAIConsent: Bool {
        get { UserDefaults.standard.bool(forKey: openAIConsentKey) }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: openAIConsentKey) }
    }

    private var openAIConsentKey: String {
        "aiDesignOpenAIConsent-\(auth.currentUser?.id ?? "guest")"
    }

    private var accountKey: String {
        guard let user = auth.currentUser else { return "guest" }
        return "\(user.id)-\(user.isPhoneVerified)-\(user.isVerified)"
    }

    // MARK: Intro

    private var intro: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("ხელოვნური ინტელექტი", systemImage: "sparkles")
                .font(.caption.weight(.bold))
                .foregroundStyle(AIDesignTheme.gradient)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.purple.opacity(0.12), in: Capsule())
            Text("AI ბინის დიზაინი")
                .font(.largeTitle.bold())
            Text("ატვირთეთ ოთახის ფოტო ან ბინის გეგმა — ფოტოდან მიიღებთ ოთახის დიზაინს, გეგმიდან მთლიანი ბინის დიზაინს.")
                .foregroundStyle(.secondary)
            Button {
                isShowingHowTo = true
            } label: {
                Label("როგორ გამოვიყენოთ?", systemImage: "info.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ config: AIDesignConfig) -> some View {
        if config.available, config.access.state == .allowed {
            workspace(config)
        } else {
            // A used-up limit shows the last result instead of the showcase.
            if !config.available || config.access.state != .exhausted {
                showcase
            }
            accessBlock(config)
            if config.access.state == .guest || !config.available {
                howItWorks
            }
            AIDesignDemoView(config: config)
        }
    }

    /// The website's hero: the same bare room before and after an AI design, compared with a drag.
    private var showcase: some View {
        VStack(spacing: 10) {
            BeforeAfterSlider(
                before: Image(resource: "ai-hero-before.jpg"),
                after: Image(resource: "ai-hero-after.jpg")
            )
            .shadow(color: .purple.opacity(0.22), radius: 18, y: 10)
            Label("გადაათრიეთ და შეადარეთ", systemImage: "hand.draw")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    /// Three steps from a photo to a design, for accounts that have not tried it yet.
    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("როგორ მუშაობს?")
                .font(.headline)
            HStack(alignment: .top, spacing: 10) {
                howItWorksStep(1, title: "ფოტო ან გეგმა", systemImage: "photo.badge.plus", colors: [.orange, .pink])
                howItWorksStep(2, title: "ოთახი და სტილი", systemImage: "paintpalette.fill", colors: [.blue, .indigo])
                howItWorksStep(3, title: "AI დიზაინი", systemImage: "sparkles", colors: [.purple, .pink])
            }
        }
    }

    private func howItWorksStep(_ number: Int, title: LocalizedStringKey, systemImage: String, colors: [Color]) -> some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(alignment: .topTrailing) {
                    Text(verbatim: "\(number)")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.primary)
                        .frame(width: 18, height: 18)
                        .background(Color(.systemBackground), in: Circle())
                        .offset(x: 6, y: -6)
                }
            Text(title)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 6)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// What the account has to do before it can generate.
    @ViewBuilder
    private func accessBlock(_ config: AIDesignConfig) -> some View {
        if config.available, config.access.state == .guest {
            guestCard
        } else {
            VStack(alignment: .leading, spacing: 14) {
                if !config.available {
                    accessMessage(Text("AI გენერაცია ამჟამად მიუწვდომელია. შეგიძლიათ მზა მაგალითების ნახვა."), systemImage: "pause.fill", colors: [.gray, Color(.systemGray3)])
                } else {
                    switch config.access.state {
                    case .phone:
                        accessMessage(Text("AI დიზაინის შესაქმნელად დაადასტურეთ ტელეფონის ნომერი."), systemImage: "phone.badge.checkmark", colors: [.green, .teal])
                        accessButton("ტელეფონის დადასტურება", systemImage: "checkmark.shield") { isShowingPhoneVerification = true }
                    case .email:
                        accessMessage(Text("AI დიზაინის შესაქმნელად დაადასტურეთ ელ-ფოსტა."), systemImage: "envelope.badge", colors: [.blue, .indigo])
                        accessButton("ელ-ფოსტის დადასტურება", systemImage: "checkmark.shield") { navigation.open(.emailVerification) }
                    case .blocked:
                        accessMessage(Text("AI გენერაცია თქვენს ანგარიშზე შეზღუდულია."), systemImage: "nosign", colors: [.red, .orange])
                        Button { navigation.open(.contact) } label: {
                            Label("დაგვიკავშირდით", systemImage: "bubble.left.and.bubble.right")
                                .fontWeight(.semibold)
                                .frame(maxWidth: .infinity)
                        }
                        .secondaryButtonStyle()
                        .controlSize(.large)
                    case .exhausted:
                        accessMessage(Text(exhaustedText(config.access.resetsAt)), systemImage: "hourglass", colors: [.orange, .yellow])
                        Button("ბოლო გენერაციის ნახვა") { Task { await model.restoreLatest(announcingIdle: true) } }
                            .buttonStyle(.borderless)
                    case .guest, .allowed:
                        EmptyView()
                    }
                }
                if config.access.state != .guest {
                    NavigationLink(value: AppRoute.myAIDesigns) {
                        Label("ჩემი AI პროექტები", systemImage: "square.stack.3d.up")
                    }
                    .font(.subheadline.weight(.semibold))
                }
                if config.access.state == .exhausted {
                    resultAndProgress(config)
                }
            }
            .aiDesignCard()
        }
    }

    /// The guest's call to sign in, on the AI gradient.
    private var guestCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "wand.and.stars")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("შექმენით თქვენი ოთახის დიზაინი")
                        .font(.title3.bold())
                    Text("შედით ანგარიშზე, რომ შექმნათ AI დიზაინი თქვენი ფოტოდან ან გეგმიდან.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 8) {
                guestPerk("ოთახის ფოტოდან — ამავე ოთახის ახალი დიზაინი", systemImage: "camera.fill")
                guestPerk("ბინის გეგმიდან — მთლიანი ბინა ზემოდან", systemImage: "square.split.bottomrightquarter.fill")
                guestPerk("ყველა შედეგი ინახება „ჩემ AI პროექტებში“", systemImage: "tray.full.fill")
            }

            Button {
                navigation.signIn(.aiDesign)
            } label: {
                HStack(spacing: 8) {
                    Text("შესვლა")
                    Image(systemName: "arrow.right")
                }
                .font(.headline)
                .foregroundStyle(.indigo)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(.white, in: Capsule())
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                AIDesignTheme.gradient
                // Soft glow in the corner for depth.
                Circle()
                    .fill(.white.opacity(0.18))
                    .frame(width: 180, height: 180)
                    .blur(radius: 40)
                    .offset(x: 60, y: -70)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .purple.opacity(0.3), radius: 16, y: 8)
    }

    private func guestPerk(_ text: LocalizedStringKey, systemImage: String) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: systemImage)
                .font(.caption.weight(.bold))
                .frame(width: 24, height: 24)
                .background(.white.opacity(0.2), in: Circle())
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.white)
    }

    private func accessMessage(_ text: Text, systemImage: String, colors: [Color]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
            text
                .font(.subheadline.weight(.medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func accessButton(_ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
        }
        .primaryButtonStyle()
        .controlSize(.large)
    }

    private func exhaustedText(_ resetsAt: Date?) -> String {
        guard let resetsAt else { return L("დღიური ლიმიტი ამოიწურა.") }
        let style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: TimeZone(identifier: "Asia/Tbilisi") ?? .current)
        return L("დღიური ლიმიტი ამოიწურა. ლიმიტი შეივსება \(resetsAt.formatted(style))-ზე.")
    }

    private static let topID = "top"

    /// The step on screen: progress and result follow the generation; otherwise the form step the user is on.
    private var displayedStep: AIDesignStep {
        switch model.phase {
        case .uploading, .generating, .failed: .progress
        case .completed: .result
        case .idle: formStep
        }
    }

    /// Whether the file is ready for step 2.
    private var hasPreview: Bool {
        model.source != nil && model.previewImage != nil && !model.isPreparingSource
    }

    private func canSelect(_ step: AIDesignStep) -> Bool {
        guard !model.phase.isBusy, step != displayedStep else { return false }
        switch step {
        case .file: return true
        case .parameters: return hasPreview
        case .progress, .result: return false
        }
    }

    /// Back to one of the form steps, leaving a shown result or failure.
    private func goTo(_ step: AIDesignStep) {
        isPromptFocused = false
        model.dismissResult()
        formStep = step == .parameters && hasPreview ? .parameters : .file
    }

    /// Accounts that may generate: 1. the file and area, 2. room, style and prompt, 3. progress, 4. result.
    @ViewBuilder
    private func workspace(_ config: AIDesignConfig) -> some View {
        AIDesignStepIndicator(current: displayedStep, canSelect: canSelect) { goTo($0) }
            .padding(.vertical, 4)

        VStack(alignment: .leading, spacing: 16) {
            switch displayedStep {
            case .file: fileStep
            case .parameters: parametersStep(config)
            case .progress: progressStep
            case .result: resultStep
            }
        }
        .id(displayedStep)
        .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .opacity
        ))
        .animation(.snappy, value: displayedStep)
    }

    private var fileStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                AIDesignSectionHeader(title: "ფაილი", systemImage: "doc.badge.plus", colors: [.orange, .pink])
                AIDesignSourcePicker(model: model)
                if let image = model.previewImage {
                    AIDesignSelectionView(image: image, selection: $model.selection, isEnabled: !model.phase.isBusy)
                }
            }
            .aiDesignCard()

            errorText

            Button {
                withAnimation(.snappy) { formStep = .parameters }
            } label: {
                Label("შემდეგი", systemImage: "arrow.right")
                    .labelStyle(TrailingIconLabelStyle())
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .primaryButtonStyle()
            .controlSize(.large)
            .disabled(!hasPreview)

            latestButton
        }
    }

    @ViewBuilder
    private func parametersStep(_ config: AIDesignConfig) -> some View {
        AIDesignParametersView(model: model, config: config, isPromptFocused: $isPromptFocused) {
            goTo(.file)
        }

        VStack(alignment: .leading, spacing: 12) {
            if let remaining = config.access.remaining, let limit = config.access.limit {
                Label("დარჩენილია \(remaining) გენერაცია \(limit)-დან. ლიმიტი ივსება პირველი გენერაციიდან 24 საათში.", systemImage: "bolt.fill")
                    .font(.subheadline.weight(.semibold))
            }
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("OpenAI-ს ეგზავნება აღწერა და მონიშნული არე ან ოთახის მთლიანი ფოტო.")
                    Link("კონფიდენციალურობის პოლიტიკა", destination: SiteInfo.localizedPage("/privacy-policy"))
                }
            } icon: {
                Image(systemName: "lock.shield")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .aiDesignCard()

        errorText

        HStack(spacing: 10) {
            Button {
                goTo(.file)
            } label: {
                Image(systemName: "chevron.left")
                    .fontWeight(.semibold)
                    .frame(minWidth: 24)
                    .accessibilityLabel("უკან")
            }
            .secondaryButtonStyle()
            .controlSize(.large)

            Button {
                isPromptFocused = false
                // Nothing goes to OpenAI until the account has allowed it once (App Review 5.1.2).
                if hasOpenAIConsent {
                    Task { await model.generate() }
                } else {
                    isAskingOpenAIConsent = true
                }
            } label: {
                Label("AI დიზაინის გენერაცია", systemImage: "sparkles")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
            }
            .primaryButtonStyle()
            .controlSize(.large)
            .disabled(!model.canGenerate)
        }
    }

    @ViewBuilder
    private var progressStep: some View {
        if case .failed(let message) = model.phase {
            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.orange)
                Text(message)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                Button {
                    goTo(.parameters)
                } label: {
                    Label("ხელახლა ცდა", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .primaryButtonStyle()
                .controlSize(.large)
                latestButton
            }
            .frame(maxWidth: .infinity)
            .aiDesignCard()
        } else {
            AIDesignProgressView(phase: model.phase, preview: model.previewImage)
                .aiDesignCard()
        }
    }

    @ViewBuilder
    private var resultStep: some View {
        if case .completed(let id, let jpeg, let before) = model.phase {
            resultCards(id: id, jpeg: jpeg, before: before) {
                HStack(spacing: 10) {
                    Button {
                        goTo(.parameters)
                    } label: {
                        Label("სხვა სტილით", systemImage: "paintpalette")
                            .frame(maxWidth: .infinity)
                    }
                    .secondaryButtonStyle()
                    .controlSize(.large)

                    Button {
                        model.dismissResult()
                        model.clearSource()
                        formStep = .file
                    } label: {
                        Label("ახალი დიზაინი", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .primaryButtonStyle()
                    .controlSize(.large)
                }
            }
        }
    }

    @ViewBuilder
    private var errorText: some View {
        if let message = model.errorMessage {
            Label(message, systemImage: "exclamationmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private var latestButton: some View {
        Button {
            Task { await model.restoreLatest(announcingIdle: true) }
        } label: {
            Label("ბოლო გენერაციის ნახვა", systemImage: "clock.arrow.circlepath")
        }
        .buttonStyle(.borderless)
        .font(.subheadline)
        .frame(maxWidth: .infinity)
        .disabled(model.phase.isBusy)
    }

    /// The progress while a generation runs, then the result with its actions and the budget (the
    /// "exhausted" block, outside the steps).
    @ViewBuilder
    private func resultAndProgress(_ config: AIDesignConfig) -> some View {
        switch model.phase {
        case .uploading, .generating:
            AIDesignProgressView(phase: model.phase, preview: model.previewImage)
        case .completed(let id, let jpeg, let before):
            resultCards(id: id, jpeg: jpeg, before: before) { EmptyView() }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
        case .idle:
            EmptyView()
        }
    }

    /// A room photo and its design show the same room, so they are compared with a drag. A floor plan and the
    /// flat drawn from it do not line up, so those switch between the two pictures instead.
    @ViewBuilder
    private func resultImage(jpeg: Data, before: UIImage?) -> some View {
        let image = UIImage(data: jpeg)
        if let before, let image, model.resultRoom != "apartment", image.size.height > 0 {
            BeforeAfterSlider(
                before: Image(uiImage: before),
                after: Image(uiImage: image),
                aspectRatio: image.size.width / image.size.height,
                cornerRadius: 16
            )
        } else {
            if before != nil {
                Picker("სანახავი ვერსია", selection: $showsBefore) {
                    Text("საწყისი ვერსია").tag(true)
                    Text("მზა დიზაინი").tag(false)
                }
                .pickerStyle(.segmented)
            }
            if showsBefore, let before {
                Image(uiImage: before)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("AI-ით შექმნილი დიზაინი")
            }
        }
    }

    /// The finished design (with the before/after comparison), its actions, and the renovation budget.
    @ViewBuilder
    private func resultCards<Actions: View>(
        id: String, jpeg: Data, before: UIImage?, @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AIDesignSectionHeader(title: "AI დიზაინი მზადაა.", systemImage: "checkmark.seal.fill", colors: [.green, .teal])
            resultImage(jpeg: jpeg, before: before)
            if model.resultRoom == "apartment" {
                Text("თქვენი გეგმიდან შექმნილი მთლიანი ბინის დიზაინი.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            AIDesignResultActions(id: id, jpeg: jpeg)
            NavigationLink(value: AppRoute.myAIDesigns) {
                Text("ჩემი AI პროექტები")
            }
            .font(.subheadline)
        }
        .aiDesignCard()
        .onAppear { showsBefore = false }

        actions()

        AIDesignBudgetCard(room: model.resultRoom)
            .aiDesignCard()
    }

}

/// Puts a label's icon after its title ("შემდეგი →").
private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon
        }
    }
}

/// The demo for accounts that cannot generate: pick a room and a style and the website's pre-rendered example
/// shows at once, with the renovation budget for that room.
struct AIDesignDemoView: View {
    let config: AIDesignConfig

    @State private var room = "living"
    @State private var style = ""

    private var shownImage: AIDesignDemoImage? { config.demoImage(room: room, style: style) }

    var body: some View {
        if !config.demoStyles.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                AIDesignSectionHeader(title: "დიზაინის დემო", systemImage: "wand.and.stars", colors: [.purple, .pink])
                Text("აირჩიეთ ოთახი და სტილი და ნახეთ დიზაინის მზა მაგალითი.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 8) {
                    Text("ოთახი")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(config.rooms, id: \.key) { item in
                                AIDesignChip(title: item.name, systemImage: Self.icon(room: item.key), isSelected: item.key == room) {
                                    room = item.key
                                }
                            }
                        }
                        .padding(.horizontal, 1)
                    }
                    .scrollClipDisabled()
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("სტილი")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(config.demoStyles, id: \.key) { item in
                                AIDesignChip(title: item.name, isSelected: item.key == style) {
                                    style = item.key
                                }
                            }
                        }
                        .padding(.horizontal, 1)
                    }
                    .scrollClipDisabled()
                    if let note = config.style(style)?.note, !note.isEmpty {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if let shownImage {
                    demoImage(shownImage)
                }
            }
            .aiDesignCard()
            .onAppear {
                if config.roomName(room) == nil { room = config.rooms.first?.key ?? "living" }
                if config.demoStyles.first(where: { $0.key == style }) == nil { style = config.demoStyles.first?.key ?? "" }
            }

            if let shownImage {
                AIDesignBudgetCard(room: shownImage.room)
                    .aiDesignCard()
            }
        }
    }

    private func demoImage(_ image: AIDesignDemoImage) -> some View {
        Color(.tertiarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                AsyncImage(url: image.url, transaction: Transaction(animation: .easeInOut(duration: 0.35))) { phase in
                    switch phase {
                    case .success(let picture):
                        picture.resizable().scaledToFill()
                            .transition(.opacity)
                    case .failure:
                        Label("დიზაინის მაგალითი ვერ ჩაიტვირთა. სცადეთ ხელახლა.", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .padding()
                    default:
                        ProgressView()
                    }
                }
                .id(image)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(config.roomName(image.room) ?? "")
                        .font(.subheadline.weight(.bold))
                    Text(config.style(image.style)?.name ?? "")
                        .font(.caption.weight(.medium))
                        .opacity(0.85)
                }
                .foregroundStyle(.white)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            }
            .overlay(alignment: .topTrailing) {
                Label("დიზაინის მზა მაგალითი", systemImage: "sparkles")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.4), in: Capsule())
                    .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .combine)
    }

    /// An icon for each of the website's rooms.
    private static func icon(room: String) -> String {
        switch room {
        case "living": "sofa.fill"
        case "studio": "square.split.2x2.fill"
        case "bedroom": "bed.double.fill"
        case "kitchen": "fork.knife"
        case "hall": "door.left.hand.open"
        case "bathroom": "bathtub.fill"
        default: "house.fill"
        }
    }
}

#Preview {
    NavigationStack {
        AIDesignView()
    }
    .environmentObject(AuthViewModel())
}
