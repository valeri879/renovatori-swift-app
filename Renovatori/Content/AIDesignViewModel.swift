import SwiftUI
import UIKit

/// The AI design screen's state and its calls to `/api/v1/ai-design`: config and access, the source
/// preview, generation with polling (every 3 s, up to 210 s, like the website), and restoring the latest
/// result after the app was in the background.
@Observable
@MainActor
final class AIDesignViewModel {
    enum Phase: Equatable {
        case idle
        case uploading
        case generating(id: String, startedAt: Date)
        /// The finished JPEG; `before` is the preview it was made from, when this session still has it.
        case completed(id: String, jpeg: Data, before: UIImage?)
        case failed(message: String)

        var isBusy: Bool {
            switch self {
            case .uploading, .generating: true
            default: false
            }
        }
    }

    /// How often a running generation is checked and how long before the app stops waiting
    /// (the server reports a job older than this as interrupted).
    static let pollInterval: Duration = .seconds(3)
    static let pollTimeout: TimeInterval = 210

    private(set) var config: AIDesignConfig?
    private(set) var configError: APIError?
    private(set) var source: AIDesignSource?
    private(set) var previewImage: UIImage?
    private(set) var isPreparingSource = false
    /// Normalized area of the preview to redesign; the whole image by default.
    var selection = CGRect(x: 0, y: 0, width: 1, height: 1)
    var room = "living"
    var style = ""
    var prompt = ""
    private(set) var phase: Phase = .idle
    /// Room and source type of the shown result, for the budget's default area.
    private(set) var resultRoom: String?
    /// A server or validation error shown under the form.
    var errorMessage: String?

    private var pollTask: Task<Void, Never>?

    var access: AIDesignAccess? { config?.access }

