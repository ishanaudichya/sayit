import SwiftUI

struct OnboardingView: View {
    @Environment(AppController.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var practiceFocused: Bool

    var onFinished: () -> Void

    private enum Step: Int, CaseIterable {
        case welcome, setup, practice

        var title: String {
            switch self {
            case .welcome: "Welcome"
            case .setup: "Mac setup"
            case .practice: "First dictation"
            }
        }

        var icon: String {
            switch self {
            case .welcome: "waveform"
            case .setup: "switch.2"
            case .practice: "text.cursor"
            }
        }
    }

    @State private var step: Step = .welcome
    @State private var practiceText = ""
    @State private var dictationBaseline = 0

    var body: some View {
        HStack(spacing: 0) {
            progressRail
                .frame(width: 290)
            VStack(spacing: 0) {
                GeometryReader { available in
                    ScrollView {
                        stageContent
                            .padding(.horizontal, 34)
                            .padding(.vertical, 27)
                            .frame(maxWidth: 665, alignment: .leading)
                            .frame(maxWidth: .infinity, minHeight: available.size.height)
                            .id(step)
                            .transition(.opacity)
                    }
                }
                footer
            }
            .background(Theme.ground)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: step)
        .onChange(of: step) { _, next in
            if next == .practice {
                dictationBaseline = Store.shared.lifetimeDictations
                practiceText = ""
            }
        }
    }

    private var progressRail: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 5) {
                BrandMark(size: 30)
                Text("SaeIt")
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundStyle(.white)

            Spacer(minLength: 24)

            BrandMark(size: 134)
                .padding(8)
                .glassEffect(.regular.tint(.white.opacity(0.09)), in: .rect(cornerRadius: 35))
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)

            Spacer(minLength: 24)

