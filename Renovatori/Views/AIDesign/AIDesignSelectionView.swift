import SwiftUI

/// The server's preview of the picked file with the area to redesign: drag across it, or tap two opposite
/// corners (like the website). The rectangle stays inside the image and is at least 2.5% on each side.
struct AIDesignSelectionView: View {
    let image: UIImage
    @Binding var selection: CGRect
    var isEnabled = true

    /// The first corner after one tap; the second tap completes the rectangle.
    @State private var pendingCorner: CGPoint?
    @State private var dragStart: CGPoint?

    private var isWhole: Bool { selection == AIDesignSelection.whole }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .overlay {
                    GeometryReader { proxy in
                        let size = proxy.size
                        ZStack(alignment: .topLeading) {
                            if !isWhole {
                                dimming(in: size)
                                Rectangle()
                                    .strokeBorder(Color.accentColor, lineWidth: 2)
                                    .frame(width: selection.width * size.width, height: selection.height * size.height)
                                    .offset(x: selection.minX * size.width, y: selection.minY * size.height)
                            }
                            if let pendingCorner {
                                Circle()
                                    .fill(Color.accentColor)
                                    .frame(width: 12, height: 12)
                                    .offset(x: pendingCorner.x * size.width - 6, y: pendingCorner.y * size.height - 6)
                            }
                        }
                        .contentShape(Rectangle())
                        .gesture(dragGesture(in: size), including: isEnabled ? .all : .none)
                        .simultaneousGesture(tapGesture(in: size), including: isEnabled ? .all : .none)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel("ატვირთული გეგმა ან ფოტო. მონიშვნის არე.")

            Text(status)
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack {
                Button("მთლიანი გამოსახულების გამოყენება") {
                    pendingCorner = nil
                    selection = AIDesignSelection.whole
                }
                .font(.footnote)
                Spacer()
                Button("მონიშვნის გასუფთავება") {
                    pendingCorner = nil
                    selection = AIDesignSelection.whole
                }
                .font(.footnote)
                .disabled(isWhole && pendingCorner == nil)
            }
            .buttonStyle(.borderless)
            .disabled(!isEnabled)
        }
    }

    private var status: LocalizedStringKey {
        if pendingCorner != nil {
            return "ახლა მონიშნეთ არის მოპირდაპირე კუთხე."
        }
        if isWhole {
            return "არჩეულია მთლიანი გამოსახულება. სურვილის შემთხვევაში მონიშნეთ სასურველი არე — გადაატარეთ თითი ან შეეხეთ ორ მოპირდაპირე კუთხეს."
        }
        return "არე მონიშნულია. ახალი არისთვის ხელახლა გადაატარეთ თითი."
    }

    /// Darkens the image outside the selected area.
    private func dimming(in size: CGSize) -> some View {
        Path { path in
            path.addRect(CGRect(origin: .zero, size: size))
            path.addRect(CGRect(
                x: selection.minX * size.width, y: selection.minY * size.height,
                width: selection.width * size.width, height: selection.height * size.height
            ))
        }
        .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
        .allowsHitTesting(false)
    }

    private func normalized(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: point.x / max(size.width, 1), y: point.y / max(size.height, 1))
    }

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                pendingCorner = nil
                let start = dragStart ?? normalized(value.startLocation, in: size)
                dragStart = start
                selection = AIDesignSelection.rect(from: start, to: normalized(value.location, in: size))
            }
            .onEnded { _ in
                dragStart = nil
            }
    }

    private func tapGesture(in size: CGSize) -> some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                let point = normalized(value.location, in: size)
                if let first = pendingCorner {
                    selection = AIDesignSelection.rect(from: first, to: point)
                    pendingCorner = nil
                } else {
                    pendingCorner = point
                }
            }
    }
}

#Preview {
    @Previewable @State var selection = CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.4)
    AIDesignSelectionView(image: UIImage(named: "cover.jpg") ?? UIImage(systemName: "photo")!, selection: $selection)
        .padding()
}
