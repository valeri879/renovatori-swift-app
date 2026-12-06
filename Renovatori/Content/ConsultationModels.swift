import Foundation

/// A consultation package from `views/pages/consultation-page`. `name` must match the backend's
/// `consultationTypes` exactly, because it is sent as `consultationType`.
struct ConsultationPackage: Identifiable, Hashable {
    let name: String
    /// `name` in the app's language, for display.
    let title: String
    let price: Double
    let features: [String]
    /// The site draws this package with a primary border and a filled button.
    var isHighlighted = false
    var id: String { name }

    /// `150 ₾`, like the site's `formatMoney(150)`.
    var priceFormatted: String {
        "\(Int(price)) ₾"
    }
}

/// Body of `POST /consultations`.
struct ConsultationRequest: Encodable {
    let consultationType: String
    let address: String
    /// `YYYY-MM-DD`, like the web form's date input.
    let visitDate: String
    let comment: String
}

/// A consultation request as the API returns it.
struct Consultation: Decodable, Identifiable, Hashable {
    let id: String
    let consultationType: String
    /// The package name in the request language (newer servers).
    let consultationTypeLabel: String?
    let address: String
    let comment: String
    let visitDate: Date?
    let status: String
    let createdAt: Date?
}

struct ConsultationResponse: Decodable {
    let consultation: Consultation
}

/// Static content of `consultation-page.pug`.
enum ConsultationPageData {
    static var eyebrow: String { L("რემონტის კონსულტაცია") }
    static var title: String { L("ზუსტი ხარჯთაღრიცხვა და პროფესიონალური რჩევები") }
    static var intro: String { L("ჩვენი სპეციალისტი ეწვევა თქვენს ობიექტს, მოისმენს თქვენს საჭიროებებს და დაგეხმარებათ სწორი გადაწყვეტილების მიღებაში — სანამ დაიწყებთ რემონტს.") }

    static var benefitsTitle: String { L("რატომ ღირს წინასწარი კონსულტაცია?") }
    /// Emoji are kept from the site; `title` includes them.
    static var benefits: [InfoItem] { [
        InfoItem(title: L("💰 ბიუჯეტის განსაზღვრა"), text: L("თავიდან აიცილეთ ზედმეტი ხარჯები.")),
        InfoItem(title: L("🧠 პროფესიონალის რჩევები"), text: L("მიიღეთ გადაწყვეტილება გამოცდილების საფუძველზე.")),
        InfoItem(title: L("🏠 შეფასება ადგილზე"), text: L("რეალურ პირობებში ვაანალიზებთ ყველაფერს.")),
        InfoItem(title: L("📋 დეტალური ხარჯთაღრიცხვა"), text: L("მიიღეთ გამჭვირვალე, გასაგები და სანდო დოკუმენტი სამუშაოების ჩამონათვალითა და ფასებით.")),
        InfoItem(title: L("⏱ დროის დაზოგვა"), text: L("თავიდან იცილებთ შეცდომებს, რომლებიც გრაფიკს დაგიგრძელებთ.")),
        InfoItem(title: L("🤝 ნდობა და გამჭვირვალობა"), text: L("თქვენ ზუსტად იცით, რაში იხარჯება თანხა და რა შედეგს უნდა ელოდოთ.")),
    ] }

    static var stepsTitle: String { L("როგორ მუშაობს სერვისი?") }
    static var steps: [InfoItem] { [
        InfoItem(title: L("დაჯავშნა"), text: L("აირჩით სასურველი დრო ონლაინ ან სატელეფონო კონტაქტით.")),
        InfoItem(title: L("ვიზიტი ადგილზე"), text: L("სპეციალისტი ახორციელებს საჭირო წარმოჩენას და ზომებს.")),
        InfoItem(title: L("მოსმენა და ანალიზი"), text: L("თქვენი მოთხოვნების და პრიორიტეტების გამოკვლევა.")),
        InfoItem(title: L("დეტალური ხარჯთაღრიცხვა"), text: L("PDF/Excel- ფორმატში; სამუშაოების ეტაპობრივი გეგმა.")),
    ] }

    static var pricingTitle: String { L("ფასი და პირობები") }
    static var packages: [ConsultationPackage] { [
        ConsultationPackage(
            name: "სტარტ პაკეტი",
            title: L("სტარტ პაკეტი"),
            price: 50,
            features: [L("📋 ობიექტზე ვიზიტი"), L("📐 სარემონტო სივრცის აზომვა"), L("🧰 ძირითადი ხარჯთაღრიცხვა"), L("💬 მოკლე რეკომენდაციები")]
        ),
        ConsultationPackage(
            name: "სტანდარტ პაკეტი",
            title: L("სტანდარტ პაკეტი"),
            price: 150,
            features: [L("📋 ობიექტის ვიზიტი და კონსულტაცია"), L("📐 სარემონტო სივრცის აზომვა"), L("📊 დეტალური ხარჯთაღრიცხვა (PDF)"), L("📸 ფოტო დოკუმენტაცია"), L("🕒 შედეგები 48 საათში")],
            isHighlighted: true
        ),
        ConsultationPackage(
            name: "პრემიუმ პაკეტი",
            title: L("პრემიუმ პაკეტი"),
            price: 300,
            features: [L("🏠 სრული ობიექტის ანალიზი"), L("📐 სარემონტო სივრცის აზომვა"), L("📊 ზუსტი ხარჯთაღრიცხვა და მასალების სია"), L("📅 სამუშაო გეგმა + შემდგომი კონსულტაცია")]
        ),
    ] }

    static var refundNote: String { L("თუ სარემონტო მომსახურებას რენოვატორის გუნდს მიანდობთ, კონსულტაციის ფასი ავტომატურად ჩაითვლება მომსახურებაში და დამატებით არაფერს გადაიხდით.") }
}
