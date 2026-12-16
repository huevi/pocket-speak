import Foundation

enum ReadingLayout {
    enum Pause: Int {
        case none = 0, item = 440, heading = 540, paragraph = 640
    }

    struct Block: Equatable {
        var text: String
        let before: Pause
    }

    // Require whitespace after ambiguous punctuation, so "-5", "*emphasis*",
    // decimal points and dashes within phrases stay in the original text.
    private static let marker = try! NSRegularExpression(pattern: #"""
        (?x)^
        (?:
            [•◦‣⁃●○▪▫■□◆◇▸►▶➤✓✔☑☐☒]\h*
          | [-+*–—]\h+(?:\[[xX\x20]\]\h+)?
          | (?:([0-9]{1,3})[.)]|\(([0-9]{1,3}|[a-zA-Z])\)|([a-zA-Z])\))\h+
          | (\x23{1,6})\h+
        )
        (?=\S)
        """#)

    static func blocks(_ input: String) -> [Block] {
        var result: [Block] = []
        var paragraphBreak = false
        var afterHeading = false
        var lastWasItem = false
        let text = input.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\u{2029}", with: "\n\n")
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { paragraphBreak = true; continue }

            // A clipboard can flatten a bulleted list onto a single line.
            // Keep isolated inline dots (e.g. navigation separators) intact.
            let rows = line.hasPrefix("•") ? line.components(separatedBy: " •") : [line]
            for (offset, row) in rows.enumerated() {
                let source = offset == 0 ? row : "•" + row
                let match = marker.firstMatch(in: source, range: NSRange(source.startIndex..., in: source))
                let heading = match.map { $0.range(at: 4).location != NSNotFound } ?? false
                let item = match != nil && !heading
                var body = source
                if let match, let prefix = Range(match.range, in: source) {
                    body = String(source[prefix.upperBound...])
                    for capture in 1...3 {
                        if let label = Range(match.range(at: capture), in: source) {
                            body = String(source[label]) + ", " + body
                            break
                        }
                    }
                }
                // An unmarked line continues the current item or paragraph.
                if !result.isEmpty && !paragraphBreak && !afterHeading && match == nil {
                    result[result.count - 1].text += " " + body
                    continue
                }
                let pause: Pause
                if result.isEmpty { pause = .none }
                else if heading || afterHeading { pause = .heading }
                else if item && lastWasItem { pause = .item }
                else if paragraphBreak { pause = .paragraph }
                else { pause = .item }
                result.append(Block(text: body, before: pause))
                afterHeading = heading
                lastWasItem = item
                paragraphBreak = false
            }
        }
        return result
    }

    // Each adjacent clip contributes half the pause. Adjust only its quiet
    // edge so existing model silence isn't added on top of the target gap.
    static func paced(_ audio: [Float], before: Pause, after: Pause, speed: Float) -> [Float] {
        guard before != .none || after != .none else { return audio }
        func halfGap(_ pause: Pause) -> Int {
            Int((Double(pause.rawValue) * 12 / Double(speed)).rounded())  // 24 kHz mono
        }
        let active: (Float) -> Bool = { abs($0) > 0.003 }
        let start = before == .none ? 0 : (audio.firstIndex(where: active) ?? 0) - halfGap(before)
        let end = after == .none ? audio.count : (audio.lastIndex(where: active) ?? (audio.count - 1)) + 1 + halfGap(after)
        var output: [Float] = []
        output.reserveCapacity(end - start)
        if start < 0 { output.append(contentsOf: repeatElement(0, count: -start)) }
        output.append(contentsOf: audio[max(0, start)..<min(audio.count, end)])
        if end > audio.count { output.append(contentsOf: repeatElement(0, count: end - audio.count)) }
        return output
    }
}
