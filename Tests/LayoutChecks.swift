import Foundation

@main struct LayoutChecks {
    static func main() {
        typealias Pause = ReadingLayout.Pause
        func check(_ input: String, _ expected: [String], _ pauses: [Pause]) {
            let parts = ReadingLayout.blocks(input)
            precondition(parts.map(\.text) == expected && parts.map(\.before) == pauses, "\(input): \(parts)")
        }
        for marker in ["•", "-", "*", "+", "◦", "▪", "‣", "–", "—", "✓", "- [x]", "- [ ]"] {
            check("\(marker) First\n\(marker) Second", ["First","Second"], [.none,.item])
        }
        check("Results:\r\n•First\r\n  continued\r\n   ◦ Child\r\n\r\n- Last",
              ["Results:", "First continued", "Child", "Last"], [.none,.item,.item,.item])
        check("• First • Second • Third", ["First","Second","Third"], [.none,.item,.item])
        check("1. Ship\n2) Review\n(a) Check\nb) Approve", ["1, Ship","2, Review","a, Check","b, Approve"], [.none,.item,.item,.item])
        check("## Report\nFirst line\nsecond line\n\nNew paragraph", ["Report","First line second line","New paragraph"], [.none,.heading,.paragraph])
        check("Before\u{2029}After", ["Before","After"], [.none,.paragraph])
        for line in ["-5 degrees", "+20%", "3.14 points", "2026. A year.", "*bold*", "A • B", "A - B", "One. Two.", "A. Smith"] {
            check(line, [line], [.none])
        }
        check(" \n\n", [], [])
        for speed: Float in [0.5, 1, 1.25, 2, 4] {
            let silence = [Float](repeating: 0, count: 12000)
            let gap = Int((5280 / speed).rounded())
            for audio in [[Float](arrayLiteral:1), silence + [1] + silence] {
                let paced = ReadingLayout.paced(audio, before:.item, after:.item, speed:speed)
                precondition(paced.count == 2 * gap + 1 && paced[gap] == 1)
                precondition(ReadingLayout.paced(audio, before:.none, after:.none, speed:speed) == audio)
            }
        }
        print("List, paragraph, wrap and audio spacing checks passed.")
    }
}
