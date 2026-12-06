import Foundation

/// A titled paragraph used by the value, feature and process lists.
struct InfoItem: Identifiable {
    let title: String
    let text: String
    /// Asset icon name; only the "who we are" features have one.
    var icon: String?
    var id: String { title }
}

/// Static content of `views/pages/about-page/about-page.pug`.
enum AboutPageData {
    static let heroEyebrow = "რენოვატორი"
    static var heroTitle: String { L("რემონტი, რომელსაც თავიდან ბოლომდე აკონტროლებთ") }
    static var heroText: String { L("ვეხმარებით მომხმარებლებს ბინის, სახლისა და კომერციული სივრცის რემონტში ისე, რომ პროცესი იყოს დაგეგმილი, ხარჯები გამჭვირვალე და შედეგი შეთანხმებულ ხარისხთან ახლოს.") }
    static var ideaLabel: String { L("სერვისის იდეა") }
    static var ideaText: String { L("რემონტი არ უნდა იყოს გაურკვეველი, დაუსრულებელი და სტრესული პროცესი.") }

    static var values: [InfoItem] { [
        InfoItem(title: L("დაგეგმვა"), text: L("სამუშაოს დაწყებამდე ვადგენთ ეტაპებს, ვადებს და ბიუჯეტს.")),
        InfoItem(title: L("გამჭვირვალობა"), text: L("მომხმარებელი ხედავს რა კეთდება, რატომ კეთდება და რა ჯდება.")),
        InfoItem(title: L("კონტროლი"), text: L("პროცესი, ხარჯები, გადახდები და ისტორია ერთ სივრცეში იყრის თავს.")),
    ] }

    static var whoLabel: String { L("ვინ ვართ ჩვენ") }
    static var whoTitle: String { L("სარემონტო გუნდი, რომელიც პროცესს თავიდან ბოლომდე მართავს") }
    static var whoText: String { L("რენოვატორი შეიქმნა ერთი მარტივი მიზეზით: რემონტი არ უნდა იყოს გაურკვეველი, დაუსრულებელი და სტრესული პროცესი. ჩვენ ვაერთიანებთ დაგეგმვას, ხარჯთაღრიცხვას, სამუშაოების კოორდინაციას და ხარისხის კონტროლს ერთ სისტემურ სერვისში.") }

    static var differences: [InfoItem] { [
        InfoItem(title: L("შეთანხმებული ვადები"), text: L("დეტალური გრაფიკი გვეხმარება, სამუშაოები პროგნოზირებადად და ორგანიზებულად წარიმართოს."), icon: "clock"),
        InfoItem(title: L("გამჭვირვალე ხარჯები"), text: L("წინასწარ ჩანს სამუშაოების მოცულობა, მასალები და თითოეული ეტაპის ღირებულება."), icon: "calculator"),
        InfoItem(title: L("პასუხისმგებლიანი გუნდი"), text: L("თითოეულ ობიექტს ვუდგებით ისე, როგორც სივრცეს, სადაც მომავალში ადამიანმა კომფორტულად უნდა იცხოვროს."), icon: "helmet"),
        InfoItem(title: L("მუდმივი კომუნიკაცია"), text: L("მომხმარებელი პროცესის მიღმა არ რჩება: გადაწყვეტილებები, ცვლილებები და პროგრესი შეთანხმებულად მიდის."), icon: "phone"),
    ] }

    static var clientLabel: String { L("კლიენტის სივრცე") }
    static var clientTitle: String { L("პროექტის ისტორია და ხარჯები ერთ ადგილზე") }
    static var clientText: String { L("რემონტის პროცესში კლიენტს არ უნდა უწევდეს ინფორმაციის გამოცნობა. ამიტომ პროექტის დეტალურ გვერდზე ვაჩვენებთ იმ მონაცემებს, რაც რეალურ კონტროლს ქმნის: ფინანსურ მდგომარეობას, გადახდებს, ვადებს და შესრულებული სამუშაოების ისტორიას.") }
    static var dashboardBadge: String { L("ხილულია მხოლოდ კლიენტისთვის") }
    static var dashboardTitle: String { L("პროექტის გამჭვირვალე მართვა") }
    static var dashboardProgressLabel: String { L("პროექტის დასრულების პროგრესი") }
    static var dashboardProgressNote: String { L("შეთანხმებული ვადებით") }
    /// Sample value shown in the illustrative progress bar.
    static let dashboardProgress = 0.68

    /// Here `title` is the small caption and `text` the bold value, as on the site.
    static var dashboardCards: [InfoItem] { [
        InfoItem(title: L("ფინანსები და პროგრესი"), text: L("ჯამური ღირებულება, ჩასარიცხი თანხა და გადახდები")),
        InfoItem(title: L("ჩარიცხვების ისტორია"), text: L("თითოეული გადახდა თარიღით")),
        InfoItem(title: L("პროექტის ისტორია"), text: L("კომენტარები და ფოტო განახლებები")),
        InfoItem(title: L("პირადი ინფორმაცია"), text: L("დაშვებული მომხმარებლებისთვის")),
    ] }

    static var processLabel: String { L("პროცესი") }
    static var processTitle: String { L("როგორ ვმუშაობთ") }
    static var processText: String { L("ჩვენი პროცესი მარტივია, მაგრამ მკაფიო. ჯერ ვარკვევთ საჭიროებებს, შემდეგ ვგეგმავთ სამუშაოებს და მხოლოდ ამის შემდეგ იწყება შესრულება.") }

    static var processSteps: [InfoItem] { [
        InfoItem(title: L("კონსულტაცია და დათვალიერება"), text: L("ვისმენთ მოთხოვნებს, ვაფასებთ სივრცეს და ვადგენთ საწყის სამუშაო მოცულობას.")),
        InfoItem(title: L("ხარჯთაღრიცხვა და გრაფიკი"), text: L("ვამზადებთ ბიუჯეტს, ეტაპებს და ვადებს, რომ გადაწყვეტილება ინფორმირებულად მიიღოთ.")),
        InfoItem(title: L("სამუშაოების მართვა"), text: L("ვაკოორდინირებთ გუნდს, მასალებს და შესრულების ხარისხს შეთანხმებული გეგმის მიხედვით.")),
        InfoItem(title: L("ხარისხის შემოწმება და ჩაბარება"), text: L("დასრულებულ პროექტს ვამოწმებთ დეტალებში და მომხმარებელთან ერთად ვაბარებთ შედეგს.")),
    ] }

    static var ctaTitle: String { L("გეგმავთ რემონტს?") }
    static var ctaText: String { L("მოგვწერეთ ან დაგვიტოვეთ მოთხოვნა. დაგეხმარებით რეალური ბიუჯეტის, ვადებისა და სამუშაო მოცულობის წინასწარ განსაზღვრაში.") }
}
