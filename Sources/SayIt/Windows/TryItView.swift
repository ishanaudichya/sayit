import SwiftUI

/// Lets people practice a real dictation without switching to another app.
struct TryItView: View {
    @Environment(AppController.self) private var app
    @FocusState private var isFocused: Bool
    @AppStorage("onboardingComplete") private var onboardingComplete = false
    @State private var scratch = ""
    @State private var example = Example.search

    private enum Example: String, CaseIterable, Identifiable {
        case search = "Search"
        case prompt = "Prompt"
        case message = "Message"

        var id: Self { self }

        var phrase: String {
            switch self {
            case .search: "Coffee shops near the train station"
            case .prompt: "Explain when to use a Swift actor"
            case .message: "I’m running ten minutes late. Go ahead and grab a table."
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Try dictation")
                    .font(Theme.display(30))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Text("Click in the field, hold Fn, speak, then release.")
                    .font(Theme.body(14))
                    .foregroundStyle(Theme.textDim)
            }

            HStack {
                Picker("Example", selection: $example) {
                    ForEach(Example.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Example to dictate")
                .frame(maxWidth: 295)
                Spacer()
                if !scratch.isEmpty {
                    Button("Clear") { scratch = "" }
                        .buttonStyle(.glass)
                        .controlSize(.small)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Say “\(example.phrase)”")
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $scratch)
                        .font(Theme.body(15))
                        .foregroundStyle(Theme.text)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .focused($isFocused)
                        .accessibilityLabel("Dictation scratchpad")
                    if scratch.isEmpty && !isFocused {
                        Text("Your words will appear here")
                            .font(Theme.body(15))
                            .foregroundStyle(Theme.textDim)
                            .padding(.top, 10)
                            .padding(.leading, 13)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .frame(minHeight: 130, maxHeight: .infinity)
                .well(focused: isFocused || app.status == .recording)
            }

            HStack {
                InputMeter(active: app.status == .recording)
                    .foregroundStyle(Theme.accent)
                Text(statusLabel)
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textDim)
                Spacer()
                if !canDictate {
                    Button("Open setup") { onboardingComplete = false }
                        .buttonStyle(.glass)
                }
            }
        }
        .padding(26)
    }

    private var canDictate: Bool {
        guard app.permissions.canArmShortcut, case .ready = app.speechAssets else { return false }
        return true
    }

    private var statusLabel: String {
        guard app.permissions.canArmShortcut else { return "Finish setup to use Fn" }
        switch app.speechAssets {
        case .preparing: return "Preparing the speech model"
        case .failed(let message): return message
        case .ready: break
        }
        switch app.status {
        case .idle: return "Ready to dictate"
        case .recording: return "Listening"
        case .finishing: return "Preparing text"
        case .inserted: return "Text sent to the cursor"
        case .error(let message): return message
        }
    }
}
