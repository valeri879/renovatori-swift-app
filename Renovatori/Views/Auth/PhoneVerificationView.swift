import SwiftUI

/// "ტელეფონის დადასტურება" (`views/pages/phone-verification-page`): the account's number (it can be
/// changed) and the 6-digit SMS code. Required before using the account, like on the website.
struct PhoneVerificationView: View {
    @EnvironmentObject private var auth: AuthViewModel

    @State private var phone = ""
    @State private var code = ""
    @State private var sent: SmsCodeSent?
    @State private var resendAvailableAt = Date.distantPast

    @State private var phoneError: String?
    @State private var codeError: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isResending = false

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
            } header: {
                Text("ანგარიშით სარგებლობისთვის დაადასტურეთ ტელეფონის ნომერი. ნომერზე გამოგეგზავნებათ 6-ნიშნა კოდი.")
                    .textCase(nil)
            }

            if let sent {
                Section {
                    SmsCodeField(
                        maskedPhone: sent.maskedPhone,
                        code: $code,
                        error: codeError,
                        resendAvailableAt: resendAvailableAt,
                        isResending: isResending,
                        resend: { send(isResend: true) },
                        changeNumber: changeNumber
                    )
                }
            }

            Section {
                SubmitButton(title: sent == nil ? "კოდის გაგზავნა" : "დადასტურება", isLoading: isSubmitting) {
                    if sent == nil { send(isResend: false) } else { confirm() }
                }
            } footer: {
                if let errorMessage {
                    FormErrorBanner(message: errorMessage)
                        .padding(.top, 4)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("ტელეფონის დადასტურება")
        .navigationBarTitleDisplayMode(.inline)
        // The number pad has no return key: a complete code (typed or filled from the SMS) is sent at once.
        .onChange(of: code) { _, value in
            if value.count == 6, sent != nil, !isSubmitting { confirm() }
        }
        .onAppear {
            if phone.isEmpty {
                phone = auth.currentUser?.phoneNumber ?? ""
            }
        }
    }

    private var digits: String {
        phone.filter(\.isNumber)
    }

    private func clearErrors() {
        phoneError = nil
        codeError = nil
        errorMessage = nil
    }

    private func send(isResend: Bool) {
        clearErrors()
        // 9 digits, or 12 starting with the 995 country code.
        guard digits.count == 9 || (digits.count == 12 && digits.hasPrefix("995")) else {
            phoneError = L("ტელეფონი უნდა იყოს 9-ნიშნა (მაგ: 579123123).")
            return
        }

        if isResend { isResending = true } else { isSubmitting = true }
        Task {
            defer {
                isResending = false
                isSubmitting = false
            }
            do {
                let result = try await auth.sendPhoneVerificationCode(phone: digits)
                sent = result
                code = ""
                resendAvailableAt = .now.addingTimeInterval(TimeInterval(result.resendInSeconds))
            } catch let error as APIError where error.code == "sms_cooldown" && !isResend {
                // A code went out less than a minute ago (e.g. before the app was reopened): use it.
                let recent = SmsCodeSent(recentCodeTo: digits, error: error)
                sent = recent
                code = ""
                resendAvailableAt = .now.addingTimeInterval(TimeInterval(recent.resendInSeconds))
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
                // The account is now confirmed; the verification flow moves on by itself.
                try await auth.confirmPhoneVerification(phone: digits, code: code)
            } catch let error as APIError where error.code == "phone_taken" {
                changeNumber()
                phoneError = error.message
            } catch let error as APIError {
                show(error)
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }

    private func changeNumber() {
        sent = nil
        code = ""
        clearErrors()
    }

    /// Puts the server's message under its field (`details`), or below the form.
    private func show(_ error: APIError) {
        if let seconds = error.retryAfterSeconds {
            resendAvailableAt = .now.addingTimeInterval(TimeInterval(seconds))
        }
        if let message = error.details?["code"], sent != nil {
            codeError = message
        } else if let message = error.details?["phone"], sent == nil {
            phoneError = message
        } else {
            errorMessage = error.message
        }
    }
}

/// Shown over the whole app while the signed-in account has no confirmed phone, like the website's
/// redirect: first the phone (no skipping, only signing out), then the email if it is unconfirmed.
struct AccountVerificationFlow: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var isShowingEmailStep = false
    @State private var isSigningOut = false

    var body: some View {
        NavigationStack {
            PhoneVerificationView()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("გასვლა", role: .destructive) {
                            isSigningOut = true
                            Task {
                                await auth.logout()
                                isSigningOut = false
                            }
                        }
                        .disabled(isSigningOut)
                    }
                }
                .navigationBarBackButtonHidden()
                .navigationDestination(isPresented: $isShowingEmailStep) {
                    EmailVerificationView()
                        .navigationBarBackButtonHidden()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("დახურვა") { dismiss() }
                            }
                        }
                }
        }
        .interactiveDismissDisabled()
        .onChange(of: auth.currentUser?.isPhoneVerified) { _, isVerified in
            guard isVerified == true else { return }
            // Phone done: continue with the email, or close when that is confirmed too.
            if auth.currentUser?.isVerified == true {
                dismiss()
            } else {
                isShowingEmailStep = true
            }
        }
        // The email was confirmed on the next step: both are done.
        .onChange(of: auth.currentUser?.isVerified) { _, isVerified in
            if isVerified == true, auth.currentUser?.isPhoneVerified == true { dismiss() }
        }
        .onChange(of: auth.currentUser == nil) { _, isSignedOut in
            if isSignedOut { dismiss() }
        }
    }
}

#Preview {
    NavigationStack {
        PhoneVerificationView()
    }
    .environmentObject(AuthViewModel())
}
