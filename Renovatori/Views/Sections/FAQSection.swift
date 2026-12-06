import SwiftUI

/// "ხშირად დასმული კითხვები" on the main page, loaded from `GET /faq`.
struct FAQSection: View {
    @StateObject private var model = FAQViewModel()

    var body: some View {
        VStack(spacing: 16) {
            SectionHeader(
                title: FAQAccordion.title,
                subtitle: FAQAccordion.subtitle
            )
            switch model.state {
            case .loading:
                ProgressView()
            case .failed(let error):
                ErrorStateView(error: error) { await model.load() }
            case .loaded(let items):
                FAQAccordion(items: items)
            }

            NavigationLink(value: AppRoute.faq) {
                Label("ყველა კითხვის ნახვა", systemImage: "questionmark.circle")
                    .frame(maxWidth: .infinity)
            }
            .secondaryButtonStyle()
        }
        .padding(.horizontal)
        .task { await model.loadIfNeeded() }
    }
}

/// `faq.component.pug`: disclosure groups where only one answer is open at a time.
struct FAQAccordion: View {
    static let title: LocalizedStringKey = "ხშირად დასმული კითხვები"
    static let subtitle: LocalizedStringKey = "კითხვები, რომლებსაც ყველაზე ხშირად გვისვამენ ჩვენი მომხმარებლები"

    let items: [FAQItem]
    /// The first question starts expanded, as on the site.
    @State private var expandedID: FAQItem.ID?

    init(items: [FAQItem]) {
        self.items = items
        _expandedID = State(initialValue: items.first?.id)
    }

    var body: some View {
        if items.isEmpty {
            ContentUnavailableView("FAQ ინფორმაცია ცარიელია.", systemImage: "questionmark.circle")
        } else {
            GroupBox {
                VStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider()
                        }
                        DisclosureGroup(isExpanded: binding(for: item)) {
                            Text(item.answer)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                // Links stand out in the accent color (the group's tint is for the chevron).
                                .tint(.accentColor)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 8)
                        } label: {
                            Text(item.question)
                                .font(.subheadline.bold())
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                        }
                        .tint(.primary)
                    }
                }
            }
        }
    }

    private func binding(for item: FAQItem) -> Binding<Bool> {
        Binding {
            expandedID == item.id
        } set: { isExpanded in
            withAnimation {
                expandedID = isExpanded ? item.id : nil
            }
        }
    }
}
