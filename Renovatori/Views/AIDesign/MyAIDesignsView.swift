import SwiftUI

/// "ჩემი AI პროექტები" (the website's /profile/my-ai-projects): the account's finished designs, newest first,
/// in two columns, loading the next page at the end. A design opens full screen with share and save.
struct MyAIDesignsView: View {
    @Environment(\.appNavigation) private var navigation
    @StateObject private var list = PagedList<AIDesignItem>(path: "ai-design/designs", requiresAuth: true)
    @State private var openedDesign: AIDesignItem?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        content
            .navigationTitle("ჩემი AI პროექტები")
            .navigationBarTitleDisplayMode(.inline)
            // Reloads on every appearance, so designs made after "AI დიზაინის შექმნა" show on the way back.
            // The shown cards stay until page 1 arrives.
            .task { await list.reload() }
            .fullScreenCover(item: $openedDesign) { design in
                AIDesignDetailView(design: design)
            }
    }

    @ViewBuilder
    private var content: some View {
        if list.items.isEmpty {
            if let error = list.error {
                ErrorStateView(error: error) { await list.reload() }
            } else if list.isEmpty {
                ContentUnavailableView {
                    Label("ჩემი AI პროექტები", systemImage: "wand.and.stars")
                } description: {
                    Text("აქ გამოჩნდება შენ მიერ გენერირებული დიზაინები.")
                } actions: {
                    Button("AI დიზაინის შექმნა") { navigation.open(.aiDesign) }
                        .primaryButtonStyle()
                }
            } else {
                ProgressView()
            }
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(list.items) { design in
                        Button {
                            openedDesign = design
                        } label: {
                            AIDesignCard(design: design)
                        }
                        .buttonStyle(.plain)
                        .task { await list.loadMoreIfNeeded(after: design) }
                    }
                }
                .padding()
                if list.hasNext {
                    PageLoadingFooter()
                }
            }
            .refreshable { await list.reload() }
        }
    }
}

/// One design in the grid: the image, room, style and date.
private struct AIDesignCard: View {
    let design: AIDesignItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AIDesignThumbnail(id: design.id)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Text(design.roomName)
                .font(.subheadline.bold())
                .lineLimit(1)
            Text(design.styleName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(design.createdAt, format: .dateTime.day().month().year())
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}

/// A design's JPEG, downloaded with the account's token and kept in memory for the app run.
private struct AIDesignThumbnail: View {
    let id: String
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Color(.secondarySystemFill)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if failed {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                } else {
                    ProgressView()
                }
            }
            .clipped()
            .task(id: id) {
                guard image == nil else { return }
                do {
                    let data = try await AIDesignFiles.image(id: id)
                    image = UIImage(data: data)
                    failed = image == nil
                } catch {
                    failed = true
                }
            }
    }
}

/// A design full screen, with share and "save to Photos".
private struct AIDesignDetailView: View {
    let design: AIDesignItem
    @Environment(\.dismiss) private var dismiss
    @State private var jpeg: Data?
    @State private var error: APIError?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let jpeg, let image = UIImage(data: jpeg) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text("\(design.roomName) · \(design.styleName)")
                            .font(.headline)
                        Text(design.createdAt, format: .dateTime.day().month().year().hour().minute())
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        AIDesignResultActions(id: design.id, jpeg: jpeg)
                    } else if let error {
                        ErrorStateView(error: error) { await load() }
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                }
                .padding()
            }
            .navigationTitle("AI დიზაინი")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("დახურვა") { dismiss() }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            jpeg = try await AIDesignFiles.image(id: design.id)
            error = nil
        } catch let apiError as APIError {
            error = apiError
        } catch {
            self.error = .network
        }
    }
}

#Preview {
    NavigationStack {
        MyAIDesignsView()
    }
}
