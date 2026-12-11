import AuthenticationServices
import SwiftUI

/// "Continue with Apple / Google / Facebook" buttons for the login and registration forms.
/// Apple comes first, as App Review expects when other social logins are offered.
struct SocialSignInSection: View {
    /// Called when the account has two-step login on and its second step should open.
    let onTwoFactor: (TwoFactorChallenge) -> Void
    /// Called after the session started (the registration screen closes itself).
    var onSignedIn: () -> Void = {}

    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var appleNonce = AppleSignInNonce()
    @State private var activeProvider: Provider?
    @State private var errorMessage: String?

    private enum Provider {
        case apple, google, facebook
    }

    private let buttonHeight: CGFloat = 50
    private let cornerRadius: CGFloat = 12

    var body: some View {
        Section {
            VStack(spacing: 12) {
                SignInWithAppleButton(.continue) { request in
                    appleNonce = AppleSignInNonce()
                    request.requestedScopes = [.fullName, .email]
                    request.nonce = appleNonce.sha256
                } onCompletion: { result in
                    handleApple(result)
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: buttonHeight)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .overlay { progress(for: .apple, tint: colorScheme == .dark ? .black : .white) }

                providerButton(.google, title: "Google-ით გაგრძელება", logo: "GoogleLogo",
                               foreground: .primary, background: Color(.secondarySystemGroupedBackground), border: Color(.separator))
                providerButton(.facebook, title: "Facebook-ით გაგრძელება", logo: "FacebookLogo",
                               foreground: .white, background: Color(red: 0x18 / 255, green: 0x77 / 255, blue: 0xF2 / 255), border: .clear)
            }
            .disabled(activeProvider != nil)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            Text("ან")
                .frame(maxWidth: .infinity)
        } footer: {
            if let errorMessage {
                FormErrorBanner(message: errorMessage)
                    .padding(.top, 4)
            }
        }
    }

    private func providerButton(_ provider: Provider, title: LocalizedStringKey, logo: String,
                                foreground: Color, background: Color, border: Color) -> some View {
        Button {
            run(provider) {
                provider == .google ? try await auth.signInWithGoogle() : try await auth.signInWithFacebook()
            }
        } label: {
            HStack(spacing: 10) {
                Image(logo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                Text(title)
                    .font(.body.weight(.semibold))
            }
            .opacity(activeProvider == provider ? 0 : 1)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: buttonHeight)
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(border))
            .overlay { progress(for: provider, tint: foreground) }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func progress(for provider: Provider, tint: Color) -> some View {
        if activeProvider == provider {
            ProgressView().tint(tint)
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8) else {
                errorMessage = L("შესვლა ვერ მოხერხდა. სცადეთ თავიდან.")
                return
            }
            let nonce = appleNonce.raw
            let authorizationCode = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            run(.apple) {
                try await auth.signInWithApple(
                    identityToken: identityToken,
                    nonce: nonce,
                    authorizationCode: authorizationCode,
                    firstName: credential.fullName?.givenName,
                    lastName: credential.fullName?.familyName
                )
            }
        case .failure(let error):
            // Closing the Apple sheet is not an error worth showing.
            if (error as? ASAuthorizationError)?.code != .canceled {
                errorMessage = L("შესვლა ვერ მოხერხდა. სცადეთ თავიდან.")
            }
        }
    }

    /// Runs one sign-in, shows its spinner, and maps failures to a message.
    private func run(_ provider: Provider, _ signIn: @escaping () async throws -> TwoFactorChallenge?) {
        errorMessage = nil
        activeProvider = provider
        Task {
            defer { activeProvider = nil }
            do {
                if let challenge = try await signIn() {
                    onTwoFactor(challenge)
                } else {
                    onSignedIn()
                }
            } catch SocialSignInError.cancelled {
                // The user closed the sheet: stay on the form quietly.
            } catch SocialSignInError.conflict {
                errorMessage = L("ეს ელ-ფოსტა სხვა ანგარიშზეა მიბმული. შედით ელ-ფოსტით და პაროლით.")
            } catch SocialSignInError.failed {
                errorMessage = L("შესვლა ვერ მოხერხდა. სცადეთ თავიდან.")
            } catch let error as APIError {
                errorMessage = error.message
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }
}

#Preview {
    NavigationStack {
        Form {
            SocialSignInSection(onTwoFactor: { _ in })
        }
    }
    .environmentObject(AuthViewModel())
}
