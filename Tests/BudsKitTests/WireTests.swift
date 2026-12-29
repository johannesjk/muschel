import Foundation
import Testing
@testable import BudsKit

@Test func checksumMatchesTheStandard() { #expect(Frame.checksum("123456789".utf8) == 0xCBF4_3926) }

@Test func knownHashes() {
    #expect(Method.service == 0x7ede_71ea)
    #expect(Method.softwareInfo.hash == 0x7199_fa44)
    #expect(Method.settingsChanges.hash == 0x2821_adf5)
}

@Test func frameEscapesAndSurvivesChunks() {
    let payload = Data([0x7E, 0x42, 0x7D, 0x00, 0x5E])
    let frame = Frame.encode(address: 0x2680, payload: payload)
    #expect(frame.first == 0x7E && frame.last == 0x7E)
    #expect(!frame.dropFirst().dropLast().contains(0x7E))
    #expect(frame.starts(with: [0x7E, 0x00, 0x9B, 0x03, 0x7D, 0x5E, 0x42, 0x7D, 0x5D, 0x00, 0x5E]))
    var decoder = Frame.Decoder()
    var got: [(address: UInt32, payload: Data)] = []
    for byte in frame + frame { got += decoder.feed(Data([byte])) }
    #expect(got.count == 2 && got.allSatisfy { $0.address == 0x2680 && $0.payload == payload })
    var broken = frame; broken[6] ^= 1
    #expect(decoder.feed(broken).isEmpty)
}

@Test func batteryKnowsWhatItDoesNotKnow() {
    // Left 0 % without charging means unknown, right 55 % charging, right one in the case.
    let info = RuntimeInfo(Data([0x32, 8, 0x12, 0, 0x1A, 4, 8, 55, 16, 2, 0x3A, 2, 8, 1]))
    #expect(info?.left == nil && info?.box == nil)
    #expect(info?.right == Battery(level: 55, charging: true))
    #expect(info?.rightInCase == true && info?.leftInCase == false)
}

@Test func noModeWhenNotWorn() { #expect(Setting(reply: Data([0x22, 2, 0x68, 0])) == .noise(nil)) }

@Test func packetsRoundTrip() {
    let packet = RpcPacket(kind: .stream, channel: 21, service: Method.service, method: Method.readSetting.hash, payload: Data([1, 2]), status: 3, call: .max)
    #expect(RpcPacket(packet.encoded) == packet)
}

@Test func settingsRoundTrip() {
    for setting in [Setting.noise(.adaptive), .multipoint(false), .speechDetection(true), .equalizer([-6, 0, 1.5, 3, 6])] {
        #expect(Setting(reply: setting.writeRequest) == setting)
    }
    #expect(Setting.noise(.transparency).writeRequest == Data([0x22, 2, 0x68, 3]))
}

@Test func garbageNeverCrashes() {
    var random = SystemRandomNumberGenerator()
    var decoder = Frame.Decoder()
    for _ in 0..<20_000 {
        let data = Data((0..<Int.random(in: 0...40, using: &random)).map { _ in UInt8.random(in: 0...255, using: &random) })
        _ = RpcPacket(data); _ = RuntimeInfo(data); _ = Setting(reply: data); _ = decoder.feed(data)
    }
}

@Test func equalizerRefusesNonsense() {
    #expect(Setting(reply: Setting.equalizer([.nan, 9, -9, 1, 2]).writeRequest) == .equalizer([0, 6, -6, 1, 2]))
    // The same message with a NaN put in where the 6 is.
    var data = Setting.equalizer([6, 0, 0, 0, 0]).writeRequest
    let six = withUnsafeBytes(of: Float(6).bitPattern.littleEndian) { Data($0) }
    guard let place = data.range(of: six) else { Issue.record("no gain found"); return }
    data.replaceSubrange(place, with: withUnsafeBytes(of: Float.nan.bitPattern.littleEndian) { Data($0) })
    #expect(Setting(reply: data) == nil)
}
