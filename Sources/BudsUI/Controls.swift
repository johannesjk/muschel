import SwiftUI

struct ModePicker: View {
    let model: BudsModel
    @Environment(\.movement) private var movement
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let modes = model.modes
        let chosen = model.mode.flatMap { modes.firstIndex(of: $0) }
        VStack(spacing: 8) {
            SoundField(mode: model.mode, origin: (Double(chosen ?? 0) + 0.5) / Double(max(modes.count, 1)))
                .padding(.horizontal, 6)
                .overlay {
                    if model.mode == nil {
                        Text("Bud einsetzen, um den Modus zu ändern").font(.system(size: 12)).foregroundStyle(.secondary).transition(.opacity)
                    }
                }
            GeometryReader { space in
                let width = space.size.width / CGFloat(max(modes.count, 1))
                if let chosen {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.accentColor)
                        .frame(width: width)
                        .offset(x: width * CGFloat(chosen))
                        .animation(movement.slide, value: chosen)
                        .transition(.opacity)
                }
                HStack(spacing: 0) {
                    ForEach(modes) { mode in
                        ModeButton(mode: mode, isOn: mode == model.mode) { model.choose(mode) }
                    }
                }
            }
            .frame(height: 58)
            .opacity(model.mode == nil ? 0.4 : 1)
            .disabled(model.mode == nil)
            .padding(3)
            .background(.primary.opacity(0.07), in: .rect(cornerRadius: 18, style: .continuous))
            .overlay {
                if contrast == .increased { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.5)) }
            }
        }
        .animation(movement.slide, value: model.mode == nil)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Geräuschsteuerung")
    }
}

private struct ModeButton: View {
    let mode: NoiseMode
    let isOn: Bool
    let action: () -> Void
    @Environment(\.movement) private var movement

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: mode.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .frame(height: 20)
                    .symbolEffect(.bounce, options: .nonRepeating, value: isOn && !movement.reduced)
                Text(mode.short).font(.system(size: 10, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary.opacity(0.85)))
            .animation(movement.slide, value: isOn)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(SoftPress())
        .modifier(HoverFill(shape: .rect(cornerRadius: 15, style: .continuous)))
        .help(mode.name)
        .accessibilityLabel(mode.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct SwitchRow: View {
    let symbol: String, title: String, detail: String
    let isOn: Bool
    let change: @MainActor @Sendable (Bool) -> Void

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { change($0) })) {
            RowLabel(symbol: symbol, title: title, detail: detail)
        }
        .toggleStyle(SoftSwitch())
    }
}

/// The whole row is the target. Drawn here because the system switch turns grey in a panel that is not key.
private struct SoftSwitch: ToggleStyle {
    @Environment(\.movement) private var movement
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label
                Capsule()
                    .fill(configuration.isOn ? Color.accentColor : .primary.opacity(contrast == .increased ? 0.45 : 0.18))
                    .frame(width: 40, height: 22)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Capsule().fill(.white).frame(width: 23, height: 18).padding(2)
                    }
                    .animation(movement.slide, value: configuration.isOn)
            }
            .padding(.horizontal, 10)
            .frame(height: 46)
        }
        .buttonStyle(SoftPress())
        .modifier(HoverFill(shape: .rect(cornerRadius: 12, style: .continuous)))
    }
}

struct RowLabel: View {
    let symbol: String, title: String, detail: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).contentTransition(.opacity)
            }
            Spacer(minLength: 4)
        }
    }
}

struct EqualizerRow: View {
    let model: BudsModel
    let gains: [Float]
    @Binding var isOpen: Bool
    @Environment(\.movement) private var movement

