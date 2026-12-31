import Foundation

/// Keeps the log in the app's Documents folder.
///
/// Logs.txt is the human-readable log that the user can open in the Files app.
/// LogEntries.json keeps the same entries in a form that the app can load again.
enum LogStore {
    static let fileName = "Logs.txt"
    static let header = "IPARenamer log\n"

    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var logFileURL: URL {
        documentsDirectory.appendingPathComponent(fileName)
    }

    private static var entriesFileURL: URL {
        documentsDirectory.appendingPathComponent("LogEntries.json")
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    /// Makes sure Logs.txt exists, with its header line.
    static func prepareLogFile() {
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: logFileURL.path) {
            _ = fileManager.createFile(atPath: logFileURL.path, contents: Data(header.utf8))
        }
    }

    static func loadEntries() -> [LogEntry] {
        guard let data = try? Data(contentsOf: entriesFileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([LogEntry].self, from: data)) ?? []
    }

    static func saveEntries(_ entries: [LogEntry]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(entries) {
            try? data.write(to: entriesFileURL, options: .atomic)
        }
    }

    static func formatLine(for entry: LogEntry) -> String {
        let tag: String
        switch entry.kind {
        case .renamed: tag = "RENAMED"
        case .moved: tag = "MOVED"
        case .deleted: tag = "DELETED"
        case .failed: tag = "FAILED"
        case .skipped: tag = "SKIPPED"
        case .info: tag = "INFO"
        }
        return "\(dateFormatter.string(from: entry.date)) [\(tag)] \(entry.message)\n"
    }

    /// Adds one line to the end of Logs.txt.
    static func append(_ entry: LogEntry) {
        prepareLogFile()
        guard let data = formatLine(for: entry).data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: logFileURL) {
            defer { try? handle.close() }
            if (try? handle.seekToEnd()) != nil {
                try? handle.write(contentsOf: data)
            }
        }
    }

    /// Rewrites Logs.txt from the given entries.
    static func rewrite(entries: [LogEntry]) {
        let body = entries.map { formatLine(for: $0) }.joined()
        if let data = (header + body).data(using: .utf8) {
            try? data.write(to: logFileURL, options: .atomic)
        }
    }
}
