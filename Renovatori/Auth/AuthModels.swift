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
    /// Two-step login is on (older servers send nothing: off).
    let twoFactorEnabled: Bool
    /// Language saved on the account for the server's messages (`ka`, `en`, `ru`), if the server has it.
    let language: String?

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
        case isAdmin, isModerator, isVerified, isPhoneVerified, phoneVerifiedAt, createdAt, twoFactorEnabled, language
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
        twoFactorEnabled = try container.decodeIfPresent(Bool.self, forKey: .twoFactorEnabled) ?? false
        language = try container.decodeIfPresent(String.self, forKey: .language)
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
    /// Tells the server this app can show the second login step; without it an account with
    /// two-step login gets `two_factor_required` instead of a session.
    var supportsTwoFactor = true
}

/// Google ID token from the app's OAuth sign-in (`/auth/social/google`).
struct GoogleSignInRequest: Encodable {
    let idToken, device: String
    var supportsTwoFactor = true
}

/// Sign in with Apple identity token, the raw nonce hashed into it, the one-time authorization code
/// (the server keeps Apple's refresh token from it to revoke the link when the account is deleted),
/// and the name Apple shares only on the first sign-in (`/auth/social/apple`).
struct AppleSignInRequest: Encodable {
    let identityToken, nonce, device: String
    let authorizationCode, firstName, lastName: String?
    var supportsTwoFactor = true
}

/// The one-time code the website's Facebook login handed back, with this attempt's PKCE verifier
/// (`/auth/social/exchange`).
struct SocialCodeExchangeRequest: Encodable {
    let code, verifier, device: String
    var supportsTwoFactor = true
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

struct LanguageRequest: Encodable {
    let language: String
}

struct LanguageResponse: Decodable {
    let language: String
}

// MARK: Two-step login

/// A channel the second login code can go to (`sms` or `email`), with its masked destination.
struct TwoFactorMethod: Decodable, Hashable, Identifiable {
    let method: String
    let destination: String

    var id: String { method }
    var isSMS: Bool { method == "sms" }
}

/// The first login step passed and the account has two-step login on: the session starts only
/// after a second code (`/auth/two-factor/send` + `/confirm`), like the website's `/two-factor`.
struct TwoFactorChallenge: Decodable, Hashable, Identifiable {
    /// Short-lived (15 min) proof of the first step.
    let twoFactorToken: String
    let methods: [TwoFactorMethod]

    var id: String { twoFactorToken }
}

/// Answer of the first login step: the session, or the second step.
enum LoginStep: Decodable {
    case signedIn(TokenBundle)
    case twoFactor(TwoFactorChallenge)

    private enum CodingKeys: String, CodingKey {
        case twoFactorRequired
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if try container.decodeIfPresent(Bool.self, forKey: .twoFactorRequired) == true {
            self = .twoFactor(try TwoFactorChallenge(from: decoder))
        } else {
            self = .signedIn(try TokenBundle(from: decoder))
        }
    }
}

struct TwoFactorSendRequest: Encodable {
    let twoFactorToken, method: String
}

/// Where the second code went and when another can be asked for.
struct TwoFactorCodeSent: Decodable, Equatable {
    let method: String
    let destination: String
    let resendInSeconds: Int
}

struct TwoFactorConfirmRequest: Encodable {
    let twoFactorToken, method, code, device: String
}

/// Two-step login settings (`GET/PUT /profile/two-factor`).
struct TwoFactorSettings: Decodable, Equatable {
    struct Channel: Decodable, Equatable {
        /// SMS needs a confirmed phone, email a confirmed address.
        let available: Bool
        let destination: String
    }

    struct Channels: Decodable, Equatable {
        let sms: Channel
        let email: Channel
    }

    let enabled: Bool
    let sms: Bool
    let email: Bool
    let channels: Channels
}

struct TwoFactorSettingsResponse: Decodable {
    let twoFactor: TwoFactorSettings
}

struct TwoFactorSettingsRequest: Encodable {
    let enabled, sms, email: Bool
}
