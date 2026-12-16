import AVFoundation

@main struct SpeedChecks {
    static func main() throws {
        func read(_ value: String) -> Float {
            SpeechRate.multiplier(in: "<speak><prosody rate=\"\(value)\">Test</prosody></speak>")
        }
        precondition(SpeechRate.multiplier(in: "<speak>Test</speak>") == 1)
        precondition(read("invalid") == 1 && read("100%") == 1)
        precondition(read("70.0%") == 0.7 && read("150%") == 1.5)
        precondition(read("+25%") == 1.25 && read("-25%") == 0.75)
        let format = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1)!
        let tone = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000)!
        tone.frameLength = tone.frameCapacity
        for i in 0..<Int(tone.frameLength) {
            tone.floatChannelData![0][i] = Float(0.5 * sin(2 * Double.pi * 220 * Double(i) / 24000))
        }
        for (i, rate) in ["56.25", "78.125", "100", "175", "250", "325", "400", "475",
                          "550", "625", "700", "775", "850", "925", "1000"].enumerated() {
            let speed = read(rate + "%")
            let expected = Float(i + 2) / 4
            guard speed == expected else {
                print("Picker \(expected)x mapped to \(speed)x")
                exit(1)
            }
            let samples = try SpeechRate.adjust(tone, speed: speed)
            precondition(samples.count == Int((48000 / Double(speed)).rounded()))
            let middle = samples.dropFirst(2400).dropLast(2400)
            let crossings = zip(middle, middle.dropFirst()).filter { $0 <= 0 && $1 > 0 }.count
            let pitch = Double(crossings) * 24000 / Double(middle.count)
            precondition(abs(pitch - 220) < 6, "Pitch changed at \(speed)x to \(pitch) Hz")
            print("\(speed)x: \(samples.count) frames, \(pitch.rounded()) Hz")
        }
    }
}
