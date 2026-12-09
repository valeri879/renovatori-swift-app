import SwiftUI

/// One project from `GET /projects/:id`: photo gallery, facts and description. Signed-in users also get
/// what the web project page shows them: dates, client contact and finances (admins, moderators and the
/// linked client) and the project history (admins and the linked client), which admins can add to,
/// edit and delete.
struct ProjectDetailView: View {
    let id: String

    private enum HistorySheet: Identifiable {
        case add
        case edit(ProjectHistoryEntry)

        var id: String {
            switch self {
            case .add: "add"
            case .edit(let entry): entry.id
            }
        }
    }

    @EnvironmentObject private var auth: AuthViewModel
    @State private var state: Loadable<ProjectDetailResponse> = .loading
    /// Kept apart from `state` so history changes apply without reloading the page.
    @State private var history: [ProjectHistoryEntry] = []
    @State private var galleryIndex = 0
    @State private var viewer: GalleryPosition?
    @State private var historySheet: HistorySheet?
    @State private var pendingDelete: ProjectHistoryEntry?
    @State private var deletingID: ProjectHistoryEntry.ID?
    @State private var actionError: String?
    @State private var notice: String?

    var body: some View {
        content
            .navigationTitle("პროექტი")
            .navigationBarTitleDisplayMode(.inline)
            // Signing in or out changes what the page shows, so the account is part of the task id.
            .task(id: "\(id)|\(auth.currentUser?.id ?? "")") { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ProgressView()
        case .failed(let error):
            ErrorStateView(error: error, notFoundTitle: "პროექტი ვერ მოიძებნა") { await load() }
        case .loaded(let response):
            detail(response)
        }
    }

