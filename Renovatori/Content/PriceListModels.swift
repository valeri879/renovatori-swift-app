import Foundation

/// `GET /api/v1/prices`: the website's /prices page in the app's language — the offer cards and the
/// full ✓/✕ package comparison. One source with the website (`helpers/price-list.helper.js`), so a
/// new price or package shows up in the app without an update.
struct PriceList: Decodable, Equatable {
    struct Note: Decodable, Equatable {
        let title, text: String
    }

    struct Group: Decodable, Equatable {
        let title, details: String
    }

    /// One offer (cosmetic renovation, green / white / black carcass), cheapest first.
    struct Card: Decodable, Equatable, Identifiable {
        let name, title: String
        let priceFrom: Int
        let priceText: String
        /// "-დან / მ²", " and up / m²".
        let unit: String
        let includedCount, totalCount: Int
        /// "28-დან 5 სამუშაო".
        let coverage: String
        let lead: String
        let groups: [Group]
        let blogId: String
        let blogLinkTitle: String

        var id: String { name }

        /// "550 ₾-დან / მ²": Georgian sticks the unit to the price, other languages need a space.
        var priceWithUnit: String {
            let trimmed = unit.trimmingCharacters(in: .whitespaces)
            return trimmed.hasPrefix("-") ? priceText + trimmed : "\(priceText) \(trimmed)"
        }
    }

    struct Package: Decodable, Equatable, Identifiable {
        let name, title, priceText, blogId: String
        var id: String { name }
    }

    struct Row: Decodable, Equatable, Identifiable {
        let name, title: String
        /// One mark per package, in the order of `Comparison.packages`.
        let included: [Bool]
        var id: String { name }
    }

    struct Section: Decodable, Equatable, Identifiable {
        let name, title: String
        let rows: [Row]
        var id: String { name }
    }

    struct Comparison: Decodable, Equatable {
        let title, subtitle, workColumn: String
        let includedText, notIncludedText: String?
        let packages: [Package]
        let sections: [Section]
    }

    struct CallToAction: Decodable, Equatable {
        let title, text: String
        let calculator, consultation: String?
    }

    let title, intro: String
    let note: Note
    let cards: [Card]
    let comparison: Comparison
    let seeAllText: String?
    let cta: CallToAction
}

/// Loads the price list for the main page's comparison and the prices screen.
@MainActor
final class PriceListViewModel: ObservableObject {
    @Published private(set) var priceList: PriceList?
    @Published private(set) var error: APIError?

    func load() async {
        do {
            priceList = try await APIClient.shared.send(Endpoint(method: .get, path: "prices"))
            error = nil
        } catch let apiError as APIError {
            // Keep what is shown when a refresh fails.
            if priceList == nil { error = apiError }
        } catch {
            if priceList == nil { self.error = .network }
        }
    }
}
