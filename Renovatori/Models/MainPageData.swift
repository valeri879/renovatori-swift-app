import SwiftUI

/// The website the app mirrors. Phones, emails and social links come from `SiteContacts`.
enum SiteInfo {
    static let baseURL = URL(string: "https://renovatori.ge")!

    static func page(_ path: String) -> URL {
        baseURL.appending(path: path)
    }

    /// The page in the app's language, like the website's `localePath`: Georgian at the root,
    /// English and Russian under `/en` and `/ru` (for sharing and the in-app browser).
    static func localizedPage(_ path: String) -> URL {
        let language = AppLanguage.current
        return language == .ka ? page(path) : page("/\(language.rawValue)\(path)")
    }
}

/// Screens that exist inside the app; other menu items open renovatori.ge.
enum AppRoute: Hashable {
    case about
    case prices
    case faq
    case profile
    case projects
    case project(String)
    case blog
    case blogPost(String)
    case calculator
    /// The calculator's result. A route like the others, so its buttons can push further screens.
    case calculatorResult(CalculatorSubmission)
    case consultation
    /// Booking form, preselected with a package name from `ConsultationPageData.packages`.
    case consultationOrder(String)
    case contact
    /// "დისტანციური რემონტი": the page for clients living abroad.
    case remoteRenovation
    /// "ზარის მოთხოვნა": phone links open it outside working hours.
    case callRequest
    case emailVerification
    case passwordChange
    /// "ორდონიანი ავტორიზაცია" settings.
    case twoFactorSettings
    /// "ანგარიშის წაშლა". Not in `requiresAccount`: it stays open after the deletion signs the user out,
    /// to show the result.
    case accountDeletion
    /// "ჩემი პროექტები": projects linked to the signed-in user.
    case myProjects
    /// Admin: expense projects (`/admin/expenses-list`). Staff only.
    case expenses
    /// Admin: one expense project. Staff only.
    case expenseDetail(String)
    /// "AI ბინის დიზაინი" (`/generate-design`). Open to guests: they see the demo and a sign-in button.
    case aiDesign
    /// "ჩემი AI პროექტები" (`/profile/my-ai-projects`).
    case myAIDesigns

    /// Screens that need a signed-in account; they are closed when the session ends.
    var requiresAccount: Bool {
        switch self {
        case .profile, .emailVerification, .passwordChange, .twoFactorSettings, .myProjects, .myAIDesigns, .expenses, .expenseDetail: true
        default: false
        }
    }

    /// The in-app screen for a renovatori.ge link (`/blog/:id`, `/project/:id`, …), so links inside
    /// blog posts stay in the app. Nil for other sites and for pages the app does not have.
    init?(siteURL url: URL) {
        let siteHosts = [SiteInfo.baseURL.host(), APIConfig.origin.host()].compactMap { $0 }
        guard let host = url.host()?.lowercased() else { return nil }
        let bareHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        guard siteHosts.contains(bareHost) else { return nil }

        var parts = url.pathComponents.filter { $0 != "/" }
        // `/en/blog/…`, `/ru/prices`: the same screens in another language.
        if let first = parts.first, AppLanguage(rawValue: first) != nil {
            parts.removeFirst()
        }
        switch (parts.first, parts.count) {
        case ("blog", 2): self = .blogPost(parts[1])
        case ("blog-list", 1): self = .blog
        case ("project", 2): self = .project(parts[1])
        case ("projects", 1): self = .projects
        case ("faq", 1): self = .faq
        case ("prices", 1): self = .prices
        case ("about", 1): self = .about
        case ("calculator", 1): self = .calculator
        case ("consultation", 1): self = .consultation
        case ("contact", 1): self = .contact
        case ("remote-renovation", 1): self = .remoteRenovation
        case ("call-request", 1): self = .callRequest
        case ("generate-design", 1): self = .aiDesign
        case ("profile", 2) where parts[1] == "my-ai-projects": self = .myAIDesigns
        default: return nil
        }
    }
}

struct NavItem: Identifiable {
    /// Looked up in the app's language where it is shown.
    let title: LocalizedStringKey
    let path: String
    var symbol: String?
    /// When set, the item opens this in-app screen instead of the website page.
    var route: AppRoute?
    var id: String { path }
}

struct Service: Identifiable {
    let icon: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    var id: String { icon }
}

struct Partner: Identifiable {
    let name: String
    let profession: LocalizedStringKey
    let imageURL: URL?
    var id: String { name }
}

struct FAQItem: Identifiable {
    let id: String
    let question: String
    let answer: AttributedString
}

