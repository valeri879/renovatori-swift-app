import Foundation

/// Answer of every endpoint that sends an SMS code (`sms-login/send`, `phone-verification/send`,
/// `calculator/send-code`).
struct SmsCodeSent: Decodable, Equatable {
    /// The number with its middle hidden, e.g. `5** ** ** 73`.
    let maskedPhone: String
    let expiresInMinutes: Int
    /// Seconds until a new code can be asked for (the resend countdown).
    let resendInSeconds: Int
}

/// `GET /captcha`: the math captcha that guards SMS sending, like the website's forms.
struct CaptchaResponse: Decodable {
    let captcha: CallRequestCaptcha
}

struct SmsLoginSendRequest: Encodable {
    let phone: String
    let captchaInput: String?
    let captchaHash: String?
    /// A new code for a number that already got one: no captcha needed.
    let resend: Bool
}

struct SmsLoginConfirmRequest: Encodable {
    let phone, code, device: String
    var supportsTwoFactor = true
}

struct PhoneVerificationSendRequest: Encodable {
    let phone: String
}

struct PhoneVerificationConfirmRequest: Encodable {
    let phone, code: String
}

extension SmsCodeSent {
    /// The code step for a code that was sent less than a minute ago (the server refused a new one
    /// with `sms_cooldown`): that code is still valid, so the user can type it in.
    init(recentCodeTo phone: String, error: APIError) {
        let digits = String(phone.filter(\.isNumber).suffix(9))
        let masked = digits.count == 9 ? "\(digits.prefix(1))** ** ** \(digits.suffix(2))" : digits
        self.init(maskedPhone: masked, expiresInMinutes: 5, resendInSeconds: error.retryAfterSeconds ?? 60)
    }
}

extension APIError {
    /// Seconds to wait from an `sms_cooldown` / `sms_rejected` error (`details.retryAfter`).
    var retryAfterSeconds: Int? {
        details?["retryAfter"].flatMap(Int.init)
    }
}
