import Foundation

struct Conversion: Equatable {
    let amount: Double
    let from: String
    let to: String

    init?(_ text: String) {
        let query = text.uppercased()
        guard let match = query.wholeMatch(of: #/([$€£₫]?)\s*((?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]+)?)\s*([KM]?)\s*([A-Z]{3})?(?:\s+TO\s+([A-Z]{3}))?/#),
              let number = Double(match.2.replacingOccurrences(of: ",", with: "")) else { return nil }
        let symbol = ["$":"USD","€":"EUR","£":"GBP","₫":"VND"][String(match.1)]
        guard let source = match.4.map(String.init) ?? symbol, symbol == nil || symbol == source else { return nil }
        let target = match.5.map(String.init) ?? "VND"
        guard Self.codes.contains(source), Self.codes.contains(target) else { return nil }
        amount = number * (match.3 == "M" ? 1_000_000 : match.3 == "K" ? 1000 : 1)
        from = source
        to = target
    }

    private static let codes = Set(Locale.Currency.isoCurrencies.map(\.identifier))

    func result() async throws -> String {
        let rate = try await Rates.shared.rate(from: from, to: to)
        let value = rate * amount
        guard value.isFinite else { throw URLError(.badServerResponse) }
        let digits = ["VND", "JPY", "KRW"].contains(to) ? 0 : 2
        let formatted = value.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0...digits)))
        return "\(formatted) \(to)"
    }
}

private actor Rates {
    static let shared = Rates()
    private struct Quote: Decodable { let rate: Double }

    func rate(from: String, to: String) async throws -> Double {
        if from == to { return 1 }
        let key = "Frankfurter.\(from).\(to)"
        let defaults = UserDefaults.standard
        if let saved = defaults.dictionary(forKey: key), let date = saved["date"] as? Date,
           (-86400...0).contains(date.timeIntervalSinceNow), let rate = saved["rate"] as? Double { return rate }
        guard let url = URL(string: "https://api.frankfurter.dev/v2/rate/\(from)/\(to)") else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8))
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let quote = try? JSONDecoder().decode(Quote.self, from: data), quote.rate > 0 else {
            throw URLError(.badServerResponse)
        }
        defaults.set(["date": Date(), "rate": quote.rate], forKey: key)
        return quote.rate
    }
}
