import Foundation

/// `GET /api/v1/ai-design`: what the AI design screen needs (the website's /generate-design). Works for
/// guests too: they get `access.state == .guest` and the website's pre-rendered examples in `demoImages`.
struct AIDesignConfig: Decodable, Equatable, Sendable {
    /// False while the server has no image API key: only the demo can be shown.
    let available: Bool
    let access: AIDesignAccess
    let rooms: [AIDesignRoom]
    let styles: [AIDesignStyle]
    /// Style key for "მხოლოდ ჩემი პრომპტი" (`custom`), which needs a prompt.
    let customStyleKey: String
    let maxPromptLength: Int
    let maxFileMb: Int
    let demoImages: [AIDesignDemoImage]

    /// The styles the website has example images for (the demo's choices).
    var demoStyles: [AIDesignStyle] { styles.filter(\.demo) }

    var maxFileBytes: Int { maxFileMb * 1024 * 1024 }

    func roomName(_ key: String) -> String? { rooms.first { $0.key == key }?.name }

    func style(_ key: String) -> AIDesignStyle? { styles.first { $0.key == key } }

    func demoImage(room: String, style: String) -> AIDesignDemoImage? {
        demoImages.first { $0.room == room && $0.style == style }
    }
}

/// Whether the account may generate, and its 24-hour limit.
struct AIDesignAccess: Decodable, Equatable, Sendable {
    enum State: String, Decodable, Sendable {
        /// Not signed in: the demo and a sign-in button.
        case guest
        /// The phone number is not confirmed yet.
        case phone
        /// The email address is not confirmed yet.
        case email
        /// An admin restricted AI generation for this account (or its limit is 0).
        case blocked
        /// Every generation of the current 24 hours is used; `resetsAt` says when it refills.
        case exhausted
        case allowed
    }

    let state: State
    /// Generations left; nil for admins (no limit) and for accounts that cannot generate.
    let remaining: Int?
    let limit: Int?
    let resetsAt: Date?
}

struct AIDesignRoom: Decodable, Hashable, Sendable {
    let key: String
    let name: String
}

struct AIDesignStyle: Decodable, Hashable, Sendable {
    let key: String
    let name: String
    let note: String
    /// The website has example images of this style for every room.
    let demo: Bool
}

/// One pre-rendered example of the website's demo (`/pages/generate-design-page/assets/<room>-<style>.webp`).
struct AIDesignDemoImage: Decodable, Hashable, Sendable {
    let room: String
    let style: String
    let path: String

    var url: URL? { APIConfig.imageURL(path) }
}

/// A generation's state: `GET ai-design/generations/latest` and `…/generations/:id`.
struct AIDesignGeneration: Decodable, Equatable, Sendable {
    enum Status: String, Decodable, Sendable {
        case idle, running, completed, failed
    }

    let id: String?
    let status: Status
    let room: String?
    let style: String?
    let sourceType: String?
    /// The reason a failed generation stopped, in the app's language.
    let message: String?
}

/// `POST ai-design/generations` answer (202).
struct AIDesignStarted: Decodable, Sendable {
    let id: String
}

/// One finished design in "ჩემი AI პროექტები" (`GET ai-design/designs`).
struct AIDesignItem: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let room: String
    let roomName: String
    let style: String
    let styleName: String
    let createdAt: Date

    var imageEndpoint: Endpoint {
        Endpoint(method: .get, path: "ai-design/generations/\(id)/image", requiresAuth: true)
    }
}

/// The file the AI design starts from. JPEGs can be a room photo or a floor plan; a PDF is always a plan,
/// rendered from one of its pages.
enum AIDesignSource: Equatable, Sendable {
    case photo(jpeg: Data)
    case planImage(jpeg: Data)
    case planPDF(data: Data, page: Int)

    /// The multipart `sourceType` field.
    var sourceType: String {
        if case .photo = self { return "photo" }
        return "plan"
    }

    var isPlan: Bool { sourceType == "plan" }

    var isPDF: Bool {
        if case .planPDF = self { return true }
        return false
    }

    /// The bytes sent in the multipart `plan` field.
    var fileData: Data {
        switch self {
        case .photo(let jpeg), .planImage(let jpeg): jpeg
        case .planPDF(let data, _): data
        }
    }

    /// The same JPEG as a room photo or as a floor plan; a PDF stays a plan.
    func withJPEGKind(plan: Bool) -> AIDesignSource {
        switch self {
        case .photo(let jpeg), .planImage(let jpeg): plan ? .planImage(jpeg: jpeg) : .photo(jpeg: jpeg)
        case .planPDF: self
        }
    }

    /// The upload's `plan` file plus `page` (PDF only) and `sourceType`.
    var formFile: MultipartForm.File {
        isPDF
            ? MultipartForm.File(field: "plan", fileName: "plan.pdf", mimeType: "application/pdf", data: fileData)
            : MultipartForm.File(field: "plan", fileName: "plan.jpg", mimeType: "image/jpeg", data: fileData)
    }

    var formFields: [(name: String, value: String)] {
        var fields: [(name: String, value: String)] = []
        if case .planPDF(_, let page) = self {
            fields.append((name: "page", value: String(page)))
        }
        fields.append((name: "sourceType", value: sourceType))
        return fields
    }
}

/// The renovation budget under a result (B6), like the website's "რემონტის ბიუჯეტი": area × the package's
/// starting price per m².
enum AIDesignBudget {
    static let areaRange: ClosedRange<Double> = 1...1000
    static let defaultPackage = "green"

    /// Example floor area of each room (the website's sample plan); a whole-flat plan defaults to 60 m².
    static func defaultArea(room: String?) -> Double {
        switch room {
        case "living": 22
        case "studio": 34
        case "bedroom": 14
        case "kitchen": 11
        case "hall": 8
        case "bathroom": 6
        default: 60
        }
    }

    /// Starting cost in lari, rounded up like the website (22 m² × 550 ₾ = 12 100 ₾).
    static func total(area: Double, priceFrom: Int) -> Int? {
        guard areaRange.contains(area), area.isFinite else { return nil }
        return Int((area * Double(priceFrom)).rounded(.up))
    }
}
