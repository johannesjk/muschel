import SwiftUI

public struct PanelView: View {
    public static let width: CGFloat = 352
    public enum Surface { case glass, plain }

    let model: BudsModel
    let surface: Surface
    @State private var equalizerOpen: Bool
    @State private var shown = false
    @Environment(\.movement) private var movement
    @Environment(\.accessibilityReduceTransparency) private var opaque

    /// `plain` leaves the background to the caller; the offscreen pictures need that.
    public init(model: BudsModel, surface: Surface = .glass, equalizerOpen: Bool = false) {
        self.model = model
        self.surface = surface
        _equalizerOpen = State(initialValue: equalizerOpen)
    }

    public var body: some View {
        content
            .clipShape(.rect(cornerRadius: 28, style: .continuous))
            .modifier(Backdrop(surface: surface, opaque: opaque))
            // Outside the backdrop, so that the glass grows together with its contents.
            .animation(movement.unfold, value: model.phase)
            .animation(movement.unfold, value: model.problem)
            .scaleEffect(shown || movement.reduced ? 1 : 0.96, anchor: .top)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(movement.open) { shown = true } }
    }

    private var content: some View {
        VStack(spacing: 14) {
            header
            BatteryStage(model: model, shown: shown)
            if let problem = model.problem, model.phase == .connected {
                ProblemRow(text: problem).transition(.opacity)
            }
            if model.phase == .connected {
                VStack(spacing: 12) {
                    ModePicker(model: model)
                    extras
                }
                .transition(handover)
            } else {
                Invitation(model: model, phase: model.phase, problem: model.problem).id(model.phase).transition(handover)
            }
        }
        .padding(14)
        .frame(width: Self.width)
    }

    /// The old text leaves before the new one arrives, so the two are never read on top of each other.
    private var handover: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.10)), removal: .opacity.animation(.easeOut(duration: 0.10)))
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 1) {
                Text(model.name).font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Text(model.status).font(.system(size: 12)).foregroundStyle(.secondary).contentTransition(.opacity)
            }
            Spacer()
            Menu {
                Toggle("Bei der Anmeldung starten", isOn: Binding(get: { model.startsAtLogin }, set: {
                    model.startsAtLogin = $0
                    model.send(.startAtLogin($0))
                }))
                Button("Bluetooth-Einstellungen …") { model.send(.openBluetoothSettings) }
                Divider()
                Button("Beenden") { model.send(.quit) }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).frame(width: 30, height: 30).contentShape(.circle)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .modifier(HoverFill(shape: .circle))
            .accessibilityLabel("Mehr")
        }
        .padding(.leading, 6)
    }

    @ViewBuilder private var extras: some View {
        if model.equalizer != nil || model.conversation != nil || model.multipoint != nil {
            VStack(spacing: 0) {
                if let gains = model.equalizer, gains.count == 5 {
                    EqualizerRow(model: model, gains: gains, isOpen: $equalizerOpen)
                }
                if let on = model.conversation {
                    SwitchRow(symbol: "bubble.left.and.bubble.right", title: "Unterhaltungserkennung", detail: "Pausiert, wenn du sprichst", isOn: on) {
                        model.conversation = $0
                        model.send(.conversation($0))
                    }
                }
                if let on = model.multipoint {
                    SwitchRow(symbol: "macbook.and.iphone", title: "Multipoint", detail: "Mit zwei Geräten verbunden bleiben", isOn: on) {
                        model.multipoint = $0
                        model.send(.multipoint($0))
                    }
                }
            }
            .background(.primary.opacity(0.05), in: .rect(cornerRadius: 16, style: .continuous))
        }
    }
}

private struct Backdrop: ViewModifier {
    let surface: PanelView.Surface
    let opaque: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        switch surface {
        case .plain: content
        case .glass where opaque: content.background(Color(nsColor: .windowBackgroundColor), in: shape).overlay(shape.strokeBorder(.separator))
        case .glass: content.glassEffect(.regular, in: shape)
        }
    }
}

private struct ProblemRow: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.system(size: 14))
            Text(text).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.orange.opacity(0.13), in: .rect(cornerRadius: 14, style: .continuous))
    }
}

/// What to do when nothing is connected.
private struct Invitation: View {
    let model: BudsModel
    /// Fixed values, so a leaving view keeps its own words.
    let phase: Phase, problem: String?

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            if let button {
                Button { model.send(button.1) } label: {
                    Text(button.0).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 36)
                        .background(Color.accentColor, in: .capsule)
                }
                .buttonStyle(SoftPress())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 4)
    }

    private var title: String {
        switch phase {
        case .connecting: "Einen Moment …"
        case .unreachable: "Keine Antwort"
        case .bluetoothOff: "Bluetooth einschalten"
        case .bluetoothDenied: "Zugriff erlauben"
        default: "Bereit zum Verbinden"
        }
    }
    private var text: String {
        switch phase {
        case .connecting: "Die Pixel Buds werden verbunden."
        case .unreachable: problem ?? "Die Pixel Buds antworten nicht. Sind sie in der Nähe und geladen?"
        case .bluetoothOff: "Ohne Bluetooth sind die Pixel Buds nicht erreichbar."
        case .bluetoothDenied: "Erlaube Bluetooth in den Systemeinstellungen unter „Datenschutz & Sicherheit“."
        default: problem ?? "Öffne das Case oder setz die Pixel Buds ein."
        }
    }
    private var button: (String, BudsModel.Wish)? {
        switch phase {
        case .connecting, .connected: nil
        case .disconnected: ("Verbinden", .connect)
        case .unreachable: ("Wiederholen", .retry)
        case .bluetoothOff: ("Bluetooth-Einstellungen öffnen", .openBluetoothSettings)
        case .bluetoothDenied: ("Systemeinstellungen öffnen", .openPrivacySettings)
        }
    }
}
