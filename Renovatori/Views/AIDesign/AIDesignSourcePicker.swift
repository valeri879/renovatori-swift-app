import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Picks the file the AI design starts from: a photo from the library (HEIC, PNG or JPEG, always sent as
/// JPEG) or a PDF / JPEG from Files. Then, for a JPEG, whether it is a room photo or a floor plan, and for a
/// PDF, which page to open.
struct AIDesignSourcePicker: View {
    let model: AIDesignViewModel

    @State private var photoItem: PhotosPickerItem?
    @State private var isImportingFile = false
    @State private var isReading = false
    @State private var pdfPage = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    SourceTile(
                        systemImage: "photo.on.rectangle.angled",
                        title: "ფოტოს არჩევა",
                        subtitle: "გალერეიდან",
                        colors: [.orange, .pink]
                    )
                }
                .buttonStyle(PressScaleButtonStyle())

                Button {
                    isImportingFile = true
                } label: {
                    SourceTile(
                        systemImage: "doc.richtext",
                        title: "PDF ან JPG ფაილი",
                        subtitle: "Files აპიდან",
                        colors: [.blue, .indigo]
                    )
                }
                .buttonStyle(PressScaleButtonStyle())
            }
            .fixedSize(horizontal: false, vertical: true)
            .disabled(isReading || model.isPreparingSource || model.phase.isBusy)

            HStack(spacing: 6) {
                FormatChip(text: Text(verbatim: "PDF"))
                FormatChip(text: Text(verbatim: "JPG"))
                FormatChip(text: Text("15 მბ-მდე"))
                Spacer(minLength: 0)
            }
            Label("ფოტო JPEG-ად გაიგზავნება.", systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let source = model.source {
                if source.isPDF {
                    HStack {
                        Stepper(value: $pdfPage, in: 1...100) {
                            Text("PDF-ის გვერდი: \(pdfPage)")
                        }
                        Button("გვერდის გახსნა") {
                            Task { await model.setPDFPage(pdfPage) }
                        }
                        .secondaryButtonStyle()
                        .disabled(model.isPreparingSource || model.phase.isBusy)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("JPG ფაილის ტიპი")
                            .font(.subheadline.weight(.semibold))
                        Picker("JPG ფაილის ტიპი", selection: jpegKind) {
                            Text("ოთახის ფოტო").tag(false)
                            Text("ბინის გეგმა").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .disabled(model.phase.isBusy)
                        Text(source.isPlan ? "ბინის გეგმაა არჩეული. დაგენერირდება მთლიანი ბინა." : "ოთახის ფოტოა არჩეული.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if isReading || model.isPreparingSource {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(model.source?.isPDF == true ? "იტვირთება PDF-ის გვერდი \(pdfPage)…" : "იტვირთება გამოსახულება…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await loadPhoto(item) }
        }
        .fileImporter(isPresented: $isImportingFile, allowedContentTypes: [.pdf, .jpeg]) { result in
            Task { await importFile(result) }
        }
    }

    private var jpegKind: Binding<Bool> {
        Binding {
            model.source?.isPlan ?? false
        } set: { isPlan in
            model.setJPEGKind(plan: isPlan)
        }
    }

    private var maxBytes: Int { model.config?.maxFileBytes ?? 15 * 1024 * 1024 }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        isReading = true
        defer {
            isReading = false
            photoItem = nil
        }
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            model.reportSourceError(L("ფოტო ვერ გაიხსნა. სცადეთ სხვა ფოტო."))
            return
        }
        await useImage(data)
    }

    private func importFile(_ result: Result<URL, Error>) async {
        guard case .success(let url) = result else { return }
        isReading = true
        defer { isReading = false }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            model.reportSourceError(L("ფაილი ვერ გაიხსნა."))
            return
        }
        if data.starts(with: Data("%PDF-".utf8)) {
            guard data.count <= maxBytes else {
                model.reportSourceError(L("ატვირთეთ ერთი PDF ან JPG ფაილი, 15 მბ-მდე."))
                return
            }
            pdfPage = 1
            await model.setSource(.planPDF(data: data, page: 1))
        } else {
            await useImage(data)
        }
    }

    /// Any image becomes an upright JPEG of at most 4000 px on its long side and under the size limit.
    private func useImage(_ data: Data) async {
        let limit = maxBytes
        let jpeg = await Task.detached(priority: .userInitiated) {
            AIDesignImageProcessing.uploadJPEG(from: data, maxBytes: limit)
        }.value
        guard let jpeg else {
            model.reportSourceError(L("ფოტო ვერ გაიხსნა. სცადეთ სხვა ფოტო."))
            return
        }
        let keepsPlan = model.source.map { $0.isPlan && !$0.isPDF } ?? false
        await model.setSource(keepsPlan ? .planImage(jpeg: jpeg) : .photo(jpeg: jpeg))
    }
}

/// One way to add the file: a gradient icon, a title and where it comes from, on a dashed drop-zone card.
private struct SourceTile: View {
    let systemImage: String
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey
    let colors: [Color]

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .shadow(color: colors.last?.opacity(0.35) ?? .clear, radius: 6, y: 3)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(colors.first ?? .accentColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    (colors.first ?? .accentColor).opacity(0.35),
                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .opacity(isEnabled ? 1 : 0.5)
    }
}

/// A small capsule naming an accepted format or the size limit.
private struct FormatChip: View {
    let text: Text

    var body: some View {
        text
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(.tertiarySystemFill), in: Capsule())
    }
}

/// Turns a picked image (HEIC, PNG, JPEG) into the JPEG the server accepts.
enum AIDesignImageProcessing {
    /// Longest side sent to the server; the server works at 1600 px, so more only costs upload time.
    static let maxPixelSize = 4000

    /// An upright JPEG of at most `maxPixelSize` px, at quality 0.9 (0.8, then 0.7 when that is over `maxBytes`).
    static func uploadJPEG(from data: Data, maxBytes: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Applies the EXIF orientation, so the pixels are upright like the preview.
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let uiImage = UIImage(cgImage: image)
        for quality in [0.9, 0.8, 0.7] {
            if let jpeg = uiImage.jpegData(compressionQuality: quality), jpeg.count <= maxBytes {
                return jpeg
            }
        }
        return nil
    }
}
