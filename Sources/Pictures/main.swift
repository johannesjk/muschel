import AppKit
import SwiftUI
import BudsUI

// Draws the views into PNG files. The windows are never ordered in, so nothing appears on screen.
let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Design")
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

@MainActor func buds(_ change: (BudsModel) -> Void = { _ in }) -> BudsModel {
    let m = BudsModel(phase: .connected, mode: .cancelling)
    m.left = Bud(Battery(86)); m.right = Bud(Battery(82)); m.caseBattery = Battery(64)
    m.equalizer = [3, 2, -1, 1.5, 2.5]; m.ownEqualizer = m.equalizer; m.conversation = true; m.multipoint = false
    change(m)
    return m
}

/// Stands in for the glass, which only exists on a real screen.
struct Stage: View {
    let model: BudsModel
    let dark: Bool
    var equalizer = false
    /// Films need a fixed height, as in the real panel.
    var height: CGFloat?
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        PanelView(model: model, surface: .plain, equalizerOpen: equalizer)
            .background {
                shape.fill(dark ? Color(red: 0.13, green: 0.14, blue: 0.17).opacity(0.88) : Color.white.opacity(0.80))
                    .shadow(color: .black.opacity(dark ? 0.45 : 0.18), radius: 18, y: 8)
            }
            .overlay(shape.strokeBorder(.white.opacity(dark ? 0.16 : 0.7), lineWidth: 1))
            .animation(.spring(response: 0.42, dampingFraction: 0.90), value: model.phase) // the stand-in follows like the glass
            .padding(28)
            .frame(height: height, alignment: .top)
            .background(LinearGradient(colors: dark ? [Color(red: 0.10, green: 0.13, blue: 0.26), Color(red: 0.22, green: 0.12, blue: 0.27)]
                                                    : [Color(red: 0.72, green: 0.84, blue: 0.96), Color(red: 0.95, green: 0.83, blue: 0.80)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .environment(\.colorScheme, dark ? .dark : .light)
    }
}

@MainActor func wait(_ seconds: Double) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

@MainActor func window(_ stage: Stage) -> NSWindow {
    let host = NSHostingView(rootView: stage)
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: stage.dark ? .darkAqua : .aqua)
    window.contentView = host
    return window
}

@MainActor func picture(_ window: NSWindow) -> NSBitmapImageRep {
    let view = window.contentView!
    view.layoutSubtreeIfNeeded()
    let size = view.bounds.size
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    view.cacheDisplay(in: view.bounds, to: rep)
    return rep
}

@MainActor func save(_ rep: NSBitmapImageRep, _ name: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name + ".png"))
}

/// Several pictures side by side.
@MainActor func sheet(_ reps: [NSBitmapImageRep], columns: Int, scale: CGFloat, _ name: String) {
    let rows = stride(from: 0, to: reps.count, by: columns).map { Array(reps[$0..<min($0 + columns, reps.count)]) }
    let width = rows.map { $0.reduce(0) { $0 + $1.size.width } }.max()! * scale
    let heights = rows.map { $0.map(\.size.height).max()! * scale }
    let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(heights.reduce(0, +)), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
    NSGraphicsContext.current?.imageInterpolation = .high
    NSColor(white: name.contains("hell") ? 0.93 : 0.12, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: CGFloat(out.pixelsWide), height: CGFloat(out.pixelsHigh)).fill()
    var top = heights.reduce(0, +)
    for (row, height) in zip(rows, heights) {
        var x: CGFloat = 0
        for rep in row {
            let size = NSSize(width: rep.size.width * scale, height: rep.size.height * scale)
            rep.draw(in: NSRect(x: x, y: top - size.height, width: size.width, height: size.height))
            x += size.width
        }
        top -= height
    }
    NSGraphicsContext.restoreGraphicsState()
    save(out, name)
}

let states: [(String, BudsModel, Bool)] = [
    ("verbunden", buds(), false),
    ("equalizer", buds { $0.mode = .transparency }, true),
    ("ein-bud-im-case", buds { $0.mode = .adaptive; $0.left = Bud(Battery(41, charging: true), inCase: true); $0.right = Bud(Battery(18)) }, false),
    ("fehler", buds { $0.mode = .off; $0.problem = "Der Modus wurde nicht übernommen." }, false),
    ("kein-bud-im-ohr", buds { $0.mode = nil; $0.left = Bud(Battery(86, charging: true), inCase: true); $0.right = Bud(Battery(82, charging: true), inCase: true) }, false),
    ("nicht-erreichbar", BudsModel(phase: .unreachable), false),
    ("verbindet", BudsModel(phase: .connecting), false),
    ("nicht-verbunden", BudsModel(phase: .disconnected), false),
    ("bluetooth-nicht-erlaubt", BudsModel(phase: .bluetoothDenied), false),
    ("bluetooth-aus", BudsModel(phase: .bluetoothOff), false),
]
for dark in [false, true] {
    var all: [NSBitmapImageRep] = []
    for (name, model, equalizer) in states {
        let w = window(Stage(model: model, dark: dark, equalizer: equalizer))
        wait(1.6)
        let rep = picture(w)
        all.append(rep)
    }
    sheet(all, columns: 5, scale: 1, "uebersicht-\(dark ? "dunkel" : "hell")")
}

