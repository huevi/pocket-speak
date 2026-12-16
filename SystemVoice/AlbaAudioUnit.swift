import AVFoundation
import AudioToolbox
import NaturalLanguage
import OSLog

/// Speech synthesizer Audio Unit that exposes Pocket TTS "Alba" as a macOS system voice.
/// Run the bundled local model in the extension sandbox.
public final class AlbaAudioUnit: AVSpeechSynthesisProviderAudioUnit {
    static let voiceIdentifier = "io.github.huevi.pocket-voice.alba"

    private let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
    private var outputBus: AUAudioUnitBus!
    private var busArray: AUAudioUnitBusArray!
    private let state = StreamState()
    private let worker = DispatchQueue(label: "Pocket Voice synthesis", qos: .userInitiated)

    public override init(componentDescription: AudioComponentDescription,
                         options: AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription: componentDescription, options: options)
        outputBus = try AUAudioUnitBus(format: format)
        busArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [outputBus])
    }

    public override var outputBusses: AUAudioUnitBusArray { busArray }

    private static let voices: [AVSpeechSynthesisProviderVoice] = {
        let voice = AVSpeechSynthesisProviderVoice(name: "Alba (Pocket TTS)",
                                                   identifier: voiceIdentifier,
                                                   primaryLanguages: ["en-US"],
                                                   supportedLanguages: ["en-US"])
        voice.gender = .female
        voice.version = "4.0"
        return [voice]
    }()

    public override var speechVoices: [AVSpeechSynthesisProviderVoice] {
        get { Self.voices }
        set {}
    }

    public override func allocateRenderResources() throws {
        try super.allocateRenderResources()
        state.reserve(Int(maximumFramesToRender))
    }

    public override func synthesizeSpeechRequest(_ request: AVSpeechSynthesisProviderRequest) {
        let speed = SpeechRate.multiplier(in: request.ssmlRepresentation)
        let text = Self.plainText(request.ssmlRepresentation)
        let generation = state.begin()
        worker.async { [state] in
            Self.stream(text, speed: speed, into: state, generation: generation)
        }
    }

    public override func cancelSpeechRequest() {
        state.cancel()
    }

    public override var internalRenderBlock: AUInternalRenderBlock {
        let state = self.state
        return { actionFlags, _, frameCount, _, outputData, _, _ in
            let buffers = UnsafeMutableAudioBufferListPointer(outputData)
            let frames = Int(frameCount)
            for index in 0..<buffers.count {
                if buffers[index].mData == nil { buffers[index].mData = state.scratch(frames) }
                buffers[index].mDataByteSize = UInt32(frames * MemoryLayout<Float>.size)
            }
            guard let first = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let complete = state.read(into: first, count: frames)
            for index in 1..<max(buffers.count, 1) {
                if let data = buffers[index].mData {
                    memcpy(data, first, frames * MemoryLayout<Float>.size)
                }
            }
            if complete { actionFlags.pointee.insert(.offlineUnitRenderAction_Complete) }
            return noErr
        }
    }

    // MARK: - Text

    static func plainText(_ ssml: String) -> String {
        if let utterance = AVSpeechUtterance(ssmlRepresentation: ssml) {
            let text = utterance.speechString.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        // Fallback: strip tags.
        let stripped = ssml.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return stripped.replacingOccurrences(of: "\\h+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func chunks(_ input: String) -> [String] {
        let text = SpokenNumbers.expand(input)
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var result: [String] = []
        var current = ""
        var start = text.startIndex
        for range in tokenizer.tokens(for: text.startIndex..<text.endIndex) {
            // NLTokenizer can put a boundary inside a URL at the query string.
            let end = range.upperBound
            if end < text.endIndex && !text[end].isWhitespace && !text[text.index(before: end)].isWhitespace {
                continue
            }
            let sentence = text[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            start = end
            guard !sentence.isEmpty else { continue }
            // Keep the first chunk short so speech starts quickly; group the rest.
            if current.isEmpty { current = sentence }
            else if !result.isEmpty, current.count + sentence.count < 400 {
                current += " " + sentence
            } else {
                result.append(current)
                current = sentence
            }
        }
        if !current.isEmpty { result.append(current) }
        return result.isEmpty ? [text] : result
    }

    private static let logger = Logger(subsystem: "io.github.huevi.pocket-voice", category: "speech")

    static func stream(_ text: String, speed: Float, into state: StreamState, generation: Int) {
        defer { state.finish(generation) }
        guard !text.isEmpty, let resources = Bundle.main.resourceURL else { return }
        let parts = ReadingLayout.blocks(text).flatMap { block in
            chunks(block.text).enumerated().map { i, sentence in
                ReadingLayout.Block(text: sentence, before: i == 0 ? block.before : .none)
            }
        }
        for (index, part) in parts.enumerated() {
            let chunk = part.text
            guard state.isCurrent(generation) else { return }
            let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
            defer { try? FileManager.default.removeItem(at: output) }
            let engine = Process()
            engine.executableURL = Bundle.main.url(forAuxiliaryExecutable: "pocket-tts")
            engine.currentDirectoryURL = resources
            engine.arguments = ["generate", "--quiet", "--config", "english.yaml",
                                "--voice", "alba.safetensors", "--output-path", output.path,
                                "--text=" + chunk]
            engine.standardError = FileHandle.nullDevice
            do {
                try engine.run()
                while engine.isRunning {
                    if !state.isCurrent(generation) { engine.terminate(); engine.waitUntilExit(); return }
                    Thread.sleep(forTimeInterval: 0.01)
                }
                guard engine.terminationStatus == 0 else {
                    logger.error("Pocket TTS exited with status \(engine.terminationStatus)")
                    return
                }
                let file = try AVAudioFile(forReading: output)
                guard file.processingFormat.sampleRate == 24000, file.processingFormat.channelCount == 1,
                      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return }
                try file.read(into: buffer)
                let samples: [Float]
                do {
                    samples = try SpeechRate.adjust(buffer, speed: speed)
                } catch {
                    Self.logger.error("Time stretch failed. Using original audio.")
                    samples = try SpeechRate.adjust(buffer, speed: 1)
                }
                let after = index + 1 < parts.count ? parts[index + 1].before : .none
                let paced = ReadingLayout.paced(samples, before: part.before, after: after, speed: speed)
                guard state.append(paced, generation) else { return }
                logger.info("Alba generated \(buffer.frameLength, privacy: .public) frames, rendered \(paced.count, privacy: .public) at \(speed, privacy: .public)x")
            } catch {
                logger.error("Local synthesis failed: \(error.localizedDescription, privacy: .public)")
                return
            }
        }
    }
}

/// Thread-safe sample queue shared by the synthesis worker and the render thread.
final class StreamState: @unchecked Sendable {
    private let lock = NSCondition()
    private var samples: [Float] = []
    private var readIndex = 0
    private var generation = 0
    private var finished = true
    private var scratchBuffer = UnsafeMutablePointer<Float>.allocate(capacity: 4_096)
    private var scratchCapacity = 4_096

    deinit { scratchBuffer.deallocate() }

    func reserve(_ frames: Int) {
        lock.lock(); defer { lock.unlock() }
        if frames > scratchCapacity {
            scratchBuffer.deallocate()
            scratchBuffer = .allocate(capacity: frames)
            scratchCapacity = frames
        }
    }

    func scratch(_ frames: Int) -> UnsafeMutableRawPointer {
        UnsafeMutableRawPointer(scratchBuffer)
    }

    func begin() -> Int {
        lock.lock(); defer { lock.unlock() }
        lock.broadcast()
        generation += 1
        samples.removeAll(keepingCapacity: true)
        readIndex = 0
        finished = false
        return generation
    }

    func cancel() {
        lock.lock(); defer { lock.unlock() }
        lock.broadcast()
        generation += 1
        samples.removeAll(keepingCapacity: true)
        readIndex = 0
        finished = true
    }

    func isCurrent(_ id: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return id == generation
    }

    func append(_ batch: [Float], _ id: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard id == generation else { return false }
        if readIndex > 240_000 {
            samples.removeFirst(readIndex)
            readIndex = 0
        }
        samples.append(contentsOf: batch)
        lock.broadcast()
        return true
    }

    func finish(_ id: Int) {
        lock.lock(); defer { lock.unlock() }
        if id == generation { finished = true; lock.broadcast() }
    }

    /// Copies available samples, pads with silence. Returns true when the utterance is fully played.
    func read(into output: UnsafeMutablePointer<Float>, count: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        // Speech hosts pull offline buffers faster than playback. Returning
        // silence while waiting would turn model latency into minutes of silence.
        let id = generation
        let deadline = Date().addingTimeInterval(30)
        while id == generation && !finished && samples.count - readIndex < count {
            if !lock.wait(until: deadline) { finished = true; generation += 1; break }
        }
        guard id == generation else {
            output.update(repeating: 0, count: count)
            return true
        }
        let available = min(count, samples.count - readIndex)
        if available > 0 {
            samples.withUnsafeBufferPointer { source in
                output.update(from: source.baseAddress! + readIndex, count: available)
            }
            readIndex += available
        }
        if available < count {
            (output + max(available, 0)).update(repeating: 0, count: count - max(available, 0))
        }
        return finished && readIndex >= samples.count
    }
}

/// Principal class of the extension: creates the Audio Unit for the host.
@objc(AlbaAudioUnitFactory)
public final class AlbaAudioUnitFactory: NSObject, AUAudioUnitFactory {
    public func beginRequest(with context: NSExtensionContext) {}

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        try AlbaAudioUnit(componentDescription: componentDescription, options: [])
    }
}
