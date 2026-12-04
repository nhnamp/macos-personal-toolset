import Foundation

/// Reduces a desktop rollout to the most recent turn and outstanding async input.
struct CodexRollout {
    struct Turn {
        let id: String
        let started: Date
        var completed: Date?
        var isAborted = false
    }

    struct Question {
        let turnID: String
        let asked: Date
    }

    let sessionID: String
    private(set) var workspace: String?
    private(set) var turn: Turn?
    private var questions: [String: Question] = [:]

    init?(header: JSONRecord) {
        guard header["type"] as? String == "session_meta",
              let payload = header["payload"] as? JSONRecord,
              payload["originator"] as? String == "Codex Desktop",
              payload["source"] is String,
              (payload["thread_source"] as? String ?? "user") == "user",
              let id = payload["id"] as? String else { return nil }
        sessionID = id
        workspace = payload["cwd"] as? String
    }

    mutating func ingest(_ record: JSONRecord) {
        guard let payload = record["payload"] as? JSONRecord else { return }
        switch record["type"] as? String {
        case "turn_context":
            if let cwd = payload["cwd"] as? String { workspace = cwd }
        case "event_msg":
            ingestEvent(payload, date: SessionDates.date(record["timestamp"]))
        default:
            break
        }
    }

    private mutating func ingestEvent(_ payload: JSONRecord, date: Date?) {
        guard let type = payload["type"] as? String, let id = payload["turn_id"] as? String else { return }
        switch type {
        case "task_started":
            if let started = date ?? SessionDates.date(payload["started_at"]), turn?.id != id {
                // A new user turn supersedes the previous turn's outstanding questions.
                questions.removeAll()
                turn = Turn(id: id, started: started)
            }
        case "task_complete":
            // In the desktop build tested, a finished turn no longer presents its unanswered card.
            questions = questions.filter { $0.value.turnID != id }
            if turn?.id == id || turn == nil {
                let completed = SessionDates.date(payload["completed_at"]) ?? date
                if let completed {
                    if turn == nil { turn = Turn(id: id, started: SessionDates.date(payload["started_at"]) ?? completed) }
                    turn?.completed = completed
                }
            }
        case "turn_aborted":
            if turn?.id == id { turn?.isAborted = true }
            questions = questions.filter { $0.value.turnID != id }
        case "item_completed":
            guard let item = payload["item"] as? JSONRecord else { return }
            if item["type"] as? String == "AgentMessage", item["delivery"] as? String == "async",
               let callID = item["id"] as? String, let list = item["questions"] as? [JSONRecord],
               let date {
                for index in list.indices {
                    questions["\(callID):\(index)"] = Question(turnID: id, asked: date)
                }
            } else if item["type"] as? String == "UserMessage" {
                removeAnsweredQuestions(item)
            }
        default:
            break
        }
    }

    private mutating func removeAnsweredQuestions(_ item: JSONRecord) {
        guard let content = item["content"] as? [JSONRecord] else { return }
        let open = "<send_user_message_question_reply>"
        let close = "</send_user_message_question_reply>"
        for part in content {
            guard let text = part["text"] as? String,
                  let start = text.range(of: open),
                  let end = text.range(of: close, range: start.upperBound..<text.endIndex),
                  let data = text[start.upperBound..<end.lowerBound].data(using: .utf8),
                  let decoded = try? JSONSerialization.jsonObject(with: data) else { continue }
            let replies = decoded as? [JSONRecord] ?? (decoded as? JSONRecord).map { [$0] } ?? []
            for reply in replies {
                guard let id = reply["questionItemId"] as? String,
                      let parts = try? JSONSerialization.jsonObject(with: Data(id.utf8)) as? [Any],
                      parts.count == 3, parts[0] as? String == "request_user_input_async",
                      let callID = parts[1] as? String, let index = parts[2] as? Int else { continue }
                questions.removeValue(forKey: "\(callID):\(index)")
            }
        }
    }

    func entry(title: String?, desktopStarted: Date?, now: Date) -> SessionEntry? {
        func entry(_ status: SessionStatus, _ date: Date, _ revision: String) -> SessionEntry {
            SessionEntry(app: .codex, sessionID: sessionID, name: title ?? "Codex session",
                         workspace: workspace, status: status, activityAt: date, revision: revision)
        }
        if let desktopStarted {
            // Async cards live in the desktop client. Old rollouts cannot prove a card survived an app restart.
            if let pending = questions.filter({ $0.value.asked >= desktopStarted }).max(by: { $0.value.asked < $1.value.asked }) {
                return entry(.waiting, pending.value.asked, pending.key)
            }
            if let turn, !turn.isAborted, turn.completed == nil, turn.started >= desktopStarted {
                return entry(.running, turn.started, turn.id)
            }
        }
        if let turn, !turn.isAborted, let completed = turn.completed,
           completed > now.addingTimeInterval(-SessionEntry.completionLifetime) {
            return entry(.completed, completed, turn.id)
        }
        return nil
    }
}
