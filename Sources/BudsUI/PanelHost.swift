import AppKit
import SwiftUI

/// Status item plus panel. While the panel is closed there is no view tree, no monitor and no timer.
@MainActor public final class PanelHost: NSObject {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
        var onCancel: () -> Void = {}
        override func cancelOperation(_ sender: Any?) { onCancel() }
    }

    private let item = NSStatusBar.system.statusItem(withLength: MenuBarIcon.width)
    private let model: BudsModel
    private let icon = MenuBarIcon()
    /// Tells the rest of the app when somebody is looking, so it can ask for fresh values only then.
    public var onVisible: (Bool) -> Void = { _ in }
    private var panel: Panel?
    private var monitor: Any?
    private static let maxHeight: CGFloat = 800

    public init(model: BudsModel) {
        self.model = model
        super.init()
        if let button = item.button {
            // The button gets its height, and with it the area for clicks, from its image alone.
            button.image = NSImage(size: NSSize(width: MenuBarIcon.width, height: 22), flipped: false) { _ in true }
            button.imagePosition = .imageOnly
            icon.frame = button.bounds
            icon.autoresizingMask = [.width, .height]
            button.addSubview(icon)
        }
        follow()
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: .leftMouseDown)
    }

    /// Runs once per change of the model, never on a clock.
    private func follow() {
        withObservationTracking {
            icon.show(model.phase == .connected ? model.mode : nil, connected: model.phase == .connected)
            item.button?.setAccessibilityLabel("\(model.name), \(model.status)" + (model.mode.map { ", \($0.name)" } ?? ""))
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
    }

    @objc private func toggle() { panel == nil ? open(takingKeys: true) : close() }
    /// For other programs: the panel appears without taking the keyboard.
    public func toggleQuietly() { panel == nil ? open(takingKeys: false) : close() }

    private func open(takingKeys: Bool) {
        guard let button = item.button, let window = button.window, let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let width = PanelView.width + 40
        let area = screen.visibleFrame
        let x = min(max(anchor.midX - width / 2, area.minX - 12), area.maxX - width + 12)
        let height = min(Self.maxHeight, anchor.minY - 6 - area.minY)
        let frame = NSRect(x: x, y: anchor.minY - 6 - height, width: width, height: height)

        // Taller than its contents and clear: the glass can grow inside without the window changing size.
        let panel = Panel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.onCancel = { [weak self] in self?.close() }
        panel.contentView = NSHostingView(rootView: PanelView(model: model).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))
        if takingKeys { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
        button.highlight(true)
        onVisible(true)
        self.panel = panel
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    public func close() {
        guard let panel else { return }
        self.panel = nil
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        onVisible(false)
        item.button?.highlight(false)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            panel.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated {
                panel.orderOut(nil)
                panel.contentView = nil
            }
        }
    }
}
