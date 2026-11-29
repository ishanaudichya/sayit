import SwiftUI

/// Compact feedback that stays out of the target app's focus chain.
struct BubbleView: View {
    @Environment(AppController.self) private var app

    var body: some View {
        HStack(spacing: 11) {
            indicator
                .frame(width: 36, height: 19)
                .foregroundStyle(signal)
            Rectangle()
                .fill(Theme.hairline)
                .frame(width: 1, height: 16)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .glassEffect(
            .regular.tint(signal.opacity(app.status == .recording ? 0.22 : 0.09)),
            in: .rect(cornerRadius: 14)
        )
        .opacity(app.status == .idle ? 0 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var indicator: some View {
        switch app.status {
        case .recording:
            InputMeter(active: true)
        case .finishing:
            Image(systemName: "text.alignleft")
        case .inserted:
            Image(systemName: "checkmark")
        case .error:
            Image(systemName: "exclamationmark")
        case .idle:
            Color.clear
        }
    }

    private var signal: Color {
        if case .error = app.status { return Theme.coral }
        return Theme.accent
    }

    private var label: String {
        switch app.status {
        case .idle: return ""
        case .recording: return app.handsFree ? "Hands-free" : "Listening"
        case .finishing: return "Preparing text"
        case .inserted: return "Inserted"
        case .error(let message): return message
        }
    }
}

/// The meter reads the audio level directly so only the bars update with the tap.
struct InputMeter: View {
    @Environment(AppController.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var active: Bool
    private let profile: [CGFloat] = [0.35, 0.77, 0.56, 1, 0.7, 0.85, 0.46]

    var body: some View {
        let level = active ? CGFloat(app.audioLevel) : 0
        HStack(spacing: 2.4) {
            ForEach(profile.indices, id: \.self) { index in
                let weight = profile[index]
                Capsule()
                    .frame(width: 2.3, height: 3 + weight * (active ? 3 + level * 13 : 3))
            }
        }
        .frame(height: 19)
        .animation(reduceMotion ? nil : .linear(duration: 0.065), value: level)
        .accessibilityHidden(true)
    }
}
