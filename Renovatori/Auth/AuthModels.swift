import Foundation

/// Account returned by the API (`serializeUser` on the backend).
struct User: Codable, Identifiable, Equatable {
    let id: String
    let firstName, lastName, email, phoneNumber: String
    /// File name under `/uploads/small/`, when the user uploaded a photo.
    let profileImage: String?
    let isAdmin, isModerator, isVerified: Bool
    /// Phone confirmed with an SMS code. Signed-in users without it confirm the number first.
    let isPhoneVerified: Bool
    let phoneVerifiedAt: Date?
    /// Missing for some older accounts, so optional despite the API docs.
    let createdAt: Date?

    /// Admins and moderators can open the admin screens; moderators only read.
    var isStaff: Bool { isAdmin || isModerator }

    var fullName: String {
        [firstName, lastName].filter { !$0.isEmpty }.joined(separator: " ")
    }

    var profileImageURL: URL? {
        profileImage.map { SiteInfo.page("/uploads/small/\($0)") }
    }

    private enum CodingKeys: String, CodingKey {
        case id, firstName, lastName, email, phoneNumber, profileImage
        case isAdmin, isModerator, isVerified, isPhoneVerified, phoneVerifiedAt, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        firstName = try container.decode(String.self, forKey: .firstName)
        lastName = try container.decode(String.self, forKey: .lastName)
        email = try container.decode(String.self, forKey: .email)
        phoneNumber = try container.decode(String.self, forKey: .phoneNumber)
        profileImage = try container.decodeIfPresent(String.self, forKey: .profileImage)
        isAdmin = try container.decode(Bool.self, forKey: .isAdmin)
        isModerator = try container.decode(Bool.self, forKey: .isModerator)
        isVerified = try container.decode(Bool.self, forKey: .isVerified)
        // A server without SMS confirmation sends no flag: treat the number as fine, so the app
        // never asks for a confirmation that server cannot do.
        isPhoneVerified = try container.decodeIfPresent(Bool.self, forKey: .isPhoneVerified) ?? true
        phoneVerifiedAt = try container.decodeIfPresent(Date.self, forKey: .phoneVerifiedAt)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
    }
}

/// Response of login, signup and refresh.
struct TokenBundle: Decodable {
    let accessToken, refreshToken: String
    /// Access token lifetime in seconds (3600).
    let expiresIn: Int
    let user: User
}

struct LoginRequest: Encodable {
    let email, password, device: String
}

struct SignupRequest: Encodable {
    let firstName, lastName, phoneNumber, email, password, device: String
}

struct RefreshRequest: Encodable {
    let refreshToken, device: String
}

struct LogoutRequest: Encodable {
    let refreshToken: String
}

struct MeResponse: Decodable {
    let user: User
}

struct LogoutResponse: Decodable {
    let loggedOut: Bool
}

struct PasswordResetRequest: Encodable {
    let email: String
}

struct PasswordResetConfirmRequest: Encodable {
    let email, code, password: String
}

struct EmailVerificationRequest: Encodable {
    let code: String
}

struct PasswordChangeRequest: Encodable {
    let currentPassword, newPassword, confirmPassword, device: String
}

/// `{ sent: true }` from the reset-request and resend endpoints.
struct SentResponse: Decodable {
    let sent: Bool
}

struct AccountDeletionRequest: Encodable {
    let password: String
}

struct AccountDeletionResponse: Decodable {
    let deleted: Bool
}

struct PasswordResetResponse: Decodable {
    let passwordReset: Bool
}
