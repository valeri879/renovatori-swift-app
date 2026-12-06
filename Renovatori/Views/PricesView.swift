import SwiftUI

/// "ფასები" screen (`views/pages/prices-page/prices-page.pug`): an offer card per package with its
/// price, how much of the table it covers and its five groups, the note, the full comparison and the
/// calculator / consultation buttons. Everything comes from `GET /prices` in the app's language.
struct PricesView: View {
    @Environment(\.appNavigation) private var navigation
    @StateObject private var model = PriceListViewModel()

    var body: some View {
        Group {
            if let priceList = model.priceList {
                content(priceList)
            } else if let error = model.error {
                ErrorStateView(error: error) { await model.load() }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("ფასები")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: SiteInfo.localizedPage("/prices")) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("გაზიარება")
            }
        }
        .task {
            if model.priceList == nil { await model.load() }
        }
    }

    private func content(_ priceList: PriceList) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(priceList.title)
                            .font(.largeTitle.bold())
                        Text(priceList.intro)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    ForEach(priceList.cards) { card in
                        PriceCard(card: card, seeAllText: priceList.seeAllText) {
                            withAnimation { proxy.scrollTo("comparison", anchor: .top) }
                        }
                    }

                    (Text(priceList.note.title).bold() + Text(". " + priceList.note.text))
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(priceList.comparison.title)
                            .font(.title3.bold())
                        Text(priceList.comparison.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        PriceComparison(comparison: priceList.comparison, expandsAllCategories: true)
                    }
                    .id("comparison")

                    callToAction(priceList.cta)
                }
                .padding()
            }
            .refreshable { await model.load() }
        }
    }

    private func callToAction(_ cta: PriceList.CallToAction) -> some View {
        VStack(spacing: 12) {
            Text(cta.title)
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text(cta.text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button { navigation.open(.calculator) } label: {
                Label(cta.calculator ?? L("გამოიყენეთ კალკულატორი"), systemImage: "plus.forwardslash.minus")
                    .frame(maxWidth: .infinity)
            }
            .primaryButtonStyle()
            .controlSize(.large)
            Button { navigation.open(.consultation) } label: {
                Label(cta.consultation ?? L("კონსულტაცია"), systemImage: "bubble.left.and.bubble.right")
                    .frame(maxWidth: .infinity)
            }
            .secondaryButtonStyle()
            .controlSize(.large)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// One offer: name, price per m², how many of the table's works it covers, and its groups.
private struct PriceCard: View {
    let card: PriceList.Card
    let seeAllText: String?
    let showComparison: () -> Void

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Text(card.priceWithUnit)
                    .font(.title2.bold())
                    .foregroundStyle(Color.accentColor)

                VStack(alignment: .leading, spacing: 4) {
                    Text(card.coverage)
                        .font(.footnote.weight(.semibold))
                    ProgressView(value: Double(card.includedCount), total: Double(max(card.totalCount, 1)))
                        .accessibilityHidden(true)
                }

                Text(card.lead)
                    .font(.footnote.weight(.semibold))

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(card.groups, id: \.title) { group in
                        Label {
                            (Text(group.title).bold() + Text(" — " + group.details))
                                .font(.footnote)
                        } icon: {
                            Image(systemName: "checkmark")
                                .font(.footnote.bold())
                                .foregroundStyle(.green)
                        }
                    }
                }

                HStack {
                    if let seeAllText {
                        Button(seeAllText, action: showComparison)
                    }
                    Spacer()
                    NavigationLink(card.blogLinkTitle, value: AppRoute.blogPost(card.blogId))
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.borderless)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(card.title)
                .font(.headline)
        }
    }
}

#Preview {
    NavigationStack {
        PricesView()
    }
}
