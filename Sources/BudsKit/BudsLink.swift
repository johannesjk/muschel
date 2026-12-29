import Foundation
import IOBluetooth

/// The control channel to the earbuds, next to the audio connection. Main thread only.
/// It never connects or disconnects the earbuds themselves and never polls: everything arrives as an event.
public final class BudsLink: NSObject, IOBluetoothRFCOMMChannelDelegate {
    public enum Failure: Error, Equatable { case notPaired, notConnected, noControlChannel, refused(IOReturn), timeout, closed }
    public enum Event {
        case ready
        case runtime(RuntimeInfo)
        case setting(Setting)
        case written(Setting)
        case unsupported(Setting.Key)
        case writeFailed(Setting, status: Int)
        case closed(Failure)
    }

    static let service: [UInt8] = [0x25, 0xe9, 0x7f, 0xf7, 0x24, 0xce, 0x4c, 0x4c, 0x89, 0x51, 0xf7, 0x64, 0xa7, 0x08, 0xf7, 0xb5]

    public var onEvent: (Event) -> Void = { _ in }
    public var log: (String) -> Void = { _ in }
    public private(set) var channelID: UInt32?

    private let device: IOBluetoothDevice
    private var channel: IOBluetoothRFCOMMChannel?
    private var decoder = Frame.Decoder()
    private var deadline: DispatchWorkItem?
    private var done = false
    private var writing: NSMutableData?
    private var outbox: [Data] = []
    private var nextCall = UInt32.random(in: 1_000...1_000_000)   // late replies to an earlier link must not match
    private var reads: [UInt32: Setting.Key] = [:]
    private var writes: [UInt32: Setting] = [:]
    private var subscriptions: [(method: Method, call: UInt32)] = []
    private var closing = false

    public init(device: IOBluetoothDevice) { self.device = device }

    /// Paired earbuds that offer the control service, connected ones first.
    public static func pairedBuds() -> [IOBluetoothDevice] {
        let all = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        return all.filter { controlChannel(of: $0) != nil || ($0.name ?? "").contains("Pixel Buds") }
            .sorted { $0.isConnected() && !$1.isConnected() }
    }

    private static func controlChannel(of device: IOBluetoothDevice) -> BluetoothRFCOMMChannelID? {
        let uuid = IOBluetoothSDPUUID(bytes: service, length: 16)
        guard let record = device.getServiceRecord(for: uuid) else { return nil }
        var id: BluetoothRFCOMMChannelID = 0
        return record.getRFCOMMChannelID(&id) == kIOReturnSuccess ? id : nil
    }

    public func open() {
        guard device.isConnected() else { return finish(.notConnected) }
        // The channel number may change between connections, so ask first.
        arm(10)
        let status = device.performSDPQuery(self)
        if status != kIOReturnSuccess { openChannel() }
    }

