import AVFoundation

/// Device hardware runs at its negotiated rate. Live uses 24 kHz mono PCM16.
final class DuplexAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let output = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
    private var tapping = false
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

    func start(_ deliver: @escaping (Data) -> Void) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetoothHFP])
        try session.setActive(true)
        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(true)
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, source.channelCount > 0,
              let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 24_000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: source, to: target) else { throw AudioFailure.format }
        // Voice processing can expose extra reference channels. Use the mic channel.
        if source.channelCount > 1 { converter.channelMap = [0] }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: output)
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
        tapping = true
        engine.prepare()
        try engine.start()
        player.play()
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
        if tapping { engine.inputNode.removeTap(onBus: 0); tapping = false }
        if player.engine != nil { player.stop() }
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    enum AudioFailure: Error { case format }
}
