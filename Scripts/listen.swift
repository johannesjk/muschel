// Shows what Muschel tells other apps. Usage: swift Scripts/listen.swift <seconds> ['{"mode":"adaptive"}']
import Foundation
let center = DistributedNotificationCenter.default()
let start = Date()
center.addObserver(forName: .init("local.neobuds.state"), object: nil, queue: .main) {
    print(String(format: "%.2f", Date().timeIntervalSince(start)), $0.object as? String ?? "?"); fflush(stdout)
}
let command = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : #"{"hello":true}"#
DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
    center.postNotificationName(.init("local.neobuds.command"), object: command, userInfo: nil, deliverImmediately: true)
}
RunLoop.main.run(until: Date().addingTimeInterval(Double(CommandLine.arguments.dropFirst().first ?? "5") ?? 5))
