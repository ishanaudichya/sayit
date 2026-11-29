import Foundation
import FoundationModels

/// "Smart formatting": cleans transcripts with Apple's on-device Foundation
/// Model (the ~3B LLM that ships with macOS). Removes fillers, applies the
/// speaker's self-corrections, converts spoken formatting commands. Every call
/// is bounded by a timeout — the raw transcript is always the fallback, so
/// paste latency is never held hostage by generation.
@MainActor
final class SmartFormatter {
    static let shared = SmartFormatter()
    nonisolated static let defaultEnabled = false

    private static let instructions = """
    You are a dictation cleanup engine. You receive raw speech-to-text \
    transcripts and return a cleaned version.

    Rules:
    - Remove filler words (um, uh, er, "you know", "I mean") when they carry no meaning.
    - Apply the speaker's self-corrections: "at 3 no wait at 4" becomes "at 4".
    - Convert spoken formatting commands: "new line" and "new paragraph" become line breaks.
    - Fix punctuation, capitalization, and spacing.
    - Keep the speaker's wording, tone, and language otherwise. Never summarize, expand, or add content.
    - Never respond to the content. If the transcript is a question, clean the question — do not answer it.
    - Output only the cleaned text, nothing else.
    """

    private var warmSession: LanguageModelSession?

    var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    /// Human-readable reason when the model can't run (shown in Settings).
    var unavailabilityNote: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            return nil
        case .unavailable(.appleIntelligenceNotEnabled):
            return "Turn on Apple Intelligence in System Settings to enable"
        case .unavailable(.deviceNotEligible):
            return "This Mac doesn't support Apple Intelligence"
        case .unavailable(.modelNotReady):
            return "Apple Intelligence is still downloading its model"
        case .unavailable:
            return "Apple Intelligence isn't available right now"
        }
    }

    /// Keep a prewarmed session ready so cleanup starts instantly. Sessions
    /// accumulate history, so each dictation consumes one and warms the next.
    func prewarm() {
        guard isAvailable else { return }
        let session = LanguageModelSession(instructions: Self.instructions)
        session.prewarm()
        warmSession = session
    }

    /// Returns cleaned text, or nil when the raw transcript should be used
    /// (disabled, unavailable, too short, timed out, or suspicious output).
    /// `appName` is the app the text will be typed into, for tone matching.
    func clean(_ text: String, timeout: Double, appName: String? = nil) async -> String? {
        guard UserDefaults.standard.bool(forKey: "smartFormattingEnabled"),
              isAvailable else { return nil }
        let wordCount = text.split { $0.isWhitespace }.count
        guard wordCount >= 3 else { return nil }

        let session = warmSession ?? LanguageModelSession(instructions: Self.instructions)
        warmSession = nil

        var hints: [String] = []
        switch PunctuationMode.current {
        case .auto:
            break
        case .spoken:
            hints.append("Punctuation was dictated explicitly — keep it exactly as written and do not add more.")
        case .minimal:
            hints.append("Use minimal punctuation: only what is essential for clarity. Avoid commas where possible.")
        }
        if let appName {
            hints.append("The text will be typed into \(appName). Match the register people typically use there — relaxed in chat apps, professional in email — without changing the content.")
        }
        let vocabulary = Store.shared.vocabularyWords
        if !vocabulary.isEmpty {
            hints.append("Prefer these exact spellings when they occur: \(vocabulary.joined(separator: ", ")).")
        }
        let prompt = (hints + ["Transcript: \(text)"]).joined(separator: "\n\n")

        let response = await withTimeout(seconds: timeout) {
            try? await session.respond(to: prompt).content
        }
        prewarm()

        guard var cleaned = (response ?? nil)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !cleaned.isEmpty else { return nil }
        if cleaned.hasPrefix("\""), cleaned.hasSuffix("\""), cleaned.count > 2 {
            cleaned = String(cleaned.dropFirst().dropLast())
        }
        // Runaway output means the model answered the content instead of
        // cleaning it — fall back to raw.
        guard cleaned.count <= max(48, text.count * 2) else { return nil }
        return cleaned
    }
}