            GlassEffectContainer(spacing: 1) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Step.allCases, id: \.rawValue) { item in
                        progressRow(item)
                    }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background { GlassBackdrop() }
        .environment(\.colorScheme, .dark)
    }

    private func progressRow(_ item: Step) -> some View {
        let current = item == step
        let completed = item.rawValue < step.rawValue
        return Label(item.title, systemImage: completed ? "checkmark" : item.icon)
            .font(.system(size: 13, weight: current ? .semibold : .medium))
            .foregroundStyle(.white.opacity(current ? 1 : 0.78))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 13)
            .frame(height: 37)
            .glassEffect(current ? .regular.tint(.white.opacity(0.14)) : .identity, in: .capsule)
            .accessibilityAddTraits(current ? .isSelected : [])
    }

    @ViewBuilder
    private var stageContent: some View {
        switch step {
        case .welcome: welcome
        case .setup: setup
        case .practice: practice
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 25) {
            heading(
                "Talk to your Mac.",
                "Hold Fn in a search box, prompt, message, or document. Speak, then release to insert text at your cursor."
            )

            HStack(spacing: 7) {
                flowStep("Hold Fn", detail: "In a text field") {
                    KeyCap(size: 42)
                }
                flowConnector
                flowStep("Speak", detail: "On-device speech") {
                    Image(systemName: "waveform")
                }
                flowConnector
                flowStep("Release", detail: "Text at your cursor") {
                    Image(systemName: "text.cursor")
                }
            }
            .foregroundStyle(.white)
            .padding(.vertical, 17)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .glassEffect(.regular.tint(.white.opacity(0.10)), in: .rect(cornerRadius: 20))
            .padding(13)
            .background {
                GlassBackdrop().clipShape(RoundedRectangle(cornerRadius: 24))
            }
            .environment(\.colorScheme, .dark)

            Label("Speech stays on this Mac after the language model is installed.", systemImage: "lock.shield")
                .font(Theme.body(13))
                .foregroundStyle(Theme.textDim)
        }
    }

    private func flowStep<Icon: View>(
        _ title: String, detail: String, @ViewBuilder icon: () -> Icon
    ) -> some View {
        VStack(spacing: 6) {
            icon()
                .font(.system(size: 23, weight: .medium))
                .frame(height: 42)
                .accessibilityHidden(true)
            Text(title).font(Theme.title(13))
            Text(detail)
                .font(Theme.body(11))
                .foregroundStyle(.white.opacity(0.78))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var flowConnector: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.white.opacity(0.58))
            .accessibilityHidden(true)
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 17) {
            heading("Set up voice input.", "Get the microphone and speech model ready for your first dictation.")
            setupProgress
            VStack(spacing: 0) {
                setupRow(
                    "Microphone", icon: "mic", detail: app.permissions.microphoneDetail,
                    ready: app.permissions.microphoneGranted, actionTitle: app.permissions.microphoneActionTitle
                ) { app.permissions.requestMicrophone() }
                Divider()
                appControlRow
                Divider()
                languageRow
                Divider()
                setupRow(
                    "Fn shortcut", icon: "keyboard", detail: "If macOS intercepts Fn, set “Press 🌐 key to” to “Do Nothing.”",
                    ready: app.permissions.fnKeyConfigured, actionTitle: "Keyboard Settings"
                ) { app.permissions.openKeyboardSettings() }
            }
        }
    }

    @ViewBuilder
    private var appControlRow: some View {
        if PermissionsModel.usesScopedAppAccess {
            setupRow(
                "Dictation in other apps", icon: "macwindow.badge.plus",
                detail: "In System & App Protection Override, add SaeIt with +. Pick Choose Apps and select where you want to dictate. Leave the full override off."
            ) {
                Button("Open Settings") { app.permissions.openAppControlSettings() }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .accessibilityLabel("Open per-app control settings")
            }
        } else {
            setupRow(
                "Accessibility", icon: "accessibility",
                detail: "Detect Fn and paste into the active app. If SaeIt is missing in Settings, add it with +.",
                ready: app.permissions.accessibilityGranted, actionTitle: "Open Settings"
            ) {
                app.permissions.openAppControlSettings()
            }
        }
    }

    private var setupProgress: some View {
        var required = [app.permissions.microphoneGranted, speechModelReady]
        if !PermissionsModel.usesScopedAppAccess { required.append(app.permissions.accessibilityGranted) }
        let complete = required.filter { $0 }.count
        return ProgressView(value: Double(complete), total: Double(required.count)) {
            Text("Setup progress")
                .font(Theme.title(12))
        } currentValueLabel: {
            Text("\(complete) of \(required.count) ready")
                .font(Theme.mono(11, weight: .medium))
                .foregroundStyle(Theme.textDim)
        }
        .tint(Theme.accent)
    }

    @ViewBuilder
    private var languageRow: some View {
        switch app.speechAssets {
        case .preparing:
            setupRow("Speech model", icon: "waveform", detail: "Preparing the language model on this Mac.") {
                ProgressView().controlSize(.small).accessibilityLabel("Preparing speech model")
            }
        case .ready(let language):
            setupRow("Speech model", icon: "waveform", detail: "\(language) is ready for offline dictation.") {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Ready")
            }
        case .failed(let message):
            setupRow("Speech model", icon: "waveform", detail: message, ready: false, actionTitle: "Retry") {
                app.prepareSpeechAssets()
            }
        }
    }

    private func setupRow(
        _ title: String, icon: String, detail: String, ready: Bool, actionTitle: String?,
        action: @escaping () -> Void
    ) -> some View {
        setupRow(title, icon: icon, detail: detail) {
            if ready {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Ready")
            } else if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .accessibilityLabel("\(actionTitle) for \(title)")
            } else {
                Image(systemName: "lock.circle")
                    .foregroundStyle(Theme.textDim)
                    .accessibilityLabel("Restricted")
            }
        }
    }

    private func setupRow<Trailing: View>(
        _ title: String, icon: String, detail: String, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.title(13))
                Text(detail)
                    .font(Theme.body(12))
                    .foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 10)
            trailing()
        }
        .padding(.vertical, 11)
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 19) {
            heading(
                "Your first dictation.",
                "Click in the field, hold Fn, and say “Remind me to bring my headphones.” Then release Fn."
            )

            ZStack(alignment: .topLeading) {
                TextEditor(text: $practiceText)
                    .font(Theme.body(15))
                    .foregroundStyle(Theme.text)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .focused($practiceFocused)
                    .accessibilityLabel("Practice dictation")
                if practiceText.isEmpty && !practiceFocused {
                    Text("Your words will appear here")
                        .font(Theme.body(15))
                        .foregroundStyle(Theme.textDim)
                        .padding(.top, 10)
                        .padding(.leading, 13)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 126)
            .well(focused: practiceFocused)

            HStack(spacing: 9) {
                if hasDictated {
                    Label("Text received. You’re ready.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                } else {
                    InputMeter(active: app.status == .recording)
                        .foregroundStyle(Theme.accent)
                    Text(practiceStatus)
                        .foregroundStyle(Theme.textDim)
                }
            }
            .font(Theme.body(13))
            .onChange(of: hasDictated) { _, completed in
                if completed { AccessibilityNotification.Announcement("Text received. You’re ready.").post() }
            }
            if PermissionsModel.usesScopedAppAccess {
                Text("You can practice here with Microphone access. For other apps, select the destinations in Choose Apps.")
                    .font(Theme.body(12))
                    .foregroundStyle(Theme.textDim)
            }
        }
    }

    private var practiceStatus: String {
        switch app.status {
        case .idle: "Waiting for dictation"
        case .recording: "Listening"
        case .finishing: "Preparing your text"
        case .inserted: "Text sent to the field"
        case .error(let message): message
        }
    }

    private func heading(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.display(38))
                .tracking(-1.7)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(Theme.body(14))
                .foregroundStyle(Theme.textDim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.text)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button("Set up later", action: onFinished)
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.textDim)
                    Spacer()
                    if step != .welcome {
                        Button("Back") { move(-1) }
                            .buttonStyle(.glass)
                    }
                    Button(nextTitle) {
                        if step == .practice { onFinished() } else { move(1) }
                    }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.accent)
                    .disabled(!canContinue)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 34)
            .padding(.vertical, 17)
            .frame(maxWidth: 665)
            .frame(maxWidth: .infinity)
        }
    }

    private var nextTitle: String {
        switch step {
        case .welcome: "Set up SaeIt"
        case .setup: "Try dictation"
        case .practice: "Finish setup"
        }
    }

    private var hasDictated: Bool {
        Store.shared.lifetimeDictations > dictationBaseline
            && !practiceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canContinue: Bool {
        switch step {
        case .welcome: return true
        case .setup: return app.permissions.canArmShortcut && speechModelReady
        case .practice: return hasDictated
        }
    }

    private func move(_ offset: Int) {
        if let next = Step(rawValue: step.rawValue + offset) { step = next }
    }

    private var speechModelReady: Bool {
        if case .ready = app.speechAssets { return true }
        return false
    }
}
