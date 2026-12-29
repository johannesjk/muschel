import Observation

public enum NoiseMode: String, CaseIterable, Identifiable, Sendable {
    case off, transparency, adaptive, cancelling
    public var id: Self { self }

    var short: String {
        switch self {
        case .off: "Aus"
        case .transparency: "Transparenz"
        case .adaptive: "Adaptiv"
        case .cancelling: "Unterdrückung"
        }
    }
    var name: String { self == .cancelling ? "Geräuschunterdrückung" : self == .off ? "Geräuschsteuerung aus" : short }
    var symbol: String {
        switch self {
        case .off: "slash.circle"
        case .transparency: "person.wave.2.fill"
        case .adaptive: "circle.lefthalf.filled"
        case .cancelling: "waveform.slash"
        }
    }
}

/// Five gains in dB (-6...6): low bass, bass, mids, treble, upper treble.
public enum EqualizerPreset: String, CaseIterable, Identifiable, Sendable {
    case standard = "Standard", heavyBass = "Viel Bass", lightBass = "Wenig Bass"
    case balanced = "Balance", vocal = "Stimmen", clarity = "Klarheit"
    public var id: Self { self }

    /// Shortcuts of this app, not the maker's values.
    public var gains: [Float] {
        switch self {
        case .standard: [0, 0, 0, 0, 0]
        case .heavyBass: [5, 3.5, 0, 0, 0.5]
        case .lightBass: [-4, -2.5, 0, 0, 0]
        case .balanced: [2, 1, -1, 1, 2]
        case .vocal: [-2, 0, 3.5, 2.5, 0]
        case .clarity: [-1, -0.5, 0.5, 3, 4.5]
        }
    }
}

func isSame(_ a: [Float]?, _ b: [Float]?) -> Bool {
    guard let a, let b, a.count == b.count else { return false }
    return zip(a, b).allSatisfy { abs($0 - $1) < 0.05 }
}

public struct Battery: Equatable, Sendable {
    public var level: Int
    public var isCharging: Bool
    public init(_ level: Int, charging: Bool = false) { self.level = min(max(level, 0), 100); isCharging = charging }
    var isLow: Bool { level <= 20 && !isCharging }
}

public struct Bud: Equatable, Sendable {
    public var battery: Battery?
    public var inCase: Bool
    public init(_ battery: Battery?, inCase: Bool = false) { self.battery = battery; self.inCase = inCase }
}

public enum Phase: Equatable, Sendable {
    case connected, connecting, disconnected, unreachable, bluetoothOff, bluetoothDenied
}

/// Everything the views know. The Bluetooth side writes the state and receives the user's wishes in `send`.
@MainActor @Observable public final class BudsModel {
    public enum Wish: Equatable, Sendable {
        case connect, retry, openBluetoothSettings, openPrivacySettings, quit
        case mode(NoiseMode), equalizer([Float]), conversation(Bool), multipoint(Bool), startAtLogin(Bool)
    }

    public var name = "Pixel Buds Pro 2"
    public var phase: Phase
    public var left = Bud(nil)
    public var right = Bud(nil)
    /// `nil` when the case does not report; that is normal while it is closed or empty.
    public var caseBattery: Battery?
    /// The mode to show. Set at once on a click; set back if the buds refuse.
    /// `nil`: no bud is in an ear, so there is nothing to switch.
    public var mode: NoiseMode?
    public var modes: [NoiseMode] = NoiseMode.allCases
    /// `nil` hides the row: the buds did not offer the feature.
    public var equalizer: [Float]?
    /// The user's own values, kept safe by the app. "Meiner" goes back to them.
    public var ownEqualizer: [Float]?
    /// Earlier values, newest last. Every change can be taken back.
    var earlier: [[Float]] = []
    public var conversation: Bool?
    public var multipoint: Bool?
    public var problem: String?
    public var startsAtLogin = false
    @ObservationIgnored public var send: (Wish) -> Void = { _ in }

    public init(phase: Phase = .disconnected, mode: NoiseMode? = nil) { self.phase = phase; self.mode = mode }

    func choose(_ new: NoiseMode) {
        guard mode != nil, new != mode else { return }
        mode = new
        send(.mode(new))
    }

    func tune(_ new: [Float]) {
        guard let old = equalizer, !isSame(old, new) else { return }
        // Values that belong to no preset are the user's work: keep them before they are replaced.
        if ownEqualizer == nil, !EqualizerPreset.allCases.contains(where: { isSame($0.gains, old) }) { ownEqualizer = old }
        earlier = earlier.suffix(19) + [old]
        equalizer = new
        send(.equalizer(new))
    }

    func undoTuning() {
        guard let last = earlier.popLast() else { return }
        equalizer = last
        send(.equalizer(last))
    }

    var equalizerName: String {
        if isSame(equalizer, ownEqualizer) { return "Meiner" }
        return EqualizerPreset.allCases.first { isSame($0.gains, equalizer) }?.rawValue ?? "Eigener"
    }

    var status: String {
        switch phase {
        case .connecting: return "Verbindet …"
        case .disconnected: return "Nicht verbunden"
        case .unreachable: return "Nicht erreichbar"
        case .bluetoothOff: return "Bluetooth ist aus"
        case .bluetoothDenied: return "Kein Zugriff auf Bluetooth"
        case .connected:
            switch (left.inCase, right.inCase) {
            case (true, true): return "Beide im Case"
            case (true, false): return "Verbunden · linker im Case"
            case (false, true): return "Verbunden · rechter im Case"
            default: return "Verbunden"
            }
        }
    }
}