    @objc public func sdpQueryComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        log("Dienste abgefragt, Status \(status)")
        openChannel()
    }

    private func openChannel() {
        guard !done, channel == nil else { return }
        guard device.isConnected() else { return finish(.notConnected) }
        guard let id = Self.controlChannel(of: device) else { return finish(.noControlChannel) }
        log("Steuerkanal \(id)")
        arm(5)
        var opened: IOBluetoothRFCOMMChannel?
        let status = device.openRFCOMMChannelAsync(&opened, withChannelID: id, delegate: self)
        guard status == kIOReturnSuccess, let opened else { return finish(.refused(status)) }
        channel = opened
    }

    public func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status: IOReturn) {
        guard !done else { return }
        guard status == kIOReturnSuccess else { return finish(.refused(status)) }
        log("Kanal offen, MTU \(channel.getMTU())")
        // The earbuds introduce themselves, which tells the route. If they stay silent, ask on every route.
        arm(2) { [weak self] in
            guard let self else { return }
            self.log("keine Begrüßung, frage nach")
            Route.channels.forEach { self.send(.softwareInfo, on: $0) }
            self.arm(4)
        }
    }

    public func rfcommChannelData(_ channel: IOBluetoothRFCOMMChannel!, data: UnsafeMutableRawPointer!, length: Int) {
        guard let data, length > 0 else { return }
        for frame in decoder.feed(Data(bytes: data, count: length)) {
            if let packet = RpcPacket(frame.payload) { receive(packet) }
        }
    }

    private func receive(_ packet: RpcPacket) {
        guard packet.service == Method.service, let method = Method.byHash[packet.method] else {
            return log("unbekannt: Dienst \(String(packet.service, radix: 16)) Methode \(String(packet.method, radix: 16))")
        }
        log("← \(method.rawValue) Art \(packet.kind) Route \(packet.channel) Aufruf \(packet.call) Status \(packet.status), \(packet.payload.count) Bytes")
        switch method {
        case .softwareInfo:
            guard channelID == nil, packet.kind == .response, packet.status == 0, Route.channels.contains(packet.channel) else { return }
            channelID = packet.channel
            deadline?.cancel()
            onEvent(.ready)
        case .runtimeInfo:
            if packet.kind == .stream, let info = RuntimeInfo(packet.payload) { onEvent(.runtime(info)) }
        case .settingsChanges:
            if packet.kind == .stream, let setting = Setting(reply: packet.payload) { onEvent(.setting(setting)) }
        case .readSetting:
            guard let key = reads.removeValue(forKey: packet.call) else { return }
            if packet.status == 0, packet.kind == .response, let setting = Setting(reply: packet.payload) { onEvent(.setting(setting)) }
            else { onEvent(.unsupported(key)) }
        case .writeSetting:
            guard let setting = writes.removeValue(forKey: packet.call) else { return }
            if writes.isEmpty, !closing { deadline?.cancel() }
            if packet.status == 0, packet.kind == .response { onEvent(.written(setting)) }
            else { onEvent(.writeFailed(setting, status: packet.status)) }
        }
    }

    public func subscribe() {
        guard let channelID else { return }
        for method in [Method.runtimeInfo, .settingsChanges] { subscriptions.append((method, send(method, on: channelID))) }
    }

    public func read(_ key: Setting.Key) {
        guard let channelID else { return }
        reads[send(.readSetting, on: channelID, Setting.readRequest(key))] = key
    }

    public func write(_ setting: Setting) {
        guard let channelID, !closing, setting != .noise(nil) else { return }
        writes[send(.writeSetting, on: channelID, setting.writeRequest)] = setting
        arm(5)   // with audio on another host the link can look alive and be dead
    }

    @discardableResult private func send(_ method: Method, on route: UInt32, _ payload: Data = Data()) -> UInt32 {
        guard let address = Route.address(channel: route) else { return 0 }
        let call = nextCall
        nextCall += 1
        let packet = RpcPacket(kind: .request, channel: route, service: Method.service, method: method.hash, payload: payload, call: call)
        outbox.append(Frame.encode(address: address, payload: packet.encoded))
        pump()
        return call
    }

    private func pump() {
        guard writing == nil, let channel, !done else { return }
        guard !outbox.isEmpty else {
            if closing { arm(0.2) { [weak self] in self?.finish(.closed) } }
            return
        }
        let size = max(1, min(Int(channel.getMTU()), 1024))
        let piece = outbox[0].prefix(size)
        outbox[0].removeFirst(piece.count)
        outbox[0] = Data(outbox[0])
        if outbox[0].isEmpty { outbox.removeFirst() }
        // Has to stay valid until the write is complete.
        let buffer = NSMutableData(data: Data(piece))
        writing = buffer
        let status = channel.writeAsync(buffer.mutableBytes, length: UInt16(buffer.length), refcon: nil)
        if status != kIOReturnSuccess { finish(.refused(status)) }
    }

    public func rfcommChannelWriteComplete(_ channel: IOBluetoothRFCOMMChannel!, refcon: UnsafeMutableRawPointer!, status error: IOReturn) {
        writing = nil
        guard error == kIOReturnSuccess else { return finish(.refused(error)) }
        pump()
    }

    public func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) { finish(.closed) }

    /// Closes only the control channel, the audio connection stays. Cancels the subscriptions first,
    /// the earbuds would otherwise keep them.
    public func close() {
        guard !done, !closing else { return }
        guard let channelID, let address = Route.address(channel: channelID), !subscriptions.isEmpty else { return finish(.closed) }
        closing = true
        for (method, call) in subscriptions {
            let packet = RpcPacket(kind: .clientError, channel: channelID, service: Method.service, method: method.hash, status: 1, call: call)
            outbox.append(Frame.encode(address: address, payload: packet.encoded))
        }
        subscriptions = []
        arm(2) { [weak self] in self?.finish(.closed) }
        pump()
    }

    private func arm(_ seconds: Double, _ action: (() -> Void)? = nil) {
        deadline?.cancel()
        let item = DispatchWorkItem { [weak self] in if let action { action() } else { self?.finish(.timeout) } }
        deadline = item
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func finish(_ reason: Failure) {
        guard !done else { return }
        done = true
        deadline?.cancel()
        channelID = nil
        if let channel {
            channel.setDelegate(nil)
            if reason != .closed || channel.isOpen() { channel.close() }
        }
        channel = nil
        onEvent(.closed(reason))
    }
}
