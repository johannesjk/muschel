import BudsKit
import Foundation
import IOBluetooth

// Usage: BudsProbe <seconds> [noise off|cancelling|transparency|adaptive]. Without "noise" nothing is changed.
setvbuf(stdout, nil, _IOLBF, 0)
let start = Date()
func say(_ text: String) { print(String(format: "%6.2f  ", Date().timeIntervalSince(start)) + text) }
let arguments = Array(CommandLine.arguments.dropFirst())
let seconds = arguments.first.flatMap(Double.init) ?? 15
let wanted: NoiseMode? = arguments.count == 3 && arguments[1] == "noise"
    ? ["off": .off, "cancelling": .cancelling, "transparency": .transparency, "adaptive": .adaptive][arguments[2]] : nil

guard let device = BudsLink.pairedBuds().first else { say("keine Pixel Buds gekoppelt oder kein Bluetooth-Zugriff"); exit(2) }
say("gefunden: \(device.name ?? "?"), verbunden: \(device.isConnected())")
let link = BudsLink(device: device)
link.log = { say("   " + $0) }
link.onEvent = { event in
    switch event {
    case .ready:
        say("BEREIT")
        link.subscribe()
        Setting.Key.allCases.forEach(link.read)
        if let wanted { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { say("schreibe \(wanted)"); link.write(.noise(wanted)) } }
    case .closed(let reason): say("ZU: \(reason)"); exit(reason == .closed ? 0 : 1)
    default: say("\(event)")
    }
}
link.open()
DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
    say("Ende, Audio-Verbindung vorher: \(device.isConnected())")
    link.onEvent = { _ in }
    link.close()
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { say("nach dem Schließen verbunden: \(device.isConnected())"); exit(0) }
}
RunLoop.main.run()
