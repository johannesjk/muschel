import SwiftUI

/// Glazed white in light, a shade softer in dark. The light comes from the upper left in every drawing.
private struct Porcelain {
    let dark: Bool
    var high: Color { Color(white: dark ? 0.97 : 1) }
    var middle: Color { Color(white: dark ? 0.82 : 0.93) }
    var low: Color { Color(white: dark ? 0.52 : 0.72) }
    var edge: Color { .black.opacity(dark ? 0.30 : 0.16) }
    var rubber: [Color] { dark ? [Color(white: 0.52), Color(white: 0.27)] : [Color(white: 0.56), Color(white: 0.34)] }

    func ball(_ center: CGPoint, _ radius: CGFloat) -> GraphicsContext.Shading {
        .radialGradient(Gradient(stops: [.init(color: high, location: 0), .init(color: middle, location: 0.55), .init(color: low, location: 1)]),
                        center: .init(x: center.x - radius * 0.38, y: center.y - radius * 0.45), startRadius: 0, endRadius: radius * 1.62)
    }
}

private func disc(_ center: CGPoint, _ radius: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
}

/// A made-up earbud seen from outside: a round button, the ear tip peeking out behind it, a small fin on top.
/// Every round part is a true circle, so it never looks stretched.
struct BudDrawing: View {
    var mirrored = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 40, y: size.height / 40)
            let look = Porcelain(dark: scheme == .dark)
            let middle = CGPoint(x: 18, y: 19), radius: CGFloat = 12.5

            // Ear tip: neck and dome, pointing down and inwards.
            var tip = context
            tip.translateBy(x: middle.x, y: middle.y)
            tip.rotate(by: .degrees(38))
            tip.fill(Path(CGRect(x: 8, y: -4.2, width: 7, height: 8.4)), with: .color(look.rubber[1]))
            let dome = Path { path in
                path.move(to: .init(x: 13, y: -7))
                path.addCurve(to: .init(x: 13, y: 7), control1: .init(x: 22.5, y: -6.6), control2: .init(x: 22.5, y: 6.6))
                path.addQuadCurve(to: .init(x: 13, y: -7), control: .init(x: 11, y: 0))
            }
            tip.fill(dome, with: .linearGradient(Gradient(colors: look.rubber), startPoint: .init(x: 13, y: -7), endPoint: .init(x: 17, y: 7)))

            // Fin: a short arc that follows the button.
            let fin = Path { $0.addArc(center: middle, radius: radius + 1.2, startAngle: .degrees(-82), endAngle: .degrees(-28), clockwise: false) }
            context.stroke(fin, with: .linearGradient(Gradient(colors: look.rubber), startPoint: .init(x: 18, y: 5), endPoint: .init(x: 32, y: 15)),
                           style: .init(lineWidth: 3.6, lineCap: .round))

            context.fill(disc(middle, radius), with: look.ball(middle, radius))
            context.stroke(disc(middle, radius - 0.25), with: .color(look.edge), lineWidth: 0.5)

            // Touch surface: a shallow dish, dark at the upper rim and light at the lower one.
            let dish: CGFloat = 8
            context.fill(disc(middle, dish), with: .linearGradient(Gradient(colors: [look.low.opacity(0.62), look.middle, look.high]),
                                                                  startPoint: .init(x: middle.x - 5, y: middle.y - 7), endPoint: .init(x: middle.x + 5, y: middle.y + 7)))
            context.stroke(disc(middle, dish), with: .linearGradient(Gradient(colors: [look.edge, .white.opacity(0.75)]),
                                                                    startPoint: .init(x: middle.x - 5, y: middle.y - 7), endPoint: .init(x: middle.x + 5, y: middle.y + 7)), lineWidth: 0.6)
        }
        .frame(width: 47, height: 47)
        .scaleEffect(x: mirrored ? -1 : 1, y: 1)
        .accessibilityHidden(true)
    }
}

