import BudsKit
import Foundation

/// The way for other apps on this Mac (NeoBar's Touch Bar) to show and change the state.
/// Local distributed notifications: nothing runs while nobody sends. The text is the notification's object, as JSON.
/// The names keep the app's first name, so that apps which know them go on working.
///   out  local.neobuds.state    {"phase":"connected","mode":"transparency","left":{"level":100,"charging":false},…}
///   in   local.neobuds.command  {"mode":"cancelling"} | {"refresh":true} | {"hello":true} | {"panel":true}
@MainActor final class Remote: NSObject {
    static let stateName = Notification.Name("local.neobuds.state")
    static let commandName = Notification.Name("local.neobuds.command")

    struct Report: Codable, Equatable {
        var phase: String
        var live: Bool
        var mode: String?
        var left, right, box: Battery?
        var leftInCase, rightInCase: Bool
    }
    private struct Command: Codable { var mode: String?; var refresh: Bool?; var hello: Bool?; var panel: Bool? }

    var onPanel: () -> Void = {}
    private let controller: BudsController
    private var last: String?
    // Any program can send commands, so each kind has a shortest distance.
    private var lastRefresh = Date.distantPast, lastPanel = Date.distantPast, lastHello = Date.distantPast, lastMode = Date.distantPast
    private var waitingMode: NoiseMode?

    private func due(_ last: inout Date, _ distance: Double) -> Bool {
        guard abs(last.timeIntervalSinceNow) >= distance else { return false }
        last = Date()
        return true
    }

    /// Quick changes are fine, but only the newest one goes out, at most three per second.
    private func choose(_ mode: NoiseMode) {
        let isWaiting = waitingMode != nil
        waitingMode = mode
        guard !isWaiting else { return }
        let delay = max(0, 0.35 - abs(lastMode.timeIntervalSinceNow))
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let mode = self.waitingMode else { return }
                self.waitingMode = nil
                self.lastMode = Date()
                if self.controller.state.noise != nil, self.controller.state.noise != mode { self.controller.set(.noise(mode)) }
            }
        }
    }

    init(controller: BudsController) {
        self.controller = controller
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(received(_:)), name: Self.commandName, object: nil,
                                                            suspensionBehavior: .deliverImmediately)
    }

    static func name(_ mode: NoiseMode) -> String {
        switch mode { case .off: "off"; case .cancelling: "cancelling"; case .transparency: "transparency"; case .adaptive: "adaptive" }
    }

    func publish(_ state: BudsController.State, force: Bool = false) {
        let report = Report(phase: "\(state.phase)", live: state.live, mode: state.noise.map(Self.name),
                            left: state.left, right: state.right, box: state.box, leftInCase: state.leftInCase, rightInCase: state.rightInCase)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(report), let text = String(data: data, encoding: .utf8), force || text != last else { return }
        last = text
        DistributedNotificationCenter.default().postNotificationName(Self.stateName, object: text, userInfo: nil, deliverImmediately: true)
    }

    @objc private func received(_ note: Notification) {
        guard let text = note.object as? String, text.utf8.count < 1000,
              let command = try? JSONDecoder().decode(Command.self, from: Data(text.utf8)) else { return }
        if let mode = NoiseMode.allCases.first(where: { Self.name($0) == command.mode }) { choose(mode) }
        if command.refresh == true, controller.state.phase == .connected, !controller.state.live, due(&lastRefresh, 15) { controller.refreshIfIdle() }
        if command.panel == true, due(&lastPanel, 0.5) { onPanel() }
        if command.hello == true, due(&lastHello, 0.2) { publish(controller.state, force: true) }
    }
}
