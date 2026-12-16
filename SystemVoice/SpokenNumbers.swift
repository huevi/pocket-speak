import Foundation

/// Pocket TTS can drop digits and currency symbols. Expand English prose before
/// sentence detection so punctuation inside a number never becomes a boundary.
enum SpokenNumbers {
    private struct Currency {
        let unit: String
        let minor: String
        let pluralMinor: String
    }
    private static let currencies = [
        "$": Currency(unit: "dollar", minor: "cent", pluralMinor: "cents"),
        "€": Currency(unit: "euro", minor: "cent", pluralMinor: "cents"),
        "£": Currency(unit: "pound", minor: "penny", pluralMinor: "pence"),
        "₹": Currency(unit: "rupee", minor: "paisa", pluralMinor: "paise")
    ]
    private static let digits = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]

    // Consume URLs unchanged. Guard both ends so dates, times, ranges,
    // versions and malformed groupings cannot match a numeric substring.
    private static let pattern = try! NSRegularExpression(pattern: #"""
        (?ix)
        (?:https?://|www\.)\S+
        |
        (?<![\w./$€£₹+−–-]) (?<!\d[:,])
        (?<sign>[-+−])?
        (?:(?<currency>[$€£₹])\h*)?
        (?:
            (?<whole>[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)
            (?:\.(?<fraction>[0-9]+))?
          | \.(?<bare>[0-9]+)
        )
        (?:\h*(?<percent>%)|\h+(?<scale>thousand|million|billion|trillion)\b)?
        (?![\w/–-]|[.,:][0-9])
        """#)

    static func expand(_ text: String) -> String {
        guard text.utf8.contains(where: { (48...57).contains($0) }) else { return text }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        func words(_ number: Int) -> String {
            formatter.string(from: NSNumber(value: number)) ?? String(number)
        }

        var result = ""
        var cursor = text.startIndex
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            func field(_ name: String) -> String {
                guard let range = Range(match.range(withName: name), in: text) else { return "" }
                return String(text[range])
            }
            let bare = field("bare")
            let whole = bare.isEmpty ? field("whole").replacingOccurrences(of: ",", with: "") : "0"
            let currency = currencies[field("currency")]
            let fraction = bare.isEmpty ? field("fraction") : bare
            let scale = field("scale")
            let percent = !field("percent").isEmpty
            guard let range = Range(match.range, in: text), let number = Int(whole),
                  whole.count <= 15, fraction.count <= 15,
                  currency != nil || whole.count == 1 || whole.first != "0",
                  currency == nil || !percent else { continue }

            result += text[cursor..<range.lowerBound]
            cursor = range.upperBound
            let sign = field("sign")
            if !sign.isEmpty { result += sign == "+" ? "plus " : "minus " }
            if let currency, scale.isEmpty, fraction.count <= 2 {
                let cents = Int(fraction.padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0
                if number != 0 || cents == 0 {
                    result += words(number) + " " + currency.unit + (number == 1 ? "" : "s")
                }
                if cents != 0 {
                    if number != 0 { result += " and " }
                    result += words(cents) + " " + (cents == 1 ? currency.minor : currency.pluralMinor)
                }
            } else {
                result += words(number)
                if !fraction.isEmpty {
                    result += " point " + fraction.utf8.map { digits[Int($0 - 48)] }.joined(separator: " ")
                }
                if !scale.isEmpty { result += " " + scale }
                if let currency { result += " " + currency.unit + "s" }
                if percent { result += " percent" }
            }
        }
        result += text[cursor...]
        return result
    }
}
