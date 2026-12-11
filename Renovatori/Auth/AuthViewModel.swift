import Foundation
import UIKit

/// Session state and the auth actions the screens call.
@MainActor
final class AuthViewModel: ObservableObject {
    enum State: Equatable {
        /// Checking a stored token against `/auth/me` on launch.
        case loading
        case unauthenticated
        /// A stored session that opens only after Face ID (the user turned it on in the profile).
        case locked
        case authenticated(User)
    }

    /// UserDefaults key for "open the account with Face ID".
    static let biometricUnlockKey = "biometricUnlockEnabled"

    @Published private(set) var state: State = .loading
    /// Set by `deleteAccount`, so the deletion screen can show its result after the sign-out
    /// rebuilds the navigation stack (and the screen's own state with it).
    @Published private(set) var accountWasDeleted = false
    /// Set after signing in with the password on a device with Face ID that hasn't turned it on yet,
    /// so the app can offer it once.
    @Published var shouldOfferBiometricUnlock = false
    @Published private(set) var isBiometricUnlockEnabled = UserDefaults.standard.bool(forKey: AuthViewModel.biometricUnlockKey)

    private let client: APIClient
    private let tokenStore: TokenStore

    init(client: APIClient = .shared, tokenStore: TokenStore = .shared) {
        self.client = client
        self.tokenStore = tokenStore
    }

    var currentUser: User? {
        if case .authenticated(let user) = state { user } else { nil }
    }

    /// On launch: with a stored token, confirm it (refreshing if needed) via `/auth/me`.
    /// With Face ID turned on, the session waits for `unlockWithBiometrics()` instead.
    func restoreSession() async {
        guard tokenStore.accessToken != nil else {
            setBiometricUnlock(false)
            state = .unauthenticated
            return
        }
        if isBiometricUnlockEnabled, BiometricAuth.availableKind != nil {
            state = .locked
            return
        }
        await confirmStoredSession()
    }

    /// Opens the stored session after Face ID. Stays locked when it fails or is cancelled.
    func unlockWithBiometrics() async {
        guard state == .locked else { return }
        guard await BiometricAuth.authenticate(reason: L("ანგარიშში შესასვლელად")) else { return }
        state = .loading
        await confirmStoredSession()
    }

    /// Turns "open the account with Face ID" on (after a Face ID check) or off.
    @discardableResult
    func setBiometricUnlock(enabled: Bool) async -> Bool {
        if enabled {
            guard await BiometricAuth.authenticate(reason: L("Face ID-ით შესვლის ჩასართავად")) else { return false }
        }
        setBiometricUnlock(enabled)
        return true
    }

