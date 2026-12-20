import SwiftUI

/// Transport status is independent of model readiness. A WebSocket handshake
/// alone doesn't prove that the phone captured or played a single sample.
struct AudioProgress {
    var incoming = 0
    private(set) var outgoing = 0
    private var lastSignal: Date?
    private var firstReply: Date?
    var route: String?
    var muted = false
    init(muted: Bool = false) { self.muted = muted }

    mutating func input(_ bytes: Data, now: Date = Date()) {
        incoming += bytes.count
        let signal = bytes.withUnsafeBytes { raw in
            stride(from: 0, to: raw.count - 1, by: 2).contains {
                abs(Int(raw.loadUnaligned(fromByteOffset: $0, as: Int16.self))) > 100
            }
        }
        if signal { lastSignal = now }
    }

    mutating func reply(_ count: Int, now: Date = Date()) {
        if firstReply == nil { firstReply = now }
        outgoing += count
    }

    // Leave turn-taking to GPT-Live. This only guards initial setup and playback.
    func timedOut(start: Date, now: Date = Date()) -> Bool {
        guard !verified else { return false }
        if let firstReply { return now.timeIntervalSince(firstReply) > 30 }
        return now.timeIntervalSince(lastSignal ?? start) > 30
    }

    var description: String {
        let heardInput = lastSignal.map { Date().timeIntervalSince($0) < 2 } ?? false
        let mic = muted ? "muted" : incoming == 0 ? "waiting" : heardInput ? "signal" : "quiet"
        let reply = outgoing == 0 ? "waiting" : route ?? "awaiting playback"
        return "Mic \(mic) · Reply \(reply)"
    }

    var verified: Bool { (incoming > 0 || muted) && outgoing > 0 && route != nil }
}

protocol RelayPeer: AnyObject {
    var receive: (Packet) -> Void { get set }
    var failed: (String) -> Void { get set }
    func advertise()
    func send(_ packet: Packet)
    func finish(_ packet: Packet)
    func close()
}
extension Peer: RelayPeer {}

@MainActor final class LiveRelay: ObservableObject {
    @Published var code = ""
    @Published var status = "Ready to pair"
    @Published var diagnostics = ""
    private var link: RelayPeer?
    private let makePeer: (String) -> RelayPeer

    init(makePeer: @escaping (String) -> RelayPeer = { Peer(name: "psst Mac", code: $0) }) {
        self.makePeer = makePeer
    }

    private var socket: URLSessionWebSocketTask?
    private var timer: Task<Void, Never>?
    private var monitor: Task<Void, Never>?
    private var started = false
    private var revision = 0
    private var cue = ""
    private var since = Date()
    private var audioStart = Date()
    private var ignoreBefore = 0
    private var key = ""
    private var progress = AudioProgress()
    private var connected = false
    private var lastContact = Date()
    private var recoveryDeadline: Date?
    private var greeted = false
    @Published private(set) var localCheck = false

    func pair(_ apiKey: String, local: Bool = false) {
        guard link == nil else { return }
        localCheck = local
        progress = AudioProgress()
        diagnostics = ""
        greeted = false
        key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        code = String(Int.random(in: 10000000...99999999))
        status = local ? "Local check • Enter this code on iPhone" : "Enter this code in the iPhone call"
        advertise()
        deadline(180, "Pairing expired")
    }

    private func advertise() {
        let peer = makePeer(code)
        link = peer
        peer.failed = { [weak self] reason in self?.lostLink(reason) }
        peer.receive = { [weak self] in self?.handle($0) }
        peer.advertise()
    }

    private func lostLink(_ reason: String) {
        guard started, connected else { stop(reason); return }
        connected = false
        link?.close()
        link = nil
        recoveryDeadline = Date().addingTimeInterval(15)
        status = "Phone link dropped. Reconnecting…"
        progress = AudioProgress(muted: progress.muted)
        advertise()
    }