    private func detail(_ response: ProjectDetailResponse) -> some View {
        let project = response.project
        let access = response.access

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                gallery(project.images)

                VStack(alignment: .leading, spacing: 12) {
                    Text(project.title)
                        .font(.title2.bold())
                    if access.canManage, project.isPublished == false {
                        Text("გამოუქვეყნებელი")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.gray, in: Capsule())
                    }
                    // Like the web, dates are shown only to the people who may see the client details.
                    if access.canViewClientInfo, let dates = dateRange(project) {
                        Label(dates, systemImage: "calendar")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ProjectFacts(location: project.location, area: project.area)

                    if let notice {
                        Label(notice, systemImage: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.green)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                            .transition(.opacity)
                    }
                    if access.canViewClientInfo {
                        clientInfo(response.client)
                    }
                    if let finance = response.financialSummary {
                        financeCard(finance, project: project)
                    }
                    if access.canManage {
                        Button("ისტორიის დამატება", systemImage: "plus") {
                            historySheet = .add
                        }
                        .secondaryButtonStyle()
                    }
                    if !project.description.isEmpty {
                        Divider()
                        HTMLContentView(html: project.description)
                    }
                    if access.canViewHistory {
                        Divider()
                        historySection(canManage: access.canManage)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom)
        }
        .refreshable { await load() }
        .fullScreenCover(item: $viewer) { position in
            ImageViewer(images: position.images, startIndex: position.index)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: SiteInfo.page("/project/\(project.id)")) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("გაზიარება")
            }
        }
        .sheet(item: $historySheet) { sheet in
            NavigationStack {
                switch sheet {
                case .add:
                    ProjectHistoryFormView(project: project) { updated, emailSent in
                        applyHistory(updated, notice: emailSent ? L("ისტორია დაემატა. კლიენტს ელ-ფოსტა გაეგზავნა.") : L("ისტორია დაემატა."))
                    }
                case .edit(let entry):
                    ProjectHistoryFormView(project: project, entry: entry) { updated, emailSent in
                        applyHistory(updated, notice: emailSent ? L("ისტორია განახლდა. კლიენტს ელ-ფოსტა გაეგზავნა.") : L("ისტორია განახლდა."))
                    }
                }
            }
        }
        .alert(
            "ნამდვილად გსურთ ამ ისტორიის ჩანაწერის წაშლა?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { entry in
            Button("წაშლა", role: .destructive) {
                Task { await delete(entry) }
            }
            Button("გაუქმება", role: .cancel) {}
        } message: { _ in
            Text("ეს მოქმედება შეუქცევადია.")
        }
        .alert("მოქმედება ვერ შესრულდა", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("კარგი", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    @ViewBuilder
    private func gallery(_ images: [ProjectDetail.Image]) -> some View {
        if images.isEmpty {
            Color.clear
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay { RemoteImage(url: nil, fallbackAsset: "cover.jpg") }
        } else {
            TabView(selection: $galleryIndex) {
                ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                    Button {
                        viewer = GalleryPosition(images: images, index: index)
                    } label: {
                        RemoteImage(url: APIConfig.imageURL(image.url))
                    }
                    .buttonStyle(.plain)
                    .tag(index)
                    .accessibilityLabel("ფოტო \(index + 1), \(images.count)-დან")
                }
            }
            .tabViewStyle(.page(indexDisplayMode: images.count > 1 ? .always : .never))
            .aspectRatio(4 / 3, contentMode: .fit)
        }
    }

    // MARK: Signed-in blocks

    private func clientInfo(_ client: ProjectDetailResponse.Client?) -> some View {
        PrivateCard(title: L("დამკვეთის ინფორმაცია")) {
            VStack(spacing: 10) {
                LabeledContent("სახელი", value: nonEmpty(client?.firstName))
                LabeledContent("გვარი", value: nonEmpty(client?.lastName))
                LabeledContent("ელ-ფოსტა") {
                    if let email = client?.email, !email.isEmpty, let url = URL(string: "mailto:\(email)") {
                        Link(email, destination: url)
                    } else {
                        Text("-")
                    }
                }
                LabeledContent("ტელეფონი") {
                    if let phone = client?.phoneNumber, !phone.isEmpty, let url = URL(string: "tel:\(phone.filter(\.isNumber))") {
                        Link(phone, destination: url)
                    } else {
                        Text("-")
                    }
                }
            }
            .font(.subheadline)
        }
    }

    /// „პროექტის ფინანსები და პროგრესი" as on the web project page (`#project-finance-accordion`):
    /// lari is the main (large) amount and dollars sit below it, smaller and lighter.
    private func financeCard(_ finance: ProjectDetailResponse.FinancialSummary, project: ProjectDetail) -> some View {
        let finalLari = finance.finalAmount ?? finance.totalAmount.map { $0 + (finance.totalAdditionalServices ?? 0) }
        let finalDollar = finance.finalAmountDollar ?? finance.totalAmountDollar + (finance.totalAdditionalServicesDollar ?? 0)
        let hasServices = !finance.services.isEmpty
        let paidPercent = finance.paidPercent ?? (finalDollar > 0 ? min(100, Int((finance.totalPaidAmountDollar / finalDollar * 100).rounded())) : 0)

        return PrivateCard(title: L("პროექტის ფინანსები და პროგრესი")) {
            VStack(alignment: .leading, spacing: 18) {
                // 1. Final cost, full width in the accent color.
                VStack(alignment: .leading, spacing: 6) {
                    Text(hasServices ? "საბოლოო ღირებულება" : "ჯამური ღირებულება")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    FinanceAmount(lari: finalLari, dollar: finalDollar, color: .accentColor, size: .large)
                    if hasServices {
                        Divider()
                            .padding(.vertical, 4)
                        FinanceBreakdownRow(
                            title: "საწყისი ღირებულება",
                            value: Self.pair(finance.totalAmount, finance.totalAmountDollar)
                        )
                        FinanceBreakdownRow(
                            title: "დამატებითი მომსახურება",
                            value: Self.pair(finance.totalAdditionalServices, finance.totalAdditionalServicesDollar ?? 0, sign: "+")
                        )
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))

                // 2. Paid and still due, side by side.
                HStack(alignment: .top, spacing: 10) {
                    FinanceStatCard(title: "ჩარიცხულია", lari: finance.totalPaidAmount, dollar: finance.totalPaidAmountDollar, color: .green)
                    FinanceStatCard(title: "ჩასარიცხი თანხა", lari: finance.remainingAmount, dollar: finance.remainingAmountDollar, color: .red)
                }

                // 3. Payment progress against the final cost.
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(L("გადახდილია \(paidPercent)%"))
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 8)
                        Text(finalLari.map { "\((finance.totalPaidAmount ?? 0).webMoney(fractionDigits: 2)) / \($0.webMoney(fractionDigits: 2))" }
                             ?? "\(finance.totalPaidAmountDollar.webMoney(fractionDigits: 2, currency: "$")) / \(finalDollar.webMoney(fractionDigits: 2, currency: "$"))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    ProgressView(value: Double(paidPercent), total: 100)
                        .tint(.green)
                }

                // 4. Additional services, oldest first, only when there are any.
                if hasServices {
                    VStack(alignment: .leading, spacing: 10) {
                        FinanceListHeader(
                            title: "დამატებითი მომსახურება",
                            count: finance.services.count,
                            lari: finance.totalAdditionalServices,
                            dollar: finance.totalAdditionalServicesDollar ?? 0,
                            sign: "+",
                            color: .accentColor
                        )
                        ForEach(Array(finance.services.enumerated()), id: \.element.id) { index, service in
                            if index > 0 { Divider() }
                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(service.title)
                                        .font(.subheadline.bold())
                                    if !service.comment.isEmpty {
                                        Text(service.comment)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Text(service.serviceDate?.siteFormatted ?? "-")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                FinanceAmount(lari: service.amount, dollar: service.amountDollar, sign: "+", color: .accentColor, alignment: .trailing)
                            }
                        }
                    }
                }

                // 5. Payments, oldest first.
                VStack(alignment: .leading, spacing: 10) {
                    FinanceListHeader(
                        title: "ჩარიცხვები",
                        count: finance.paidAmounts.count,
                        lari: finance.totalPaidAmount,
                        dollar: finance.totalPaidAmountDollar,
                        color: .green
                    )
                    if finance.paidAmounts.isEmpty {
                        Text("ინდივიდუალური ჩარიცხვები ჯერ არ არის დამატებული.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(finance.paidAmounts.enumerated()), id: \.element.id) { index, payment in
                            if index > 0 { Divider() }
                            HStack(alignment: .top) {
                                Text(payment.paidAt?.siteFormatted ?? "-")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 12)
                                // A payment without dollars shows lari only (not "$0.00").
                                FinanceAmount(
                                    lari: payment.paidAmount,
                                    dollar: payment.paidAmountDollar > 0 || payment.paidAmount == nil ? payment.paidAmountDollar : nil,
                                    color: .green,
                                    alignment: .trailing
                                )
                            }
                        }
                    }
                }

                // 6. Project completion progress, dates under the bar.
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("პროექტის დასრულების პროგრესი")
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 8)
                        Text(finance.progress.label)
                            .font(.subheadline.bold())
                    }
                    ProgressView(value: Double(finance.progress.percent), total: 100)
                        .tint(ExpenseDetailView.progressColor(finance.progress))
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text(L("პროექტის დაწყება: \(project.startDate?.siteFormatted ?? "-")"))
                            Spacer(minLength: 8)
                            Text(L("პროექტის დასრულება: \(project.endDate?.siteFormatted ?? "-")"))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("პროექტის დაწყება: \(project.startDate?.siteFormatted ?? "-")"))
                            Text(L("პროექტის დასრულება: \(project.endDate?.siteFormatted ?? "-")"))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
            }
        }
    }

    /// „₾ · $" on one line; dollars alone when an older backend sent no lari.
    private static func pair(_ lari: Double?, _ dollar: Double, sign: String = "") -> String {
        let dollars = sign + dollar.webMoney(fractionDigits: 2, currency: "$")
        guard let lari else { return dollars }
        return "\(sign)\(lari.webMoney(fractionDigits: 2)) · \(dollars)"
    }

    private func historySection(canManage: Bool) -> some View {
        PrivateCard(title: L("პროექტის ისტორია")) {
            if history.isEmpty {
                Text("ამ პროექტზე ისტორიის ჩანაწერები ჯერ არ არის დამატებული.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(history.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { Divider().padding(.vertical, 10) }
                        historyRow(entry, canManage: canManage)
                    }
                }
            }
        }
    }

    private func historyRow(_ entry: ProjectHistoryEntry, canManage: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.timestamp.map(ExpenseDetailView.dayTime) ?? "-")
                .font(.caption.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(.tertiarySystemFill), in: Capsule())
            if !entry.comment.isEmpty {
                Text(entry.comment)
                    .font(.subheadline)
            }
            if !entry.images.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(entry.images.enumerated()), id: \.offset) { index, image in
                            Button {
                                viewer = GalleryPosition(images: entry.images, index: index)
                            } label: {
                                RemoteImage(url: APIConfig.imageURL(image.thumbUrl))
                                    .frame(width: 80, height: 60)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("ფოტო \(index + 1), \(entry.images.count)-დან")
                        }
                    }
                }
            }
            if canManage {
                HStack(spacing: 8) {
                    Button("რედაქტირება") { historySheet = .edit(entry) }
                        .secondaryButtonStyle()
                    Button("წაშლა", role: .destructive) { pendingDelete = entry }
                        .secondaryButtonStyle()
                        .tint(.red)
                    if deletingID == entry.id {
                        ProgressView()
                    }
                }
                .controlSize(.small)
                .disabled(deletingID == entry.id)
            }
        }
        .opacity(deletingID == entry.id ? 0.5 : 1)
    }

    // MARK: Helpers

    private func dateRange(_ project: ProjectDetail) -> String? {
        switch (project.startDate, project.endDate) {
        case let (start?, end?): "\(start.siteFormatted) – \(end.siteFormatted)"
        case let (start?, nil): L("დაწყება: \(start.siteFormatted)")
        case let (nil, end?): L("დასრულება: \(end.siteFormatted)")
        case (nil, nil): nil
        }
    }

    private func nonEmpty(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "-" }
        return value
    }

    // MARK: Loading and actions

    private func load() async {
        let signedIn = auth.currentUser != nil
        do {
            let response: ProjectDetailResponse
            do {
                response = try await APIClient.shared.send(
                    Endpoint(method: .get, path: "projects/\(id)", requiresAuth: signedIn)
                )
            } catch let error as APIError where signedIn && error.code == APIError.sessionExpiredCode {
                // The session could not be refreshed: show the public page rather than an error.
                response = try await APIClient.shared.send(Endpoint(method: .get, path: "projects/\(id)"))
            }
            history = response.history
            state = .loaded(response)
        } catch is CancellationError {
        } catch let error as APIError {
            state = .failed(error)
        } catch {
            state = .failed(.network)
        }
    }

    private func delete(_ entry: ProjectHistoryEntry) async {
        deletingID = entry.id
        defer { deletingID = nil }
        do {
            let response: ProjectHistoryResponse = try await APIClient.shared.send(
                Endpoint(method: .delete, path: "admin/project-history/\(entry.id)", requiresAuth: true)
            )
            applyHistory(response.history, notice: L("ისტორიის ჩანაწერი წაიშალა."))
        } catch let error as APIError {
            actionError = error.message
        } catch {
            actionError = APIError.network.message
        }
    }

    private func applyHistory(_ updated: [ProjectHistoryEntry], notice: String) {
        withAnimation {
            history = updated
            self.notice = notice
        }
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { self.notice = nil }
        }
    }
}

