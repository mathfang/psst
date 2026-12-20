import AVFoundation

@main enum DuplexChecks {
    static func main() throws {
        let chime = SendChime.pcm.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        precondition(chime.count == 5280 && chime.first == 0 && chime.last == 0)
        let peak = chime.map { abs(Int($0)) }.max()!
        precondition((3000...9000).contains(peak))
        print("PASS • send chime duration, endpoints and level")
        let format = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1)!
        let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 6)!
        pcm.frameLength = 6
        let values: [Float] = [-1.1, -0.25, 0, 0.25, 1, .nan]
        pcm.floatChannelData![0].update(from: values, count: 6)
        let bytes = CaptureGraph.encode(pcm)!
        precondition(bytes.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) } == [-32768,-8192,0,8192,32767,0])
        print("PASS • PCM encoding and clipping")
        var mixer = AudioComponentDescription(componentType: kAudioUnitType_Mixer,
            componentSubType: kAudioUnitSubType_MultiChannelMixer, componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0, componentFlagsMask: 0)
        guard AudioComponentFindNext(nil, &mixer) != nil else {
            print("SKIP • Core Audio mixer unavailable for offline rendering")
            return
        }
        for rate: Double in [16000, 24000, 44100, 48000] {
            try render(rate)
        }
        print("PASS • simultaneous mic and reply, no sidetone, 16/24/44.1/48 kHz")
    }

    static func render(_ rate: Double) throws {
        let engine = AVAudioEngine()
        let graph = CaptureGraph()
        let source = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let mic = AVAudioPlayerNode()
        let reply = AVAudioPlayerNode()
        engine.attach(mic)
        engine.attach(reply)
        engine.connect(reply, to: engine.mainMixerNode, format: graph.format)
        graph.attach(to: engine, input: mic, source: source)
        try engine.enableManualRenderingMode(.offline, format: graph.format, maximumFrameCount: 480)
        let captured = DispatchSemaphore(value: 0)
        graph.capture.installTap(onBus: 0, bufferSize: 480, format: graph.format) { buffer, _ in
            if let data = CaptureGraph.encode(buffer), data.withUnsafeBytes({ raw in
                raw.bindMemory(to: Int16.self).contains { $0 > 7000 && $0 < 9000 }
            }) { captured.signal() }
        }
        defer { engine.stop(); graph.capture.removeTap(onBus: 0) }
        try engine.start()
        func feed(_ node: AVAudioPlayerNode, _ format: AVAudioFormat, _ value: Float) {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(format.sampleRate))!
            buffer.frameLength = buffer.frameCapacity
            buffer.floatChannelData![0].update(repeating: value, count: Int(buffer.frameLength))
            node.scheduleBuffer(buffer)
            node.play()
        }
        feed(mic, source, 0.25)
        feed(reply, graph.format, -0.125)
        let out = AVAudioPCMBuffer(pcmFormat: graph.format, frameCapacity: 480)!
        for _ in 0..<40 {
            let status = try engine.renderOffline(480, to: out)
            precondition(status == .success && out.frameLength == 480)
            precondition(abs(out.floatChannelData![0][240] + 0.125) < 0.001, "Mic leaked into output")
        }
        precondition(captured.wait(timeout: .now() + 1) == .success, "No captured signal")
    }
}
