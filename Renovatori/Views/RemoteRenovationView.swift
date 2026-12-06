import SwiftUI

/// "დისტანციური რემონტი" (`views/pages/remote-renovation-page`): the page for clients living abroad.
/// Texts are the website's (`remote.*`, admin: /admin/translations) in the app's language; the project,
/// history and finances shown are the website's static sample, marked as such. Every call to action
/// opens a WhatsApp chat with the main WhatsApp number (or the main phone), with a first message in
/// the app's language; without a number they open the contact screen.
struct RemoteRenovationView: View {
    @Environment(\.siteContacts) private var contacts
    @Environment(\.appNavigation) private var navigation
    @Environment(\.openURL) private var openURL
    @StateObject private var t = ServerTexts(prefixes: ["remote."])
    @StateObject private var latest = PagedList<ProjectSummary>(path: "projects", pageSize: 3)

    var body: some View {
        Group {
            if t.isLoaded {
                content
            } else if let error = t.error {
                ErrorStateView(error: error) { await t.load() }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("რემონტი საზღვარგარეთიდან")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: SiteInfo.localizedPage("/remote-renovation")) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("გაზიარება")
            }
        }
        .task {
            if !t.isLoaded { await t.load() }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                hero
                tracking
                services
                payment
                steps
                trust
                faq
                callToAction
            }
            .padding()
        }
        // On phones the website pins a WhatsApp bar to the bottom instead of the usual buttons.
        .safeAreaInset(edge: .bottom) {
            whatsappButton
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(.bar)
        }
        .refreshable { await t.load() }
    }

    // MARK: WhatsApp

    private func openChat() {
        if let url = contacts.whatsappChat(message: t("remote.whatsapp.message")) {
            openURL(url)
        } else {
            navigation.open(.contact)
        }
    }

    private var whatsappButton: some View {
        Button(action: openChat) {
            Label {
                Text(t("remote.whatsapp.button"))
            } icon: {
                AssetIcon(name: "whatsapp-black", size: 18)
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
        }
        .primaryButtonStyle()
        .tint(.green)
        .controlSize(.large)
    }

    // MARK: Sections

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            Badge(text: t("remote.hero.eyebrow"), color: .green, filled: true)
            Text(t("remote.hero.title"))
                .font(.largeTitle.bold())
            Text(t("remote.hero.lead"))
                .font(.title3)
                .foregroundStyle(.secondary)

            // A phone showing a sample project update.
            VStack(alignment: .leading, spacing: 12) {
                Label(t("remote.phone.notification"), systemImage: "clock.arrow.circlepath")
                    .font(.footnote.weight(.semibold))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
                RemoteImage(url: asset("order-2-m.webp"))
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel(t("remote.tracking.item.2.image.alt"))
                Text(t("remote.phone.comment"))
                    .font(.subheadline)
                Badge(text: t("remote.sample.label"), color: .secondary, filled: true)
            }
            .padding(12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(Color(.separator), lineWidth: 4))
            .padding(.horizontal, 24)
        }
    }

    private struct HistorySample: Identifiable {
        let number: Int
        let image: String
        let color: Color
        let photos: Int
        var id: Int { number }
    }

    private let historySamples = [
        HistorySample(number: 3, image: "order-3-m.webp", color: .green, photos: 8),
        HistorySample(number: 2, image: "order-2-m.webp", color: .blue, photos: 12),
        HistorySample(number: 1, image: "order-1-m.webp", color: .orange, photos: 6),
    ]

    private var tracking: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: t("remote.tracking.title"), subtitle: t("remote.tracking.subtitle"))

            // The client's project in their account: header, numbers and the history timeline.
            GroupBox {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("remote.tracking.project.title"))
                            .font(.headline)
                        Text(t("remote.tracking.project.meta"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        HStack {
                            Badge(text: t("remote.tracking.project.status"), color: .green)
                            Badge(text: t("remote.sample.label"), color: .secondary, filled: true)
                        }
                    }

                    HStack(spacing: 8) {
                        stat(45, key: "days", symbol: "calendar")
                        stat(38, key: "photos", symbol: "camera")
                        stat(24, key: "updates", symbol: "clock.arrow.circlepath")
                    }

                    Divider()

                    ForEach(Array(historySamples.enumerated()), id: \.element.id) { index, sample in
                        historyEntry(sample, isLast: index == historySamples.count - 1)
                    }
                }
            }

            finance

            Label(t("remote.tracking.channels"), systemImage: "iphone")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func stat(_ value: Int, key: String, symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
            Text("\(value)")
                .font(.title2.bold())
            Text(t("remote.tracking.stats.\(key)"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10))
    }

    /// One timeline entry: a coloured dot on the line, the date and tag, the comment and a photo.
    private func historyEntry(_ sample: HistorySample, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle()
                    .fill(sample.color)
                    .frame(width: 14, height: 14)
                if !isLast {
                    Rectangle()
                        .fill(Color(.separator))
                        .frame(width: 2)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(t("remote.tracking.item.\(sample.number).date"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Badge(text: t("remote.tracking.item.\(sample.number).tag"), color: sample.color)
                }
                Text(t("remote.tracking.item.\(sample.number).comment"))
                    .font(.subheadline)
                RemoteImage(url: asset(sample.image))
                    .aspectRatio(21 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(alignment: .bottomTrailing) {
                        Text(t("remote.tracking.item.photos", ["count": sample.photos]))
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.7), in: Capsule())
                            .padding(8)
                    }
                    .accessibilityLabel(t("remote.tracking.item.\(sample.number).image.alt"))
                Text("✓ " + t("remote.tracking.notified"))
                    .font(.caption)
                    .foregroundStyle(.green)
            }
            .padding(.bottom, isLast ? 0 : 20)
        }
    }

    private struct Payment: Identifiable {
        let stage: Int
        let amount: String
        let isPaid: Bool
        var id: Int { stage }
    }

    private var finance: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(t("remote.finance.title"), systemImage: "wallet.bifold")
                        .font(.headline)
                    Spacer()
                    Badge(text: t("remote.sample.label"), color: .secondary, filled: true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("remote.finance.total"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(verbatim: "$12,000")
                        .font(.largeTitle.bold())
                }
                HStack(spacing: 8) {
                    amountTile(title: t("remote.finance.paid"), amount: "$9,600", color: .green)
                    amountTile(title: t("remote.finance.remaining"), amount: "$2,400", color: .red)
                }
                // 80% paid: 4 of 5 segments.
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { index in
                        Capsule()
                            .fill(index < 4 ? Color.green : Color(.tertiarySystemFill))
                            .frame(height: 8)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(t("remote.finance.progress", ["percent": 80]))
                Text(t("remote.finance.progress", ["percent": 80]))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                Text(t("remote.finance.schedule"))
                    .font(.subheadline.bold())
                    .padding(.top, 8)
                ForEach([
                    Payment(stage: 1, amount: "$4,800", isPaid: true),
                    Payment(stage: 2, amount: "$4,800", isPaid: true),
                    Payment(stage: 3, amount: "$2,400", isPaid: false),
                ]) { payment in
                    HStack {
                        Text(t("remote.payment.stage.\(payment.stage).title"))
                            .font(.subheadline)
                        Spacer()
                        Text(verbatim: payment.amount)
                            .font(.subheadline.weight(.semibold))
                        Badge(
                            text: payment.isPaid ? t("remote.finance.status.paid") : t("remote.finance.status.handover"),
                            color: payment.isPaid ? .green : .orange
                        )
                    }
                    Divider()
                }
            }
        }
    }

    private func amountTile(title: String, amount: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
            Text(verbatim: amount)
                .font(.title3.bold())
        }
        .foregroundStyle(color)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    private var services: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: t("remote.services.title"), subtitle: t("remote.services.subtitle"))
            ForEach([
                ("costs", "doc.text", Color.blue),
                ("materials", "shippingbox", Color.orange),
                ("waste", "truck.box", Color.red),
                ("cleaning", "paintbrush", Color.cyan),
                ("reports", "camera", Color.green),
                ("payment", "creditcard", Color.gray),
            ], id: \.0) { name, symbol, color in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: symbol)
                        .font(.title3)
                        .foregroundStyle(color)
                        .frame(width: 48, height: 48)
                        .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("remote.services.\(name).title"))
                            .font(.headline)
                        Text(t("remote.services.\(name).text"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14)
                        .fill(color)
                        .frame(height: 4)
                }
            }
        }
    }

    private var payment: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: t("remote.payment.title"), subtitle: t("remote.payment.subtitle"))
            // 40-40-20.
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    share("40%", color: .blue, width: proxy.size.width * 0.4)
                    share("40%", color: .cyan, width: proxy.size.width * 0.4)
                    share("20%", color: .green, width: proxy.size.width * 0.2 - 4)
                }
            }
            .frame(height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)

            ForEach(1...3, id: \.self) { stage in
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("remote.payment.stage.\(stage).title"))
                        .font(.headline)
                    Text(t("remote.payment.stage.\(stage).text"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            }

            Label(t("remote.payment.note"), systemImage: "checkmark.circle.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.green)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func share(_ text: String, color: Color, width: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .frame(width: max(width, 0), height: 36)
            .background(color)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(t("remote.steps.title"))
                .font(.title2.bold())
            ForEach([(1, "camera"), (2, "doc.text"), (3, "hands.clap"), (4, "iphone"), (5, "key")], id: \.0) { number, symbol in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: symbol)
                        .font(.title3)
                        .foregroundStyle(.green)
                        .frame(width: 48, height: 48)
                        .background(Color.green.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        (Text(verbatim: "\(number). ").foregroundColor(.green) + Text(t("remote.steps.\(number).title")))
                            .font(.headline)
                        Text(t("remote.steps.\(number).text"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            whatsappButton
        }
    }

    private var trust: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: t("remote.trust.title"), subtitle: t("remote.trust.subtitle"))
            ForEach(latest.items) { project in
                NavigationLink(value: AppRoute.project(project.id)) {
                    ProjectCard(project: project)
                }
                .buttonStyle(.plain)
            }
            NavigationLink(value: AppRoute.projects) {
                Text(t("remote.trust.projects"))
                    .frame(maxWidth: .infinity)
            }
            .secondaryButtonStyle()
            .controlSize(.large)
        }
        .task { await latest.loadIfNeeded() }
    }

    private var faq: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(t("remote.faq.title"))
                .font(.title2.bold())
            ForEach(1...6, id: \.self) { number in
                DisclosureGroup {
                    Text(t("remote.faq.\(number).answer"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                } label: {
                    Text(t("remote.faq.\(number).question"))
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                }
                .tint(.primary)
                Divider()
            }
        }
    }

    private var callToAction: some View {
        VStack(spacing: 12) {
            Text(t("remote.cta.title"))
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(t("remote.cta.text"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
    }

    /// The website's sample photos (`/assets/…`).
    private func asset(_ name: String) -> URL {
        APIConfig.origin.appending(path: "assets/\(name)")
    }
}

/// Title and subtitle of a remote renovation section (server texts, so not looked up again).
private struct SectionTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title2.bold())
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

/// A small rounded label, like the website's badges.
private struct Badge: View {
    let text: String
    let color: Color
    var filled = false

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .foregroundStyle(filled ? .white : color)
            .background(filled ? AnyShapeStyle(color) : AnyShapeStyle(color.opacity(0.15)), in: Capsule())
    }
}

#Preview {
    NavigationStack {
        RemoteRenovationView()
    }
}
