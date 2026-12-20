import AVFoundation
import Combine

@MainActor final class CallVoice: ObservableObject {
    enum Mode { case silent, searching, live, muted }
    @Published private(set) var mode: Mode = .silent
    @Published var error: String?
    private var link: Peer?
    private var audio: DuplexAudio?
    private var timeout: Task<Void, Never>?
    private var pendingSpeech: Task<Void, Never>?
    private var fragment = ""
    private var subscriptions = Set<AnyCancellable>()
    private weak var session: CallSession?
    private var attempt = UUID()

    init() {
        let events = NotificationCenter.default
        events.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] notification in
                if let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                   AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable {
                    self?.interrupt()
                }
            }.store(in: &subscriptions)
        events.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main).sink { [weak self] notification in
                if let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   AVAudioSession.InterruptionType(rawValue: raw) == .began { self?.interrupt() }
            }.store(in: &subscriptions)
    }

    private func interrupt() {
        guard mode != .silent else { return }
        stop()
        error = "Audio paused. Reconnect to continue with voice."
    }

    func connect(_ code: String, to session: CallSession) {
        stop()
        self.session = session
        error = nil
        let id = attempt
        mode = .searching
        Task {
            let granted = await AVAudioApplication.requestRecordPermission()
            guard id == attempt else { return }
            guard granted else { fail("Allow microphone access in Settings to speak."); return }
            let peer = Peer(name: "psst iPhone", code: code)
            link = peer
            peer.connected = { [weak self] in self?.update() }
            peer.failed = { [weak self] message in
                if self?.attempt == id { self?.fail(message) }
            }
            peer.receive = { [weak self] packet in
                if self?.attempt == id { self?.receive(packet) }
            }
            peer.find()
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(30))
                if !Task.isCancelled && self?.attempt == id { self?.fail("Couldn’t connect. Check the Mac code and local network.") }
            }
        }
    }

    func update() {
        guard let session, let link else { return }
        discardSpeech()
        audio?.flush()
        if session.phase == .idle || session.phase == .finished { stop(); return }
        link.send(.prompt(session.cue, session.revision))
    }

    private func receive(_ packet: Packet) {
        switch packet {
        case .ready where mode == .searching:
            timeout?.cancel()
            let engine = DuplexAudio()
            audio = engine
            do {
                let id = attempt
                try engine.start { [weak self] bytes in
                    DispatchQueue.main.async {
                        guard let self, self.mode == .live, self.attempt == id else { return }
                        self.link?.send(.pcm(bytes))
                    }
                }
                mode = .live
            } catch { fail("Couldn’t start audio. Check your microphone and reconnect.") }
        case .pcm(let data): audio?.play(data)
        case .failure(let message): fail(message)
        case .transcript(let part, let version):
            guard mode == .live, session?.revision == version else { return }
            pendingSpeech?.cancel()
            fragment += part
            let words = fragment
            pendingSpeech = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(480))
                guard !Task.isCancelled, let self else { return }
                self.fragment = ""
                self.session?.hear(words, at: version)
            }
        default: break
        }
    }

    private func discardSpeech() {
        pendingSpeech?.cancel()
        fragment = ""
    }

    func toggleMute() {
        guard mode == .live || mode == .muted else { return }
        discardSpeech()
        mode = mode == .live ? .muted : .live
        link?.send(.muted(mode == .muted))
    }

    func stop() {
        attempt = UUID()
        timeout?.cancel()
        discardSpeech()
        mode = .silent
        audio?.stop()
        audio = nil
        link?.send(.hangUp)
        link?.close()
        link = nil
        session = nil
    }

    private func fail(_ text: String) {
        stop()
        error = text
    }
}
