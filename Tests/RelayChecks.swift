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
        var opening = CallOpening()
        precondition(opening.prepare("") == nil)
        precondition(opening.prepare("Monday") == "OPEN\npsst!\nMonday")
        precondition(opening.prepare("Thursday") == "Thursday")
        precondition(opening.prepare("Monday") == "Monday")
        print("PASS • one psst opening per call across changes and re-pairing the same session")
        try checkDelegation()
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
        peer.receive(.prompt("test", 1, "context"))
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
        next.receive(.prompt("test", 1, "context"))
        guard case .ready = next.packets.last else { fatalError("resume") }
        next.receive(.muted(true))
        try await Task.sleep(for: .milliseconds(1250))
        precondition(relay.diagnostics == "Mic muted · Reply waiting")
        next.receive(.hangUp)
        precondition(next.closed && relay.code.isEmpty)
        print("Relay echo, heartbeat, playback, reconnection and hangup passed")
    }
}

extension RelayChecks {
    @MainActor static func checkDelegation() throws {
        let suite = "psst-tools-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let phone = CallSession(defaults: defaults)
        phone.reset(beginningWith: .snooze)
        phone.start()
        let revision = phone.revision
        var bridge = LiveTools()
        typealias JSON = LiveTools.JSON
        let config = LiveTools.configuration(phone.actionContext, revision: revision)
        let backend = config["responses"] as! JSON
        precondition((backend["tools"] as! [JSON]).count == 5 && JSONSerialization.isValidJSONObject(config))
        func begin(_ id: String) {
            let info = ["id":id, "target":"responses", "response_id":"r-" + id]
            _ = bridge.receive(["type":"session.delegation.created","delegation":info], revision:phone.revision, enabled:true)
            _ = bridge.receive(["type":"response.event","delegation_id":id,"event":["type":"response.created","response":["id":"r-" + id]] as JSON], revision:phone.revision, enabled:true)
        }
        func call(_ id: String, _ call: String, _ args: String, enabled: Bool = true) -> LiveTools.Effect? {
            let item = ["type":"function_call","name":"update_and_confirm","arguments":args,"call_id":call]
            let event: JSON = ["type":"response.output_item.done", "item":item]
            return bridge.receive(["type":"response.event","event":event,"delegation_id":id], revision:phone.revision, enabled:enabled)
        }
        begin("a")
        let args = "{\"revision\":\(revision),\"values\":[\"15 min\"]}"
        let transcript: JSON = ["type":"session.input_transcript.delta","delta":"sure go ahead"]
        precondition(bridge.receive(transcript, revision:revision, enabled:true) == nil)
        guard case .phone(let request) = call("a","tool1",args) else { fatalError("missing tool") }
        let encoded = try JSONEncoder().encode(Packet.action(request.id, request.action))
        guard case .action(let key, let action) = try JSONDecoder().decode(Packet.self, from:encoded) else { fatalError() }
        let reply = try JSONEncoder().encode(Packet.result(key, phone.execute(action), phone.voicePrompt()))
        guard case .result(let returned, let result, let nextPrompt) = try JSONDecoder().decode(Packet.self, from:reply),
              case .output(let callID, .completed) = bridge.finish(returned, result) else { fatalError("result") }
        precondition(phone.progress.receipts == ["Reminder in 15 min."])
        let events = LiveTools.continuation(callID, result, line: nextPrompt!.line)
        let output = (events[0]["item"] as! JSON)["output"] as! String
        let payload = try JSONDecoder().decode([String:String].self, from:Data(output.utf8))
        precondition(payload["line"] == phone.liveCue() && !output.contains("sent"))
        precondition(events.map { $0["type"] as! String } == ["response.item.create","response.create"])
        precondition((events[0]["item"] as! JSON)["call_id"] as? String == "tool1")
        precondition(call("a","tool1",args) == nil && bridge.finish(key,result) == nil)
        begin("b")
        phone.apply(.step(1))
        guard case .output(_, .stale) = call("b","tool2",args) else { fatalError("tap race") }
        begin("c")
        guard case .output(_, .invalid) = call("c","tool3","{}") else { fatalError("bad args") }
        begin("d")
        guard case .output(_, .stale) = call("d","tool4",args,enabled:false) else { fatalError("mute") }
        print("PASS • delegated Live event → phone → tool result, replay, tap race, muted and malformed calls")
    }
}
