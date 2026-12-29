import AppKit
import CoreBluetooth
import IOBluetooth

/// Decides when the control channel is open. At rest there is no channel, no timer and no scan:
/// macOS reports when the earbuds connect, then their state is read once and the channel closes again.
/// It stays open only while something on screen needs it.
@MainActor public final class BudsController: NSObject {
    public enum Phase: Equatable { case bluetoothDenied, bluetoothOff, notPaired, away, connecting, connected, unreachable }

    public struct State: Equatable {
        public var phase = Phase.away
        public var name = "Pixel Buds"
        public var left, right, box: Battery?
        public var leftInCase = false, rightInCase = false
        public var noise: NoiseMode?
        public var multipoint, speechDetection, volumeEq: Bool?
        public var equalizer: [Float]?
        /// True while the channel is open, so everything above is live and not the last known state.
        public var live = false
    }

    public private(set) var state = State() { didSet { if state != oldValue { onChange(state) } } }
    public var onChange: (State) -> Void = { _ in }
    /// The earbuds refused a change; the state holds the old value again.
    public var onRefused: (Setting) -> Void = { _ in }

    private var central: CBCentralManager?
    private var connectNote, disconnectNote: IOBluetoothUserNotification?
    private var device: IOBluetoothDevice?
    private var link: BudsLink?
    private var ready = false
    private var users = 0
    private var failures = 0
    /// Wishes not sent yet, only the newest of each kind, and those the earbuds have not answered yet.
    private var pending: [Setting] = []
    private var underway: [Setting.Key: Setting] = [:]
    /// We are closing the channel ourselves, so its end is no failure.
    private var closing = false
    private var confirmed: [Setting.Key: Setting] = [:]
    private var timer: DispatchWorkItem?
    private var asleep = false
    private let linger = 8.0

