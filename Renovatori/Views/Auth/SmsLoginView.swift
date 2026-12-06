import SwiftUI

/// "SMS-ით შესვლა" (`views/pages/sms-login-page`): a number confirmed on an account and the captcha,
/// then the 6-digit code from the SMS on the same screen. Signing in works like a password login.
struct SmsLoginView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var phone = ""
    @State private var captcha: CallRequestCaptcha?
    @State private var captchaAnswer = ""
    @State private var code = ""
    /// Set once a code was sent; the number is locked until "change number".
    @State private var sent: SmsCodeSent?
    @State private var resendAvailableAt = Date.distantPast

    @State private var phoneError: String?
    @State private var captchaError: String?
    @State private var codeError: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isResending = false
    /// The account has two-step login on: the email code step opens.
    @State private var twoFactorChallenge: TwoFactorChallenge?

    var body: some View {
        Form {
            Section {
                FormFieldRow(title: "ტელეფონი", error: phoneError) {
                    TextField("მაგ: 579123123", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .disabled(sent != nil)
                        .foregroundStyle(sent == nil ? .primary : .secondary)
                }
            } footer: {
                if sent == nil {
                    Text("შესვლა შესაძლებელია ანგარიშზე დადასტურებული ნომრით.")
                }
            }

            if let sent {
                Section {
                    SmsCodeField(
                        maskedPhone: sent.maskedPhone,
                        code: $code,
                        error: codeError,
                        resendAvailableAt: resendAvailableAt,
                        isResending: isResending,
                        resend: resend,
                        changeNumber: changeNumber
                    )
                }
            } else {
                Section {
                    CaptchaField(captcha: $captcha, answer: $captchaAnswer, error: captchaError)
                }
            }

            Section {
                SubmitButton(title: sent == nil ? "კოდის გაგზავნა" : "შესვლა", isLoading: isSubmitting) {
                    if sent == nil { sendCode() } else { confirm() }
                }
            } footer: {
                if let errorMessage {
                    FormErrorBanner(message: errorMessage)
                        .padding(.top, 4)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("SMS-ით შესვლა")
        .navigationBarTitleDisplayMode(.inline)
        // The number pad has no return key: a complete code (typed or filled from the SMS) is sent at once.
        .onChange(of: code) { _, value in
            if value.count == 6, sent != nil, !isSubmitting, twoFactorChallenge == nil { confirm() }
        }
        .navigationDestination(item: $twoFactorChallenge) { challenge in
            TwoFactorLoginView(challenge: challenge)
        }
        // Signed in (here or after the second step): in the profile tab this screen sits on top of the
        // login form, which now turns into the profile, so it closes (in the login sheet the whole
        // sheet closes anyway).
        .onChange(of: auth.currentUser != nil) { _, isSignedIn in
            if isSignedIn { dismiss() }
        }
    }

    private var digits: String {
        phone.filter(\.isNumber)
    }

    private func clearErrors() {
        phoneError = nil
        captchaError = nil
        codeError = nil
        errorMessage = nil
    }

    private func sendCode() {
        clearErrors()
        // 9 digits, or 12 starting with the 995 country code.
        guard digits.count == 9 || (digits.count == 12 && digits.hasPrefix("995")) else {
            phoneError = L("ტელეფონი უნდა იყოს 9-ნიშნა (მაგ: 579123123).")
            return
        }
        guard !captchaAnswer.trimmingCharacters(in: .whitespaces).isEmpty else {
            captchaError = L("ჩაწერეთ მაგალითის პასუხი")
            return
        }

        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                let result = try await auth.sendSmsLoginCode(phone: digits, captcha: captcha, captchaAnswer: captchaAnswer, resend: false)
                codeSent(result)
            } catch let error as APIError where error.code == "sms_cooldown" {
                // A code went out less than a minute ago: it is still valid, so the code step opens.
                codeSent(SmsCodeSent(recentCodeTo: digits, error: error))
            } catch let error as APIError {
                show(error)
                // A captcha is used once: a refused send needs a new expression.
                captcha = nil
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }

    private func resend() {
        clearErrors()
        isResending = true
        Task {
            defer { isResending = false }
            do {
                let result = try await auth.sendSmsLoginCode(phone: digits, captcha: nil, captchaAnswer: "", resend: true)
                codeSent(result)
            } catch let error as APIError {
                show(error)
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }

    private func confirm() {
        clearErrors()
        guard code.count == 6 else {
            codeError = L("ჩაწერეთ 6-ნიშნა კოდი.")
            return
        }

        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                // Signed in: the `currentUser` change closes this screen. With two-step login on,
                // the email code step opens first.
                twoFactorChallenge = try await auth.confirmSmsLogin(phone: digits, code: code)
            } catch let error as APIError where error.code == "phone_not_found" {
                changeNumber()
                phoneError = error.message
            } catch let error as APIError {
                show(error)
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }

    private func codeSent(_ result: SmsCodeSent) {
        sent = result
        code = ""
        resendAvailableAt = .now.addingTimeInterval(TimeInterval(result.resendInSeconds))
    }

    /// Back to the number and a new captcha.
    private func changeNumber() {
        sent = nil
        code = ""
        captcha = nil
        clearErrors()
    }

    /// Puts the server's message under its field (`details`), or below the form.
    private func show(_ error: APIError) {
        if let seconds = error.retryAfterSeconds {
            resendAvailableAt = .now.addingTimeInterval(TimeInterval(seconds))
        }
        if let message = error.details?["code"], sent != nil {
            codeError = message
        } else if let message = error.details?["captchaInput"] {
            captchaError = message
        } else if let message = error.details?["phone"], sent == nil {
            phoneError = message
        } else {
            errorMessage = error.message
        }
    }
}

#Preview {
    NavigationStack {
        SmsLoginView()
    }
    .environmentObject(AuthViewModel())
}
