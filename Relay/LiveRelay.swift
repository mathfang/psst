import SwiftUI

@MainActor final class LiveRelay: ObservableObject {
    @Published var code = ""
    @Published var status = "Ready to pair"
    private var link: Peer?
    private var socket: URLSessionWebSocketTask?
    private var timer: Task<Void, Never>?
    private var started = false
    private var revision = 0
    private var cue = ""
    private var since = Date()
    private var ignoreBefore = 0
    private var key = ""

    func pair(_ apiKey: String) {
        key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        code = String(Int.random(in: 10000000...99999999))
        status = "Enter this code in the iPhone call"
        let peer = Peer(name: "psst Mac", code: code)
        link = peer
        peer.failed = { [weak self] reason in self?.stop(reason) }
        peer.receive = { [weak self] in self?.handle($0) }
        peer.advertise()
        deadline(180, "Pairing expired")
    }

    private func deadline(_ seconds: Int, _ message: String) {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.stop(message) }
        }
    }

    private func handle(_ packet: Packet) {
        switch packet {
        case .prompt(let text, let version):
            cue = String(text.prefix(650))
            revision = version
            if socket == nil { connect() }
            else if started { update() }
        case .pcm(let data) where started && data.count <= 48000:
            send(["type":"session.input_audio.append", "audio":data.base64EncodedString()])
        case .muted(let muted) where started:
            send(["type": muted ? "session.input_audio.mute" : "session.input_audio.unmute"])
        case .hangUp: stop("Call ended")
        default: break
        }
    }

    private func connect() {
        status = "Connecting to GPT-Live…"
        deadline(20, "Connection timed out")
        var request = URLRequest(url: URL(string: "wss://api.openai.com/v1/live/sessions")!)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        key = ""
        let ws = URLSession(configuration: .ephemeral).webSocketTask(with: request)
        socket = ws
        ws.resume()
        let instructions = """
        You are psst, a quiet voice for a simulated inbox. Ask one concise question at a time.
        Speak first. Read the current prompt and suggestion. Acknowledge interruptions briefly.
        The phone owns the decision. When it changes, follow the new selection immediately.
        Do not invent choices, send anything, claim delivery, or move on by yourself.
        Speak the new selection after a silent change. On review read the exact draft.
        Current phone state: \(cue)
        """
        let session: [String:Any] = ["model":"gpt-live-1.2","instructions":instructions,
            "audio":["format":["type":"audio/pcm","rate":24000],"output":["voice":"marin"]]]
        send(["type":"session.start","session":session])
        Task { [weak self] in
            do {
                while self?.socket === ws {
                    let message = try await ws.receive()
                    guard self?.socket === ws else { return }
                    if case .string(let json) = message { self?.accept(json) }
                }
            } catch {
                if self?.socket === ws { self?.stop("Live disconnected. Check internet and project access.") }
            }
        }
    }

    private func update() {
        ignoreBefore = max(0, Int(Date().timeIntervalSince(since) * 1000) - 100)
        send(["type":"session.instructions.append","delegation_id": NSNull(),
              "content":"Phone state changed. Say this briefly now, replacing the previous question: \(cue)"])
    }

    private func accept(_ json: String) {
        guard let event = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String:Any] else { return }
        switch event["type"] as? String {
        case "session.started":
            started = true
            status = "Live • audio only"
            since = Date()
            ignoreBefore = 0
            deadline(600, "Ten-minute demo limit reached")
            link?.send(.ready)
            update()
        case "session.output_audio.delta":
            if let chunk = event["delta"] as? String, let data = Data(base64Encoded: chunk) { link?.send(.pcm(data)) }
        case "session.input_transcript.delta":
            guard let delta = event["delta"] as? String, (event["start_ms"] as? Int ?? Int.max) >= ignoreBefore else { return }
            link?.send(.transcript(delta, revision))
        case "error": stop("Live rejected a request. Check API access and billing.")
        case "session.closed": stop("Call ended")
        default: break
        }
    }

    private func send(_ payload: [String:Any]) {
        guard let ws = socket, let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        ws.send(.string(String(decoding: data, as: UTF8.self))) { [weak self] error in
            if error != nil {
                Task { @MainActor in
                    if self?.socket === ws { self?.stop("Unable to reach GPT-Live.") }
                }
            }
        }
    }

    func stop(_ reason: String = "Ready to pair") {
        timer?.cancel()
        key = ""
        code = ""
        cue = ""
        status = reason
        link?.close()
        link = nil
        if let ws = socket {
            socket = nil
            if started {
                Task {
                    try? await ws.send(.string(#"{"type":"session.close"}"#))
                    try? await Task.sleep(for: .seconds(1))
                    ws.cancel(with: .normalClosure, reason: nil)
                }
            } else { ws.cancel(with: .goingAway, reason: nil) }
        }
        started = false
    }
}