    public func start() {
        guard central == nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        // Only for the permission and the power state, never for scanning.
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    /// Something on screen shows the state: keep it live until `release`.
    public func acquire() { users += 1; failures = 0; step() }
    public func release() { users = max(0, users - 1); step() }
    /// Reads the state once.
    public func refresh() { failures = 0; if link == nil { openSoon(0) } }
    /// The same for other programs: they cannot restart the count of failed attempts or hold the channel open.
    public func refreshIfIdle() { if link == nil, failures == 0 { openSoon(0) } }

    public func set(_ setting: Setting) {
        guard device != nil else { return }
        apply(setting)
        pending.removeAll { $0.key == setting.key }
        pending.append(setting)
        if ready { flush() } else if link == nil { openSoon(0) }
    }

    /// Asks macOS to connect the earbuds, as a click in the Bluetooth menu does.
    public func connect() {
        guard device == nil, central?.state == .poweredOn, let buds = BudsLink.pairedBuds().first else { return }
        state.phase = .connecting
        buds.openConnection(self)
    }

    @objc public func connectionComplete(_ device: IOBluetoothDevice!, status: IOReturn) {
        if status == kIOReturnSuccess { adopt(device) } else if self.device == nil { state.phase = .away }
    }

    /// Closes the channel properly before the app quits.
    public func stop(_ done: @escaping @MainActor @Sendable () -> Void) {
        asleep = true
        closeLink()
        DispatchQueue.main.asyncAfter(deadline: .now() + (link == nil ? 0 : 1), execute: done)
    }

    // MARK: Channel

    private func step() {
        guard device != nil, !asleep else { return }
        if link == nil { if users > 0 { openSoon(0) } }
        else if ready { settle() }
    }

    /// With nobody watching, the channel closes after a moment.
    private func settle() {
        timer?.cancel()
        guard users == 0, pending.isEmpty, underway.isEmpty else { return }
        after(linger) { $0.closeLink() }
    }

    private func after(_ seconds: Double, _ action: @escaping (BudsController) -> Void) {
        timer?.cancel()
        let item = DispatchWorkItem { [weak self] in if let self { action(self) } }
        timer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func openSoon(_ delay: Double) {
        after(delay) { $0.openLink() }
    }

    private func openLink() {
        guard link == nil, !asleep, let device, device.isConnected() else { return }
        if state.phase == .unreachable { state.phase = .connecting }
        let link = BudsLink(device: device)
        self.link = link
        link.onEvent = { [weak self, weak link] event in
            MainActor.assumeIsolated { if let self, let link, self.link === link { self.handle(event) } }
        }
        link.open()
    }

    private func closeLink() {
        timer?.cancel()
        guard let link else { return }
        // From here on wishes wait for the next channel.
        ready = false
        closing = true
        link.close()
    }

    private func flush() {
        guard let link, ready else { return }
        // One at a time of each kind. A newer wish waits for the answer and then replaces the older one.
        for setting in pending where underway[setting.key] == nil {
            underway[setting.key] = setting
            link.write(setting)
        }
        pending.removeAll { underway[$0.key] == $0 }
        settle()
    }

    private func handle(_ event: BudsLink.Event) {
        switch event {
        case .ready:
            ready = true
            failures = 0
            state.live = true
            link?.subscribe()
            // The mode last: with its answer everything is there and the view opens in one go.
            for key in [Setting.Key.multipoint, .speechDetection, .volumeEq, .equalizer, .noise] { link?.read(key) }
            flush()
        case .runtime(let info):
            state.left = info.left ?? (info.leftInCase ? state.left : nil)
            state.right = info.right ?? (info.rightInCase ? state.right : nil)
            state.box = info.box
            state.leftInCase = info.leftInCase
            state.rightInCase = info.rightInCase
        case .setting(let setting):
            confirmed[setting.key] = setting
            if underway[setting.key] == nil, !isWanted(setting.key) { apply(setting) }
            if setting.key == .noise { state.phase = .connected }
        case .written(let setting):
            underway[setting.key] = nil
            confirmed[setting.key] = setting
            if !isWanted(setting.key) { apply(setting) }
            flush()
        case .writeFailed(let setting, _):
            underway[setting.key] = nil
            if !isWanted(setting.key) {
                if let old = confirmed[setting.key] { apply(old) }
                onRefused(setting)
            }
            flush()
        case .unsupported(let key): if key == .noise { state.phase = .connected }
        case .closed(let reason):
            link = nil
            ready = false
            state.live = false
            let planned = closing
            closing = false
            // What was never answered goes out again, unless there is a newer wish.
            pending += underway.values.filter { !isWanted($0.key) }
            underway = [:]
            guard device != nil, !asleep, users > 0 || !pending.isEmpty || state.phase == .connecting else { failures = 0; return }
            if planned { return openSoon(0.5) }
            // Taking out an earbud closes the channel, that is normal.
            failures += 1
            guard failures <= 3 else { return giveUp() }
            openSoon(1.5 * Double(failures))
        }
    }

    private func isWanted(_ key: Setting.Key) -> Bool { pending.contains { $0.key == key } }

    private func giveUp() {
        // The next request starts with fresh attempts.
        failures = 0
        let lost = pending
        pending = []
        for setting in lost {
            if let old = confirmed[setting.key] { apply(old) }
            onRefused(setting)
        }
        if state.phase == .connecting { state.phase = .unreachable }
    }

    private func apply(_ setting: Setting) {
        switch setting {
        case .noise(let mode): state.noise = mode
        case .multipoint(let on): state.multipoint = on
        case .speechDetection(let on): state.speechDetection = on
        case .volumeEq(let on): state.volumeEq = on
        case .equalizer(let bands): state.equalizer = bands
        case .onHeadDetection: break
        }
    }

    // MARK: Earbuds come and go

    private func look() {
        let buds = BudsLink.pairedBuds()
        guard let first = buds.first else { state.phase = .notPaired; return }
        state.name = first.name ?? state.name
        if first.isConnected() { adopt(first) } else { lost() }
    }

    private func adopt(_ found: IOBluetoothDevice) {
        guard device == nil else { return step() }
        device = found
        failures = 0
        state.name = found.name ?? state.name
        state.phase = .connecting
        disconnectNote = found.register(forDisconnectNotification: self, selector: #selector(disconnected(_:device:)))
        // Audio goes first.
        openSoon(users > 0 ? 0.3 : 1.5)
    }

    private func lost() {
        disconnectNote?.unregister()
        disconnectNote = nil
        device = nil
        pending = []
        underway = [:]
        closing = false
        confirmed = [:]
        timer?.cancel()
        let old = link
        link = nil
        ready = false
        old?.close()
        state = State(phase: .away, name: state.name)
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        if BudsLink.pairedBuds().contains(where: { $0.addressString == device.addressString }) { adopt(device) }
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        if device.addressString == self.device?.addressString { lost() }
    }

    @objc private func willSleep() { asleep = true; closeLink() }

    @objc private func didWake() {
        asleep = false
        failures = 0
        guard central?.state == .poweredOn else { return }
        if let device, device.isConnected() { if users > 0 || !pending.isEmpty || state.phase == .connecting { openSoon(1) } } else { look() }
    }
}

extension BudsController: @preconcurrency CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if connectNote == nil {
                connectNote = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
            }
            return look()
        }
        connectNote?.unregister()
        connectNote = nil
        lost()
        state.phase = central.state == .unauthorized ? .bluetoothDenied : .bluetoothOff
    }
}