    private func deadline(_ seconds: Int, _ message: String) {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.stop(message) }
        }
    }

    private func handle(_ packet: Packet) {
        lastContact = Date()
        switch packet {
        case .prompt(let text, let version):
            let changed = revision != version || cue != text
            cue = String(text.prefix(650))
            revision = version
            let resume = recoveryDeadline != nil
            recoveryDeadline = nil
            connected = true
            if resume {
                audioStart = Date()
                status = "Waiting for phone audio…"
                link?.send(.ready)
                if !localCheck { update() }
            } else if !started && socket == nil {
                if localCheck { ready() } else { connect() }
            } else if started && changed && !localCheck { update() }
        case .pcm(let data) where started && !data.isEmpty && data.count <= 48000:
            progress.input(data)
            if localCheck {
                // A local echo confirms both audio paths without an API key.
                progress.reply(data.count)
                link?.send(.pcm(data))
            } else {
                send(["type":"session.input_audio.append", "audio":data.base64EncodedString()])
                if !greeted { update() }
            }
        case .muted(let muted) where started:
            if progress.muted != muted && !localCheck {
                send(["type": muted ? "session.input_audio.mute" : "session.input_audio.unmute"])
            }
            progress.muted = muted
            if muted && !greeted && !localCheck { update() }
        case .ping: link?.send(.pong)
        case .playback(let route): progress.route = String(route.prefix(32))
        case .failure(let reason): stop(String(reason.prefix(160)))
        case .hangUp: stop("Call ended")
        default: break
        }
    }

    private func ready() {
        started = true
        status = "Waiting for phone audio…"
        since = Date()
        audioStart = since
        ignoreBefore = 0
        deadline(localCheck ? 30 : 600, localCheck ? "Audio check complete" : "Ten-minute demo limit reached")
        link?.send(.ready)
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { self?.tick() }
            }
        }
    }

    private func tick() {
        diagnostics = progress.description
        if let until = recoveryDeadline {
            if Date() > until { stop("Phone unreachable. Check Wi-Fi and pair again.") }
            return
        }
        if Date().timeIntervalSince(lastContact) > 6 {
            lostLink("Phone stopped responding")
            return
        }
        if progress.verified { status = localCheck ? "Local echo • no API" : "Live • audio flowing" }
        else if progress.outgoing > 0 { status = "Waiting for phone playback…" }
        else if progress.incoming > 0 { status = "Waiting for voice reply…" }
        if !localCheck && progress.timedOut(start: audioStart) {
            stop("No two-way audio. Try the local check.")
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
        The phone handles taps and spoken approvals. Never ask for a tap or a second confirmation.
        Sound like one continuous phone call. Accept a decision and a change in the same breath.
        Let the caller interrupt. Never list options unless asked. For a tentative change, briefly
        check the new proposal. Never ask again after a completed decision. Use the supplied bridge
        naturally in the next question, without pausing or announcing task numbers. A skipped topic
        gets only a bridge, no claim that it was completed. Never speak the cue instructions aloud.
        Wait for a phone cue marked "Completed in demo" before acknowledging an action. When it arrives,
        say its exact acknowledgment immediately, once, then ask the next question in the same breath.
        For an empty queue say just the acknowledgment and stop. Never narrate sending or processing.
        All actions are simulated. Never claim real delivery, invent a choice or advance on your own.
        """
        let session: [String:Any] = ["model":"gpt-live-1.2","instructions":instructions,
            "audio":["format":["type":"audio/pcm","rate":24000],"output":["voice":"marin"]]]
        send(["type":"session.start","session":session])
        Task { [weak self] in
            do {
                while self?.socket === ws {
                    let message = try await ws.receive()
                    guard self?.socket === ws else { return }
                    switch message {
                    case .string(let json): self?.accept(Data(json.utf8))
                    case .data(let data): self?.accept(data)
                    @unknown default: break
                    }
                }
            } catch {
                if self?.socket === ws { self?.stop("Live connection lost (\((error as NSError).code)).") }
            }
        }
    }

    private func update() {
        greeted = true
        ignoreBefore = max(0, Int(Date().timeIntervalSince(since) * 1000) - 100)
        send(["type":"session.commentary.append","delegation_id": NSNull(), "content":cue])
    }

    private func accept(_ data: Data) {
        guard let event = try? JSONSerialization.jsonObject(with: data) as? [String:Any] else { return }
        switch event["type"] as? String {
        case "session.started": ready()
        case "session.output_audio.delta":
            if connected, let chunk = event["delta"] as? String, let audio = Data(base64Encoded: chunk), !audio.isEmpty {
                progress.reply(audio.count)
                link?.send(.pcm(audio))
            }
        case "session.input_transcript.delta":
            guard let delta = event["delta"] as? String, (event["start_ms"] as? Int ?? Int.max) >= ignoreBefore else { return }
            link?.send(.transcript(delta, revision))
        case "error":
            let error = event["error"] as? [String:Any]
            let code = error?["code"] as? String ?? error?["type"] as? String ?? "request rejected"
            stop("GPT-Live error • \(code.prefix(72))")
        case "session.closed": stop("GPT-Live ended the call")
        default: break
        }
    }

    private func send(_ payload: [String:Any]) {
        guard let ws = socket, let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        ws.send(.string(String(decoding: data, as: UTF8.self))) { [weak self] error in
            if let error {
                Task { @MainActor in
                    if self?.socket === ws { self?.stop("Live send failed (\((error as NSError).code)).") }
                }
            }
        }
    }

    func stop(_ reason: String = "Mac disconnected") {
        timer?.cancel()
        monitor?.cancel()
        recoveryDeadline = nil
        connected = false
        key = ""
        code = ""
        cue = ""
        status = reason
        if started { diagnostics = progress.description }
        link?.finish(.failure(reason))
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
