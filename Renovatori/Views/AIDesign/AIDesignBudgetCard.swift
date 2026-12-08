import SwiftUI

/// "რემონტის ბიუჯეტი" under a result, like the website: the area × the chosen package's starting price per
/// m² (from `GET /prices`, so it follows the prices page). The area starts at the example size of the room.
struct AIDesignBudgetCard: View {
    let room: String?

    @Environment(\.appNavigation) private var navigation
    @Environment(\.locale) private var locale
    @StateObject private var prices = PriceListViewModel()
    @State private var area: Double?
    @State private var package = AIDesignBudget.defaultPackage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("რემონტის ბიუჯეტი")
                .font(.title3.bold())
            Text("ფასი ითვლება მითითებული ფართობისა და Renovatori-ის პაკეტის საწყისი ტარიფის მიხედვით.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if let cards = prices.priceList?.cards, !cards.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    requiredLabel("ფართობი (მ²)")
                    TextField("22", value: $area, format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    requiredLabel("რემონტის პაკეტი")
                    Picker("რემონტის პაკეტი", selection: $package) {
                        ForEach(cards) { card in
                            Text(card.title).tag(card.name)
                        }
                    }
                    .pickerStyle(.menu)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("საორიენტაციო საწყისი ღირებულება")
                        .font(.footnote.weight(.semibold))
                    if let priceFrom = cards.first(where: { $0.name == package })?.priceFrom,
                       let area, let total = AIDesignBudget.total(area: area, priceFrom: priceFrom) {
                        Text("\(format(Double(total))) ₾-დან")
                            .font(.title.bold())
                            .contentTransition(.numericText())
                        Text("\(format(area)) მ² × \(format(Double(priceFrom))) ₾/მ²")
                            .font(.footnote)
                    } else {
                        Text("მიუთითეთ 1–1 000 მ²")
                            .font(.title3.bold())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                Text("საბოლოო ღირებულება დამოკიდებულია ბინის მდგომარეობაზე, მასალებსა და სამუშაოების მოცულობაზე.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                HStack {
                    Button("დეტალური კალკულატორი") { navigation.open(.calculator) }
                        .secondaryButtonStyle()
                    Button("პაკეტების შედარება") { navigation.open(.prices) }
                        .buttonStyle(.borderless)
                }
                .font(.subheadline)
            } else if prices.error != nil {
                Button("თავიდან ცდა") { Task { await prices.load() } }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .task { if prices.priceList == nil { await prices.load() } }
        .onChange(of: room, initial: true) { _, newRoom in
            area = AIDesignBudget.defaultArea(room: newRoom)
        }
    }

    private func requiredLabel(_ title: LocalizedStringKey) -> some View {
        HStack(spacing: 2) {
            Text(title)
            Text(" *").foregroundStyle(.red)
        }
        .font(.subheadline.weight(.semibold))
    }

    private func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }
}