    var body: some View {
        VStack(spacing: 0) {
            Button { withAnimation(movement.unfold) { isOpen.toggle() } } label: {
                HStack {
                    RowLabel(symbol: "slider.vertical.3", title: "Equalizer", detail: model.equalizerName)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.horizontal, 10)
                .frame(height: 46)
            }
            .buttonStyle(SoftPress())
            .modifier(HoverFill(shape: .rect(cornerRadius: 12, style: .continuous)))
            .accessibilityLabel("Equalizer")
            .accessibilityValue("\(model.equalizerName), \(isOpen ? "geöffnet" : "geschlossen")")

            if isOpen {
                VStack(spacing: 10) {
                    EqualizerCurve(gains: gains) { model.tune($0) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 6) {
                        chip("Meiner", isOn: isSame(gains, model.ownEqualizer)) { model.ownEqualizer.map(model.tune) }
                            .disabled(model.ownEqualizer == nil)
                        ForEach(EqualizerPreset.allCases) { item in
                            chip(item.rawValue, isOn: model.equalizerName == item.rawValue) { model.tune(item.gains) }
                        }
                        chip("Zurück", isOn: false) { model.undoTuning() }
                            .disabled(model.earlier.isEmpty)
                            .help("Letzte Änderung zurücknehmen")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
        .clipped()
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { ChipLabel(title: title, isOn: isOn) }
            .buttonStyle(SoftPress())
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ChipLabel: View {
    let title: String, isOn: Bool
    @Environment(\.movement) private var movement
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1)
            .foregroundStyle(isOn ? Color.white : .primary)
            .opacity(enabled ? 1 : 0.4)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(isOn ? Color.accentColor : .primary.opacity(0.07), in: .capsule)
            .animation(movement.slide, value: isOn)
            .animation(movement.slide, value: enabled)
    }
}

/// The real gains. A point follows the pointer; the buds hear about it only when it is let go.
struct EqualizerCurve: View {
    let gains: [Float]
    let commit: ([Float]) -> Void
    @State private var draft: [Float]?
    @State private var held: Int?
    @Environment(\.movement) private var movement
    private static let names = ["Tiefbass", "Bass", "Mitten", "Höhen", "Obere Höhen"]
    private static let height: CGFloat = 92

    var body: some View {
        let shown = draft ?? gains
        let parts = shown.map { Double($0) / 6 }
        VStack(spacing: 3) {
            ZStack {
                Rectangle().fill(.primary.opacity(0.12)).frame(height: 1)
                CurveLine(points: parts, closed: true)
                    .fill(.linearGradient(colors: [.accentColor.opacity(0.34), .accentColor.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                CurveLine(points: parts).stroke(Color.accentColor, style: .init(lineWidth: 2.5, lineCap: .round))
                HStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { index in handle(index, shown) }
                }
            }
            .frame(height: Self.height)
            .animation(draft == nil ? movement.slide : nil, value: gains)
            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { index in
                    VStack(spacing: 0) {
                        Text(Self.text(shown[index])).font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        Text(Self.names[index]).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func handle(_ index: Int, _ shown: [Float]) -> some View {
        Circle().fill(.white)
            .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2.5))
            .frame(width: 15, height: 15)
            .scaleEffect(held == index && !movement.reduced ? 1.25 : 1)
            .animation(movement.press, value: held)
            .offset(y: -CGFloat(shown[index]) / 6 * (Self.height / 2 - 9))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 1)
                .onChanged { drag in
                    held = index
                    var new = gains
                    let gain = gains[index] - Float(drag.translation.height / (Self.height / 2 - 9)) * 6
                    new[index] = min(max((gain * 2).rounded() / 2, -6), 6)
                    draft = new
                }
                .onEnded { _ in
                    if let draft { commit(draft) }
                    draft = nil
                    held = nil
                })
            .accessibilityElement()
            .accessibilityLabel(Self.names[index])
            .accessibilityValue("\(Self.text(shown[index])) Dezibel")
            .accessibilityAdjustableAction { direction in
                var new = gains
                new[index] = min(max(new[index] + (direction == .increment ? 0.5 : -0.5), -6), 6)
                commit(new)
            }
    }

    static func text(_ gain: Float) -> String {
        Double(gain).formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false)).locale(Locale(identifier: "de")))
    }
}
