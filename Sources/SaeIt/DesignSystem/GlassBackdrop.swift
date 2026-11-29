import SwiftUI

/// A stationary background gives the controls color to refract without rendering an idle animation.
struct GlassBackdrop: View {
    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0, 0], [0.48, 0], [1, 0],
                [0, 0.53], [0.32, 0.61], [1, 0.42],
                [0, 1], [0.68, 1], [1, 1],
            ],
            colors: [
                Color(red: 0.07, green: 0.08, blue: 0.16),
                Color(red: 0.19, green: 0.22, blue: 0.49),
                Color(red: 0.08, green: 0.11, blue: 0.29),
                Color(red: 0.12, green: 0.21, blue: 0.48),
                Color(red: 0.34, green: 0.38, blue: 0.73),
                Color(red: 0.16, green: 0.17, blue: 0.37),
                Color(red: 0.08, green: 0.10, blue: 0.20),
                Color(red: 0.10, green: 0.13, blue: 0.25),
                Color(red: 0.06, green: 0.08, blue: 0.17),
            ],
            background: Theme.ground,
            smoothsColors: true
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
