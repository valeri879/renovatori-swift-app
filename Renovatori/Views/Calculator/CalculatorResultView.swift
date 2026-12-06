import SwiftUI

/// Result of `POST /calculator` (`views/pages/calculator-result-page`):
/// the client total, price per m², what the money pays for, and the entered parameters.
struct CalculatorResultView: View {
    @Environment(\.appNavigation) private var navigation
    let submission: CalculatorSubmission
    @Environment(\.siteContacts) private var contacts

    private var result: CalculationResult { submission.result }
    private var request: CalculationRequest { submission.request }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                totalCard
                shareButton
                breakdownCard
                parametersCard
                callToAction
            }
            .padding()
        }
        .navigationTitle("შედეგი")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: shareURL, subject: Text("რემონტის ხარჯთაღრიცხვა"), message: Text(shareMessage)) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("შედეგის გაზიარება")
            }
        }
    }

    private var totalCard: some View {
        VStack(spacing: 8) {
            Text("თქვენი რემონტის სავარაუდო ღირებულება")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .opacity(0.8)
            Text(result.clientTotal.lariFormatted)
                .font(.system(.largeTitle, design: .rounded).bold())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("1 მ²-ის ფასი: \(result.clientPricePerArea.lariFormatted)")
                .font(.subheadline)
                .opacity(0.85)
            Label("მიახლოებითი შეფასებაა — ზუსტ ფასს ადგილზე უფასო დათვალიერების შემდეგ დაგიდასტურებთ.", systemImage: "info.circle")
                .font(.footnote)
                .opacity(0.8)
                .padding(.top, 4)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(.vertical, 24)
        .padding(.horizontal)
        .frame(maxWidth: .infinity)
        .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private var breakdownCard: some View {
        GroupBox {
            if result.breakdown.isEmpty {
                Text("დეტალური ჩაშლა მიუწვდომელია.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 14) {
                    ForEach(result.breakdown) { item in
                        BreakdownRow(item: item)
                    }
                    Divider()
                    HStack {
                        Text("ჯამი")
                            .font(.subheadline.bold())
                        Spacer()
                        Text(result.clientTotal.lariFormatted)
                            .font(.subheadline.bold().monospacedDigit())
                    }
                }
                .padding(.top, 8)
            }
        } label: {
            Label("რაში იხდით თანხას", systemImage: "list.bullet.rectangle")
        }
    }

    private var parametersCard: some View {
        GroupBox {
            VStack(spacing: 10) {
                ParameterRow(title: L("ბინის ფართობი"), value: area(result.info.totalArea ?? request.totalArea))
                ParameterRow(title: L("ოთახები"), value: "\(request.rooms.count)")
                ParameterRow(title: L("აბაზანა"), value: "\(request.bathrooms.count)")
                if let walls = result.info.wallsTotalArea {
                    ParameterRow(title: L("კედლები"), value: area(walls))
                }
                ParameterRow(title: L("ჭერის სიმაღლე"), value: L("\(request.height.compactFormatted) სმ"))
                ParameterRow(title: "ჭერის ტიპი", value: ceilingSummary)
                ParameterRow(title: "იატაკის ტიპი", value: floorSummary)
                ParameterRow(title: L("MDF-ის კარი"), value: "\(request.doors)")
                ParameterRow(title: L("ბოილერი (გათბობის ქვები)"), value: "\(request.boilers)")
                ParameterRow(title: L("სველი წერტილები"), value: "\(request.wetAreas)")
                ParameterRow(
                    title: L("ელექტრო წერტილები"),
                    value: (result.info.electricalPoints ?? electricalPointsTotal).compactFormatted
                )
                ParameterRow(title: L("სართული"), value: request.floor.map(String.init) ?? "-")
                ParameterRow(
                    title: "ლიფტი",
                    value: request.elevator.flatMap(CalculatorForm.Elevator.init(rawValue:))?.title ?? "-"
                )
            }
            .padding(.top, 8)
        } label: {
            Label("თქვენი პარამეტრები", systemImage: "slider.horizontal.3")
        }
    }

    private var callToAction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("მზად ხართ რემონტის დასაწყებად?")
                .font(.headline)
            Text("დაჯავშნეთ უფასო კონსულტაცია და მიიღეთ ზუსტი შეფასება ჩვენი სპეციალისტისგან.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            // Side by side while both labels fit on one line; stacked on narrow phones.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { actionButtons }
                VStack(spacing: 10) { actionButtons }
            }
            .controlSize(.regular)
            .font(.subheadline)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var actionButtons: some View {
        Button { navigation.open(.consultation) } label: {
            Label("კონსულტაციის დაჯავშნა", systemImage: "calendar.badge.plus")
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity)
        }
        .primaryButtonStyle()

        if let phone = contacts.mainPhone {
            ContactButton(action: .call(phone)) {
                Label("დაგვიკავშირდით", systemImage: "phone")
                    .lineLimit(1)
                    .fixedSize()
                    .frame(maxWidth: .infinity)
            }
            .secondaryButtonStyle()
        }
    }

    private var shareButton: some View {
        ShareLink(item: shareURL, subject: Text("რემონტის ხარჯთაღრიცხვა"), message: Text(shareMessage)) {
            Label("შედეგის გაზიარება", systemImage: "square.and.arrow.up")
                .frame(maxWidth: .infinity)
        }
        .secondaryButtonStyle()
        .controlSize(.large)
    }

    /// The same result on the website (`/calculator/result/:id`), so it opens for anyone.
    private var shareURL: URL {
        SiteInfo.page("/calculator/result/\(result.resultId)")
    }

    private var shareMessage: String {
        L("რემონტის სავარაუდო ღირებულება: \(result.clientTotal.lariFormatted) ")
            + L("(\(area(result.info.totalArea ?? request.totalArea)), 1 მ² — \(result.clientPricePerArea.lariFormatted))")
    }

    private func area(_ value: Double) -> String {
        "\(value.compactFormatted) მ²"
    }

    private var ceilingSummary: String {
        let ceilings = request.rooms.map(\.ceilingType)
        let french = ceilings.filter { $0 == CalculatorForm.CeilingType.french.rawValue }.count
        return L("\(french) გასაჭიმი, \(ceilings.count - french) თაბაშირ მუყაო")
    }

    private var floorSummary: String {
        let laminate = request.rooms.filter { $0.floorType == CalculatorForm.FloorType.laminate.rawValue }.count
        return L("\(laminate) ლამინატი, \(request.rooms.count - laminate) მეტლახი/გრანიტი")
    }

    private var electricalPointsTotal: Double {
        request.rooms.map(\.electricalPoints).reduce(0, +) + request.bathrooms.map(\.electricalPoints).reduce(0, +)
    }
}

private struct BreakdownRow: View {
    let item: CalculationResult.BreakdownItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label(item.label, systemImage: item.symbolName)
                    .font(.subheadline)
                Spacer(minLength: 8)
                Text(item.amount.lariFormatted)
                    .font(.subheadline.monospacedDigit())
            }
            HStack(spacing: 8) {
                ProgressView(value: min(max(item.percent, 0), 100), total: 100)
                Text("\(item.percent.formatted(.number.precision(.fractionLength(0...1))))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ParameterRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 8)
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}
