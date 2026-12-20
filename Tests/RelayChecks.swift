import Foundation

private final class Probe: RelayPeer {
    var receive: (Packet) -> Void = { _ in }
    var failed: (String) -> Void = { _ in }
    var packets = [Packet]()
    var closed = false
    func advertise() {}
    func send(_ packet: Packet) { packets.append(packet) }
    func close() { closed = true }
    func finish(_ packet: Packet) { send(packet); close() }
}

@main enum RelayChecks {
    @MainActor static func main() async throws {
        let start = Date()
        var progress = AudioProgress()
        precondition(progress.timedOut(start: start, now: start.addingTimeInterval(31)))
        for second in 0...65 {
            let now = start.addingTimeInterval(Double(second))
            progress.input(Data([0, 8]), now: now)
            precondition(!progress.timedOut(start: start, now: now))
        }
        progress.reply(480, now: start.addingTimeInterval(66))
        precondition(!progress.timedOut(start: start, now: start.addingTimeInterval(67)))
        precondition(progress.timedOut(start: start, now: start.addingTimeInterval(97)))
        progress.route = "Headphones"
        precondition(!progress.timedOut(start: start, now: start.addingTimeInterval(98)))
        var probes = [Probe]()
        let relay = LiveRelay { _ in
            let peer = Probe()
            probes.append(peer)
            return peer
        }
        relay.pair("", local: true)
        let code = relay.code
        let peer = probes[0]
        peer.receive(.prompt("test", 1))
        guard case .ready = peer.packets.last else { fatalError("missing ready") }
        peer.receive(.ping)
        guard case .pong = peer.packets.last else { fatalError("heartbeat") }
        let samples = Data([0, 0, 255, 127])
        peer.receive(.pcm(samples))
        guard case .pcm(let result) = peer.packets.last, result == samples else { fatalError("echo") }
        try await Task.sleep(for: .milliseconds(1250))
        precondition(relay.status.contains("Waiting for phone playback"))
        peer.receive(.pcm(samples))
        peer.receive(.playback("Earpiece"))
        try await Task.sleep(for: .milliseconds(1250))
        precondition(relay.status.contains("Local echo") && relay.diagnostics.contains("Mic signal · Reply Earpiece"))
        peer.failed("lost")
        precondition(peer.closed && probes.count == 2 && relay.code == code)
        let next = probes[1]
        next.receive(.prompt("test", 1))
        guard case .ready = next.packets.last else { fatalError("resume") }
        next.receive(.muted(true))
        try await Task.sleep(for: .milliseconds(1250))
        precondition(relay.diagnostics == "Mic muted · Reply waiting")
        next.receive(.hangUp)
        precondition(next.closed && relay.code.isEmpty)
        print("Relay echo, heartbeat, playback, reconnection and hangup passed")
    }
}