/// A block only signed-in viewers get, titled like the web's accordions ("ხილულია მხოლოდ თქვენთვის").
private struct PrivateCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        GroupBox {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text("ხილულია მხოლოდ თქვენთვის")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A lari amount (large) with its dollar amount below (smaller, lighter). Without lari (older
/// backends) the dollars take the main place. Amounts never wrap mid-number.
private struct FinanceAmount: View {
    enum Size {
        case regular, large
    }

    let lari: Double?
    let dollar: Double?
    var sign = ""
    let color: Color
    var size: Size = .regular
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: 1) {
            if let main = lari.map({ sign + $0.webMoney(fractionDigits: 2) }) ?? dollar.map({ sign + $0.webMoney(fractionDigits: 2, currency: "$") }) {
                Text(main)
                    .font(size == .large ? .title.bold() : .subheadline.bold())
                    .foregroundStyle(color)
            }
            if lari != nil, let dollar {
                Text(sign + dollar.webMoney(fractionDigits: 2, currency: "$"))
                    .font(size == .large ? .subheadline : .caption)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// „ჩარიცხულია" / „ჩასარიცხი თანხა" card.
private struct FinanceStatCard: View {
    let title: LocalizedStringKey
    let lari: Double?
    let dollar: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            FinanceAmount(lari: lari, dollar: dollar, color: color)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// „საწყისი ღირებულება — ₾ · $" line under the final cost; stacks when the screen is too narrow.
private struct FinanceBreakdownRow: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 8)
                Text(value)
                    .fontWeight(.semibold)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(value)
                    .fontWeight(.semibold)
            }
        }
        .font(.footnote)
        .lineLimit(1)
    }
}

