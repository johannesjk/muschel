import SwiftUI

/// All movements of the panel. Each runs once and ends; nothing here repeats.
/// With "Bewegung reduzieren" every one of them becomes a short fade.
struct Movement {
    let reduced: Bool

    private func pick(_ full: Animation) -> Animation { reduced ? .easeOut(duration: 0.15) : full }

    var open: Animation { pick(.spring(response: 0.34, dampingFraction: 0.86)) }
    var slide: Animation { pick(.spring(response: 0.38, dampingFraction: 0.80)) }
    var unpack: Animation { pick(.spring(response: 0.62, dampingFraction: 0.78)) }
    var unfold: Animation { pick(.spring(response: 0.42, dampingFraction: 0.90)) }
    var fill: Animation { pick(.spring(response: 0.80, dampingFraction: 0.95)) }
    var press: Animation { pick(.spring(response: 0.22, dampingFraction: 0.75)) }
    var hover: Animation { .easeOut(duration: 0.12) }

    /// Runs outwards from the chosen mode, like a sound passing through.
    func ripple(distance: Double) -> Animation {
        pick(.spring(response: 0.42, dampingFraction: 0.72).delay(distance * 0.22))
    }
}

extension EnvironmentValues {
    var movement: Movement { Movement(reduced: accessibilityReduceMotion) }
}

/// Gives a little under the finger and springs back.
struct SoftPress: ButtonStyle {
    @Environment(\.movement) private var movement
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed && !movement.reduced ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(movement.press, value: configuration.isPressed)
    }
}

struct HoverFill<S: Shape>: ViewModifier {
    let shape: S
    @State private var inside = false
    @Environment(\.movement) private var movement
    func body(content: Content) -> some View {
        content
            .background(Color.primary.opacity(inside ? 0.07 : 0), in: shape)
            .onHover { inside = $0 }
            .animation(movement.hover, value: inside)
    }
}
