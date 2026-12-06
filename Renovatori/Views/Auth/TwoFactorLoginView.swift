import SwiftUI

/// The second login step (`views/pages/two-factor-page`): the account has two-step login on, so after
/// the password (or the SMS login) a code goes to one of its channels, and the session starts with it.
/// With one channel the code is sent at once; with two the user picks SMS or email first.
struct TwoFactorLoginView: View {
    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    let challenge: TwoFactorChallenge

    @State private var method: TwoFactorMethod?
    @State private var sent: TwoFactorCodeSent?
    @State private var code = ""
    @State private var resendAvailableAt = Date.distantPast
    @State private var codeError: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isResending = false
    /// The 15-minute step ran out: back to the first step.
    @State private var isExpired = false

    var body: some View {
        Form {
            Section {
                Text("თქვენს ანგარიშზე ჩართულია ორდონიანი ავტორიზაცია. აირჩიეთ, სად გამოგიგზავნოთ დამადასტურებელი კოდი.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let sent, let method {
                Section {
                    codeStep(sent: sent, method: method)
                }
            } else {
                Section("კოდის მიღების არხი") {
                    ForEach(challenge.methods) { option in
                        Button {
                            send(option, isResend: false)
                        } label: {
                            HStack {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(option.isSMS ? "SMS" : "ელ-ფოსტა")
                                        Text(option.destination)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: option.isSMS ? "message" : "envelope")
                                }
                                Spacer()
                                if isSubmitting, method == option {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(isSubmitting)
                    }
                }
            }

            if sent != nil {
                Section {
                    SubmitButton(title: "დადასტურება და შესვლა", isLoading: isSubmitting, action: confirm)
                }
            }

            if let errorMessage {
                Section {
                    FormErrorBanner(message: errorMessage)
                    if isExpired {
                        Button("გაუქმება და თავიდან შესვლა") { dismiss() }
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("ორდონიანი ავტორიზაცია")
        .navigationBarTitleDisplayMode(.inline)
        // The number pad has no return key: a complete code is sent at once.
        .onChange(of: code) { _, value in
            if value.count == 6, sent != nil, !isSubmitting { confirm() }
        }
        // One channel: nothing to choose, the code goes out right away.
        .task {
            if challenge.methods.count == 1, let only = challenge.methods.first, sent == nil {
                send(only, isResend: false)
            }
        }
        // Signed in: this screen was pushed by the login form, which in the profile tab turns into the
        // profile at that moment; the stack does not drop a screen pushed that way, so it closes itself
        // (as the SMS login does). Otherwise it stays up and a second tap reuses the spent code.
        .onChange(of: auth.currentUser != nil) { _, isSignedIn in
            if isSignedIn { dismiss() }
        }
    }

    private func codeStep(sent: TwoFactorCodeSent, method: TwoFactorMethod) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(
                method.isSMS ? "კოდი გაიგზავნა ნომერზე \(sent.destination)" : "კოდი გაიგზავნა ელ-ფოსტაზე \(sent.destination)",
                systemImage: method.isSMS ? "message.fill" : "envelope.fill"
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)

            FormFieldRow(title: "დამადასტურებელი კოდი", error: codeError) {
                TextField("6-ნიშნა კოდი", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.title3.monospaced())
                    .onChange(of: code) { _, value in
                        let digits = String(value.filter(\.isNumber).prefix(6))
                        if digits != value { code = digits }
                    }
            }

            HStack {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = max(0, Int(resendAvailableAt.timeIntervalSince(context.date).rounded(.up)))
                    Button {
                        send(method, isResend: true)
                    } label: {
                        HStack(spacing: 6) {
                            Text(seconds > 0 ? "ხელახლა გაგზავნა (\(seconds) წმ)" : "კოდის ხელახლა გაგზავნა")
                            if isResending {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(seconds > 0 || isResending)
                }
                Spacer()
                // Another channel, when the account has two.
                if challenge.methods.count > 1 {
                    Button("სხვა არხის არჩევა") {
                        self.sent = nil
                        self.method = nil
                        code = ""
                        codeError = nil
                        errorMessage = nil
                    }
                }
            }
            .buttonStyle(.borderless)
            .font(.footnote.weight(.semibold))
        }
    }

    private func send(_ option: TwoFactorMethod, isResend: Bool) {
        codeError = nil
        errorMessage = nil
        method = option
        if isResend { isResending = true } else { isSubmitting = true }
        Task {
            defer {
                isSubmitting = false
                isResending = false
            }
            do {
                let result = try await auth.sendTwoFactorCode(challenge, method: option)
                sent = result
                code = ""
                resendAvailableAt = .now.addingTimeInterval(TimeInterval(result.resendInSeconds))
            } catch let error as APIError {
                show(error)
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }

    private func confirm() {
        guard let method else { return }
        codeError = nil
        errorMessage = nil
        guard code.count == 6 else {
            codeError = L("ჩაწერეთ 6-ნიშნა კოდი.")
            return
        }

        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                // Signed in: the login screens give way to the profile (or the login sheet closes).
                try await auth.confirmTwoFactor(challenge, method: method, code: code)
            } catch let error as APIError {
                show(error)
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }

    private func show(_ error: APIError) {
        if let seconds = error.retryAfterSeconds {
            resendAvailableAt = .now.addingTimeInterval(TimeInterval(seconds))
        }
        if error.code == "two_factor_expired" {
            isExpired = true
            sent = nil
            errorMessage = error.message
        } else if let message = error.details?["code"], sent != nil {
            codeError = message
        } else {
            errorMessage = error.message
        }
    }
}

#Preview {
    NavigationStack {
        TwoFactorLoginView(challenge: TwoFactorChallenge(
            twoFactorToken: "preview",
            methods: [TwoFactorMethod(method: "sms", destination: "5** ** ** 73"), TwoFactorMethod(method: "email", destination: "v***@gmail.com")]
        ))
    }
    .environmentObject(AuthViewModel())
}
