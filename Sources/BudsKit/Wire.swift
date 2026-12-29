import Foundation

/// Protocol buffer wire format: just the parts the earbuds use.
public struct ProtoWriter {
    public private(set) var data = Data()
    public init() {}

    private mutating func raw(_ value: UInt64) {
        var rest = value
        while rest > 0x7F { data.append(UInt8(rest & 0x7F) | 0x80); rest >>= 7 }
        data.append(UInt8(rest))
    }

    public mutating func varint(_ field: Int, _ value: UInt64) { raw(UInt64(field) << 3); raw(value) }

    public mutating func fixed32(_ field: Int, _ value: UInt32) {
        raw(UInt64(field) << 3 | 5)
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }

    public mutating func bytes(_ field: Int, _ value: Data) {
        raw(UInt64(field) << 3 | 2); raw(UInt64(value.count)); data.append(value)
    }
}

/// A decoded message: every field it holds, in order. Broken input gives nil instead of a crash.
public struct ProtoMessage {
    public enum Value: Equatable { case varint(UInt64), fixed64(UInt64), bytes(Data), fixed32(UInt32) }
    public let fields: [(number: Int, value: Value)]

    public init?(_ data: Data) {
        let bytes = [UInt8](data)
        var at = 0
        var found: [(number: Int, value: Value)] = []

        func varint() -> UInt64? {
            var value: UInt64 = 0, shift: UInt64 = 0
            while at < bytes.count, shift < 64 {
                let byte = bytes[at]; at += 1
                value |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 { return value }
                shift += 7
            }
            return nil
        }
        func little(_ count: Int) -> UInt64? {
            guard bytes.count - at >= count else { return nil }
            defer { at += count }
            return (0..<count).reduce(0) { $0 | UInt64(bytes[at + $1]) << UInt64(8 * $1) }
        }

        while at < bytes.count {
            guard let key = varint(), key >> 3 > 0, key >> 3 < 1 << 29 else { return nil }
            let number = Int(key >> 3)
            switch key & 7 {
            case 0: guard let v = varint() else { return nil }; found.append((number, .varint(v)))
            case 1: guard let v = little(8) else { return nil }; found.append((number, .fixed64(v)))
            case 2:
                guard let length = varint(), length <= UInt64(bytes.count - at) else { return nil }
                found.append((number, .bytes(Data(bytes[at..<at + Int(length)])))); at += Int(length)
            case 5: guard let v = little(4) else { return nil }; found.append((number, .fixed32(UInt32(v))))
            default: return nil
            }
        }
        fields = found
    }

    public func int(_ field: Int) -> Int? {
        guard case .varint(let v)? = fields.last(where: { $0.number == field })?.value else { return nil }
        return Int(truncatingIfNeeded: v)
    }
    public func bool(_ field: Int) -> Bool { (int(field) ?? 0) != 0 }
    public func fixed32(_ field: Int) -> UInt32? {
        guard case .fixed32(let v)? = fields.last(where: { $0.number == field })?.value else { return nil }
        return v
    }
    public func data(_ field: Int) -> Data? {
        guard case .bytes(let v)? = fields.last(where: { $0.number == field })?.value else { return nil }
        return v
    }
    public func message(_ field: Int) -> ProtoMessage? { data(field).flatMap(ProtoMessage.init) }
}

/// Frames on the serial channel: flag, address, control, payload, checksum, flag.
public enum Frame {
    static let flag: UInt8 = 0x7E, escape: UInt8 = 0x7D, control: UInt8 = 0x03

    static func checksum(_ bytes: some Sequence<UInt8>) -> UInt32 {
        ~bytes.reduce(0xFFFF_FFFF as UInt32) { state, byte in
            (0..<8).reduce(state ^ UInt32(byte)) { s, _ in s & 1 == 1 ? s >> 1 ^ 0xEDB8_8320 : s >> 1 }
        }
    }

    public static func encode(address: UInt32, payload: Data) -> Data {
        var body = Data()
        var rest = address
        while rest > 0x7F { body.append(UInt8(rest & 0x7F) << 1); rest >>= 7 }
        body.append(UInt8(rest) << 1 | 1)
        body.append(control)
        body.append(payload)
        withUnsafeBytes(of: checksum(body).littleEndian) { body.append(contentsOf: $0) }

        var out = Data([flag])
        for byte in body {
            if byte == flag || byte == escape { out.append(escape); out.append(byte ^ 0x20) } else { out.append(byte) }
        }
        out.append(flag)
        return out
    }

    /// Collects bytes as they arrive and hands out whole, verified frames.
    public struct Decoder {
        private var body: [UInt8] = []
        private var escaped = false
        private static let limit = 8192
        public init() {}

        public mutating func feed(_ data: Data) -> [(address: UInt32, payload: Data)] {
            var frames: [(address: UInt32, payload: Data)] = []
            for byte in data {
                if byte == Frame.flag {
                    if !escaped, let frame = Self.open(body) { frames.append(frame) }
                    body.removeAll(keepingCapacity: true); escaped = false
                } else if byte == Frame.escape {
                    escaped = true
                } else if body.count < Self.limit {
                    body.append(escaped ? byte ^ 0x20 : byte); escaped = false
                }
            }
            return frames
        }

        private static func open(_ body: [UInt8]) -> (address: UInt32, payload: Data)? {
            guard body.count >= 6 else { return nil }
            let end = body.count - 4
            let sum = (0..<4).reduce(0 as UInt32) { $0 | UInt32(body[end + $1]) << UInt32(8 * $1) }
            guard checksum(body[..<end]) == sum else { return nil }
            var address: UInt64 = 0, at = 0
            while at < 5, at < end {
                address |= UInt64(body[at] >> 1) << UInt64(7 * at)
                at += 1
                if body[at - 1] & 1 == 1 {
                    guard at < end, address <= UInt64(UInt32.max) else { return nil }
                    return (UInt32(address), Data(body[(at + 1)..<end]))
                }
            }
            return nil
        }
    }
}
