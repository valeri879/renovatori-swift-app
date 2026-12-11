import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

/// Why a Google or Facebook sign-in in the browser sheet did not finish.
enum SocialSignInError: Error {
    /// The user closed the sheet or cancelled at the provider: nothing to show.
    case cancelled
    /// The provider or the website answered with an error, or the answer could not be read.
    case failed
    /// The website's Facebook login refused the account (the Facebook id or email is linked elsewhere).
    case conflict
}

/// PKCE (RFC 7636) values for one sign-in: a random verifier the app keeps and its S256 challenge.
struct PKCE {
    let verifier: String
    let challenge: String

    init() {
        verifier = Self.randomURLSafeString(byteCount: 32)
        challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncodedString()
    }

    /// Random bytes as base64url text (no padding), for verifiers, states and nonces.
    static func randomURLSafeString(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return Data(bytes).base64URLEncodedString()
    }
}

extension Data {
    /// Base64url without padding, as PKCE and JWTs use it.
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Sign in with Apple's nonce: the app sends the raw value to the server and puts its SHA-256 (hex)
/// into the Apple request, so the identity token is tied to this one attempt.
struct AppleSignInNonce {
    let raw = PKCE.randomURLSafeString(byteCount: 32)

    var sha256: String {
        SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Opens a login page in the system browser sheet (`ASWebAuthenticationSession`) and returns the URL
/// it finishes at (the app's custom scheme).
@MainActor
final class WebAuthenticator: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = WebAuthenticator()

    /// Kept alive while the sheet is open.
    private var session: ASWebAuthenticationSession?

    /// Shows `url` and waits for a redirect to `callbackScheme://…`.
    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] callbackURL, error in
                self?.session = nil
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: SocialSignInError.cancelled)
                } else {
                    continuation.resume(throwing: SocialSignInError.failed)
                }
            }
            session.presentationContextProvider = self
            self.session = session
            // A sheet that could not open (e.g. another one is showing) counts as a failure.
            if !session.start() {
                self.session = nil
                continuation.resume(throwing: SocialSignInError.failed)
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

/// Google sign-in without the Google SDK: OAuth 2.0 for native apps (authorization code + PKCE) with
/// the iOS client, in the browser sheet. Returns Google's ID token, which the server verifies.
enum GoogleSignIn {
    private static let authorizeURL = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    private static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    private static let clientSuffix = ".apps.googleusercontent.com"

    /// The iOS OAuth client id from Info.plist (`GIDClientID`).
    private static var clientID: String? {
        Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String
    }

    private struct TokenResponse: Decodable {
        let id_token: String
    }

    @MainActor
    static func idToken() async throws -> String {
        guard let clientID, clientID.hasSuffix(clientSuffix) else { throw SocialSignInError.failed }
        // Google's iOS clients redirect to the reversed client id (registered in Info.plist).
        let scheme = "com.googleusercontent.apps." + clientID.dropLast(clientSuffix.count)
        let redirectURI = "\(scheme):/oauth2redirect"
        let pkce = PKCE()
        let state = PKCE.randomURLSafeString(byteCount: 16)

        var components = URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "prompt", value: "select_account"),
        ]

        let callback = try await WebAuthenticator.shared.authenticate(url: components.url!, callbackScheme: scheme)
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }

        if value("error") == "access_denied" { throw SocialSignInError.cancelled }
        guard value("state") == state, let code = value("code") else { throw SocialSignInError.failed }

        // The iOS client is a public client: the code is redeemed with the PKCE verifier, no secret.
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "code_verifier", value: pkce.verifier),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
        ]
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw SocialSignInError.failed }
            return try JSONDecoder().decode(TokenResponse.self, from: data).id_token
        } catch let error as SocialSignInError {
            throw error
        } catch {
            throw APIError.network
        }
    }
}

/// Facebook sign-in through the website's Facebook login, without the Facebook SDK. The page ends at
/// `renovatori://auth/facebook?code=…`; the code works only with this attempt's PKCE verifier.
enum FacebookSignIn {
    static let callbackScheme = "renovatori"

    struct Result {
        let code: String
        let verifier: String
    }

    @MainActor
    static func authorize() async throws -> Result {
        let pkce = PKCE()
        var components = URLComponents(url: APIConfig.origin.appending(path: "auth/facebook"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "app_challenge", value: pkce.challenge)]

        let callback = try await WebAuthenticator.shared.authenticate(url: components.url!, callbackScheme: callbackScheme)
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }

        switch value("error") {
        case nil:
            break
        case "cancelled":
            throw SocialSignInError.cancelled
        case "conflict":
            throw SocialSignInError.conflict
        default:
            throw SocialSignInError.failed
        }
        guard callback.host() == "auth", callback.path() == "/facebook", let code = value("code") else {
            throw SocialSignInError.failed
        }
        return Result(code: code, verifier: pkce.verifier)
    }
}
