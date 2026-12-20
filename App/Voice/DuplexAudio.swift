import AVFoundation

/// Keep the microphone on an actively rendered branch, with a separate
/// silent downstream mixer so the local mic never plays into the speaker.
final class CaptureGraph {
    let capture = AVAudioMixerNode()
    private let silent = AVAudioMixerNode()
    let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!

    func attach(to engine: AVAudioEngine, input: AVAudioNode, source: AVAudioFormat) {
        engine.attach(capture)
        engine.attach(silent)
        engine.connect(input, to: capture, format: source)
        engine.connect(capture, to: silent, format: format)
        engine.connect(silent, to: engine.mainMixerNode, format: format)
        silent.outputVolume = 0
    }

    static func encode(_ buffer: AVAudioPCMBuffer) -> Data? {
        guard buffer.frameLength > 0, buffer.format.sampleRate == 24000,
              buffer.format.channelCount == 1, let samples = buffer.floatChannelData?[0] else { return nil }
        var data = Data(count: Int(buffer.frameLength) * 2)
        data.withUnsafeMutableBytes { raw in
            let out = raw.bindMemory(to: Int16.self)
            for i in out.indices {
                let value = samples[i]
                out[i] = value.isFinite ? Int16(max(-32768, min(32767, value * 32768))) : 0
            }
        }
        return data
    }
}

/// A soft rising fifth with a short attack and a tapered tail, in call format.
enum SendChime {
    static let pcm: Data = {
        let count = 5280
        let samples: [Int16] = (0..<count).map { index in
            let time = Double(index) / 24000
            func note(_ hz: Double, _ t: Double) -> Double {
                guard t > 0 else { return 0 }
                return min(1, t / 0.006) * exp(-21 * t) * sin(2 * .pi * hz * t)
            }
            let wave = note(740, time) + 0.75 * note(1110, time - 0.045)
            return Int16(5300 * wave * min(1, Double(count - 1 - index) / 480))
        }
        return samples.withUnsafeBytes { Data($0) }
    }()
}

#if os(iOS)
/// Device hardware runs at its negotiated rate. Live uses 24 kHz mono PCM16.
final class DuplexAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let output = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
    private let graph = CaptureGraph()
    private var tapped: AVAudioNode?
    var isRunning: Bool { engine.isRunning }

    static var route: String {
        switch AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType {
        case .builtInReceiver: return "Earpiece"
        case .builtInSpeaker: return "Speaker"
        case .headphones, .bluetoothHFP, .bluetoothA2DP, .bluetoothLE: return "Headphones"
        default: return "External"
        }
    }

    func changeSpeaker(_ enabled: Bool) throws {
        try AVAudioSession.sharedInstance().overrideOutputAudioPort(enabled ? .speaker : .none)
    }

    func start(fallback: Bool, _ deliver: @escaping (Data) -> Void) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: fallback ? .default : .voiceChat, options: [.allowBluetoothHFP])
        try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)
        let input = engine.inputNode
        if !fallback { try input.setVoiceProcessingEnabled(true) }
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0 else { throw AudioFailure.format }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: output)
        if fallback {
            // A different route for devices that stall with voice processing enabled.
            try tapDirect(input, source: source, deliver)
            tapped = input
        } else {
            graph.attach(to: engine, input: input, source: source)
            graph.capture.installTap(onBus: 0, bufferSize: 480, format: graph.format) { buffer, _ in
                if let bytes = CaptureGraph.encode(buffer) { deliver(bytes) }
            }
            tapped = graph.capture
        }
        engine.prepare()
        try engine.start()
        player.play()
    }

    private func tapDirect(_ input: AVAudioInputNode, source: AVAudioFormat,
                           _ deliver: @escaping (Data) -> Void) throws {
        guard let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 24_000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: source, to: target) else { throw AudioFailure.format }
        // Voice processing can expose extra reference channels. Use the mic channel.
        if source.channelCount > 1 { converter.channelMap = [0] }
        input.installTap(onBus: 0, bufferSize: 1024, format: source) { buffer, _ in
            let size = ceil(Double(buffer.frameLength) * target.sampleRate / source.sampleRate)
            guard let pcm = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(size) + 32) else { return }
            var consumed = false
            let status = converter.convert(to: pcm, error: nil) { _, state in
                if consumed { state.pointee = .noDataNow; return nil }
                consumed = true
                state.pointee = .haveData
                return buffer
            }
            if status != .error, pcm.frameLength > 0, let samples = pcm.int16ChannelData?[0] {
                deliver(Data(bytes: samples, count: Int(pcm.frameLength) * 2))
            }
        }
    }

    func play(_ data: Data, played: @escaping () -> Void) {
        guard engine.isRunning, data.count > 1, data.count % 2 == 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: AVAudioFrameCount(data.count / 2)),
              let samples = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = buffer.frameCapacity
        data.withUnsafeBytes { bytes in
            for i in 0..<Int(buffer.frameLength) {
                samples[i] = Float(bytes.loadUnaligned(fromByteOffset: 2*i, as: Int16.self)) / 32768
            }
        }
        if !player.isPlaying { player.play() }
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in played() }
    }

    func flush() { player.stop() }

    func stop() {
        tapped?.removeTap(onBus: 0)
        tapped = nil
        if player.engine != nil { player.stop() }
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    enum AudioFailure: Error { case format }
}
#endif
