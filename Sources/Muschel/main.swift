import AppKit
import BudsKit
import BudsUI
import ServiceManagement

/// Connects the earbuds (BudsKit) with what is on screen (BudsUI) and with other apps (Remote).
@MainActor final class App: NSObject, NSApplicationDelegate {
    private let controller = BudsController()
    private let model = BudsModel()
    private var host: PanelHost?
    private var remote: Remote?
    private var forget: DispatchWorkItem?
    private static let ownKey = "ownEqualizer"

    func applicationDidFinishLaunching(_ notification: Notification) {
        let host = PanelHost(model: model)
        let remote = Remote(controller: controller)
        self.host = host
        self.remote = remote
        remote.onPanel = { [weak host] in host?.toggleQuietly() }
        if let saved = (UserDefaults.standard.array(forKey: Self.ownKey) as? [NSNumber])?.map(\.floatValue),
           saved.count == 5, saved.allSatisfy({ $0.isFinite && abs($0) <= 6 }) { model.ownEqualizer = saved }
        model.startsAtLogin = SMAppService.mainApp.status == .enabled
        model.send = { [weak self] in self?.fulfil($0) }
        host.onVisible = { [weak self] visible in
            guard let self else { return }
            if visible {
                self.model.startsAtLogin = SMAppService.mainApp.status == .enabled
                self.controller.acquire()
            } else { self.controller.release() }
        }
        controller.onChange = { [weak self] state in
            self?.show(state)
            self?.remote?.publish(state)
        }
        controller.onRefused = { [weak self] setting in
            self?.tell(setting.key == .noise ? "Der Modus wurde nicht übernommen." : "Die Änderung wurde nicht übernommen.")
        }
        controller.start()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        controller.stop { NSApp.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    private func put<T: Equatable>(_ path: ReferenceWritableKeyPath<BudsModel, T>, _ value: T) {
        if model[keyPath: path] != value { model[keyPath: path] = value }
    }

    private func show(_ state: BudsController.State) {
        put(\.name, state.name)
        put(\.left, Bud(state.left.map { .init($0.level, charging: $0.charging) }, inCase: state.leftInCase))
        put(\.right, Bud(state.right.map { .init($0.level, charging: $0.charging) }, inCase: state.rightInCase))
        put(\.caseBattery, state.box.map { .init($0.level, charging: $0.charging) })
        put(\.mode, state.noise.map(Self.shown))
        put(\.conversation, state.speechDetection)
        put(\.multipoint, state.multipoint)
        if let gains = state.equalizer { keepOwn(gains) }
        put(\.equalizer, state.equalizer)
        put(\.phase, { switch state.phase {
            case .connected: .connected
            case .connecting: .connecting
            case .away, .notPaired: .disconnected
            case .unreachable: .unreachable
            case .bluetoothOff: .bluetoothOff
            case .bluetoothDenied: .bluetoothDenied
        } }())
    }

    /// The values the earbuds had before this app ever changed them stay reachable for good.
    private func keepOwn(_ gains: [Float]) {
        guard model.ownEqualizer == nil,
              !EqualizerPreset.allCases.contains(where: { zip($0.gains, gains).allSatisfy { abs($0 - $1) < 0.05 } }) else { return }
        model.ownEqualizer = gains
        UserDefaults.standard.set(gains.map { NSNumber(value: $0) }, forKey: Self.ownKey)
    }

    private func tell(_ text: String) {
        model.problem = text
        forget?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.model.problem = nil }
        forget = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: item)
    }

    private func fulfil(_ wish: BudsModel.Wish) {
        switch wish {
        case .connect: controller.connect()
        case .retry: controller.refresh()
        case .mode(let mode): controller.set(.noise(Self.sent(mode)))
        case .equalizer(let gains): controller.set(.equalizer(gains))
        case .conversation(let on): controller.set(.speechDetection(on))
        case .multipoint(let on): controller.set(.multipoint(on))
        case .openBluetoothSettings: settings("com.apple.BluetoothSettings")
        case .openPrivacySettings: settings("com.apple.preference.security?Privacy_Bluetooth")
        case .startAtLogin(let on):
            do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { tell("Der Start bei der Anmeldung ließ sich nicht ändern.") }
            model.startsAtLogin = SMAppService.mainApp.status == .enabled
        case .quit: NSApp.terminate(nil)
        }
    }

    private func settings(_ pane: String) {
        host?.close()
        if let url = URL(string: "x-apple.systempreferences:" + pane) { NSWorkspace.shared.open(url) }
    }

    private static func shown(_ mode: BudsKit.NoiseMode) -> BudsUI.NoiseMode {
        switch mode { case .off: .off; case .cancelling: .cancelling; case .transparency: .transparency; case .adaptive: .adaptive }
    }
    private static func sent(_ mode: BudsUI.NoiseMode) -> BudsKit.NoiseMode {
        switch mode { case .off: .off; case .cancelling: .cancelling; case .transparency: .transparency; case .adaptive: .adaptive }
    }
}

MainActor.assumeIsolated {
    let app = App()
    NSApplication.shared.delegate = app
    NSApplication.shared.setActivationPolicy(.accessory)
    withExtendedLifetime(app) { NSApplication.shared.run() }
}
