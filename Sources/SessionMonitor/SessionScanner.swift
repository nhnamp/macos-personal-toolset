import AppKit
import Foundation

/// The scanner is owned by a serial background queue. Polling filesystem metadata lets it see
/// both atomic replacements of Claude's session files and appended Codex records.
final class SessionScanner {
    private struct FileStamp: Equatable {
        let size: UInt64
        let modified: Date
        let inode: UInt64

        init(size: UInt64, modified: Date, inode: UInt64) {
            self.size = size
            self.modified = modified
            self.inode = inode
        }

        init?(_ url: URL) {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                  let size = attrs[.size] as? NSNumber,
                  let modified = attrs[.modificationDate] as? Date,
                  let inode = attrs[.systemFileNumber] as? NSNumber else { return nil }
            self.size = size.uint64Value
            self.modified = modified
            self.inode = inode.uint64Value
        }
    }

    private struct RolloutFile {
        var stamp: FileStamp
        var offset: UInt64
        var rollout: CodexRollout?
        var readingBacklog = false
    }

    private let home: URL
    private let processExists: (Int32) -> Bool
    private var codexFiles: [URL: RolloutFile] = [:]
    private var rolloutPaths: Set<URL> = []
    private var listedRolloutsAt = Date.distantPast
    private var indexStamp: FileStamp?
    private var codexTitles: [String: String] = [:]
    private var claudeLogs: [String: URL] = [:]
    private var claudeCompletion: [String: (Date, FileStamp?, Bool)] = [:]
    private var claudeProjects: [URL] = []
    private var listedClaudeProjects = Date.distantPast

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
         processExists: @escaping (Int32) -> Bool = { kill($0, 0) == 0 || errno == EPERM }) {
        self.home = home
        self.processExists = processExists
    }

    func scan(now: Date = .now, codexStarted: Date?) -> SessionScan {
        var result = SessionScan()
        scanClaude(now: now, result: &result)
        scanCodex(now: now, started: codexStarted, result: &result)
        return result
    }

    private func scanClaude(now: Date, result: inout SessionScan) {
        let root = home.appendingPathComponent(".claude", isDirectory: true)
        guard let files = list(root.appendingPathComponent("sessions"), app: .claude, result: &result) else { return }
        var live: Set<String> = []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file), let record = jsonRecord(data),
                  record["entrypoint"] as? String == "claude-desktop",
                  record["kind"] as? String == "interactive",
                  let pid = record["pid"] as? Int32, pid > 0, processExists(pid),
                  let id = record["sessionId"] as? String, UUID(uuidString: id) != nil,
                  let status = record["status"] as? String,
                  let changed = SessionDates.date(record["statusUpdatedAt"]) else { continue }
            let cwd = record["cwd"] as? String
            live.insert(id)
            result.observedIDs.insert("\(SessionApp.claude.rawValue):\(id)")
            let stage: SessionStatus
            switch status {
            case "waiting":
                guard record["waitingFor"] as? String == "input needed" else { continue }
                stage = .waiting
            case "busy":
                stage = .running
            case "idle":
                guard changed > now.addingTimeInterval(-SessionEntry.completionLifetime),
                      didClaudeComplete(id: id, cwd: cwd, at: changed, root: root, now: now) else { continue }
                stage = .completed
            default:
                continue
            }
            result.entries.append(SessionEntry(app: .claude, sessionID: id,
                                               name: record["name"] as? String ?? "Claude Code session",
                                               workspace: cwd, status: stage, activityAt: changed,
                                               revision: "\(changed.timeIntervalSince1970)",
                                               desktopSessionID: record["hostSessionId"] as? String))
        }
        claudeLogs = claudeLogs.filter { live.contains($0.key) }
        claudeCompletion = claudeCompletion.filter { live.contains($0.key) }
    }

    private func didClaudeComplete(id: String, cwd: String?, at changed: Date, root: URL, now: Date) -> Bool {
        let log = claudeLog(id: id, cwd: cwd, root: root, now: now)
        let stamp = log.flatMap(FileStamp.init)
        if let cached = claudeCompletion[id], cached.0 == changed, cached.1 == stamp { return cached.2 }
        guard let log, stamp != nil else { return false }
        let finished = readTail(log, limit: 1_048_576).reversed().lazy.compactMap(jsonRecord).first { row in
            guard row["isSidechain"] as? Bool != true else { return false }
            return row["type"] as? String == "user" || row["type"] as? String == "assistant"
        }.map { row in
            guard row["type"] as? String == "assistant",
                  let message = row["message"] as? JSONRecord,
                  message["stop_reason"] as? String == "end_turn",
                  let date = SessionDates.date(row["timestamp"]) else { return false }
            return abs(date.timeIntervalSince(changed)) < 30
        } ?? false
        claudeCompletion[id] = (changed, stamp, finished)
        return finished
    }

    private func claudeLog(id: String, cwd: String?, root: URL, now: Date) -> URL? {
        if let known = claudeLogs[id], FileManager.default.fileExists(atPath: known.path) { return known }
        let projects = root.appendingPathComponent("projects", isDirectory: true)
        if let cwd {
            let key = String(cwd.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
            let expected = projects.appendingPathComponent(key).appendingPathComponent("\(id).jsonl")
            if FileManager.default.fileExists(atPath: expected.path) {
                claudeLogs[id] = expected
                return expected
            }
        }
        if now.timeIntervalSince(listedClaudeProjects) > 30 {
            listedClaudeProjects = now
            claudeProjects = (try? FileManager.default.contentsOfDirectory(at: projects, includingPropertiesForKeys: nil)) ?? []
        }
        let found = claudeProjects.lazy.map { $0.appendingPathComponent("\(id).jsonl") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
        claudeLogs[id] = found
        return found
    }

    private func scanCodex(now: Date, started: Date?, result: inout SessionScan) {
        let root = home.appendingPathComponent(".codex", isDirectory: true)
        let sessions = root.appendingPathComponent("sessions", isDirectory: true)
        let index = root.appendingPathComponent("session_index.jsonl")
        let stamp = FileStamp(index)
        if stamp != indexStamp {
            indexStamp = stamp
            codexTitles = [:]
            for data in readTail(index, limit: 2_097_152) {
                if let row = jsonRecord(data), let id = row["id"] as? String,
                   let title = row["thread_name"] as? String, !title.isEmpty {
                    codexTitles[id] = title
                }
            }
        }
        // A resumed chat appends to its original rollout, including files from earlier dates.
        if now.timeIntervalSince(listedRolloutsAt) >= 15 {
            listedRolloutsAt = now
            if list(sessions, app: .codex, result: &result) != nil,
               let paths = FileManager.default.enumerator(at: sessions, includingPropertiesForKeys: nil,
                                                          options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                rolloutPaths = Set(paths.compactMap { $0 as? URL }.filter {
                    $0.pathExtension == "jsonl" && $0.lastPathComponent.hasPrefix("rollout-")
                })
            }
        }
        // Discover new conversations immediately without walking the whole archive each scan.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let day = calendar.dateComponents([.year, .month, .day], from: now)
        let dayPath = String(format: "%04d/%02d/%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
        if let files = list(sessions.appendingPathComponent(dayPath), app: .codex, result: &result) {
            rolloutPaths.formUnion(files.filter { $0.pathExtension == "jsonl" && $0.lastPathComponent.hasPrefix("rollout-") })
        }
        let cutoff = min(now.addingTimeInterval(-SessionEntry.completionLifetime), started ?? now)
        let candidates = rolloutPaths.compactMap { path -> (URL, FileStamp)? in
            guard let stamp = FileStamp(path), stamp.modified >= cutoff else {
                codexFiles.removeValue(forKey: path)
                return nil
            }
            return (path, stamp)
        }.sorted { $0.1.modified > $1.1.modified }
        let candidatePaths = Set(candidates.map(\.0))
        codexFiles = codexFiles.filter { candidatePaths.contains($0.key) }

        for (file, stamp) in candidates {
            refreshRollout(file, stamp: stamp)
            guard let state = codexFiles[file], let rollout = state.rollout else { continue }
            let id = "\(SessionApp.codex.rawValue):\(rollout.sessionID)"
            guard result.observedIDs.insert(id).inserted, !state.readingBacklog else { continue }
            if let entry = rollout.entry(title: codexTitles[rollout.sessionID], desktopStarted: started, now: now) {
                result.entries.append(entry)
            }
        }
    }

    private func refreshRollout(_ url: URL, stamp: FileStamp) {
        let previous = codexFiles[url]
        guard previous?.stamp != stamp, let file = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? file.close() }
        do {
            var state: RolloutFile
            if let previous, previous.stamp.inode == stamp.inode, previous.stamp.size < stamp.size {
                state = previous
                state.stamp = stamp
            } else {
                let prefix = try file.read(upToCount: 524_288) ?? Data()
                guard let firstNewline = prefix.firstIndex(of: 10) else { return }
                let rollout = jsonRecord(Data(prefix[..<firstNewline])).flatMap(CodexRollout.init)
                state = RolloutFile(stamp: stamp, offset: UInt64(firstNewline + 1), rollout: rollout)
            }
            state.readingBacklog = false
            if state.rollout != nil {
                // Bound one pass. If it did not reach EOF, the old stamp keeps this file eligible on the next scan.
                let limit = 8 * 1_048_576
                try file.seek(toOffset: state.offset)
                if let data = try file.read(upToCount: limit), let end = data.lastIndex(of: 10) {
                    let lines = data[..<end].split(separator: 10)
                    for line in lines {
                        guard Self.relevant.contains(where: { line.range(of: $0) != nil }),
                              let record = jsonRecord(Data(line)) else { continue }
                        state.rollout?.ingest(record)
                    }
                    state.offset += UInt64(end + 1)
                    if data.count == limit, state.offset < stamp.size {
                        // Force the next scan to continue reading from the last full record.
                        state.readingBacklog = true
                        state.stamp = FileStamp(size: state.offset, modified: .distantPast, inode: stamp.inode)
                    }
                } else if stamp.size > UInt64(limit) + state.offset {
                    // A single oversized record carries no useful lifecycle data. Move forward to its newline.
                    state.offset += UInt64(limit)
                    state.readingBacklog = true
                    state.stamp = FileStamp(size: state.offset, modified: .distantPast, inode: stamp.inode)
                }
            }
            if state.rollout != nil || state.offset > 0 || stamp.size > 0 {
                codexFiles[url] = state
            }
        } catch {
            // Keep the previous cursor if the app rotates or truncates the file while we read it.
        }
    }

    private static let relevant = ["task_started", "task_complete", "turn_aborted", "turn_context",
                                   "questions", "send_user_message_question_reply"].map { Data($0.utf8) }

    private func list(_ directory: URL, app: SessionApp, result: inout SessionScan) -> [URL]? {
        do {
            return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil,
                                                                options: .skipsHiddenFiles)
        } catch let error as NSError {
            if error.code != NSFileReadNoSuchFileError && error.code != NSFileNoSuchFileError {
                result.unavailable.insert(app)
            }
            return nil
        }
    }
}
