import Foundation

enum SessionApp: String, CaseIterable, Codable, Identifiable {
    case claude = "Claude Code"
    case codex = "Codex"

    var id: Self { self }

    var bundleIdentifier: String {
        switch self {
        case .claude: "com.anthropic.claudefordesktop"
        case .codex: "com.openai.codex"
        }
    }
}

enum SessionStatus: String, Codable {
    case running = "Running"
    case waiting = "Waiting for you"
    case completed = "Recently completed"

    var priority: Int {
        switch self {
        case .waiting: 0
        case .running: 1
        case .completed: 2
        }
    }
}

struct SessionEntry: Identifiable, Codable, Equatable {
    let app: SessionApp
    let sessionID: String
    let name: String
    let workspace: String?
    let status: SessionStatus
    let activityAt: Date
    let revision: String
    var desktopSessionID: String?

    var destination: URL? {
        var components = URLComponents()
        switch app {
        case .claude:
            guard let desktopSessionID, desktopSessionID.hasPrefix("local_"),
                  UUID(uuidString: String(desktopSessionID.dropFirst("local_".count))) != nil else { return nil }
            components.scheme = "claude"
            components.host = "code"
            components.path = "/continue"
            components.queryItems = [URLQueryItem(name: "session", value: desktopSessionID)]
        case .codex:
            guard UUID(uuidString: sessionID) != nil else { return nil }
            components.scheme = "codex"
            components.host = "threads"
            components.path = "/\(sessionID)"
        }
        return components.url
    }

    var id: String { "\(app.rawValue):\(sessionID)" }
    var workspaceKey: String { "\(app.rawValue):\(workspace ?? "")" }
    var projectName: String {
        guard let workspace else { return "No project" }
        let name = URL(fileURLWithPath: workspace).lastPathComponent
        return name.isEmpty ? workspace : name
    }

    static let completionLifetime: TimeInterval = 2 * 60 * 60
}

struct SessionScan {
    var entries: [SessionEntry] = []
    var observedIDs: Set<String> = []
    var unavailable: Set<SessionApp> = []
}

enum SessionDates {
    private static let fractional = {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return parser
    }()
    private static let wholeSeconds = ISO8601DateFormatter()

    static func date(_ value: Any?) -> Date? {
        if let number = value as? Double {
            return Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1_000 : number)
        }
        if let string = value as? String {
            return fractional.date(from: string) ?? wholeSeconds.date(from: string)
        }
        return nil
    }
}

typealias JSONRecord = [String: Any]

func jsonRecord(_ data: Data) -> JSONRecord? {
    (try? JSONSerialization.jsonObject(with: data)) as? JSONRecord
}

/// A JSONL snapshot starts directly after a newline and ignores a partial last record.
func readTail(_ url: URL, limit: Int) -> [Data] {
    guard let file = try? FileHandle(forReadingFrom: url) else { return [] }
    defer { try? file.close() }
    guard let end = try? file.seekToEnd() else { return [] }
    let offset = end > UInt64(limit) ? end - UInt64(limit) : 0
    do {
        try file.seek(toOffset: offset)
        guard let data = try file.read(upToCount: limit), let last = data.lastIndex(of: 10) else { return [] }
        let lines = data[..<last].split(separator: 10)
        return (offset == 0 ? lines[...] : lines.dropFirst()).map(Data.init)
    } catch {
        return []
    }
}
