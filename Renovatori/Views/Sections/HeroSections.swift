import SwiftUI

/// Main phone, main email, working hours and social links from the site's top bar.
struct ContactBar: View {
    @Environment(\.siteContacts) private var contacts

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                if let phone = contacts.mainPhone {
                    ContactButton(action: .call(phone)) {
                        Label { Text(phone.display) } icon: { AssetIcon(name: "phone", size: 14) }
                    }
                }
                if let email = contacts.mainEmail {
                    ContactButton(action: .email(email.email)) {
                        Label { Text(email.email) } icon: { AssetIcon(name: "envelope", size: 14) }
                    }
                }
                ForEach(contacts.workingHours) { hours in
                    Label {
                        Text("\(hours.daysShortLabel), ") + Text("\(hours.opensAt)-\(hours.closesAt)").bold()
                    } icon: {
                        AssetIcon(name: "clock", size: 14)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .font(.footnote)

            Spacer()

            HStack(spacing: 8) {
                // The main WhatsApp number comes first, like the website's header.
                if let whatsapp = contacts.mainWhatsapp, let url = whatsapp.link {
                    Link(destination: url) {
                        AssetIcon(name: "whatsapp-black", size: 16)
                    }
                    .secondaryButtonStyle()
                    .buttonBorderShape(.circle)
                    .tint(.primary)
                    .accessibilityLabel("WhatsApp")
                }
                ForEach(contacts.socialLinks) { link in
                    if let url = link.link {
                        Link(destination: url) {
                            SocialIcon(link: link)
                        }
                        .secondaryButtonStyle()
                        .buttonBorderShape(.circle)
                        .tint(.primary)
                        .accessibilityLabel(link.title)
                    }
                }
            }
        }
        .padding(.horizontal)
    }
}

/// The top of the main page: a greeting, "what are you planning?" and four tiles that start the main
/// things the app does (the price calculator, the AI design, the consultation and a call).
struct QuickStartView: View {
    let open: (AppRoute) -> Void

    @EnvironmentObject private var auth: AuthViewModel
    @Environment(\.siteContacts) private var contacts

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("რა რემონტს გეგმავთ?")
                        .font(.title2.bold())
                }
                Spacer(minLength: 8)
                Button { open(.prices) } label: {
                    Label("ფასები", systemImage: "chevron.right")
                        .labelStyle(TrailingIconLabelStyle())
                        .font(.subheadline.weight(.semibold))
                }
            }

            LazyVGrid(columns: columns, spacing: 12) {
                QuickStartTile(
                    title: "ფასის გამოთვლა",
                    subtitle: Text("წინასწარი შეფასება"),
                    systemImage: "plus.forwardslash.minus",
                    tint: .blue
                ) { open(.calculator) }

                QuickStartTile(
                    title: "AI დიზაინი",
                    subtitle: Text("ოთახის ფოტოდან"),
                    systemImage: "wand.and.stars",
                    tint: .purple
                ) { open(.aiDesign) }

                QuickStartTile(
                    title: "აზომვა და ხარჯთაღრიცხვა",
                    subtitle: Text("სპეციალისტის ვიზიტი"),
                    systemImage: "ruler",
                    tint: .teal
                ) { open(.consultation) }

                callTile
            }
        }
        .padding(.horizontal)
    }

    private var greeting: String {
        if let name = auth.currentUser?.firstName, !name.isEmpty {
            return L("გამარჯობა, \(name) 👋")
        }
        return L("გამარჯობა 👋")
    }

    /// Calls the main phone in working hours and opens the call request form otherwise (ContactButton
    /// decides); the tile says which, and checks the time again every minute.
    private var callTile: some View {
        TimelineView(.everyMinute) { context in
            let isOpen = contacts.isOpen(at: context.date)
            let label = QuickStartTileLabel(
                title: isOpen ? "დაგვირეკეთ" : "ზარის მოთხოვნა",
                subtitle: isOpen
                    ? Text(Image(systemName: "circle.fill")).font(.system(size: 7)).foregroundStyle(.green) + Text(verbatim: " ") + Text("ახლა ღიაა")
                    : Text("ჩვენ დაგირეკავთ"),
                systemImage: isOpen ? "phone.fill" : "phone.arrow.up.right",
                tint: .orange
            )
            if let phone = contacts.mainPhone {
                ContactButton(action: .call(phone)) { label }
                    .buttonStyle(PressScaleButtonStyle())
            } else {
                Button { open(.callRequest) } label: { label }
                    .buttonStyle(PressScaleButtonStyle())
            }
        }
    }
}

/// One of the main page's start tiles: a tinted card with the icon at the top and the title below.
private struct QuickStartTile: View {
    let title: LocalizedStringKey
    let subtitle: Text
    let systemImage: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            QuickStartTileLabel(title: title, subtitle: subtitle, systemImage: systemImage, tint: tint)
        }
        .buttonStyle(PressScaleButtonStyle())
    }
}

private struct QuickStartTileLabel: View {
    let title: LocalizedStringKey
    let subtitle: Text
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Spacer(minLength: 16)

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            subtitle
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(tint.opacity(0.18), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Puts a label's icon after its title (for "ფასები ›").
private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon
                .imageScale(.small)
        }
    }
}
