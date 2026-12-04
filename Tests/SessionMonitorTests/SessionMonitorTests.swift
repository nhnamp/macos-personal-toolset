import Foundation
import XCTest
@testable import SessionMonitor

final class SessionMonitorTests: XCTestCase {
    private let codexID = "00000000-0000-4000-8000-000000000001"
    private let claudeID = "00000000-0000-4000-8000-000000000002"
    private let now = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970))
    private let workspace = "/tmp/Fixture Workspace"

    func testCodexMatchesMultipleQuestionsAndAnswersByID() throws {
        var rollout = try XCTUnwrap(CodexRollout(header: header()))
        let launch = now.addingTimeInterval(-10)
        rollout.ingest(event("task_started", at: now))
        XCTAssertEqual(rollout.entry(title: "Fixture", desktopStarted: launch, now: now)?.status, .running)

        rollout.ingest(questionEvent(at: now, count: 2))
        XCTAssertEqual(rollout.entry(title: "Fixture", desktopStarted: launch, now: now)?.status, .waiting)
        rollout.ingest(replyEvent(index: 1, at: now))
        rollout.ingest(replyEvent(index: 0, id: "different_call", at: now))
        XCTAssertEqual(rollout.entry(title: "Fixture", desktopStarted: launch, now: now)?.status, .waiting)
        rollout.ingest(replyEvent(index: 0, at: now))
        XCTAssertEqual(rollout.entry(title: "Fixture", desktopStarted: launch, now: now)?.status, .running)
        rollout.ingest(event("task_complete", at: now))
        XCTAssertEqual(rollout.entry(title: "Fixture", desktopStarted: launch, now: now)?.status, .completed)
        XCTAssertNil(rollout.entry(title: nil, desktopStarted: launch, now: now.addingTimeInterval(7_200)))
    }

    func testCodexClearsAbortedQuestionAndIgnoresStaleRunsAndOtherSurfaces() throws {
        XCTAssertNil(CodexRollout(header: header(originator: "codex_cli_rs")))
        XCTAssertNil(CodexRollout(header: header(source: ["subagent": "delegate"])))
        XCTAssertNil(CodexRollout(header: header(threadSource: "automation")))

        var rollout = try XCTUnwrap(CodexRollout(header: header()))
        rollout.ingest(event("task_started", at: now))
        rollout.ingest(questionEvent(at: now, count: 1))
        XCTAssertNil(rollout.entry(title: nil, desktopStarted: now.addingTimeInterval(1), now: now))
        XCTAssertNil(rollout.entry(title: nil, desktopStarted: nil, now: now))
        rollout.ingest(event("turn_aborted", at: now))
        XCTAssertNil(rollout.entry(title: nil, desktopStarted: now, now: now))
        rollout.ingest(event("task_started", turn: "new", at: now))
        XCTAssertEqual(rollout.entry(title: nil, desktopStarted: now, now: now)?.status, .running)
    }

    func testFinishingCodexTurnClosesUnansweredQuestions() throws {
        var rollout = try XCTUnwrap(CodexRollout(header: header()))
        rollout.ingest(event("task_started", at: now))
        rollout.ingest(questionEvent(at: now, count: 1))
        XCTAssertEqual(rollout.entry(title: nil, desktopStarted: now, now: now)?.status, .waiting)
        rollout.ingest(event("task_complete", at: now))
        XCTAssertEqual(rollout.entry(title: nil, desktopStarted: now, now: now)?.status, .completed)
        rollout.ingest(event("task_started", turn: "next", at: now))
        XCTAssertEqual(rollout.entry(title: nil, desktopStarted: now, now: now)?.status, .running)
        rollout.ingest(event("task_complete", turn: "next", at: now))
        XCTAssertEqual(rollout.entry(title: nil, desktopStarted: now, now: now)?.status, .completed)
    }

    func testScannerReadsResumedOldRolloutAndWaitsForPartialLine() throws {
        try withHome { home in
            let url = home.appendingPathComponent(".codex/sessions/2020/01/01/rollout-fixture.jsonl")
            let index = home.appendingPathComponent(".codex/session_index.jsonl")
            try write([header(), event("task_started", at: now)], to: url)
            try write([["id": codexID, "thread_name": "First title"]], to: index)
            let scanner = SessionScanner(home: home)
            let launch = now.addingTimeInterval(-20)
            let first = scanner.scan(now: now, codexStarted: launch).entries
            XCTAssertEqual(first.map(\.status), [.running])
            XCTAssertEqual(first.first?.name, "First title")

            let question = try encode(questionEvent(at: now, count: 1))
            let split = question.count / 2
            try append(question.prefix(split), to: url)
            XCTAssertEqual(scanner.scan(now: now, codexStarted: launch).entries.map(\.status), [.running])
            try append(question.dropFirst(split), to: url)
            XCTAssertEqual(scanner.scan(now: now, codexStarted: launch).entries.map(\.status), [.waiting])

            try write([header(), event("task_started", at: now), event("turn_aborted", at: now)], to: url)
            let canceled = scanner.scan(now: now, codexStarted: launch)
            XCTAssertTrue(canceled.entries.isEmpty)
            XCTAssertTrue(canceled.observedIDs.contains("Codex:\(codexID)"))
        }
    }

    func testClaudeReadsDesktopWaitingAndBusyAndValidatesCompletion() throws {
        try withHome { home in
            let session = home.appendingPathComponent(".claude/sessions/42.json")
            let log = home.appendingPathComponent(".claude/projects/-tmp-Fixture-Workspace/\(claudeID).jsonl")
            let scanner = SessionScanner(home: home, processExists: { $0 == 42 })
            func state(_ status: String, waitingFor: String? = nil, entrypoint: String = "claude-desktop", pid: Int = 42) throws {
                var row: JSONRecord = ["pid": pid, "sessionId": claudeID, "cwd": workspace, "kind": "interactive",
                                       "entrypoint": entrypoint, "hostSessionId": "local_\(codexID)", "status": status, "statusUpdatedAt": now.timeIntervalSince1970 * 1_000]
                row["waitingFor"] = waitingFor
                try write([row], to: session)
            }
            try state("busy", entrypoint: "cli")
            XCTAssertTrue(scanner.scan(now: now, codexStarted: nil).entries.isEmpty)
            try state("busy", pid: 99)
            XCTAssertTrue(scanner.scan(now: now, codexStarted: nil).entries.isEmpty)
            try state("waiting", waitingFor: "input needed")
            let waiting = scanner.scan(now: now, codexStarted: nil).entries
            XCTAssertEqual(waiting.map(\.status), [.waiting])
            XCTAssertEqual(waiting.first?.desktopSessionID, "local_\(codexID)")
            try state("waiting", waitingFor: "permission")
            XCTAssertTrue(scanner.scan(now: now, codexStarted: nil).entries.isEmpty)
            try state("busy")
            XCTAssertEqual(scanner.scan(now: now, codexStarted: nil).entries.map(\.status), [.running])

            try state("idle")
            let ending: JSONRecord = ["type": "assistant", "timestamp": iso(now),
                                      "message": ["stop_reason": "end_turn"]]
            try write([ending], to: log)
            XCTAssertEqual(scanner.scan(now: now, codexStarted: nil).entries.map(\.status), [.completed])
            try append(encode(["type": "user", "timestamp": iso(now),
                               "message": ["content": "[Request interrupted]"]]), to: log)
            XCTAssertTrue(scanner.scan(now: now, codexStarted: nil).entries.isEmpty)
        }
    }

    func testSessionLinksUseExactDesktopIdentifiers() throws {
        let codex = completed("test", at: now)
        XCTAssertEqual(codex.destination?.absoluteString, "codex://threads/\(codexID)")
        var claude = SessionEntry(app: .claude, sessionID: claudeID, name: "Claude fixture",
                                  workspace: workspace, status: .completed, activityAt: now, revision: "test")
        let legacy = try JSONDecoder().decode(SessionEntry.self, from: JSONEncoder().encode(claude))
        XCTAssertNil(legacy.destination)
        claude.desktopSessionID = "local_\(codexID)"
        XCTAssertEqual(claude.destination?.absoluteString, "claude://code/continue?session=local_\(codexID)")
        claude.desktopSessionID = "local_x&session=last"
        XCTAssertNil(claude.destination)
    }

    func testCompletionExpiryAndMarkDonePersistWithoutSuppressingNewTurn() throws {
        let suite = "Toolset.SessionMonitorTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = SessionMonitor(defaults: defaults)
        let first = completed("first", at: now)
        monitor.apply(SessionScan(entries: [first], observedIDs: [first.id]), now: now)
        XCTAssertEqual(monitor.entries, [first])
        monitor.markDone(first)
        XCTAssertTrue(monitor.entries.isEmpty)

        let relaunched = SessionMonitor(defaults: defaults)
        relaunched.apply(SessionScan(entries: [first], observedIDs: [first.id]), now: now)
        XCTAssertTrue(relaunched.entries.isEmpty)
        let second = completed("second", at: now.addingTimeInterval(1))
        relaunched.apply(SessionScan(entries: [second], observedIDs: [second.id]), now: now.addingTimeInterval(1))
        XCTAssertEqual(relaunched.entries, [second])
        relaunched.setGroup(" Work ", for: second, project: true)
        relaunched.setGroup("Personal", for: second, project: false)
        let restored = SessionMonitor(defaults: defaults)
        restored.apply(SessionScan(), now: now.addingTimeInterval(60))
        XCTAssertEqual(restored.entries, [second])
        XCTAssertEqual(restored.preferences.projectGroups[second.workspaceKey], "Work")
        XCTAssertEqual(restored.preferences.sessionGroups[second.id], "Personal")
        restored.apply(SessionScan(), now: now.addingTimeInterval(7_201))
        XCTAssertTrue(restored.entries.isEmpty)
        XCTAssertTrue(restored.preferences.markedDone.isEmpty)
    }

    private func completed(_ revision: String, at: Date) -> SessionEntry {
        SessionEntry(app: .codex, sessionID: codexID, name: "Fixture", workspace: workspace,
                     status: .completed, activityAt: at, revision: revision)
    }

    private func header(originator: String = "Codex Desktop", source: Any = "vscode",
                        threadSource: String = "user") -> JSONRecord {
        ["type": "session_meta", "payload": ["id": codexID, "cwd": workspace, "source": source,
                                             "originator": originator, "thread_source": threadSource]]
    }

    private func event(_ type: String, turn: String = "turn", at: Date, item: JSONRecord? = nil) -> JSONRecord {
        var payload: JSONRecord = ["type": type, "turn_id": turn]
        payload["item"] = item
        return ["type": "event_msg", "timestamp": iso(at), "payload": payload]
    }

    private func questionEvent(at: Date, count: Int) -> JSONRecord {
        event("item_completed", at: at, item: [
            "type": "AgentMessage", "delivery": "async", "id": "call_fixture",
            "questions": (0..<count).map { ["title": "Question \($0)"] },
        ])
    }

    private func replyEvent(index: Int, id: String = "call_fixture", at: Date) -> JSONRecord {
        let encodedID = "[\"request_user_input_async\",\"\(id)\",\(index)]"
        let data = try! JSONSerialization.data(withJSONObject: [["questionItemId": encodedID, "answer": "Alpha"]])
        let text = "<send_user_message_question_reply>\n\(String(decoding: data, as: UTF8.self))\n</send_user_message_question_reply>"
        return event("item_completed", at: at, item: ["type": "UserMessage", "content": [["type": "text", "text": text]]])
    }

    private func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private func encode(_ row: JSONRecord) throws -> Data {
        try JSONSerialization.data(withJSONObject: row) + Data([10])
    }

    private func write(_ rows: [JSONRecord], to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try rows.reduce(into: Data()) { $0.append(try encode($1)) }
        try data.write(to: file, options: .atomic)
    }

    private func append(_ data: Data, to file: URL) throws {
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    private func withHome(_ body: (URL) throws -> Void) throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        try body(home)
    }
}
