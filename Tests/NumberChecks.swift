import Foundation

@main struct NumberChecks {
    static func main() {
        let examples = [
            ("It shows $4.20.", "It shows four dollars and twenty cents."),
            ("The total is $1,234.05, up 12.5% from 1,000 orders.",
             "The total is one thousand two hundred thirty-four dollars and five cents, up twelve point five percent from one thousand orders."),
            ("It shows $1.01, $0.05 and $4.00.", "It shows one dollar and one cent, five cents and four dollars."),
            ("£1.50, €2.10 and ₹1,23,456.01.", "one pound and fifty pence, two euros and ten cents and one hundred twenty-three thousand four hundred fifty-six rupees and one paisa."),
            ("It is -3.14 or 4.20, down 0.05%.", "It is minus three point one four or four point two zero, down zero point zero five percent."),
            ("The price is $0.004 per unit.", "The price is zero point zero zero four dollars per unit."),
            ("Pay $.50 and .75% tax.", "Pay fifty cents and zero point seven five percent tax."),
            ("The balance is -$4.20.", "The balance is minus four dollars and twenty cents."),
            ("The balance is $0.00.", "The balance is zero dollars."),
            ("It shows 0 and 42.", "It shows zero and forty-two."),
            ("The price is $4.2 million.", "The price is four point two million dollars."),
            ("Codes 007, A42 and 3rd.", "Codes 007, A42 and 3rd."),
            ("Use v1.2.3 at 10.0.0.1 on 2026-12-16 at 09:30.", "Use v1.2.3 at 10.0.0.1 on 2026-12-16 at 09:30."),
            ("Keep 1/2, 20–30, 5-7 and 2FA.", "Keep 1/2, 20–30, 5-7 and 2FA."),
            ("See https://example.com/42?q=123.", "See https://example.com/42?q=123."),
            ("Nothing changed here.", "Nothing changed here.")
        ]
        var failures = 0
        for (input, expected) in examples {
            let text = AlbaAudioUnit.plainText("<speak><prosody rate=\"175%\">\(input)</prosody></speak>")
            let result = AlbaAudioUnit.chunks(text)
            if result != [expected] {
                print("\(input) → \(result) (expected \(expected))")
                failures += 1
            }
        }
        let first = "The customer dashboard is perfectly correct."
        let grouped = AlbaAudioUnit.chunks("\(first) It shows $4.20. Is that right?")
        if grouped != [first, "It shows four dollars and twenty cents. Is that right?"] {
            print("Unexpected sentence grouping: \(grouped)")
            failures += 1
        }
        let sentence = "Here is one short sentence."
        let passage = Array(repeating: sentence, count: 45).joined(separator: " ")
        let chunks = AlbaAudioUnit.chunks(passage)
        precondition(chunks.count > 1 && chunks.joined(separator: " ") == passage)
        precondition(chunks[0] == sentence && chunks.allSatisfy { $0.count <= 400 })
        guard failures == 0 else { print("\(failures) failures"); exit(1) }
        print("\(examples.count) number checks, sentence grouping and long passage checks passed.")
    }
}
