import SwiftUI

/// The four steps of the AI design flow: choose the file, set the design, wait for the generation, see the result.
enum AIDesignStep: Int, CaseIterable, Comparable {
    case file = 1
    case parameters
    case progress
    case result

    var title: LocalizedStringKey {
        switch self {
        case .file: "ფაილი"
        case .parameters: "პარამეტრები"
        case .progress: "გენერაცია"
        case .result: "შედეგი"
        }
    }

    static func < (lhs: AIDesignStep, rhs: AIDesignStep) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Numbered circles joined by a line that fills up to the current step. Earlier steps can be tapped to go back.
struct AIDesignStepIndicator: View {
    let current: AIDesignStep
    let canSelect: (AIDesignStep) -> Bool
    let onSelect: (AIDesignStep) -> Void

    private let circleSize: CGFloat = 32

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(AIDesignStep.allCases, id: \.self) { step in
                VStack(spacing: 6) {
                    circle(step)
                    Text(step.title)
                        .font(.caption2.weight(step == current ? .semibold : .regular))
                        .foregroundStyle(step <= current ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { onSelect(step) }
                .allowsHitTesting(canSelect(step))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(step == current ? .isSelected : [])
                .accessibilityAddTraits(canSelect(step) ? .isButton : [])
            }
        }
        .background(alignment: .top) {
            GeometryReader { proxy in
                let column = proxy.size.width / CGFloat(AIDesignStep.allCases.count)
                let start = column / 2
                let full = proxy.size.width - column
                let filled = full * CGFloat(current.rawValue - 1) / CGFloat(AIDesignStep.allCases.count - 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                        .frame(width: full, height: 3)
                    Capsule().fill(Color.accentColor)
                        .frame(width: filled, height: 3)
                }
                .offset(x: start, y: circleSize / 2 - 1.5)
            }
        }
        .animation(.snappy, value: current)
    }

    private func circle(_ step: AIDesignStep) -> some View {
        ZStack {
            Circle()
                .fill(step <= current ? Color.accentColor : Color(.secondarySystemBackground))
            if step < current {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
            } else {
                Text(verbatim: "\(step.rawValue)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(step == current ? .white : .secondary)
            }
        }
        .frame(width: circleSize, height: circleSize)
        .background(
            Circle()
                .fill(Color.accentColor.opacity(step == current ? 0.2 : 0))
                .padding(-5)
        )
    }
}

/// A section title with a small gradient icon, used by every step's cards.
struct AIDesignSectionHeader: View {
    let title: LocalizedStringKey
    let systemImage: String
    var colors: [Color] = [.blue, .indigo]
    var required = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
            Text(title)
                .font(.headline)
            if required {
                Text(verbatim: "*")
                    .font(.headline)
                    .foregroundStyle(.red)
            }
        }
    }
}

/// The AI design screen's indigo → purple → pink accent (the progress backdrop, the sign-in card, chips).
enum AIDesignTheme {
    static let colors: [Color] = [.indigo, .purple, .pink]

    static var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// A capsule choice (a room, a style) that fills with the AI gradient when selected.
struct AIDesignChip: View {
    let title: String
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.footnote.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background {
                if isSelected {
                    Capsule().fill(AIDesignTheme.gradient)
                } else {
                    Capsule().fill(Color(.tertiarySystemFill))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.snappy, value: isSelected)
    }
}

extension View {
    /// The rounded grey card every block of the AI design screen sits on.
    func aiDesignCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Upload → generation → result while the job runs: the picked image blurred behind a pulsing icon and the
/// elapsed time, then a checklist of the stages.
struct AIDesignProgressView: View {
    let phase: AIDesignViewModel.Phase
    var preview: UIImage?

    private var isUploading: Bool {
        if case .uploading = phase { return true }
        return false
    }

    private var startedAt: Date? {
        if case .generating(_, let startedAt) = phase { return startedAt }
        return nil
    }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                backdrop
                VStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.white)
                        .symbolEffect(.pulse, options: .repeating)
                    Text(isUploading ? "ფაილი იტვირთება…" : "რენოვატორი ამუშავებს თქვენს დიზაინს…")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    if let startedAt {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(verbatim: Self.elapsed(context.date.timeIntervalSince(startedAt)))
                                .font(.subheadline.monospacedDigit().weight(.medium))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
                .padding()
            }
            .frame(height: 230)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                stage("ფაილის ატვირთვა", state: isUploading ? .active : .done)
                stage("დიზაინის გენერაცია", state: isUploading ? .pending : .active)
                stage("შედეგის მომზადება", state: .pending)
            }

            if !isUploading {
                Label("გენერაციას შეიძლება რამდენიმე წუთი დასჭირდეს. შეგიძლიათ დახუროთ აპი — შედეგი შემდეგ ჯერზე გამოჩნდება.", systemImage: "clock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var backdrop: some View {
        if let preview {
            Image(uiImage: preview)
                .resizable()
                .scaledToFill()
                .frame(height: 230)
                .frame(maxWidth: .infinity)
                .clipped()
                .blur(radius: 10)
                .overlay(Color.black.opacity(0.4))
        } else {
            LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private enum StageState { case done, active, pending }

    private func stage(_ title: LocalizedStringKey, state: StageState) -> some View {
        HStack(spacing: 12) {
            Group {
                switch state {
                case .done:
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .active:
                    ProgressView()
                        .controlSize(.small)
                case .pending:
                    Image(systemName: "circle")
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.title3)
            .frame(width: 24, height: 24)
            Text(title)
                .font(.subheadline.weight(state == .active ? .semibold : .regular))
                .foregroundStyle(state == .pending ? .secondary : .primary)
        }
        .padding(.vertical, 6)
    }

    private static func elapsed(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds), 0)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