    var canGenerate: Bool {
        guard let config, config.available, config.access.state == .allowed,
              source != nil, previewImage != nil, !isPreparingSource, !phase.isBusy,
              !style.isEmpty, prompt.count <= config.maxPromptLength else { return false }
        if style == config.customStyleKey {
            return !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }

    // MARK: Config

    /// `GET ai-design`, with the token when signed in. Keeps the chosen room and style when they still exist.
    func loadConfig() async {
        do {
            let loaded: AIDesignConfig = try await APIClient.shared.send(
                Endpoint(method: .get, path: "ai-design", sendsTokenIfSignedIn: true)
            )
            config = loaded
            configError = nil
            if loaded.roomName(room) == nil, let first = loaded.rooms.first {
                room = first.key
            }
            // Accounts that may generate choose from every style (and their own prompt); others see the demo's.
            let canUseCustom = loaded.access.state == .allowed && loaded.available
            let choices = canUseCustom ? loaded.styles : loaded.demoStyles
            let isValid = choices.contains { $0.key == style } || (canUseCustom && style == loaded.customStyleKey)
            if !isValid {
                style = choices.first?.key ?? (canUseCustom ? loaded.customStyleKey : "")
            }
        } catch let error as APIError {
            if config == nil { configError = error }
        } catch {
            if config == nil { configError = .network }
        }
    }

    // MARK: Source

    /// Uses a new photo, plan image or PDF: resets the selection and loads the server's preview raster,
    /// which the selection's coordinates refer to.
    func setSource(_ newSource: AIDesignSource) async {
        source = newSource
        selection = CGRect(x: 0, y: 0, width: 1, height: 1)
        if case .completed = phase { phase = .idle }
        if case .failed = phase { phase = .idle }
        await loadPreview()
    }

    /// A JPEG switched between "ოთახის ფოტო" and "ბინის გეგმა". The preview is the same raster, so it stays.
    func setJPEGKind(plan: Bool) {
        guard let source, !source.isPDF else { return }
        self.source = source.withJPEGKind(plan: plan)
    }

    /// Opens another page of the PDF (a new preview and a whole-page selection).
    func setPDFPage(_ page: Int) async {
        guard case .planPDF(let data, _) = source else { return }
        await setSource(.planPDF(data: data, page: page))
    }

    func clearSource() {
        source = nil
        previewImage = nil
        selection = CGRect(x: 0, y: 0, width: 1, height: 1)
        errorMessage = nil
    }

    /// Shows a problem found before uploading (an unreadable or too large file).
    func reportSourceError(_ message: String) {
        errorMessage = message
    }

    private func loadPreview() async {
        guard let source else { return }
        isPreparingSource = true
        previewImage = nil
        errorMessage = nil
        defer { isPreparingSource = false }
        var form = MultipartForm(fields: source.formFields)
        form.files = [source.formFile]
        do {
            let data = try await APIClient.shared.sendData(
                Endpoint(method: .post, path: "ai-design/preview", form: form, requiresAuth: true)
            )
            // A newer file was picked while this one was uploading.
            guard self.source == source else { return }
            guard let image = UIImage(data: data) else {
                errorMessage = APIError.decoding.message
                return
            }
            previewImage = image
        } catch let error as APIError {
            guard self.source == source else { return }
            errorMessage = error.message
        } catch {
            errorMessage = APIError.network.message
        }
    }

    // MARK: Generation

    /// Uploads the source with the room, style, prompt and selection, then waits for the result.
    func generate() async {
        guard canGenerate, let source else { return }
        errorMessage = nil
        phase = .uploading
        let before = previewImage

        var form = MultipartForm(fields: source.formFields)
        // A plan is generated as the whole flat; the server ignores a room for it.
        if !source.isPlan {
            form.fields.append((name: "room", value: room))
        }
        form.fields.append((name: "style", value: style))
        form.fields.append((name: "prompt", value: prompt))
        for (name, value) in Self.selectionFields(selection) {
            form.fields.append((name: name, value: value))
        }
        form.files = [source.formFile]

        do {
            let started: AIDesignStarted = try await APIClient.shared.send(
                Endpoint(method: .post, path: "ai-design/generations", form: form, requiresAuth: true)
            )
            resultRoom = source.isPlan ? "apartment" : room
            startPolling(id: started.id, startedAt: Date(), before: before)
            await pollTask?.value
        } catch let error as APIError {
            phase = .idle
            errorMessage = error.message
            // A refused generation may mean the limit or the account changed.
            if error.status == 403 { await loadConfig() }
        } catch {
            phase = .idle
            errorMessage = APIError.network.message
        }
    }

    /// `GET ai-design/generations/latest`: shows the newest result, or continues waiting for a running one.
    /// Called when the screen opens, when the app returns to the foreground during a generation, and by
    /// "ბოლო გენერაციის ნახვა".
    /// - Parameter announcingIdle: Tells the user when there is nothing to show (the button, not the automatic calls).
    func restoreLatest(announcingIdle: Bool = false) async {
        guard config?.access.state != .guest else { return }
        do {
            let latest: AIDesignGeneration = try await APIClient.shared.send(
                Endpoint(method: .get, path: "ai-design/generations/latest", requiresAuth: true)
            )
            switch latest.status {
            case .idle:
                if case .generating = phase { phase = .idle }
                if announcingIdle { errorMessage = L("ჯერ არცერთი AI დიზაინი არ შეგიქმნიათ.") }
            case .running:
                guard let id = latest.id else { return }
                // Already waiting for this job: polling continues on its own.
                if case .generating(let currentID, _) = phase, currentID == id, pollTask != nil { return }
                resultRoom = latest.sourceType == "plan" ? "apartment" : latest.room
                startPolling(id: id, startedAt: Date(), before: nil)
            case .completed:
                guard let id = latest.id else { return }
                if case .completed(let shownID, _, _) = phase, shownID == id { return }
                // Only replace what is on screen when the user asked or a generation was in progress.
                guard announcingIdle || isWaiting else { return }
                pollTask?.cancel()
                let before = isWaiting ? previewImage : nil
                resultRoom = latest.sourceType == "plan" ? "apartment" : latest.room
                await showResult(id: id, before: before)
            case .failed:
                guard announcingIdle || isWaiting else { return }
                pollTask?.cancel()
                phase = .failed(message: latest.message ?? L("გენერაცია ვერ დასრულდა. გადაამოწმეთ მოგვიანებით."))
            }
        } catch let error as APIError {
            if announcingIdle { errorMessage = error.message }
        } catch {
            if announcingIdle { errorMessage = APIError.network.message }
        }
    }

    private var isWaiting: Bool {
        if case .generating = phase { return true }
        return false
    }

    /// Back in the foreground: a generation that was running may have finished meanwhile.
    func sceneBecameActive() async {
        guard case .generating = phase else { return }
        await restoreLatest()
    }

    func dismissResult() {
        if !phase.isBusy { phase = .idle }
    }

    private func startPolling(id: String, startedAt: Date, before: UIImage?) {
        pollTask?.cancel()
        phase = .generating(id: id, startedAt: startedAt)
        pollTask = Task { [weak self] in
            await self?.poll(id: id, startedAt: startedAt, before: before)
            self?.pollTask = nil
        }
    }

    private func poll(id: String, startedAt: Date, before: UIImage?) async {
        while !Task.isCancelled {
            guard Date().timeIntervalSince(startedAt) < Self.pollTimeout else {
                phase = .failed(message: L("გენერაცია ჯერ არ დასრულებულა. შედეგი მოგვიანებით „ბოლო გენერაციის ნახვით“ გახსენით."))
                return
            }
            try? await Task.sleep(for: Self.pollInterval)
            guard !Task.isCancelled else { return }
            do {
                let state: AIDesignGeneration = try await APIClient.shared.send(
                    Endpoint(method: .get, path: "ai-design/generations/\(id)", requiresAuth: true)
                )
                switch state.status {
                case .running, .idle:
                    continue
                case .completed:
                    await showResult(id: id, before: before)
                    return
                case .failed:
                    phase = .failed(message: state.message ?? L("გენერაცია ვერ დასრულდა. გადაამოწმეთ მოგვიანებით."))
                    await loadConfig()
                    return
                }
            } catch let error as APIError where error.status == 0 {
                // No connection (or the app was suspended): keep waiting until the deadline.
                continue
            } catch let error as APIError {
                phase = .failed(message: error.message)
                return
            } catch {
                continue
            }
        }
    }

    private func showResult(id: String, before: UIImage?) async {
        do {
            let jpeg = try await APIClient.shared.sendData(
                Endpoint(method: .get, path: "ai-design/generations/\(id)/image", requiresAuth: true)
            )
            AIDesignFiles.remember(id: id, jpeg: jpeg)
            phase = .completed(id: id, jpeg: jpeg, before: before)
        } catch let error as APIError {
            phase = .failed(message: error.message)
        } catch {
            phase = .failed(message: APIError.network.message)
        }
        // The remaining generations changed.
        await loadConfig()
    }

    /// `x`, `y`, `w`, `h` as the server expects them: 6 decimals, rounded down so the rectangle never ends
    /// past the image edge, and at least 2.5% wide and tall.
    nonisolated static func selectionFields(_ rect: CGRect) -> [(String, String)] {
        func floor6(_ value: CGFloat) -> Double { (Double(value) * 1_000_000).rounded(.down) / 1_000_000 }
        let minimum = AIDesignSelection.minimumSize
        let width = max(floor6(rect.width), minimum)
        let height = max(floor6(rect.height), minimum)
        let x = min(max(floor6(rect.minX), 0), 1 - width)
        let y = min(max(floor6(rect.minY), 0), 1 - height)
        return [("x", x), ("y", y), ("w", width), ("h", height)].map { ($0.0, String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), $0.1)) }
    }
}

/// Rules of the marked area, the same as the server's.
enum AIDesignSelection {
    /// Each side covers at least 2.5% of the image.
    static let minimumSize = 0.025

    static let whole = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// The rectangle between two corners (normalized), kept inside the image and at least the minimum size.
    static func rect(from start: CGPoint, to end: CGPoint) -> CGRect {
        let clamp = { (value: CGFloat) in min(max(value, 0), 1) }
        let a = CGPoint(x: clamp(start.x), y: clamp(start.y))
        let b = CGPoint(x: clamp(end.x), y: clamp(end.y))
        var x = min(a.x, b.x)
        var y = min(a.y, b.y)
        let width = max(abs(a.x - b.x), minimumSize)
        let height = max(abs(a.y - b.y), minimumSize)
        x = min(x, 1 - width)
        y = min(y, 1 - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}
