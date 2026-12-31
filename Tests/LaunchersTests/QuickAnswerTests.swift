import Testing
import Foundation
@testable import Launchers

struct QuickAnswerTests {
    @Test func arithmetic() {
        #expect(Calculator.evaluate("(1200 + 350) * 1.08") == "1,674")
        #expect(Calculator.evaluate("15% of 2500") == "375")
        #expect(Calculator.evaluate("2^3^2") == "512")
        #expect(Calculator.evaluate("sqrt(81) + √16") == "13")
        #expect(Calculator.evaluate("0.1 + 0.2") == "0.3")
        #expect(Calculator.evaluate("1,000 / 2") == "500")
        #expect(Calculator.evaluate("1/0") == nil)
        #expect(Calculator.evaluate("1 2+3") == nil)
        #expect(QuickAnswer("1Password") == nil)
        #expect(QuickAnswer("Transmit") == nil)
    }

    @Test func currencies() {
        #expect(Conversion("$100") == Conversion("100 USD to VND"))
        #expect(Conversion("100 usd")?.to == "VND")
        #expect(Conversion("2m vnd to usd")?.amount == 2000000)
        #expect(Conversion("100 usd to jpy")?.to == "JPY")
        #expect(Conversion("100 xyz") == nil)
    }

    @Test func languages() {
        #expect(TranslationQuery("good morning").target == "vi")
        #expect(TranslationQuery("xin chào").target == "en")
        #expect(TranslationQuery("fr good morning").target == "fr")
        #expect(TranslationQuery("ja good morning").text == "good morning")
    }
}
