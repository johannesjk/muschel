import Foundation

/// Remote calls to the earbuds. Services and methods are named by a hash of their name.
public struct RpcPacket: Equatable {
    public enum Kind: Int { case request = 0, response = 1, clientError = 4, serverError = 5, stream = 7 }
    public var kind: Kind
    public var channel: UInt32
    public var service: UInt32
    public var method: UInt32
    public var payload = Data()
    public var status = 0
    public var call: UInt32 = 0

    public static func hash(_ name: String) -> UInt32 {
        var sum = UInt32(name.utf8.count), factor: UInt32 = 65599
        for byte in name.utf8 { sum &+= factor &* UInt32(byte); factor = factor &* 65599 }
        return sum
    }

    public var encoded: Data {
        var out = ProtoWriter()
        if kind != .request { out.varint(1, UInt64(kind.rawValue)) }
        out.varint(2, UInt64(channel))
        out.fixed32(3, service)
        out.fixed32(4, method)
        if !payload.isEmpty { out.bytes(5, payload) }
        if status != 0 { out.varint(6, UInt64(status)) }
        if call != 0 { out.varint(7, UInt64(call)) }
        return out.data
    }

    public init(kind: Kind, channel: UInt32, service: UInt32, method: UInt32, payload: Data = Data(), status: Int = 0, call: UInt32 = 0) {
        self.kind = kind; self.channel = channel; self.service = service; self.method = method
        self.payload = payload; self.status = status; self.call = call
    }

    public init?(_ data: Data) {
        guard let message = ProtoMessage(data), let kind = Kind(rawValue: message.int(1) ?? 0),
              let service = message.fixed32(3), let method = message.fixed32(4) else { return nil }
        self.init(kind: kind, channel: UInt32(truncatingIfNeeded: message.int(2) ?? 0), service: service, method: method,
                  payload: message.data(5) ?? Data(), status: message.int(6) ?? 0,
                  call: UInt32(truncatingIfNeeded: message.int(7) ?? 0))
    }
}

/// Who a channel leads to. The earbuds give this Mac one of two seats, each with its own channels.
public enum Route {
    public static let channels: [UInt32] = [19, 21, 18, 24, 26, 23]

    public static func address(channel: UInt32) -> UInt32? {
        let seat: UInt32 = channel < 23 ? 10 : 13
        let peers: [UInt32: UInt32] = [18: 2, 19: 3, 21: 4, 23: 2, 24: 3, 26: 4]
        return peers[channel].map { seat << 6 | $0 << 10 }
    }
}

public enum Method: String, CaseIterable {
    case softwareInfo = "GetSoftwareInfo"
    case runtimeInfo = "SubscribeRuntimeInfo"
    case readSetting = "ReadSetting"
    case writeSetting = "WriteSetting"
    case settingsChanges = "SubscribeToSettingsChanges"

    static let service = RpcPacket.hash("maestro_pw.Maestro")
    static let byHash = Dictionary(uniqueKeysWithValues: allCases.map { ($0.hash, $0) })
    var hash: UInt32 { RpcPacket.hash(rawValue) }
}
