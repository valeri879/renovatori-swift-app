import SwiftUI

/// Two pictures of the same room stacked on each other, split by a white line with a round handle: drag it
/// (or tap anywhere) to compare the room before and after. Like the website's hero comparison.
///
/// Only a sideways drag moves the line, so the page still scrolls when a vertical swipe starts on the picture.
struct BeforeAfterSlider: View {
    let before: Image
    let after: Image
    /// Width ÷ height of the frame; both pictures fill it.
    var aspectRatio: CGFloat = 3 / 2
    var cornerRadius: CGFloat = 24
    /// Moves the line left and right once on appear, to show that it can be dragged.
    var hintsOnAppear = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Share of the width showing the "before" picture, from the left.
    @State private var position: CGFloat = 0.5
    @State private var isDragging = false
    @State private var hasHinted = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let x = size.width * position

            ZStack(alignment: .topLeading) {
                after
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()

                before
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: x)
                    }

                labels(width: size.width)

                Rectangle()
                    .fill(.white)
                    .frame(width: 3, height: size.height)
                    .shadow(color: .black.opacity(0.35), radius: 4)
                    .offset(x: x - 1.5)

                handle
                    .position(x: x, y: size.height / 2)
            }
            .contentShape(Rectangle())
            .modifier(SidewaysDrag(onChanged: { location in
                isDragging = true
                position = clamp(location / size.width)
            }, onEnded: {
                isDragging = false
            }))
            .onTapGesture(coordinateSpace: .local) { location in
                withAnimation(.snappy) { position = clamp(location.x / size.width) }
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        )
        .sensoryFeedback(.selection, trigger: position <= 0.02 || position >= 0.98)
        .onAppear(perform: hint)
        .accessibilityElement()
        .accessibilityLabel("ოთახი რემონტამდე და AI დიზაინით")
        .accessibilityValue(Text("მანამდე \(Int((position * 100).rounded()))%"))
        .accessibilityHint("გადაათრიეთ და შეადარეთ")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: position = clamp(position + 0.1)
            case .decrement: position = clamp(position - 0.1)
            @unknown default: break
            }
        }
    }

    private var handle: some View {
        Image(systemName: "chevron.left.chevron.right")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
            .scaleEffect(isDragging ? 1.12 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isDragging)
    }

    /// "მანამდე" top left and "შემდეგ" top right, each fading out as the line covers it.
    private func labels(width: CGFloat) -> some View {
        HStack {
            chip("მანამდე")
                .opacity(position > 0.22 ? 1 : 0)
            Spacer()
            chip("შემდეგ", highlighted: true)
                .opacity(position < 0.78 ? 1 : 0)
        }
        .padding(12)
        .frame(width: width)
        .animation(.easeOut(duration: 0.2), value: position > 0.22)
        .animation(.easeOut(duration: 0.2), value: position < 0.78)
    }

    private func chip(_ title: LocalizedStringKey, highlighted: Bool = false) -> some View {
        HStack(spacing: 4) {
            if highlighted {
                Image(systemName: "sparkles")
            }
            Text(title)
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            if highlighted {
                Capsule().fill(LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .leading, endPoint: .trailing))
            } else {
                Capsule().fill(.black.opacity(0.45))
            }
        }
    }

    /// Once per appearance: a short swing left and right, back to the middle.
    private func hint() {
        guard hintsOnAppear, !hasHinted, !reduceMotion else { return }
        hasHinted = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard !isDragging else { return }
            withAnimation(.easeInOut(duration: 0.55)) { position = 0.28 }
            try? await Task.sleep(for: .milliseconds(600))
            guard !isDragging else { return }
            withAnimation(.easeInOut(duration: 0.75)) { position = 0.72 }
            try? await Task.sleep(for: .milliseconds(800))
            guard !isDragging else { return }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { position = 0.5 }
        }
    }

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 0), 1)
    }
}

/// A drag that reports the finger's x position and leaves vertical swipes to the enclosing scroll view.
///
/// Since iOS 18 a SwiftUI `DragGesture` on a scroll view's content stops the scrolling, so there a UIKit pan
/// that only begins when the finger moves more sideways than up or down does the work. iOS 17 keeps the
/// SwiftUI drag, which runs alongside the scrolling there.
private struct SidewaysDrag: ViewModifier {
    let onChanged: (CGFloat) -> Void
    let onEnded: () -> Void

    @State private var isHorizontal: Bool?

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(SidewaysPan(onChanged: onChanged, onEnded: onEnded))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .local)
                    .onChanged { value in
                        if isHorizontal == nil {
                            isHorizontal = abs(value.translation.width) > abs(value.translation.height)
                        }
                        if isHorizontal == true { onChanged(value.location.x) }
                    }
                    .onEnded { _ in
                        isHorizontal = nil
                        onEnded()
                    }
            )
        }
    }
}

@available(iOS 18.0, *)
private struct SidewaysPan: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed:
            onChanged(context.converter.localLocation.x)
        case .ended, .cancelled, .failed:
            onEnded()
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        /// The enclosing scroll view waits until this pan has failed (at once for a vertical swipe), so a
        /// sideways drag is never taken over by the page's scrolling.
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other.view is UIScrollView && other is UIPanGestureRecognizer
        }
    }
}

#Preview {
    BeforeAfterSlider(before: Image(resource: "ai-hero-before.jpg"), after: Image(resource: "ai-hero-after.jpg"))
        .padding()
}
