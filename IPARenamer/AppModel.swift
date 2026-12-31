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
    @Published var showDuplicates = false
    @Published var duplicatePlan: DuplicatePlan?
    @Published var isScanningDuplicates = false
    @Published var isDeletingDuplicates = false
    /// When true, copies removed by Find Duplicates move to the app's "Old Copies" folder instead of being deleted.
    @Published var moveDuplicatesToOldCopies: Bool = true {
        didSet { UserDefaults.standard.set(moveDuplicatesToOldCopies, forKey: Keys.moveDuplicatesToOldCopies) }
    }

    private var readAgain = false

    private enum Keys {
        static let presets = "iparenamer.presets.v1"
        static let selectedPreset = "iparenamer.selectedPreset.v1"
        static let moveDuplicatesToOldCopies = "iparenamer.moveDuplicatesToOldCopies.v1"
    }

    init() {
        let defaults = UserDefaults.standard
        if let saved = defaults.object(forKey: Keys.moveDuplicatesToOldCopies) as? Bool {
            moveDuplicatesToOldCopies = saved
        }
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
        var rejected = 0
        var known = Set(files.map { $0.url.standardizedFileURL.path })

        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            var candidates: [URL] = []
            if isDirectory {
                // The user picked a folder: take the .ipa files directly inside it.
                let children = (try? FileManager.default.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles]
                )) ?? []
                for child in children {
                    let childIsDirectory = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    if childIsDirectory { continue }
                    if child.pathExtension.lowercased() == "ipa" {
                        candidates.append(child)
                    } else {
                        rejected += 1
                    }
                }
            } else if url.pathExtension.lowercased() == "ipa" {
                candidates = [url]
            } else {
                rejected += 1
            }

            for candidate in candidates {
                let path = candidate.standardizedFileURL.path
                if known.contains(path) { continue }
                let bookmark = try? candidate.bookmarkData(
                    options: .minimalBookmark,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                files.append(SelectedIPA(url: candidate, bookmark: bookmark))
                known.insert(path)
                added += 1
            }
        }

        if added > 0 {
            statusMessage = nil
            if rejected > 0 {
                let itemWord = rejected == 1 ? "item was" : "items were"
                statusMessage = "Added \(added) .ipa file\(added == 1 ? "" : "s"). Skipped \(rejected) \(itemWord) not .ipa files."
                addLog(kind: .skipped, message: "Skipped \(rejected) picked \(itemWord) not .ipa files.")
            }
            scheduleRead()
            return
        }

        if rejected > 0 {
            statusMessage = "No .ipa files were added. \(rejected) item\(rejected == 1 ? " was" : "s were") skipped because \(rejected == 1 ? "it is" : "they are") not .ipa files."
            addLog(kind: .skipped, message: "Picker returned \(rejected) item\(rejected == 1 ? "" : "s") that are not .ipa files.")
        }
    }

    func removeFile(_ file: SelectedIPA) {
        guard !isRenaming, !isDeletingDuplicates else { return }
        files.removeAll { $0.id == file.id }
    }

    func clearFiles() {
        guard !isRenaming, !isReading, !isScanningDuplicates, !isDeletingDuplicates else { return }
        files.removeAll()
        duplicatePlan = nil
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
                    AppModel.waitForDownload(url)
                    guard FileManager.default.fileExists(atPath: url.path) else {
                        return ReadOutcome(metadata: nil, error: "File not found or no access. If the file is in iCloud Drive, open the Files app and download it first.")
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

    /// iCloud Drive files may need a download before they can be read.
    private nonisolated static func waitForDownload(_ url: URL) {
        guard FileManager.default.isUbiquitousItem(at: url) else { return }
        let statusKey: Set<URLResourceKey> = [.ubiquitousItemDownloadingStatusKey]
        let current = try? url.resourceValues(forKeys: statusKey).ubiquitousItemDownloadingStatus
        if current == .current { return }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            Thread.sleep(forTimeInterval: 0.25)
            let status = try? url.resourceValues(forKeys: statusKey).ubiquitousItemDownloadingStatus
            if status == .current { return }
        }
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
        guard !isRenaming, !isReading, !isScanningDuplicates, !isDeletingDuplicates else { return }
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

    // MARK: - Duplicates

    /// Scans the picked files for duplicates: same file content (SHA-256), and same bundle ID + version.
    /// In each group the copy with the highest version and build is kept first; the user can tap another copy to keep it.
    /// This never deletes or moves anything by itself. It shows a preview so the user can confirm first.
    func findDuplicates() {
        guard !isScanningDuplicates, !isDeletingDuplicates, !isRenaming, !isReading else { return }
        let snapshot = files.map { file in
            (id: file.id, url: resolvedURL(for: file), name: file.originalName, metadata: file.metadata)
        }
        guard snapshot.count >= 2 else {
            statusMessage = "Add at least two IPA files to find duplicates."
            return
        }

        isScanningDuplicates = true
        statusMessage = "Checking \(snapshot.count) files for duplicates…"

        Task {
            let infos = await Task.detached(priority: .userInitiated) { () -> [DuplicateFileInfo] in
                snapshot.map { item in
                    let scoped = item.url.startAccessingSecurityScopedResource()
                    defer { if scoped { item.url.stopAccessingSecurityScopedResource() } }
                    let inspection = DuplicateScanner.inspect(url: item.url)
                    return DuplicateFileInfo(
                        id: item.id,
                        url: item.url,
                        name: item.name,
                        size: inspection.size,
                        hash: inspection.hash,
                        bundleID: item.metadata?.bundleID,
                        version: item.metadata?.version,
                        build: item.metadata?.build
                    )
                }
            }.value

            let plan = DuplicateFinder.plan(from: infos)
            duplicatePlan = plan
            isScanningDuplicates = false

            if plan.deleteCount == 0 {
                showDuplicates = false
                statusMessage = "No duplicates found."
                addLog(kind: .info, message: "Find Duplicates: checked \(snapshot.count) files, no duplicates found.")
            } else {
                statusMessage = "Found \(plan.deleteCount) duplicate \(plan.deleteCount == 1 ? "copy" : "copies") in \(plan.groups.count) \(plan.groups.count == 1 ? "group" : "groups"). Review the list before removing."
                addLog(kind: .info, message: "Find Duplicates: found \(plan.deleteCount) duplicate \(plan.deleteCount == 1 ? "copy" : "copies") in \(plan.groups.count) \(plan.groups.count == 1 ? "group" : "groups"). Review the list before removing.")
                showDuplicates = true
            }
        }
    }

    /// Makes the tapped copy the kept copy in its group. The other copies in that group become copies to remove.
    func chooseKeepCopy(_ copyID: UUID, inGroup groupID: String) {
        guard !isDeletingDuplicates, !isScanningDuplicates, let plan = duplicatePlan,
              let group = plan.groups.first(where: { $0.id == groupID }),
              group.keepCopy?.id != copyID,
              group.copies.contains(where: { $0.id == copyID }) else { return }
        duplicatePlan = plan.selectingKeep(copyID: copyID, inGroup: groupID)
    }

    /// Removes the copies marked for removal in the current plan.
    /// When `moveDuplicatesToOldCopies` is on, the copies go to the app's "Old Copies" folder instead of being deleted.
    /// The UI calls this only after the user confirms in the alert.
    func removeDuplicates() {
        guard !isDeletingDuplicates, !isScanningDuplicates, !isRenaming, let plan = duplicatePlan, plan.deleteCount > 0 else { return }
        let moveToOldCopies = moveDuplicatesToOldCopies
        let targets = plan.groups.flatMap { group in
            group.deleteCopies.map { (group: group, copy: $0) }
        }
        let copyCount = targets.count
        let copyWord = copyCount == 1 ? "copy" : "copies"

        isDeletingDuplicates = true
        statusMessage = moveToOldCopies ? "Moving duplicate copies to Old Copies…" : "Deleting duplicate copies…"

        Task {
            var moved = 0
            var deleted = 0
            var failed = 0
            var freed: Int64 = 0
            var oldCopiesDirectory: URL?
            var folderError: String?

            if moveToOldCopies {
                do {
                    oldCopiesDirectory = try OldCopies.folder()
                } catch {
                    folderError = error.localizedDescription
                }
            }

            if let folderError = folderError {
                failed = copyCount
                addLog(kind: .failed, message: "Could not make the Old Copies folder: \(folderError)")
            } else {
                for target in targets {
                    let url = target.copy.url
                    let folder = oldCopiesDirectory
                    let outcome = await Task.detached(priority: .userInitiated) { () -> (destination: URL?, reason: String?) in
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        do {
                            if moveToOldCopies, let folder = folder {
                                let destination = try OldCopies.move(url, into: folder)
                                return (destination, nil)
                            }
                            try FileManager.default.removeItem(at: url)
                            return (nil, nil)
                        } catch {
                            return (nil, error.localizedDescription)
                        }
                    }.value

                    if let reason = outcome.reason {
                        failed += 1
                        if moveToOldCopies {
                            addLog(kind: .failed, message: "Could not move duplicate \(target.copy.name) to Old Copies: \(reason)")
                        } else {
                            addLog(kind: .failed, message: "Could not delete duplicate \(target.copy.name): \(reason)")
                        }
                        continue
                    }

                    files.removeAll { $0.id == target.copy.id }
                    if moveToOldCopies {
                        moved += 1
                        let savedName = outcome.destination?.lastPathComponent ?? target.copy.name
                        addLog(
                            kind: .moved,
                            message: "Moved duplicate \(target.copy.name) to Old Copies/\(savedName) (\(target.group.reason.title); kept \(target.group.keepName))"
                        )
                    } else {
                        deleted += 1
                        freed += target.copy.size
                        addLog(
                            kind: .deleted,
                            message: "Deleted duplicate \(target.copy.name) (\(target.group.reason.title); kept \(target.group.keepName))"
                        )
                    }
                }
            }

            var summary: String
            if moveToOldCopies {
                if let folderError = folderError {
                    summary = "Could not move \(copyCount) duplicate \(copyWord): \(folderError)"
                } else {
                    summary = "Moved \(moved) duplicate \(moved == 1 ? "copy" : "copies") to Old Copies."
                    if failed > 0 { summary += " \(failed) \(failed == 1 ? "copy" : "copies") could not be moved." }
                }
            } else {
                summary = "Deleted \(deleted) duplicate \(deleted == 1 ? "copy" : "copies") and freed \(DuplicateFinder.formatBytes(freed))."
                if failed > 0 { summary += " \(failed) \(failed == 1 ? "copy" : "copies") could not be deleted." }
            }
            statusMessage = summary
            let actionLabel = moveToOldCopies ? "Move Duplicates" : "Delete Duplicates"
            addLog(kind: failed > 0 ? .failed : .info, message: "\(actionLabel): \(summary)")

            duplicatePlan = nil
            isDeletingDuplicates = false
            showDuplicates = false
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
