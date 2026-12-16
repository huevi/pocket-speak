import AVFoundation
import Foundation

@main struct PocketVoice {
    static func main() {
        // The voice set is static. Registration already causes the system to scan
        // the extension. Another refresh during the scan can crash axassetsd.
        let args = CommandLine.arguments
        guard args.contains("--list") || args.contains("--say") else { return }
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.identifier.hasPrefix("io.github.huevi.pocket-voice.synthesizer.") &&
            $0.identifier.hasSuffix(".alba")
        }
        guard let voice = voices.first else {
            FileHandle.standardError.write(Data("Alba is unavailable in macOS.\n".utf8))
            exit(1)
        }
        print("\(voice.name)\t\(voice.identifier)\t\(voice.language)")
        guard let index = args.firstIndex(of: "--say") else { return }
        let synth = AVSpeechSynthesizer()
        let text = args.indices.contains(index + 1) ? args[index + 1] : "Hello from Alba."
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        synth.speak(utterance)
        repeat {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        } while synth.isSpeaking
    }
}