    private func setBiometricUnlock(_ enabled: Bool) {
        isBiometricUnlockEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.biometricUnlockKey)
        if !enabled {
            shouldOfferBiometricUnlock = false
        }
    }

    /// Offers Face ID after a password sign-in, unless it is on already or the device has none.
    private func offerBiometricUnlockIfAvailable() {
        shouldOfferBiometricUnlock = !isBiometricUnlockEnabled && BiometricAuth.availableKind != nil
    }

    /// Forgets the session on this device (tokens and the Face ID choice that unlocks them).
    private func clearSession() {
        tokenStore.clear()
        setBiometricUnlock(false)
        state = .unauthenticated
    }

    private func confirmStoredSession() async {
        do {
            try await reloadUser()
        } catch let error as APIError where error.code == APIError.networkCode {
            // Offline: keep the tokens and try again on the next launch.
            state = .unauthenticated
        } catch {
            clearSession()
        }
    }

    /// Signs in with the password. Returns the second step when the account has two-step login on
    /// (the session then starts in `confirmTwoFactor`), nil when signed in.
    func login(email: String, password: String) async throws -> TwoFactorChallenge? {
        let step: LoginStep = try await client.send(Endpoint(
            method: .post,
            path: "auth/login",
            body: LoginRequest(email: email, password: password, device: UIDevice.current.name)
        ))
        return finishFirstStep(step)
    }

    // MARK: Sign in with Apple, Google and Facebook

    /// Signs in with Google in the browser sheet. Returns the second step when the account has
    /// two-step login on, nil when signed in. Throws `SocialSignInError.cancelled` when closed.
    func signInWithGoogle() async throws -> TwoFactorChallenge? {
        let idToken = try await GoogleSignIn.idToken()
        let step: LoginStep = try await client.send(Endpoint(
            method: .post,
            path: "auth/social/google",
            body: GoogleSignInRequest(idToken: idToken, device: UIDevice.current.name)
        ))
        return finishFirstStep(step)
    }

    /// Signs in with the identity token from the Sign in with Apple button.
    func signInWithApple(identityToken: String, nonce: String, authorizationCode: String?, firstName: String?, lastName: String?) async throws -> TwoFactorChallenge? {
        let step: LoginStep = try await client.send(Endpoint(
            method: .post,
            path: "auth/social/apple",
            body: AppleSignInRequest(
                identityToken: identityToken,
                nonce: nonce,
                device: UIDevice.current.name,
                authorizationCode: authorizationCode,
                firstName: firstName,
                lastName: lastName
            )
        ))
        return finishFirstStep(step)
    }

    /// Signs in with Facebook through the website's Facebook login in the browser sheet.
    func signInWithFacebook() async throws -> TwoFactorChallenge? {
        let result = try await FacebookSignIn.authorize()
        let step: LoginStep = try await client.send(Endpoint(
            method: .post,
            path: "auth/social/exchange",
            body: SocialCodeExchangeRequest(code: result.code, verifier: result.verifier, device: UIDevice.current.name)
        ))
        return finishFirstStep(step)
    }

    /// Starts the session, or hands back the second step.
    private func finishFirstStep(_ step: LoginStep) -> TwoFactorChallenge? {
        switch step {
        case .signedIn(let bundle):
            signIn(with: bundle)
            offerBiometricUnlockIfAvailable()
            return nil
        case .twoFactor(let challenge):
            return challenge
        }
    }

    // MARK: Two-step login

    /// Sends the second login code by SMS or email. A code sent less than a minute ago counts as sent.
    func sendTwoFactorCode(_ challenge: TwoFactorChallenge, method: TwoFactorMethod) async throws -> TwoFactorCodeSent {
        try await client.send(Endpoint(
            method: .post,
            path: "auth/two-factor/send",
            body: TwoFactorSendRequest(twoFactorToken: challenge.twoFactorToken, method: method.method)
        ))
    }

    /// Checks the second code and starts the session.
    func confirmTwoFactor(_ challenge: TwoFactorChallenge, method: TwoFactorMethod, code: String) async throws {
        let bundle: TokenBundle = try await client.send(Endpoint(
            method: .post,
            path: "auth/two-factor/confirm",
            body: TwoFactorConfirmRequest(
                twoFactorToken: challenge.twoFactorToken,
                method: method.method,
                code: code,
                device: UIDevice.current.name
            )
        ))
        signIn(with: bundle)
        offerBiometricUnlockIfAvailable()
    }

    /// Two-step login settings of the signed-in account.
    func twoFactorSettings() async throws -> TwoFactorSettings {
        let response: TwoFactorSettingsResponse = try await client.send(Endpoint(method: .get, path: "profile/two-factor", requiresAuth: true))
        return response.twoFactor
    }

    /// Saves two-step login settings; the server checks the channels like the website does.
    func saveTwoFactorSettings(enabled: Bool, sms: Bool, email: Bool) async throws -> TwoFactorSettings {
        let response: TwoFactorSettingsResponse = try await client.send(Endpoint(
            method: .put,
            path: "profile/two-factor",
            body: TwoFactorSettingsRequest(enabled: enabled, sms: sms, email: email),
            requiresAuth: true
        ))
        // The profile shows whether it is on.
        try? await reloadUser()
        return response.twoFactor
    }

    func signup(firstName: String, lastName: String, phoneNumber: String, email: String, password: String) async throws {
        let bundle: TokenBundle = try await client.send(Endpoint(
            method: .post,
            path: "auth/signup",
            body: SignupRequest(
                firstName: firstName,
                lastName: lastName,
                phoneNumber: phoneNumber,
                email: email,
                password: password,
                device: UIDevice.current.name
            )
        ))
        signIn(with: bundle)
        offerBiometricUnlockIfAvailable()
    }

    // MARK: SMS (website's "SMS-ით შესვლა" and phone confirmation)

    /// Sends a login code to a number confirmed on an account. The first send needs the captcha;
    /// `resend` asks for a new code for the same number without it.
    func sendSmsLoginCode(phone: String, captcha: CallRequestCaptcha?, captchaAnswer: String, resend: Bool) async throws -> SmsCodeSent {
        try await client.send(Endpoint(
            method: .post,
            path: "auth/sms-login/send",
            body: SmsLoginSendRequest(
                phone: phone,
                captchaInput: resend ? nil : captchaAnswer,
                captchaHash: resend ? nil : captcha?.hash,
                resend: resend
            )
        ))
    }

    /// Signs in with the SMS code, like a password login. With two-step login on, returns the second
    /// step (by email: the SMS already proved the phone).
    func confirmSmsLogin(phone: String, code: String) async throws -> TwoFactorChallenge? {
        let step: LoginStep = try await client.send(Endpoint(
            method: .post,
            path: "auth/sms-login/confirm",
            body: SmsLoginConfirmRequest(phone: phone, code: code, device: UIDevice.current.name)
        ))
        return finishFirstStep(step)
    }

    /// Sends a confirmation code to the signed-in user's number (or the number they typed instead).
    func sendPhoneVerificationCode(phone: String) async throws -> SmsCodeSent {
        try await client.send(Endpoint(
            method: .post,
            path: "auth/phone-verification/send",
            body: PhoneVerificationSendRequest(phone: phone),
            requiresAuth: true
        ))
    }

    /// Confirms the number with the SMS code; the account now carries this number as confirmed.
    func confirmPhoneVerification(phone: String, code: String) async throws {
        let response: MeResponse = try await client.send(Endpoint(
            method: .post,
            path: "auth/phone-verification/confirm",
            body: PhoneVerificationConfirmRequest(phone: phone, code: code),
            requiresAuth: true
        ))
        state = .authenticated(response.user)
    }

    /// Remembers the app's language on the account, so the server's SMS, emails and push notifications
    /// use it. Does nothing signed out; a failure only means they stay in the previous language.
    func saveLanguage(_ language: AppLanguage) async {
        guard currentUser != nil, currentUser?.language != language.rawValue else { return }
        _ = try? await client.send(
            Endpoint(method: .put, path: "profile/language", body: LanguageRequest(language: language.rawValue), requiresAuth: true),
            as: LanguageResponse.self
        )
    }

    /// Fetches the latest profile; signs out if the session can no longer be refreshed.
    func reloadUser() async throws {
        do {
            let response: MeResponse = try await client.send(Endpoint(method: .get, path: "auth/me", requiresAuth: true))
            state = .authenticated(response.user)
        } catch let error as APIError where error.code == APIError.sessionExpiredCode || error.code == "not_found" {
            clearSession()
            throw error
        }
    }

    /// Revokes the refresh token on the backend, then forgets the session locally either way.
    func logout() async {
        // Needs the access token, so it runs before the session is revoked.
        await PushNotifications.shared.unregisterBeforeSignOut()
        if let refreshToken = tokenStore.refreshToken {
            _ = try? await client.send(
                Endpoint(method: .post, path: "auth/logout", body: LogoutRequest(refreshToken: refreshToken)),
                as: LogoutResponse.self
            )
        }
        clearSession()
    }

    /// After the footer switches backends: the stored tokens belong to the other server, so drop them
    /// without calling `/auth/logout` (that request would now go to the wrong backend).
    func forgetSessionForEnvironmentChange() {
        clearSession()
    }

    // MARK: Password reset (signed out)

    /// Emails a reset code. The server answers the same way for unknown emails.
    func requestPasswordReset(email: String) async throws {
        _ = try await client.send(
            Endpoint(method: .post, path: "auth/password-reset/request", body: PasswordResetRequest(email: email)),
            as: SentResponse.self
        )
    }

    /// Sets a new password with the emailed code. The server revokes every session, so the user signs in again.
    func confirmPasswordReset(email: String, code: String, password: String) async throws {
        _ = try await client.send(
            Endpoint(
                method: .post,
                path: "auth/password-reset/confirm",
                body: PasswordResetConfirmRequest(email: email, code: code, password: password)
            ),
            as: PasswordResetResponse.self
        )
    }

    // MARK: Account (signed in)

    func verifyEmail(code: String) async throws {
        let response: MeResponse = try await client.send(Endpoint(
            method: .post,
            path: "auth/email-verification",
            body: EmailVerificationRequest(code: code),
            requiresAuth: true
        ))
        state = .authenticated(response.user)
    }

    func resendVerificationCode() async throws {
        _ = try await client.send(
            Endpoint(method: .post, path: "auth/email-verification/resend", requiresAuth: true),
            as: SentResponse.self
        )
    }

    /// Changes the password. The server signs out other devices and returns a fresh pair for this one.
    func changePassword(current: String, new: String, confirmation: String) async throws {
        let bundle: TokenBundle = try await client.send(Endpoint(
            method: .post,
            path: "auth/password-change",
            body: PasswordChangeRequest(
                currentPassword: current,
                newPassword: new,
                confirmPassword: confirmation,
                device: UIDevice.current.name
            ),
            requiresAuth: true
        ))
        signIn(with: bundle)
    }

    /// Permanently deletes the account (the password is asked again). The server also removes this
    /// device's push registration and every session, so the app only forgets the tokens.
    func deleteAccount(password: String) async throws {
        _ = try await client.send(
            Endpoint(
                method: .post,
                path: "auth/account-deletion",
                body: AccountDeletionRequest(password: password),
                requiresAuth: true
            ),
            as: AccountDeletionResponse.self
        )
        clearSession()
        accountWasDeleted = true
    }

    private func signIn(with bundle: TokenBundle) {
        tokenStore.save(accessToken: bundle.accessToken, refreshToken: bundle.refreshToken)
        accountWasDeleted = false
        state = .authenticated(bundle.user)
    }
}
