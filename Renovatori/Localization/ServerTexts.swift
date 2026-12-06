import Foundation

/// `GET /translations?prefixes=…`: website texts (admin: /admin/translations) in the app's language,
/// for screens whose wording is managed on the website, like the remote renovation page.
struct ServerTextsResponse: Decodable {
    let language: String
    let texts: [String: String]
}

/// Loads one group of website texts and looks them up by key.
@MainActor
final class ServerTexts: ObservableObject {
    @Published private(set) var texts: [String: String] = [:]
    @Published private(set) var error: APIError?

    /// Key prefixes to load, e.g. `["remote."]`.
    let prefixes: [String]

    init(prefixes: [String]) {
        self.prefixes = prefixes
    }

    var isLoaded: Bool { !texts.isEmpty }

    func load() async {
        do {
            let response: ServerTextsResponse = try await APIClient.shared.send(Endpoint(
                method: .get,
                path: "translations",
                query: [URLQueryItem(name: "prefixes", value: prefixes.joined(separator: ","))]
            ))
            texts = response.texts
            error = nil
        } catch let apiError as APIError {
            if texts.isEmpty { error = apiError }
        } catch {
            if texts.isEmpty { self.error = .network }
        }
    }

    /// The text for `key` with `{name}` placeholders filled in, like the website's `t(key, params)`.
    /// An unknown key shows as empty rather than as the key.
    func callAsFunction(_ key: String, _ params: [String: CustomStringConvertible] = [:]) -> String {
        var text = texts[key] ?? ""
        for (name, value) in params {
            text = text.replacingOccurrences(of: "{\(name)}", with: value.description)
        }
        return text
    }
}
