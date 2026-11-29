import AppKit
import SwiftUI

/// The palette follows the app’s appearance.
/// Periwinkle highlights listening and primary actions.
enum Theme {
    // MARK: Surfaces

    /// Window ground.
    static let ground = dynamic(light: (0.940, 0.949, 0.975), dark: (0.052, 0.059, 0.085))
    /// Cards and raised surfaces.
    static let raised = dynamic(light: (0.987, 0.990, 1.0), dark: (0.091, 0.101, 0.147))
    /// Wells: text fields, insets.
    static let sunken = dynamic(light: (0.900, 0.915, 0.958), dark: (0.062, 0.070, 0.107))

    // MARK: Content

    /// Primary text.
    static let text = dynamic(light: (0.094, 0.112, 0.176), dark: (0.952, 0.957, 0.985))
    /// Secondary text.
    static var textDim: Color { text.opacity(0.68) }
    /// Tertiary text / hints.
    static var textFaint: Color { text.opacity(0.57) }

    // MARK: Signal

    static let accent = dynamic(light: (0.257, 0.301, 0.668), dark: (0.722, 0.752, 1.0))
    static let brandFill = accent
    static let onBrandFill = dynamic(light: (0.988, 0.990, 1.0), dark: (0.082, 0.096, 0.161))
    /// Errors and destructive state.
    static let coral = dynamic(light: (0.82, 0.26, 0.19), dark: (1.0, 0.44, 0.35))

    // MARK: Lines & fills

    static let hairline = dynamic(light: (0, 0, 0), dark: (1, 1, 1), lightAlpha: 0.10, darkAlpha: 0.08)
    static let fillFaint = dynamic(light: (0, 0, 0), dark: (1, 1, 1), lightAlpha: 0.045, darkAlpha: 0.05)
    static let fillSoft = dynamic(light: (0, 0, 0), dark: (1, 1, 1), lightAlpha: 0.085, darkAlpha: 0.12)

    private static func dynamic(
        light: (Double, Double, Double),
        dark: (Double, Double, Double),
        lightAlpha: Double = 1,
        darkAlpha: Double = 1
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let (r, g, b) = isDark ? dark : light
            return NSColor(srgbRed: r, green: g, blue: b, alpha: isDark ? darkAlpha : lightAlpha)
        })
    }

    // MARK: Type

    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold)
    }
    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold)
    }
    static func body(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .regular)
    }
    static func mono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    // MARK: Shape

    enum Radius {
        static let card: CGFloat = 14
        static let control: CGFloat = 9
        static let well: CGFloat = 10
    }

    // MARK: Motion

    /// Motion for changes between views.
    static let spring = Animation.smooth(duration: 0.20)
    /// Motion for control feedback.
    static let springFast = Animation.smooth(duration: 0.14)
}

// MARK: - Appearance

/// User-selectable appearance: system, or forced light/dark.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let defaultChoice: Self = .dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    @MainActor
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    @MainActor
    static func applyStored() {
        let raw = UserDefaults.standard.string(forKey: "appearance") ?? defaultChoice.rawValue
        (Appearance(rawValue: raw) ?? defaultChoice).apply()
    }
}
