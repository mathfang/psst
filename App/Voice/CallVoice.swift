import AVFoundation
import Combine

@MainActor final class CallVoice: ObservableObject {
    enum Mode { case silent, searching, live, muted }
    @Published private(set) var mode: Mode = .silent
    @Published private(set) var route = ""
    @Published private(set) var reconnecting = false
    @Published var error: String?
    private var deliveredRevision: Int?
    private var link: Peer?
    private var audio: DuplexAudio?
    private var timeout: Task<Void, Never>?
    private var monitor: Task<Void, Never>?
    private var closingPause: Task<Void, Never>?
    private var subscriptions = Set<AnyCancellable>()
    private weak var session: CallSession?
    private var attempt = UUID()
    private var code = ""
    private var lastContact = Date()
    private var lastCapture = Date()
    private var reportedRoute: String?
    private var restartCount = 0
    private var wasMuted = false

    init() {
        let events = NotificationCenter.default
        events.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] note in
                guard let self, self.audio != nil else { return }
                let old = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
                let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                if raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue,
                   let port = old?.outputs.first?.portType, port != .builtInReceiver && port != .builtInSpeaker {
                    self.fail("Headphones or external audio disconnected. Voice paused for privacy.")
                } else {
                    self.route = DuplexAudio.route
                }
            }.store(in: &subscriptions)
        events.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] note in
                guard let self, self.audio != nil else { return }
                if let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   AVAudioSession.InterruptionType(rawValue: raw) == .began {
                    self.fail("iOS interrupted the audio session. Reconnect after the interruption.")
                }
            }.store(in: &subscriptions)
    }

    func connect(_ pairingCode: String, to session: CallSession) {
        stop()
        self.session = session
        code = pairingCode
        error = nil
        let id = attempt
        mode = .searching
        Task {
            let granted = await AVAudioApplication.requestRecordPermission()
            guard id == attempt else { return }
            guard granted else { fail("Allow microphone access in Settings to speak."); return }
            findMac()
        }
    }

    private func findMac() {
        let id = attempt
        let peer = Peer(name: "psst iPhone", code: code)
        link = peer
        peer.connected = { [weak self] in self?.update(pairing: true) }
        peer.failed = { [weak self] message in
            if self?.attempt == id { self?.lostLink(message) }
        }
        peer.receive = { [weak self] packet in
            if self?.attempt == id { self?.receive(packet) }
        }
        peer.find()
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.reconnecting == true ? 15 : 30))
            if !Task.isCancelled && self?.attempt == id {
                self?.fail("Mac unreachable. Check Wi-Fi and the relay window, then pair again.")
            }
        }
    }

    private func lostLink(_ reason: String) {
        if session?.phase == .finished { stop(); return }
        guard mode == .live || mode == .muted else { fail(reason); return }
        wasMuted = mode == .muted
        reconnecting = true
        mode = .searching
        monitor?.cancel()
        link?.close()
        link = nil
        audio?.stop()
        audio = nil
        let id = UUID()
        attempt = id
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled && self?.attempt == id { self?.findMac() }
        }
    }

    private var scrubbing = false

    func setScrubbing(_ active: Bool) {
        scrubbing = active
        if !active { update() }
    }

    func update(pairing: Bool = false) {
        guard let session else { return }
        if session.phase == .idle { stop(); return }
        guard let link else { if session.phase == .finished { stop() }; return }
        // Keep revisions current during a drag but speak only the final proposal.
        if scrubbing && !pairing && session.phase == .asking { return }
        if !pairing && deliveredRevision == session.revision { return }
        let prompt = session.voicePrompt(opening: pairing)
        if !prompt.line.isEmpty {
            link.send(.prompt(prompt.line, prompt.revision, prompt.context))
        }
        if !pairing { feedback(session) }
    }

    private func feedback(_ session: CallSession) {
        deliveredRevision = session.revision
        audio?.flush()
        let chime = session.sentReply && audio?.isRunning == true
        if chime { audio?.play(SendChime.pcm) {} }
        if session.phase == .finished {
            // Mute input immediately. Bound the closing turn even if playback stalls.
            guard session.affirmation != nil, mode == .live || mode == .muted else { stop(); return }
            monitor?.cancel()
            mode = .muted
            link?.send(.muted(true))
            let id = attempt
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(16))
                if !Task.isCancelled && self?.attempt == id { self?.stop() }
            }
        }
    }

    private func startAudio() {
        audio?.stop()
        let engine = DuplexAudio()
        audio = engine
        lastCapture = Date()
        reportedRoute = nil
        do {
            try engine.start(fallback: restartCount > 0) { [weak self, weak engine] bytes in
                DispatchQueue.main.async {
                    guard let self, let engine, self.audio === engine else { return }
                    self.lastCapture = Date()
                    if self.mode == .live { self.link?.send(.pcm(bytes)) }
                }
            }
            route = DuplexAudio.route
            lastCapture = Date()
        } catch {
            if restartCount == 0 {
                restartCount = 1
                startAudio()
                return
            }
            let e = error as NSError
            fail("iPhone audio failed to start (\(e.domain) \(e.code)). Check the input route.")
        }
    }

    private func watch(_ id: UUID) {
        monitor?.cancel()
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled, self.attempt == id else { return }
                if Date().timeIntervalSince(self.lastContact) > 6 {
                    self.lostLink("Mac stopped responding.")
                    return
                }
                self.link?.send(.ping)
                guard self.attempt == id else { return }
                if self.audio?.isRunning != true || Date().timeIntervalSince(self.lastCapture) > 3 {
                    if self.restartCount >= 1 {
                        self.fail("No microphone buffers on \(self.route) after both capture attempts. Try the built-in mic.")
                        return
                    }
                    self.restartCount += 1
                    self.startAudio()
                }
            }
        }
    }

    private func receive(_ packet: Packet) {
        lastContact = Date()
        switch packet {
        case .ready where mode == .searching:
            timeout?.cancel()
            mode = wasMuted ? .muted : .live
            reconnecting = false
            restartCount = 0
            startAudio()
            guard audio != nil else { return }
            watch(attempt)
            link?.send(.muted(wasMuted))
        case .pcm(let data) where session?.phase == .asking || session?.phase == .finished:
            let finalChunk = session?.phase == .finished
            if finalChunk { closingPause?.cancel() }
            audio?.play(data) { [weak self, weak engine = audio] in
                DispatchQueue.main.async {
                    guard let self, let engine, self.audio === engine else { return }
                    if finalChunk && self.session?.phase == .finished {
                        self.finishAfterPlayback()
                    }
                    guard self.reportedRoute != self.route else { return }
                    self.reportedRoute = self.route
                    self.link?.send(.playback(self.route))
                }
            }
        case .failure(let message): fail(message)
        case .action(let id, let action):
            guard mode == .live, let session else {
                link?.send(.result(id, .unavailable, nil))
                return
            }
            let before = session.revision
            let result = session.execute(action)
            let changed = session.revision != before
            // Carry the next line in the tool result. SwiftUI must not prompt again.
            link?.send(.result(id, result, changed ? session.voicePrompt() : nil))
            if changed { feedback(session) }
        default: break
        }
    }

    private func finishAfterPlayback() {
        closingPause?.cancel()
        let id = attempt
        closingPause = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            if !Task.isCancelled && self?.attempt == id { self?.stop() }
        }
    }

    func toggleSpeaker() {
        guard route == "Speaker" || route == "Earpiece" else { return }
        do {
            try audio?.changeSpeaker(route != "Speaker")
            route = DuplexAudio.route
        } catch { self.error = "Couldn’t switch the output route." }
    }

    func toggleMute() {
        guard mode == .live || mode == .muted else { return }
        mode = mode == .live ? .muted : .live
        link?.send(.muted(mode == .muted))
    }

    func stop() { end(.hangUp) }

    private func end(_ packet: Packet) {
        attempt = UUID()
        closingPause?.cancel()
        timeout?.cancel()
        monitor?.cancel()
        deliveredRevision = nil
        mode = .silent
        reconnecting = false
        wasMuted = false
        route = ""
        code = ""
        audio?.stop()
        audio = nil
        link?.finish(packet)
        link = nil
        session = nil
    }

    private func fail(_ text: String) {
        end(.failure(text))
        error = text
    }
}
