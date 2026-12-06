import SwiftUI

/// The package comparison on the main page (`components/price-list.component.pug`), loaded from
/// `GET /prices` like the prices screen.
struct PricesSection: View {
    @StateObject private var model = PriceListViewModel()

    var body: some View {
        Group {
            if let priceList = model.priceList {
                VStack(spacing: 16) {
                    SectionHeader(serverTitle: priceList.comparison.title, subtitle: priceList.comparison.subtitle)
                    PriceComparison(comparison: priceList.comparison)
                }
            } else if model.error == nil {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
            // A failed load leaves the section out; the rest of the page still works.
        }
        .padding(.horizontal)
        .task {
            if model.priceList == nil { await model.load() }
        }
    }
}

/// `price-list.component.pug`: package comparison with a collapsible group per work category.
struct PriceComparison: View {
    let comparison: PriceList.Comparison
    /// The main page opens only the first category; the prices screen opens all of them.
    var expandsAllCategories = false

    private let columnWidth: CGFloat = 56

    var body: some View {
        GroupBox {
            VStack(spacing: 12) {
                packageHeader
                Divider()
                ForEach(Array(comparison.sections.enumerated()), id: \.element.id) { index, section in
                    CategoryGroup(
                        section: section,
                        columnWidth: columnWidth,
                        includedText: comparison.includedText ?? L("შედის"),
                        notIncludedText: comparison.notIncludedText ?? L("არ შედის"),
                        startsExpanded: expandsAllCategories || index == 0
                    )
                    if index < comparison.sections.count - 1 {
                        Divider()
                    }
                }
            }
        }
    }

    private var packageHeader: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Text(comparison.workColumn)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            ForEach(comparison.packages) { package in
                NavigationLink(value: AppRoute.blogPost(package.blogId)) {
                    VStack(spacing: 2) {
                        Text(package.title)
                            .font(.caption2.bold())
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .minimumScaleFactor(0.8)
                        Text(package.priceText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(width: columnWidth)
            }
        }
    }
}

private struct CategoryGroup: View {
    let section: PriceList.Section
    let columnWidth: CGFloat
    let includedText: String
    let notIncludedText: String
    @State private var isExpanded: Bool

    init(section: PriceList.Section, columnWidth: CGFloat, includedText: String, notIncludedText: String, startsExpanded: Bool) {
        self.section = section
        self.columnWidth = columnWidth
        self.includedText = includedText
        self.notIncludedText = notIncludedText
        _isExpanded = State(initialValue: startsExpanded)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(spacing: 10) {
                ForEach(section.rows) { row in
                    HStack(spacing: 0) {
                        Text(row.title)
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ForEach(Array(row.included.enumerated()), id: \.offset) { _, isIncluded in
                            Image(systemName: isIncluded ? "checkmark.circle.fill" : "xmark.circle")
                                .foregroundStyle(isIncluded ? .green : .red)
                                .frame(width: columnWidth)
                                .accessibilityLabel(isIncluded ? includedText : notIncludedText)
                        }
                    }
                }
            }
            .padding(.top, 10)
        } label: {
            Text(section.title)
                .font(.subheadline.bold())
        }
        .tint(.primary)
    }
}