/// Static demo content mirroring `views/pages/main-page/main-page.pug` and its components.
/// Team entries are a snapshot of what renovatori.ge loads from the database.
enum MainPageData {
    static let menu: [NavItem] = [
        NavItem(title: "კონსულტაცია", path: "/consultation", symbol: "bubble.left.and.bubble.right", route: .consultation),
        NavItem(title: "კალკულატორი", path: "/calculator", symbol: "plus.forwardslash.minus", route: .calculator),
        NavItem(title: "ჩვენ შესახებ", path: "/about", symbol: "info.circle", route: .about),
        NavItem(title: "ფასები", path: "/prices", symbol: "tag", route: .prices),
        NavItem(title: "ბლოგი", path: "/blog-list", symbol: "newspaper", route: .blog),
        NavItem(title: "პროექტები", path: "/projects", symbol: "hammer", route: .projects),
        NavItem(title: "AI დიზაინი", path: "/generate-design", symbol: "wand.and.stars", route: .aiDesign),
        NavItem(title: "რემონტი საზღვარგარეთიდან", path: "/remote-renovation", symbol: "globe", route: .remoteRenovation),
        NavItem(title: "ხშირად დასმული კითხვები", path: "/faq", symbol: "questionmark.circle", route: .faq),
        NavItem(title: "კონტაქტი", path: "/contact", symbol: "phone", route: .contact),
    ]

    static let services: [Service] = [
        Service(
            icon: "calculator",
            title: "ხარჯთაღრიცხვა და კონსულტაცია",
            text: "გთავაზობთ პროფესიონალურ კონსულტაციას და დეტალურ ხარჯთაღრიცხვას — დაგეხმარებით ბიუჯეტის სწორ დაგეგმვაში და ყველაზე ეფექტური გადაწყვეტილების მიღებაში."
        ),
        Service(
            icon: "palete",
            title: "დიზაინი და დაგეგმარება",
            text: "დაგეხმარებით ინტერიერის ფუნქციურად და გემოვნებით მოწყობაში — ვქმნით ბალანსს კომფორტსა და თანამედროვე სტილს შორის."
        ),
        Service(
            icon: "helmet",
            title: "შიდა მოპირკეთება და სარემონტო სამუშაოები",
            text: "გთავაზობთ შიდა სარემონტო სამუშაოებს — შპალერი, საღებავი, გიფსოკარდონი, იატაკის მოპირკეთება და სხვა. შედეგი — ესთეტიკური, კომფორტული და დახვეწილი ინტერიერი."
        ),
        Service(
            icon: "paint-roll",
            title: "კოსმეტიკური რემონტი და განახლება",
            text: "თუ გსურთ უბრალოდ განაახლოთ უკვე გაკეთებული სივრცე — შევასრულებთ კოსმეტიკურ რემონტს სწრაფად, სუფთად და ხარისხიანად."
        ),
        Service(
            icon: "electric",
            title: "ელექტრო და სანტექნიკური სამუშაოები",
            text: "პროფესიონალი ოსტატების გუნდი უზრუნველყოფს ელექტრო და სანტექნიკური სისტემების მონტაჟს, შეცვლას და გამართულ მუშაობას უსაფრთხოების ყველა ნორმის დაცვით."
        ),
        Service(
            icon: "sofa",
            title: "ავეჯის დამზადება და მონტაჟი",
            text: "ვქმნით ინდივიდუალურ ავეჯს თქვენი სივრცისა და სტილის მიხედვით — სამზარეულოები, კარადები, თაროები და სხვა. ვუზრუნველყოფთ ზუსტ ზომებს, ხარისხიან მასალას და სუფთა მონტაჟს."
        ),
    ]

    static var partners: [Partner] { [
        Partner(name: L("ვალერი"), profession: "პროექტის ხელმძღვანელი", imageURL: upload("1778940432071-768714604.jpg")),
        Partner(name: L("გიგა"), profession: "პროექტის ხელმძღვანელი", imageURL: upload("1778940904146-256162493.jpg")),
        Partner(name: L("კოტე"), profession: "პროექტის ხელმძღვანელი", imageURL: upload("1778940672827-574297705.jpg")),
        Partner(name: L("სალომე"), profession: "ინტერიერის დიზაინერი", imageURL: upload("1778939888551-94502995.jpg")),
        Partner(name: L("გიორგი"), profession: "სანტექნიკი, ბოილერის სპეციალისტი, ჩასაშენებელი უნიტაზის სპეციალისტი", imageURL: nil),
        Partner(name: L("ზურა"), profession: "ფრანგული ჭერის სპეციალისტი", imageURL: upload("1776793971446-594387919.jpg")),
        Partner(name: L("თორნიკე"), profession: "ელექტრიკოსი", imageURL: nil),
    ] }

    private static func upload(_ fileName: String) -> URL {
        SiteInfo.page("/uploads/small/\(fileName)")
    }
}
