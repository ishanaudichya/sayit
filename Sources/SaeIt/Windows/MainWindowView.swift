import Combine
import SwiftUI

/// The app window. Runs onboarding on first launch, then becomes the full
/// app shell. Closing it never stops SaeIt — the menu bar agent keeps going.
struct MainWindowView: View {
    @Environment(AppController.self) private var app
    @AppStorage("onboardingComplete") private var onboardingComplete = false
    private let permissionsPoll = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            if onboardingComplete {
                AppShell()
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                OnboardingView {
                    onboardingComplete = true
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            }
        }
        .animation(Theme.spring, value: onboardingComplete)
        .background(Theme.ground)
        .containerBackground(Theme.ground, for: .window)
        .onAppear(perform: app.refreshPermissions)
        .onReceive(permissionsPoll) { _ in app.refreshPermissions() }
    }
}

// MARK: - Shell

struct AppShell: View {
    @Environment(AppController.self) private var app
    @State private var selection: Page? = .home

    enum Page: String, CaseIterable, Identifiable {
        case home, history, dictionary, tryIt, settings

        var id: String { rawValue }

        var title: String {
            switch self {
            case .home: "Dictation"
            case .history: "History"
            case .dictionary: "Dictionary"
            case .tryIt: "Try it"
            case .settings: "Settings"
            }
        }

        var icon: String {
            switch self {
            case .home: "waveform"
            case .history: "clock"
            case .dictionary: "character.book.closed"
            case .tryIt: "text.cursor"
            case .settings: "gearshape"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $selection) { item in
                Label(item.title, systemImage: item.icon)
                    .tag(item)
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top, alignment: .leading) {
                Wordmark(size: 16)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
            .safeAreaInset(edge: .bottom, alignment: .leading) {
                StatusChip(label: statusLabel, color: statusColor)
                    .padding(10)
            }
            .navigationSplitViewColumnWidth(min: 168, ideal: 190, max: 230)
        } detail: {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.ground)
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder
    private var content: some View {
        switch selection ?? .home {
        case .home: HomeView(openPage: { selection = $0 })
        case .history: HistoryView()
        case .dictionary: DictionaryView()
        case .tryIt: TryItView()
        case .settings: SettingsPage()
        }
    }

    private var statusLabel: String {
        switch app.status {
        case .idle:
            guard app.permissions.canArmShortcut else { return "Setup needed" }
            switch app.speechAssets {
            case .preparing: return "Preparing speech"
            case .ready: return "Ready to dictate"
            case .failed: return "Speech setup needed"
            }
        case .recording: return "Listening"
        case .finishing: return "Finishing"
        case .inserted: return "Inserted"
        case .error: return "Dictation paused"
        }
    }

    private var statusColor: Color {
        if case .error = app.status { return Theme.coral }
        return app.permissions.canArmShortcut ? Theme.accent : Theme.textFaint
    }

}

// MARK: - Home

private struct HomeView: View {
    @Environment(AppController.self) private var app
    var openPage: (AppShell.Page) -> Void
    @AppStorage("smartFormattingEnabled") private var smartFormatting = SmartFormatter.defaultEnabled
    @AppStorage("onboardingComplete") private var onboardingComplete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Dictation")
                        .font(Theme.display(35))
                        .tracking(-1.4)
                        .foregroundStyle(Theme.text)
                    Text("Voice input at your cursor, across apps.")
                        .font(Theme.body(14))
                        .foregroundStyle(Theme.textDim)
                }
                captureStation

                if !app.permissions.canArmShortcut || speechNeedsAttention {
                    healthStrip
                }

                recent
            }
            .padding(28)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }

    private var captureStation: some View {
        GlassEffectContainer(spacing: 15) {
            VStack(alignment: .leading, spacing: 26) {
                HStack(spacing: 16) {
                    KeyCap(size: 56)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(captureTitle)
                            .font(.system(size: 23, weight: .semibold))
                        Text("Release Fn to insert what you said.")
                            .font(Theme.body(13))
                            .foregroundStyle(.white.opacity(0.76))
                    }
                    Spacer(minLength: 4)
                    InputMeter(active: app.status == .recording)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                }

                HStack {
                    Label(smartFormatting && SmartFormatter.shared.isAvailable ? "Smart formatting" : "Direct dictation",
                          systemImage: "keyboard")
                        .font(Theme.mono(11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.83))
                    Spacer()
                    if PermissionsModel.usesScopedAppAccess {
                        Button("Choose Apps") { app.permissions.openAppControlSettings() }
                            .buttonStyle(.glass)
                    }
                    Button(app.permissions.canArmShortcut && !speechNeedsAttention ? "Try dictation" : "Open setup") {
                        if app.permissions.canArmShortcut && !speechNeedsAttention {
                            openPage(.tryIt)
                        } else {
                            onboardingComplete = false
                        }
                    }
                        .buttonStyle(.glassProminent)
                        .tint(Color(red: 0.73, green: 0.77, blue: 1.0))
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .glassEffect(.regular.tint(.white.opacity(0.08)), in: .rect(cornerRadius: 21))
        }
        .padding(14)
        .background { GlassBackdrop().clipShape(RoundedRectangle(cornerRadius: 27)) }
        .environment(\.colorScheme, .dark)
    }

    private var speechNeedsAttention: Bool {
        if case .ready = app.speechAssets { return false }
        return true
    }

    private var captureTitle: String {
        switch app.status {
        case .recording: return "Listening"
        case .finishing: return "Preparing text"
        case .inserted: return "Inserted at cursor"
        case .error: return "Hold Fn to try again"
        case .idle: return "Hold Fn to speak"
        }
    }

    private var healthStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Finish setup", systemImage: "checklist")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
            if !app.permissions.microphoneGranted {
                if let actionTitle = app.permissions.microphoneActionTitle {
                    healthRow("Microphone access", actionTitle) { app.permissions.requestMicrophone() }
                } else {
                    Text(app.permissions.microphoneDetail)
                        .font(Theme.body(12.5))
                        .foregroundStyle(Theme.textDim)
                }
            }
            if !PermissionsModel.usesScopedAppAccess && !app.permissions.accessibilityGranted {
                healthRow("Accessibility access", "Open Settings") {
                    app.permissions.openAppControlSettings()
                }
            }
            switch app.speechAssets {
            case .ready: EmptyView()
            case .preparing:
                Text("Preparing the speech model")
                    .font(Theme.body(12.5))
                    .foregroundStyle(Theme.textDim)
            case .failed(let message):
                healthRow(message, "Retry") { app.prepareSpeechAssets() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 16)
    }

    private func healthRow(_ title: String, _ actionTitle: String, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(Theme.body(12.5))
                .foregroundStyle(Theme.text)
            Spacer()
            Button(actionTitle, action: action)
                .buttonStyle(.glass)
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(title: "Recent")
                Spacer()
                if !Store.shared.records.isEmpty {
                    Button("Open history") {
                        openPage(.history)
                    }
                    .buttonStyle(LinkButtonStyle())
                }
            }
            if Store.shared.records.isEmpty {
                HStack(spacing: 10) {
                    Text("Your dictations will appear here.")
                        .font(Theme.body(12))
                        .foregroundStyle(Theme.textFaint)
                }
                .padding(.vertical, 6)
            } else {
                ForEach(Store.shared.records.prefix(3)) { record in
                    HStack(spacing: 10) {
                        Text(record.text)
                            .font(Theme.body(12.5))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Spacer()
                        Text(record.date.formatted(.relative(presentation: .named)))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textFaint)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
    }
}
