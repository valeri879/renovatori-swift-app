import SwiftUI

/// Step 2 of the AI design: the chosen file in short, then the room (not for a plan), the style and the
/// user's own prompt, each on its own card.
struct AIDesignParametersView: View {
    @Bindable var model: AIDesignViewModel
    let config: AIDesignConfig
    var isPromptFocused: FocusState<Bool>.Binding
    let onChangeFile: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            sourceSummary

            if model.source?.isPlan != true {
                VStack(alignment: .leading, spacing: 14) {
                    AIDesignSectionHeader(title: "ოთახი", systemImage: "square.split.bottomrightquarter", colors: [.teal, .blue], required: true)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                        ForEach(config.rooms, id: \.key) { room in
                            RoomChip(name: room.name, systemImage: Self.icon(room: room.key), isSelected: model.room == room.key) {
                                model.room = room.key
                            }
                        }
                    }
                }
                .aiDesignCard()
            }

            VStack(alignment: .leading, spacing: 14) {
                AIDesignSectionHeader(title: "სტილი", systemImage: "paintpalette.fill", colors: [.orange, .pink], required: true)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(config.styles, id: \.key) { style in
                        StyleCard(
                            title: Text(style.name),
                            imageURL: config.demoImage(room: exampleRoom, style: style.key)?.url,
                            bundledImage: UIImage(named: "ai-style-\(style.key).jpg"),
                            systemImage: "paintbrush.pointed",
                            isSelected: model.style == style.key
                        ) {
                            model.style = style.key
                        }
                    }
                    StyleCard(
                        title: Text("მხოლოდ ჩემი პრომპტი"),
                        imageURL: nil,
                        bundledImage: nil,
                        systemImage: "text.quote",
                        isSelected: model.style == config.customStyleKey
                    ) {
                        model.style = config.customStyleKey
                    }
                }
                if let note = styleNote {
                    Label(note, systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .aiDesignCard()
            .animation(.snappy, value: model.style)

            VStack(alignment: .leading, spacing: 12) {
                AIDesignSectionHeader(
                    title: "საკუთარი პრომპტი",
                    systemImage: "text.bubble.fill",
                    colors: [.purple, .indigo],
                    required: model.style == config.customStyleKey
                )
                VStack(alignment: .trailing, spacing: 6) {
                    TextField("მაგ.: ღია ფერები, ხის იატაკი, მწვანე აქცენტები", text: $model.prompt, axis: .vertical)
                        .lineLimit(3...8)
                        .focused(isPromptFocused)
                    Text(verbatim: "\(model.prompt.count) / \(config.maxPromptLength)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(model.prompt.count > config.maxPromptLength ? .red : .secondary)
                }
                .padding(12)
                .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isPromptFocused.wrappedValue ? Color.accentColor : Color(.separator).opacity(0.5), lineWidth: isPromptFocused.wrappedValue ? 1.5 : 1)
                )
                .animation(.snappy, value: isPromptFocused.wrappedValue)
            }
            .aiDesignCard()
        }
    }

    /// The example images are per room; a plan (no room) shows the living room's.
    private var exampleRoom: String {
        model.source?.isPlan == true ? "living" : model.room
    }

    private var styleNote: String? {
        if let note = config.style(model.style)?.note, !note.isEmpty { return note }
        if model.style == config.customStyleKey { return L("დიზაინი შეიქმნება მხოლოდ თქვენი პრომპტით.") }
        return nil
    }

    /// The picked file in one row, with a way back to step 1.
    private var sourceSummary: some View {
        HStack(spacing: 12) {
            Group {
                if let image = model.previewImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(.tertiarySystemFill)
                }
            }
            .frame(width: 60, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(model.source?.isPlan == true ? "ბინის გეგმა" : "ოთახის ფოტო")
                    .font(.subheadline.weight(.semibold))
                Text(model.selection == AIDesignSelection.whole ? "მთლიანი გამოსახულება" : "მონიშნული არე")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button("შეცვლა", action: onChangeFile)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .disabled(model.phase.isBusy)
        }
        .aiDesignCard()
    }

    static func icon(room: String) -> String {
        switch room {
        case "living": "sofa.fill"
        case "studio": "house.fill"
        case "bedroom": "bed.double.fill"
        case "kitchen": "fork.knife"
        case "hall": "door.left.hand.open"
        case "bathroom": "bathtub.fill"
        default: "square.dashed"
        }
    }
}

/// A room to choose: icon over the name, tinted when selected.
private struct RoomChip: View {
    let name: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                Text(name)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .padding(.horizontal, 6)
            .background(
                isSelected ? Color.accentColor.opacity(0.12) : Color(.systemBackground),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .animation(.snappy, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A style to choose: its example image (the website's for this room, else the bundled thumbnail) with the
/// name underneath on a plain card; a blue border and check mark when selected.
private struct StyleCard: View {
    let title: Text
    let imageURL: URL?
    let bundledImage: UIImage?
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .aspectRatio(3 / 2, contentMode: .fit)
                    .overlay { artwork }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor)
                                .padding(6)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }

                title
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 4)
            }
            .padding(6)
            .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle())
        .animation(.snappy, value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var artwork: some View {
        if let imageURL {
            AsyncImage(url: imageURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    fallback
                }
            }
        } else {
            fallback
        }
    }

    @ViewBuilder
    private var fallback: some View {
        if let bundledImage {
            Image(uiImage: bundledImage)
                .resizable()
                .scaledToFill()
        } else {
            Color(.tertiarySystemFill)
                .overlay {
                    Image(systemName: systemImage)
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
        }
    }
}

/// Shrinks a tile a little while it is pressed.
struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
