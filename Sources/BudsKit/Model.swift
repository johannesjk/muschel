import Foundation

public enum NoiseMode: Int, CaseIterable, Codable { case off = 1, cancelling = 2, transparency = 3, adaptive = 4 }

public struct Battery: Equatable, Codable {
    public var level: Int
    public var charging: Bool
    public init(level: Int, charging: Bool) { self.level = level; self.charging = charging }

    init?(_ message: ProtoMessage?) {
        guard let message else { return nil }
        let level = message.int(1) ?? 0, charging = (message.int(2) ?? 0) >= 2
        // Zero without charging is what they send for a moment when they do not know.
        guard (0...100).contains(level), level > 0 || charging else { return nil }
        self.init(level: level, charging: charging)
    }
}

/// What the earbuds report by themselves whenever it changes.
public struct RuntimeInfo: Equatable {
    public var left, right, box: Battery?
    public var leftInCase = false, rightInCase = false

    public init?(_ data: Data) {
        guard let message = ProtoMessage(data) else { return nil }
        let battery = message.message(6), place = message.message(7)
        box = Battery(battery?.message(1)); left = Battery(battery?.message(2)); right = Battery(battery?.message(3))
        rightInCase = place?.bool(1) ?? false; leftInCase = place?.bool(2) ?? false
    }
}

public enum Setting: Equatable {
    /// Nil when neither earbud is worn: there is no mode then and it cannot be changed.
    case noise(NoiseMode?)
    case multipoint(Bool)
    case speechDetection(Bool)
    case volumeEq(Bool)
    case onHeadDetection(Bool)
    case equalizer([Float])

    /// The settings this app knows. Nothing else is ever written.
    public enum Key: Int, CaseIterable {
        case onHeadDetection = 2, multipoint = 11, noise = 13, volumeEq = 15, equalizer = 16, speechDetection = 22
    }

    public var key: Key {
        switch self {
        case .noise: .noise
        case .multipoint: .multipoint
        case .speechDetection: .speechDetection
        case .volumeEq: .volumeEq
        case .onHeadDetection: .onHeadDetection
        case .equalizer: .equalizer
        }
    }

    /// A reply or a change message.
    public init?(reply data: Data) {
        guard let value = ProtoMessage(data)?.message(4), let field = value.fields.last?.number, let key = Key(rawValue: field) else { return nil }
        switch key {
        case .noise: self = .noise(NoiseMode(rawValue: value.int(field) ?? 0))
        case .multipoint: self = .multipoint(value.bool(field))
        case .speechDetection: self = .speechDetection(value.bool(field))
        case .volumeEq: self = .volumeEq(value.bool(field))
        case .onHeadDetection: self = .onHeadDetection(value.bool(field))
        case .equalizer:
            guard let bands = value.message(field) else { return nil }
            let gains = (1...5).map { Float(bitPattern: bands.fixed32($0) ?? 0) }
            guard gains.allSatisfy(\.isFinite) else { return nil }
            self = .equalizer(gains.map { min(6, max(-6, $0)) })
        }
    }

    public static func readRequest(_ key: Key) -> Data {
        var out = ProtoWriter(); out.varint(4, UInt64(key.rawValue)); return out.data
    }

    public var writeRequest: Data {
        var value = ProtoWriter()
        switch self {
        case .noise(let mode): value.varint(Key.noise.rawValue, UInt64(mode?.rawValue ?? 0))
        case .multipoint(let on): value.varint(Key.multipoint.rawValue, on ? 1 : 0)
        case .speechDetection(let on): value.varint(Key.speechDetection.rawValue, on ? 1 : 0)
        case .volumeEq(let on): value.varint(Key.volumeEq.rawValue, on ? 1 : 0)
        case .onHeadDetection(let on): value.varint(Key.onHeadDetection.rawValue, on ? 1 : 0)
        case .equalizer(let bands):
            var inner = ProtoWriter()
            for (index, band) in bands.prefix(5).enumerated() { inner.fixed32(index + 1, (band.isFinite ? min(6, max(-6, band)) : 0).bitPattern) }
            value.bytes(Key.equalizer.rawValue, inner.data)
        }
        var out = ProtoWriter(); out.bytes(4, value.data); return out.data
    }
}