/// A made-up case: a smooth pebble with a lid.
struct CaseDrawing: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 40, y: size.height / 40)
            let look = Porcelain(dark: scheme == .dark)
            let box = CGRect(x: 3.5, y: 6.5, width: 33, height: 27)
            let shell = Path(roundedRect: box, cornerRadius: 12.5, style: .continuous)
            context.fill(shell, with: .radialGradient(Gradient(stops: [.init(color: look.high, location: 0), .init(color: look.middle, location: 0.5), .init(color: look.low, location: 1)]),
                                                      center: .init(x: 13, y: 9), startRadius: 0, endRadius: 33))
            // Gap of the lid with the lit lip of the lower half beneath it.
            var inside = context
            inside.clip(to: shell)
            let gap = Path { $0.move(to: .init(x: 3, y: 17.2)); $0.addQuadCurve(to: .init(x: 37, y: 17.2), control: .init(x: 20, y: 18.8)) }
            inside.stroke(gap.offsetBy(dx: 0, dy: 0.9), with: .color(.white.opacity(look.dark ? 0.55 : 0.9)), lineWidth: 0.7)
            inside.stroke(gap, with: .color(.black.opacity(look.dark ? 0.55 : 0.34)), lineWidth: 0.9)
            context.stroke(shell, with: .color(look.edge), lineWidth: 0.5)
            context.fill(disc(.init(x: 20, y: 24.5), 1.15), with: .color(.green.opacity(0.9)))
        }
        .frame(width: 47, height: 47)
        .accessibilityHidden(true)
    }
}

/// Shows what a mode does to the outside world: a picture, not a measurement.
/// The bars only move when the mode changes.
struct SoundField: View {
    let mode: NoiseMode?
    let origin: Double
    @Environment(\.movement) private var movement
    private static let count = 45

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<Self.count, id: \.self) { index in
                let x = Double(index) / Double(Self.count - 1)
                Capsule()
                    .fill(mode == .off || mode == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(.tint))
                    .opacity(opacity(x))
                    .frame(width: 3, height: height(x))
                    .frame(maxWidth: .infinity)
                    .animation(movement.ripple(distance: abs(x - origin)), value: mode)
            }
        }
        .frame(height: 34)
        .accessibilityHidden(true)
    }

    private func wave(_ x: Double) -> Double {
        let mix = 0.5 + 0.28 * sin(x * 23) + 0.22 * sin(x * 51 + 1.3)
        return max(0.12, mix) * (0.35 + 0.65 * sin(.pi * x))
    }

    private func height(_ x: Double) -> Double {
        switch mode {
        case .off: 3 + 9 * wave(x)
        case .transparency: 4 + 30 * wave(x)
        case .adaptive: 3 + 28 * wave(x) * (1 / (1 + exp((x - 0.5) * 14)))
        case .cancelling, nil: 3
        }
    }

    private func opacity(_ x: Double) -> Double {
        switch mode {
        case .off: 0.22
        case .transparency: 0.85
        case .adaptive: 0.85 - 0.4 * x
        case .cancelling: 0.45
        case nil: 0
        }
    }
}

/// Five points joined softly. All five animate as numbers, so one curve flows into the next.
struct CurveLine: Shape {
    var points: [Double]
    var closed = false

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { .init(.init(points[0], points[1]), .init(points[2], .init(points[3], points[4]))) }
        set { points = [newValue.first.first, newValue.first.second, newValue.second.first, newValue.second.second.first, newValue.second.second.second] }
    }

    static func y(_ part: Double, in rect: CGRect) -> CGFloat { rect.midY - part * (rect.height / 2 - 9) }

    func path(in rect: CGRect) -> Path {
        let at = points.enumerated().map { CGPoint(x: rect.minX + rect.width * (Double($0) + 0.5) / 5, y: Self.y($1, in: rect)) }
        var path = Path()
        path.move(to: .init(x: rect.minX, y: at[0].y))
        path.addLine(to: at[0])
        for (a, b) in zip(at, at.dropFirst()) {
            let middle = (a.x + b.x) / 2
            path.addCurve(to: b, control1: .init(x: middle, y: a.y), control2: .init(x: middle, y: b.y))
        }
        path.addLine(to: .init(x: rect.maxX, y: at[4].y))
        if closed {
            path.addLine(to: .init(x: rect.maxX, y: rect.maxY))
            path.addLine(to: .init(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}
