import SwiftUI
import NaturalLanguage
import Translation

struct TranslationQuery: Equatable {
    let text: String
    let source: String
    let target: String

    init(_ body: String) {
        let parts = body.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
        let code = parts.first?.lowercased() ?? ""
        // Avoid interpreting words such as "it", "is" and "to" as commands.
        let explicit = parts.count == 2 && ["en","vi","ja","fr","de","ko","zh","es","ru","th","ar","pt"].contains(code)
        text = explicit ? String(parts[1]).trimmingCharacters(in: .whitespaces) : body
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.english, .vietnamese]
        recognizer.processString(text)
        let vietnamese = recognizer.dominantLanguage == .vietnamese ||
            text.range(of: "[ăâđêôơưạ-ỹ]", options: [.regularExpression, .caseInsensitive]) != nil
        source = vietnamese ? "vi" : "en"
        target = explicit ? code : (vietnamese ? "en" : "vi")
    }
}

enum QuickAnswer: Equatable {
    case calculation(String?)
    case conversion(Conversion)
    case translation(TranslationQuery)

    init?(_ query: String) {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if query.lowercased().hasPrefix("tr ") {
            self = .translation(TranslationQuery(String(query.dropFirst(3)).trimmingCharacters(in: .whitespaces)))
        } else if text.count <= 100, let request = Conversion(text) {
            self = .conversion(request)
        } else if text.utf8.count <= 256, text.contains(where: { $0.isNumber }),
                  text.lowercased().wholeMatch(of: #/(?:[0-9.,+*/^%()√×÷−\s-]|sqrt|of)+/#) != nil,
                  text.contains(where: { "+-*/^%√×÷−(".contains($0) }) || text.lowercased().hasPrefix("sqrt") {
            self = .calculation(Calculator.evaluate(text))
        } else { return nil }
    }

    var icon: String {
        switch self {
        case .calculation: "equal"
        case .conversion: "arrow.left.arrow.right"
        case .translation: "translate"
        }
    }
}

struct AnswerRow: View {
    let answer: QuickAnswer
    let finish: (String?) -> Void
    let copy: () -> Void
    @State private var output: String?
    @State private var failure: String?
    @State private var download: TranslationSession.Configuration?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: answer.icon).font(.title2).foregroundStyle(Color.accentColor).frame(width: 28)
            if let output {
                ScrollView {
                    Text(verbatim: output).font(.title3.weight(.medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.scrollBounceBehavior(.basedOnSize)
                .fixedSize(horizontal: false, vertical: true)
                Button(action: copy) { Image(systemName: "return") }.buttonStyle(.plain).help("Copy result")
            } else {
                Text(failure ?? "…").foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            switch answer {
            case .calculation(let value):
                if let value { complete(value) } else { failure = "Invalid expression" }
            case .conversion(let conversion):
                do {
                    try await Task.sleep(for: .milliseconds(250))
                    complete(try await conversion.result())
                } catch { failure = "Rate unavailable" }
            case .translation(let request):
                guard !request.text.isEmpty else { failure = "Enter text"; return }
                guard request.source != request.target else { complete(request.text); return }
                let source = Locale.Language(identifier: request.source)
                let target = Locale.Language(identifier: request.target)
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    let status = await LanguageAvailability().status(from: source, to: target)
                    try Task.checkCancellation()
                    switch status {
                    case .installed:
                        let session = TranslationSession(installedSource: source, target: target)
                        complete(try await session.translate(request.text).targetText)
                    case .supported: download = .init(source: source, target: target)
                    default: failure = "Language unavailable"
                    }
                } catch { failure = "Translation unavailable" }
            }
        }
        .translationTask(download) { session in
            guard case .translation(let request) = answer else { return }
            do { complete(try await session.translate(request.text).targetText) }
            catch { failure = "Translation unavailable" }
        }
    }

    private func complete(_ value: String) {
        guard !Task.isCancelled else { return }
        output = value
        finish(value)
    }
}
