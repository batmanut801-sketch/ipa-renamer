import Foundation
import SwiftUI

private struct ReadOutcome: Sendable {
    let metadata: IPAMetadata?
    let error: String?
}

@MainActor
final class AppModel: ObservableObject {
    @Published var files: [SelectedIPA] = []
    @Published var presets: [Preset] = [] {
        didSet { savePresets() }
    }
    @Published var selectedPresetID: UUID = Preset.builtIns[0].id {
        didSet { UserDefaults.standard.set(selectedPresetID.uuidString, forKey: Keys.selectedPreset) }
    }
    @Published var logs: [LogEntry] = []
    @Published var isReading = false
    @Published var isRenaming = false
    @Published var statusMessage: String?

    private var readAgain = false

    private enum Keys {
        static let presets = "iparenamer.presets.v1"
        static let selectedPreset = "iparenamer.selectedPreset.v1"
    }

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Keys.presets),
           let saved = try? JSONDecoder().decode([Preset].self, from: data),
           !saved.isEmpty {
            presets = saved
        } else {
            presets = Preset.builtIns
        }
        if let raw = defaults.string(forKey: Keys.selectedPreset),
           let id = UUID(uuidString: raw),
           presets.contains(where: { $0.id == id }) {
            selectedPresetID = id
        } else {
            selectedPresetID = presets[0].id
        }
        logs = LogStore.loadEntries()
        LogStore.prepareLogFile()
    }

    // MARK: - Naming

    var selectedPreset: Preset {
        presets.first(where: { $0.id == selectedPresetID }) ?? presets.first ?? Preset.builtIns[0]
    }

    var exampleName: String {
        let meta = files.compactMap({ $0.metadata }).first ?? IPAMetadata.sample
        return Naming.fileName(for: meta, preset: selectedPreset)
    }

    var readyCount: Int {
        files.filter { $0.metadata != nil }.count
    }

    func newName(for file: SelectedIPA) -> String? {
        guard let meta = file.metadata else { return nil }
        return Naming.fileName(for: meta, preset: selectedPreset)
    }

    // MARK: - Files

    func addFiles(_ urls: [URL]) {
        var added = 0
        for url in urls {
            guard url.pathExtension.lowercased() == "ipa" else { continue }
            let path = url.standardizedFileURL.path
            if files.contains(where: { $0.url.standardizedFileURL.path == path }) { continue }
            let bookmark = try? url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            files.append(SelectedIPA(url: url, bookmark: bookmark))
            added += 1
        }
        guard added > 0 else { return }
        statusMessage = nil
        scheduleRead()
    }

    func removeFile(_ file: SelectedIPA) {
        guard !isRenaming else { return }
        files.removeAll { $0.id == file.id }
    }

    func clearFiles() {
        guard !isRenaming, !isReading else { return }
        files.removeAll()
        statusMessage = nil
    }

    private func scheduleRead() {
        if isReading {
            readAgain = true
            return
        }
        Task { await readPendingFiles() }
    }

    func readPendingFiles() async {
        guard !isReading else {
            readAgain = true
            return
        }
        isReading = true
        defer { isReading = false }

        repeat {
            readAgain = false
            while let index = files.firstIndex(where: { $0.metadata == nil && $0.error == nil }) {
                let fileID = files[index].id
                let url = resolvedURL(for: files[index])
                let result = await Task.detached(priority: .userInitiated) { () -> ReadOutcome in
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    guard FileManager.default.fileExists(atPath: url.path) else {
                        return ReadOutcome(metadata: nil, error: "File not found or no access")
                    }
                    do {
                        return ReadOutcome(metadata: try IPAReader.readMetadata(from: url), error: nil)
                    } catch {
                        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                        return ReadOutcome(metadata: nil, error: message)
                    }
                }.value

                guard let currentIndex = files.firstIndex(where: { $0.id == fileID }) else { continue }
                if let metadata = result.metadata {
                    files[currentIndex].metadata = metadata
                } else {
                    let reason = result.error ?? "Unknown error"
                    files[currentIndex].error = reason
                    addLog(kind: .failed, message: "Could not read \(files[currentIndex].originalName): \(reason)")
                }
            }
        } while readAgain
    }

    private func resolvedURL(for file: SelectedIPA) -> URL {
        if let data = file.bookmark {
            var stale = false
            if let url = try? URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ) {
                return url
            }
        }
        return file.url
    }

    // MARK: - Rename

    func renameAll() {
        guard !isRenaming, !isReading else { return }
        let preset = selectedPreset
        var plan: [RenamePlanItem] = []
        for file in files {
            guard let meta = file.metadata else { continue }
            plan.append(RenamePlanItem(
                id: file.id,
                url: resolvedURL(for: file),
                bookmark: file.bookmark,
                newName: Naming.fileName(for: meta, preset: preset)
            ))
        }
        guard !plan.isEmpty else { return }

        isRenaming = true
        statusMessage = nil

        Task {
            var reserved = Set<String>()
            var renamed = 0
            var skipped = 0
            var failed = 0
            var exported = 0

            for item in plan {
                let reservedSnapshot = reserved
                let outcome = await Task.detached(priority: .userInitiated) {
                    Renamer.renameOne(item, reserved: reservedSnapshot)
                }.value

                if let key = outcome.reservedKey {
                    reserved.insert(key)
                }

                guard files.contains(where: { $0.id == outcome.id }) else { continue }
                let index = files.firstIndex(where: { $0.id == outcome.id })

                switch outcome.kind {
                case .renamedInPlace, .copiedInPlace:
                    if let index = index {
                        files[index].url = outcome.newURL ?? files[index].url
                        files[index].bookmark = outcome.bookmark
                        files[index].error = nil
                    }
                    renamed += 1
                    var message = "\(outcome.oldName) -> \(outcome.newName)"
                    if let note = outcome.note {
                        message += " (\(note))"
                    }
                    addLog(kind: .renamed, message: message)
                case .exportedCopy:
                    exported += 1
                    addLog(
                        kind: .renamed,
                        message: "\(outcome.oldName) -> Renamed/\(outcome.newName) (\(outcome.note ?? "saved as a copy"))"
                    )
                case .skipped:
                    skipped += 1
                    addLog(kind: .skipped, message: "\(outcome.oldName): \(outcome.note ?? "no change")")
                case .failed:
                    failed += 1
                    addLog(kind: .failed, message: "\(outcome.oldName): \(outcome.note ?? "Rename failed")")
                }
            }

            var parts: [String] = []
            if renamed > 0 { parts.append("renamed \(renamed)") }
            if exported > 0 { parts.append("saved \(exported) as copies in the Renamed folder") }
            if skipped > 0 { parts.append("skipped \(skipped)") }
            if failed > 0 { parts.append("failed \(failed)") }
            statusMessage = parts.isEmpty ? "Nothing to do." : "Finished: " + parts.joined(separator: ", ") + "."
            isRenaming = false
        }
    }

    // MARK: - Logs

    func addLog(kind: LogEntry.Kind, message: String) {
        let entry = LogEntry(id: UUID(), date: Date(), kind: kind, message: message)
        logs.append(entry)
        if logs.count > 2000 {
            logs.removeFirst(logs.count - 2000)
        }
        LogStore.saveEntries(logs)
        LogStore.append(entry)
    }

    func clearLogs() {
        logs.removeAll()
        LogStore.saveEntries([])
        LogStore.rewrite(entries: [])
    }

    // MARK: - Presets

    func updatePreset(_ id: UUID, _ change: (inout Preset) -> Void) {
        guard let index = presets.firstIndex(where: { $0.id == id }) else { return }
        change(&presets[index])
    }

    func updateSelectedPreset(_ change: (inout Preset) -> Void) {
        updatePreset(selectedPresetID, change)
    }

    @discardableResult
    func addCustomPreset() -> Preset {
        let customCount = presets.filter { !$0.isBuiltIn }.count
        let preset = Preset(
            id: UUID(),
            name: "My Preset \(customCount + 1)",
            fields: [.name, .version, .build],
            separator: "-",
            prefix: "",
            suffix: "",
            isBuiltIn: false
        )
        presets.append(preset)
        return preset
    }

    func deletePreset(_ preset: Preset) {
        guard !preset.isBuiltIn else { return }
        presets.removeAll { $0.id == preset.id }
        if presets.isEmpty {
            presets = Preset.builtIns
        }
        if !presets.contains(where: { $0.id == selectedPresetID }) {
            selectedPresetID = presets[0].id
        }
    }

    func movePresets(from source: IndexSet, to destination: Int) {
        presets.move(fromOffsets: source, toOffset: destination)
    }

    func resetBuiltInPresets() {
        let custom = presets.filter { !$0.isBuiltIn }
        presets = Preset.builtIns + custom
        if !presets.contains(where: { $0.id == selectedPresetID }) {
            selectedPresetID = Preset.builtIns[0].id
        }
    }

    private func savePresets() {
        if let data = try? JSONEncoder().encode(presets) {
            UserDefaults.standard.set(data, forKey: Keys.presets)
        }
    }
}
