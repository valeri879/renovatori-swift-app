import SwiftUI
import WebKit

/// The math captcha that guards SMS sending (`GET /captcha`): the expression, a button for a new
/// one and the answer field. Loads a captcha whenever `captcha` is nil; the parent keeps both values.
struct CaptchaField: View {
    @Binding var captcha: CallRequestCaptcha?
    @Binding var answer: String
    var error: String?

    @State private var isLoading = false

    var body: some View {
        FormFieldRow(title: "ამოხსენით მაგალითი", error: error) {
            HStack(spacing: 12) {
                image
                Button {
                    Task { await reload() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(isLoading)
                .accessibilityLabel("ახალი მაგალითი")
            }
            TextField("პასუხი", text: $answer)
                .keyboardType(.numberPad)
        }
        // Setting `captcha` to nil (e.g. after a wrong answer) loads a new expression.
        .task(id: captcha == nil) {
            if captcha == nil {
                await reload()
            }
        }
    }

    @ViewBuilder
    private var image: some View {
        if let captcha {
            CaptchaImage(svg: captcha.svg)
                .frame(width: 200, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
                .accessibilityLabel("მათემატიკური მაგალითი")
        } else if isLoading {
            ProgressView()
                .frame(width: 200, height: 60)
        } else {
            Text("მაგალითი ვერ ჩაიტვირთა")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(height: 60)
        }
    }

    /// A new expression (after a wrong answer, or when the old one is hard to read).
    private func reload() async {
        isLoading = true
        defer { isLoading = false }
        answer = ""
        let response = try? await APIClient.shared.send(Endpoint(method: .get, path: "captcha"), as: CaptchaResponse.self)
        captcha = response?.captcha
    }
}

/// The SMS code step: where the code went, the 6-digit field (iOS offers the code from the SMS),
/// "send again" with a countdown and "change number".
struct SmsCodeField: View {
    let maskedPhone: String
    @Binding var code: String
    var error: String?
    /// When a new code can be asked for.
    let resendAvailableAt: Date
    let isResending: Bool
    let resend: () -> Void
    let changeNumber: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("კოდი გაიგზავნა ნომერზე \(maskedPhone)", systemImage: "message.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            FormFieldRow(title: "SMS კოდი", error: error) {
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
                    Button(action: resend) {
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
                Button("ნომრის შეცვლა", action: changeNumber)
            }
            .buttonStyle(.borderless)
            .font(.footnote.weight(.semibold))
        }
    }
}

/// Draws the captcha's SVG markup. The web shows it on a white card, so it stays white in dark mode.
struct CaptchaImage: UIViewRepresentable {
    let svg: String

    final class Coordinator {
        var loadedSVG: String?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero)
        webView.isUserInteractionEnabled = false
        webView.scrollView.isScrollEnabled = false
        webView.isOpaque = false
        webView.backgroundColor = .white
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // Typing in the form updates this view too; reload only for a new captcha.
        guard context.coordinator.loadedSVG != svg else { return }
        context.coordinator.loadedSVG = svg
        webView.loadHTMLString("""
            <!doctype html>
            <html><head><meta name="viewport" content="width=200, initial-scale=1">
            <style>html, body { margin: 0; background: #fff; } svg { display: block; }</style>
            </head><body>\(svg)</body></html>
            """, baseURL: nil)
    }
}
