import SwiftUI

/// "ორდონიანი ავტორიზაცია" settings (`views/pages/two-factor-settings-page`): turn the second
/// login step on or off and choose where its code goes. SMS needs a confirmed phone, email a confirmed
/// address; the server checks the same rules as the website and emails the account about the change.
struct TwoFactorSettingsView: View {
    @EnvironmentObject private var auth: AuthViewModel

    @State private var settings: TwoFactorSettings?
    @State private var enabled = false
    @State private var sms = false
    @State private var email = false
    @State private var loadError: APIError?
    @State private var errorMessage: String?
    @State private var savedMessage: String?
    @State private var isSaving = false

    var body: some View {
        Group {
            if let settings {
                form(settings)
            } else if let loadError {
                ErrorStateView(error: loadError) { await load() }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("ორდონიანი ავტორიზაცია")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if settings == nil { await load() }
        }
    }

    private func form(_ settings: TwoFactorSettings) -> some View {
        Form {
            Section {
                Toggle("ორდონიანი ავტორიზაციის ჩართვა", isOn: $enabled)
            } footer: {
                Text("ჩართვის შემდეგ, შესვლისას (პაროლით, Google-ით ან SMS-ით) დამატებით ჩაწერთ კოდს. რომელ არხზე მოვიდეს კოდი, შესვლისას თავად აირჩევთ ქვემოთ მონიშნულებიდან.")
            }

            if enabled {
                Section("სად შეიძლება მოვიდეს კოდი") {
                    channelToggle(
                        title: "SMS",
                        systemImage: "message",
                        isOn: $sms,
                        channel: settings.channels.sms,
                        unavailableText: "ჯერ დაადასტურეთ ტელეფონის ნომერი."
                    )
                    channelToggle(
                        title: "ელ-ფოსტა",
                        systemImage: "envelope",
                        isOn: $email,
                        channel: settings.channels.email,
                        unavailableText: "ჯერ დაადასტურეთ ელ-ფოსტა."
                    )
                }
            }

            Section {
                SubmitButton(title: "შენახვა", isLoading: isSaving, action: save)
            } footer: {
                if let errorMessage {
                    FormErrorBanner(message: errorMessage)
                        .padding(.top, 4)
                } else if let savedMessage {
                    Label(savedMessage, systemImage: "checkmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.green)
                        .padding(.top, 4)
                }
            }
        }
        .onChange(of: enabled) { _, isOn in
            // Turned on with nothing chosen: pick the channels that can be used.
            if isOn, !sms, !email {
                sms = settings.channels.sms.available
                email = settings.channels.email.available
            }
        }
    }

    private func channelToggle(
        title: LocalizedStringKey,
        systemImage: String,
        isOn: Binding<Bool>,
        channel: TwoFactorSettings.Channel,
        unavailableText: LocalizedStringKey
    ) -> some View {
        Toggle(isOn: isOn) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if channel.available {
                        Text(channel.destination)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(unavailableText)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            } icon: {
                Image(systemName: systemImage)
            }
        }
        .disabled(!channel.available && !isOn.wrappedValue)
    }

    private func apply(_ settings: TwoFactorSettings) {
        self.settings = settings
        enabled = settings.enabled
        sms = settings.sms
        email = settings.email
    }

    private func load() async {
        do {
            apply(try await auth.twoFactorSettings())
            loadError = nil
        } catch let error as APIError {
            loadError = error
        } catch {
            loadError = .network
        }
    }

    private func save() {
        errorMessage = nil
        savedMessage = nil
        if enabled, !sms, !email {
            errorMessage = L("აირჩიეთ მინიმუმ ერთი არხი: SMS ან ელ-ფოსტა.")
            return
        }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                apply(try await auth.saveTwoFactorSettings(enabled: enabled, sms: sms, email: email))
                savedMessage = L("პარამეტრები შენახულია.")
            } catch let error as APIError {
                errorMessage = error.details?.values.first ?? error.message
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }
}

/// The ka / en / ru switch, like the website's language menu. Changing it reloads the app's screens
/// in the new language.
struct LanguagePicker: View {
    @AppStorage(AppLanguage.storageKey) private var language: AppLanguage = .ka

    var body: some View {
        Picker(selection: $language) {
            ForEach(AppLanguage.allCases) { option in
                Text(verbatim: option.nativeName).tag(option)
            }
        } label: {
            Label("ენა", systemImage: "globe")
        }
    }
}

#Preview {
    NavigationStack {
        TwoFactorSettingsView()
    }
    .environmentObject(AuthViewModel())
}
