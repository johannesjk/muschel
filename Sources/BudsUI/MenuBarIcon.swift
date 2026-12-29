import AppKit
import Symbols

/// Earbuds with a small sign for the mode. Its width never changes, so the neighbours stay put.
@MainActor public final class MenuBarIcon: NSView {
    public static let width: CGFloat = 40
    private let buds = NSImageView()
    private let sign = NSImageView()
    private var current: NoiseMode?

    public init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 24))
        buds.image = Self.symbol("earbuds", 14, .regular)
        for view in [buds, sign] {
            view.translatesAutoresizingMaskIntoConstraints = false
            view.contentTintColor = .labelColor
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
        }
        buds.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 3).isActive = true
        sign.centerXAnchor.constraint(equalTo: trailingAnchor, constant: -9).isActive = true
        sign.alphaValue = 0
        alphaValue = 0.4
    }

    required init?(coder: NSCoder) { nil }

    /// Clicks belong to the status button underneath.
    public override func hitTest(_ point: NSPoint) -> NSView? { nil }

    public func show(_ mode: NoiseMode?, connected: Bool) {
        let shown = mode == .off ? nil : mode
        if shown != current, let shown, let image = Self.symbol(shown.symbol, 9, .semibold) {
            if current == nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { sign.image = image }
            else { sign.setSymbolImage(image, contentTransition: .replace) }
        }
        current = shown
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            sign.animator().alphaValue = shown == nil ? 0 : 1
            animator().alphaValue = connected ? 1 : 0.4
        }
    }

    private static func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }
}
