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
        VStack(alignment: .leading, spacing: 8) {
            Text("AI ბინის დიზაინი")
                .font(.largeTitle.bold())
            Text("ატვირთეთ ოთახის ფოტო ან ბინის გეგმა — ფოტოდან მიიღებთ ოთახის დიზაინს, გეგმიდან მთლიანი ბინის დიზაინს.")
                .foregroundStyle(.secondary)
            Button {
                isShowingHowTo = true
            } label: {
                Text("ℹ️ როგორ გამოვიყენოთ?")
            }
            .buttonStyle(.borderless)
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ config: AIDesignConfig) -> some View {
        if config.available, config.access.state == .allowed {
            workspace(config)
        } else {
            accessBlock(config)
            AIDesignDemoView(config: config)
        }
    }

    /// What the account has to do before it can generate.
    @ViewBuilder
    private func accessBlock(_ config: AIDesignConfig) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !config.available {
                Label("AI გენერაცია ამჟამად მიუწვდომელია. შეგიძლიათ მზა მაგალითების ნახვა.", systemImage: "pause.circle")
            } else {
                switch config.access.state {
                case .guest:
                    Label("შედით ანგარიშზე, რომ შექმნათ AI დიზაინი თქვენი ფოტოდან ან გეგმიდან.", systemImage: "person.crop.circle")
                    Button("შესვლა") { navigation.signIn(.aiDesign) }
                        .primaryButtonStyle()
                case .phone:
                    Label("AI დიზაინის შესაქმნელად დაადასტურეთ ტელეფონის ნომერი.", systemImage: "phone.badge.checkmark")
                    Button("ტელეფონის დადასტურება") { isShowingPhoneVerification = true }
                        .primaryButtonStyle()
                case .email:
                    Label("AI დიზაინის შესაქმნელად დაადასტურეთ ელ-ფოსტა.", systemImage: "envelope.badge")
                    Button("ელ-ფოსტის დადასტურება") { navigation.open(.emailVerification) }
                        .primaryButtonStyle()
                case .blocked:
                    Label("AI გენერაცია თქვენს ანგარიშზე შეზღუდულია.", systemImage: "nosign")
                    Button("დაგვიკავშირდით") { navigation.open(.contact) }
                        .secondaryButtonStyle()
                case .exhausted:
                    Label(exhaustedText(config.access.resetsAt), systemImage: "hourglass")
                    Button("ბოლო გენერაციის ნახვა") { Task { await model.restoreLatest(announcingIdle: true) } }
                        .buttonStyle(.borderless)
                case .allowed:
                    EmptyView()
                }
            }
            if config.access.state != .guest {
                NavigationLink(value: AppRoute.myAIDesigns) {
                    Text("ჩემი AI პროექტები")
                }
                .font(.subheadline)
            }
            if config.access.state == .exhausted {
                resultAndProgress(config)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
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

    /// The finished design (with the before/after switch), its actions, and the renovation budget.
    @ViewBuilder
    private func resultCards<Actions: View>(
        id: String, jpeg: Data, before: UIImage?, @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AIDesignSectionHeader(title: "AI დიზაინი მზადაა.", systemImage: "checkmark.seal.fill", colors: [.green, .teal])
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
            } else if let image = UIImage(data: jpeg) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("AI-ით შექმნილი დიზაინი")
            }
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

/// The demo for accounts that cannot generate: pick a room and a style and see the website's pre-rendered
/// example, with the renovation budget for that room.
struct AIDesignDemoView: View {
    let config: AIDesignConfig

    @State private var room = "living"
    @State private var style = ""
    @State private var shownImage: AIDesignDemoImage?

    var body: some View {
        if !config.demoStyles.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("დიზაინის დემო")
                    .font(.headline)
                Text("აირჩიეთ ოთახი და სტილი და ნახეთ დიზაინის მზა მაგალითი.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Picker("ოთახი", selection: $room) {
                    ForEach(config.rooms, id: \.key) { room in
                        Text(room.name).tag(room.key)
                    }
                }
                .pickerStyle(.menu)
                Picker("სტილი", selection: $style) {
                    ForEach(config.demoStyles, id: \.key) { style in
                        Text(style.name).tag(style.key)
                    }
                }
                .pickerStyle(.menu)
                if let note = config.style(style)?.note, !note.isEmpty {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Button {
                    shownImage = config.demoImage(room: room, style: style)
                } label: {
                    Text("დიზაინის დემოს გაშვება")
                        .frame(maxWidth: .infinity)
                }
                .primaryButtonStyle()

                if let shownImage {
                    AsyncImage(url: shownImage.url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFit()
                        case .failure:
                            Text("დიზაინის მაგალითი ვერ ჩაიტვირთა. სცადეთ ხელახლა.")
                                .font(.footnote)
                                .foregroundStyle(.red)
                        default:
                            ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .id(shownImage)
                    Text("დიზაინის მზა მაგალითი")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            .onAppear {
                if config.roomName(room) == nil { room = config.rooms.first?.key ?? "living" }
                if config.demoStyles.first(where: { $0.key == style }) == nil { style = config.demoStyles.first?.key ?? "" }
            }

            if let shownImage {
                AIDesignBudgetCard(room: shownImage.room)
                    .padding()
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}

#Preview {
    NavigationStack {
        AIDesignView()
    }
    .environmentObject(AuthViewModel())
}