/// List heading with a count badge and the total (₾, $ below).
private struct FinanceListHeader: View {
    let title: LocalizedStringKey
    let count: Int
    let lari: Double?
    let dollar: Double
    var sign = ""
    let color: Color

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                .font(.subheadline.bold())
            Text("\(count)")
                .font(.caption.bold())
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color(.tertiarySystemFill), in: Capsule())
            Spacer(minLength: 8)
            FinanceAmount(lari: lari, dollar: dollar, sign: sign, color: color, alignment: .trailing)
        }
    }
}

/// Images to open full screen, starting at the tapped one.
private struct GalleryPosition: Identifiable {
    let id = UUID()
    let images: [ProjectDetail.Image]
    let index: Int
}

/// Full-screen, swipeable photos with pinch and double-tap zoom.
private struct ImageViewer: View {
    let images: [ProjectDetail.Image]
    @State var startIndex: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $startIndex) {
                ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                    ZoomableImage(url: APIConfig.imageURL(image.url))
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: images.count > 1 ? .always : .never))
            .ignoresSafeArea()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .padding(12)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .padding()
            .accessibilityLabel("დახურვა")
        }
        .preferredColorScheme(.dark)
    }
}

private struct ZoomableImage: View {
    let url: URL?
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(magnify)
                    .simultaneousGesture(scale > 1 ? pan : nil)
                    .onTapGesture(count: 2) {
                        withAnimation(.spring) {
                            if scale > 1 {
                                reset()
                            } else {
                                scale = 2.5
                                lastScale = 2.5
                            }
                        }
                    }
            case .failure:
                Image(systemName: "photo")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            default:
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(max(lastScale * value.magnification, 1), 5)
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1 {
                    withAnimation(.spring) { reset() }
                }
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                offset = CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private func reset() {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
    }
}

#Preview {
    NavigationStack {
        ProjectDetailView(id: "000000000000000000000000")
    }
    .environmentObject(AuthViewModel())
}
