import Foundation

// Parse arithmetic only. Never evaluate launcher input as script or predicate code.
struct Calculator {
    private var input: Substring
    private enum Invalid: Error { case expression }

    static func evaluate(_ text: String) -> String? {
        guard text.utf8.count <= 256 else { return nil }
        let normalized = text.lowercased().replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: #"%\s*of\s+"#, with: "%*", options: .regularExpression)
        var parser = Calculator(input: normalized[...])
        guard let value = try? parser.sum(), parser.input.isEmpty, value.isFinite else { return nil }
        if value == 0 { return "0" }
        if abs(value) < 1e-10 || abs(value) >= 1e15 { return String(format: "%.12g", value) }
        return value.formatted(.number.locale(Locale(identifier: "en_US")).precision(.significantDigits(1...15)))
    }

    private mutating func take(_ token: String) -> Bool {
        input = input.drop(while: { $0.isWhitespace })
        guard input.hasPrefix(token) else { return false }
        input.removeFirst(token.count)
        return true
    }

    private mutating func sum() throws -> Double {
        var value = try product()
        while true {
            if take("+") { value += try product() }
            else if take("-") { value -= try product() }
            else { return value }
        }
    }

    private mutating func product() throws -> Double {
        var value = try power()
        while true {
            if take("*") { value *= try power() }
            else if take("/") {
                let divisor = try power()
                guard divisor != 0 else { throw Invalid.expression }
                value /= divisor
            } else { return value }
        }
    }

    private mutating func power() throws -> Double {
        if take("-") { return -(try power()) }
        if take("+") { return try power() }
        let root = take("sqrt") || take("√")
        var value: Double
        if take("(") {
            value = try sum()
            guard take(")") else { throw Invalid.expression }
        } else {
            let digits = input.prefix { $0.isNumber || $0 == "." || $0 == "," }
            guard !digits.isEmpty, !digits.contains(",") || digits.wholeMatch(of: #/[0-9]{1,3}(,[0-9]{3})+(\.[0-9]+)?/#) != nil,
                  let number = Double(digits.replacingOccurrences(of: ",", with: "")) else { throw Invalid.expression }
            input.removeFirst(digits.count)
            value = number
        }
        if root { value = sqrt(value) }
        if take("%") { value /= 100 }
        if take("^") { value = pow(value, try power()) }
        guard value.isFinite else { throw Invalid.expression }
        return value
    }
}
