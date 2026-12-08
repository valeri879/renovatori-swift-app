import Photos
import SwiftUI

/// Share and "save to Photos" for a finished design, used under the result and in "ჩემი AI პროექტები".
struct AIDesignResultActions: View {
    let id: String
    let jpeg: Data

    @State private var saveState: SaveState = .idle

    private enum SaveState: Equatable {
        case idle, saving, saved, failed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 10) {
                if let file = AIDesignFiles.shareURL(id: id, jpeg: jpeg) {
                    ShareLink(item: file, preview: SharePreview(Text("Renovatori AI დიზაინი"), image: Image(uiImage: UIImage(data: jpeg) ?? UIImage()))) {
                        Label("გაზიარება", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .secondaryButtonStyle()
                }
                Button {
                    Task { await save() }
                } label: {
                    Label(saveState == .saved ? "შენახულია" : "ფოტოებში შენახვა",
                          systemImage: saveState == .saved ? "checkmark" : "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .secondaryButtonStyle()
                .disabled(saveState == .saving || saveState == .saved)
            }
            .controlSize(.large)
            if saveState == .failed {
                Text("ფოტოებში შენახვა ვერ მოხერხდა. ნება დართეთ აპს პარამეტრებში ფოტოების დამატება.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .onChange(of: id) { _, _ in saveState = .idle }
    }

    private func save() async {
        saveState = .saving
        saveState = await AIDesignFiles.saveToPhotos(jpeg: jpeg) ? .saved : .failed
    }
}

/// Files for sharing and saving finished designs, and an in-memory cache of the downloaded images.
enum AIDesignFiles {
    private static let cache = NSCache<NSString, NSData>()

    /// The JPEG as `renovatori-design-<id>.jpg` in the temporary folder, so shared files have a clear name.
    static func shareURL(id: String, jpeg: Data) -> URL? {
        let url = FileManager.default.temporaryDirectory.appending(path: "renovatori-design-\(id).jpg")
        if !FileManager.default.fileExists(atPath: url.path()) {
            guard (try? jpeg.write(to: url, options: .atomic)) != nil else { return nil }
        }
        return url
    }

    /// Adds the JPEG to the photo library (asks for add-only access the first time).
    static func saveToPhotos(jpeg: Data) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpeg, options: nil)
            }
            return true
        } catch {
            return false
        }
    }

    /// A design's JPEG, downloaded once per app run.
    static func image(id: String) async throws -> Data {
        if let cached = cache.object(forKey: id as NSString) {
            return cached as Data
        }
        let data = try await APIClient.shared.sendData(
            Endpoint(method: .get, path: "ai-design/generations/\(id)/image", requiresAuth: true)
        )
        cache.setObject(data as NSData, forKey: id as NSString, cost: data.count)
        return data
    }

    static func remember(id: String, jpeg: Data) {
        cache.setObject(jpeg as NSData, forKey: id as NSString, cost: jpeg.count)
    }
}
