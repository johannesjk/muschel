import SwiftUI

/// Left bud, case, right bud. Without a connection both buds lie in the case; connecting takes them out.
struct BatteryStage: View {
    let model: BudsModel
    let shown: Bool
    @Environment(\.movement) private var movement

    private var out: Bool { model.phase == .connected }

    var body: some View {
        HStack(spacing: 0) {
            column("Links", model.left, side: 1) { BudDrawing() }
            GaugeColumn(title: "Case", battery: out ? model.caseBattery : nil, note: nil, live: out && shown,
                        sweep: model.phase == .connecting, showsText: out) { CaseDrawing() }
                .zIndex(1)
            column("Rechts", model.right, side: -1) { BudDrawing(mirrored: true) }
        }
        .animation(movement.unpack, value: model.phase)
    }

    private func column(_ title: String, _ bud: Bud, side: CGFloat, @ViewBuilder drawing: () -> some View) -> some View {
        GaugeColumn(title: title, battery: bud.battery, note: bud.inCase ? "Im Case" : nil, live: out && shown,
                    sweep: false, showsText: out, faded: bud.inCase, drawing: drawing)
            .scaleEffect(out || movement.reduced ? 1 : 0.5)
            .offset(x: out || movement.reduced ? 0 : side * 84, y: out || movement.reduced ? 0 : -14)
            .opacity(out ? 1 : 0)
    }
}

struct GaugeColumn<Drawing: View>: View {
    let title: String
    let battery: Battery?
    let note: String?
    let live: Bool
    let sweep: Bool
    let showsText: Bool
    var faded = false
    @ViewBuilder let drawing: Drawing
    @Environment(\.movement) private var movement

    private var part: Double {
        if sweep { return 0.28 }
        return live ? Double(battery?.level ?? 0) / 100 : 0
    }
    private var tint: Color { sweep ? .accentColor : battery?.isLow == true ? .red : .green }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(.primary.opacity(0.10), lineWidth: 5)
                Circle().trim(from: 0, to: part)
                    .stroke(tint, style: .init(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(sweep ? 270 : -90))
                    .opacity(part > 0 ? 1 : 0)
                drawing.opacity(faded ? 0.45 : 1)
            }
            .frame(width: 66, height: 66)
            .animation(movement.fill, value: part)
            .animation(movement.fill, value: sweep)

            if showsText {
                VStack(spacing: 1) {
                    HStack(spacing: 3) {
                        if battery?.isCharging == true {
                            Image(systemName: "bolt.fill").font(.system(size: 10)).foregroundStyle(.green)
                        } else if battery?.isLow == true {
                            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(.red)
                        }
                        Text(battery.map { "\($0.level) %" } ?? "–")
                            .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                            .contentTransition(.numericText(value: Double(battery?.level ?? 0)))
                    }
                    Text(note ?? title).font(.system(size: 11)).foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                }
                .animation(movement.slide, value: battery)
                .animation(movement.slide, value: note)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spoken)
        .accessibilityHidden(!showsText)
    }

    private var spoken: String {
        var parts = [battery.map { "Akku \($0.level) Prozent" } ?? "Akkustand unbekannt"]
        if battery?.isCharging == true { parts.append("lädt") }
        if battery?.isLow == true { parts.append("fast leer") }
        if let note { parts.append(note) }
        return parts.joined(separator: ", ")
    }
}
