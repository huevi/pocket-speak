import AVFoundation

enum SpeechRate {
    // macOS wraps the utterance in SSML prosody. AVSpeechUtterance.speechString
    // drops this markup and its rate property stays at the default.
    private static let pattern = try! NSRegularExpression(
        pattern: #"(?i)<prosody\b[^>]*?\srate\s*=\s*["']\s*([+\-]?[0-9]+(?:\.[0-9]+)?)%\s*["']"#
    )

    static func multiplier(in ssml: String) -> Float {
        guard let match = pattern.firstMatch(in: ssml, range: NSRange(ssml.startIndex..., in: ssml)),
              let range = Range(match.range(at: 1), in: ssml),
              let percent = Float(ssml[range]), percent.isFinite else { return 1 }
        let relative = ssml[range].first == "+" || ssml[range].first == "-"
        // Speak Selection on macOS 27 encodes quarter steps asymmetrically.
        // Only translate its discrete values. Other SSML rates (including say -r)
        // and explicit relative percentages keep their usual meaning.
        if !relative {
            let step = (percent - 100) / (percent < 100 ? 21.875 : 75)
            if (-2...12).contains(step), abs(step - step.rounded()) < 0.0001 {
                return 1 + step.rounded() / 4
            }
        }
        let speed = (relative ? 1 : 0) + percent / 100
        return min(4, max(0.25, speed))
    }

    enum Failure: Error { case render }

    // Run the pitch-preserving effect on the synthesis worker, never on the
    // host's render thread. Bypass it entirely for normal-speed playback.
    static func adjust(_ input: AVAudioPCMBuffer, speed: Float) throws -> [Float] {
        let format = input.format
        let count = Int(input.frameLength)
        guard let samples = input.floatChannelData?[0] else { throw Failure.render }
        guard speed != 1 else {
            return Array(UnsafeBufferPointer(start: samples, count: count))
        }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let pitch = AVAudioUnitTimePitch()
        pitch.rate = speed
        engine.attach(player)
        engine.attach(pitch)
        engine.connect(player, to: pitch, format: format)
        engine.connect(pitch, to: engine.mainMixerNode, format: format)
        let block: AVAudioFrameCount = 1024
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: block)
        try engine.start()
        defer { engine.stop() }
        player.scheduleBuffer(input)
        player.play()
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: block) else { throw Failure.render }
        let target = Int((Double(count) / Double(speed)).rounded())
        var output: [Float] = []
        output.reserveCapacity(target)
        var retries = 0
        while output.count < target {
            let frames = min(Int(block), target - output.count)
            let status = try engine.renderOffline(AVAudioFrameCount(frames), to: buffer)
            if status == .cannotDoInCurrentContext && retries < 5 {
                retries += 1
                continue
            }
            guard status == .success, buffer.frameLength > 0,
                  let data = buffer.floatChannelData?[0] else { throw Failure.render }
            retries = 0
            output.append(contentsOf: UnsafeBufferPointer(start: data, count: Int(buffer.frameLength)))
        }
        return output
    }
}
