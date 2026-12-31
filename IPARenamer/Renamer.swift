import Foundation

struct RenamePlanItem: Sendable {
    let id: UUID
    let url: URL
    let bookmark: Data?
    let newName: String
}

struct RenameOutcome: Sendable {
    enum Kind: Sendable {
        case renamedInPlace
        case copiedInPlace
        case exportedCopy
        case skipped
        case failed
    }

    let id: UUID
    let oldName: String
    let newName: String
    let kind: Kind
    let note: String?
    let newURL: URL?
    let bookmark: Data?
    let reservedKey: String?
}

/// Renames IPA files on disk.
///
/// Order of attempts:
/// 1. Rename in place with FileManager.moveItem inside the security-scoped URL.
/// 2. Copy the file to the new name in the same folder, then remove the old file.
/// 3. Save a renamed copy in the app's Documents/Renamed folder. The original stays as it is.
enum Renamer {
    static func renameOne(_ item: RenamePlanItem, reserved: Set<String>) -> RenameOutcome {
        let sourceURL = item.url
        let originalName = sourceURL.lastPathComponent

        if item.newName == originalName {
            return RenameOutcome(
                id: item.id,
                oldName: originalName,
                newName: item.newName,
                kind: .skipped,
                note: "Name is already correct",
                newURL: nil,
                bookmark: nil,
                reservedKey: nil
            )
        }

        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if scoped { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let fileManager = FileManager.default
        let directory = sourceURL.deletingLastPathComponent()
        let baseName = (item.newName as NSString).deletingPathExtension
        let ext = (item.newName as NSString).pathExtension.isEmpty
            ? "ipa"
            : (item.newName as NSString).pathExtension

        // Pick a free name: Name.ipa, Name-1.ipa, Name-2.ipa, ...
        var destination: URL?
        var claimedKey: String?
        var counter = 0
        while counter < 10_000 {
            let candidateName = counter == 0 ? "\(baseName).\(ext)" : "\(baseName)-\(counter).\(ext)"
            let candidate = directory.appendingPathComponent(candidateName)
            let key = directory.standardizedFileURL.path.lowercased() + "/" + candidateName.lowercased()
            let sameAsSource = candidateName.lowercased() == originalName.lowercased()
            if !reserved.contains(key), sameAsSource || !fileManager.fileExists(atPath: candidate.path) {
                destination = candidate
                claimedKey = key
                break
            }
            counter += 1
        }
        guard let destination = destination, let claimedKey = claimedKey else {
            return failure(item, originalName, "Could not find a free file name")
        }

        // 1. Rename in place.
        do {
            try fileManager.moveItem(at: sourceURL, to: destination)
            return success(item, originalName, destination, kind: .renamedInPlace, note: nil, reservedKey: claimedKey)
        } catch {
            let moveError = error.localizedDescription

            // 2. Copy to the new name next to the original, then remove the original.
            do {
                try fileManager.copyItem(at: sourceURL, to: destination)
                do {
                    try fileManager.removeItem(at: sourceURL)
                    return success(item, originalName, destination, kind: .copiedInPlace, note: nil, reservedKey: claimedKey)
                } catch {
                    return success(
                        item,
                        originalName,
                        destination,
                        kind: .copiedInPlace,
                        note: "New copy is saved, but the old file could not be removed",
                        reservedKey: claimedKey
                    )
                }
            } catch {
                // 3. Save a renamed copy in the app's Renamed folder.
                do {
                    let exportDirectory = try exportFolder()
                    let exportedName = uniqueExportName(base: baseName, ext: ext, in: exportDirectory)
                    let exportedURL = exportDirectory.appendingPathComponent(exportedName)
                    try fileManager.copyItem(at: sourceURL, to: exportedURL)
                    return RenameOutcome(
                        id: item.id,
                        oldName: originalName,
                        newName: exportedName,
                        kind: .exportedCopy,
                        note: "Could not rename in place (\(moveError)). Saved a copy in the app folder: Renamed/\(exportedName)",
                        newURL: nil,
                        bookmark: nil,
                        reservedKey: nil
                    )
                } catch let exportError {
                    return failure(
                        item,
                        originalName,
                        "Could not rename in place (\(moveError)) and could not save a copy (\(exportError.localizedDescription))"
                    )
                }
            }
        }
    }

    private static func success(
        _ item: RenamePlanItem,
        _ originalName: String,
        _ destination: URL,
        kind: RenameOutcome.Kind,
        note: String?,
        reservedKey: String?
    ) -> RenameOutcome {
        let bookmark = try? destination.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        return RenameOutcome(
            id: item.id,
            oldName: originalName,
            newName: destination.lastPathComponent,
            kind: kind,
            note: note,
            newURL: destination,
            bookmark: bookmark,
            reservedKey: reservedKey
        )
    }

    private static func failure(_ item: RenamePlanItem, _ originalName: String, _ reason: String) -> RenameOutcome {
        RenameOutcome(
            id: item.id,
            oldName: originalName,
            newName: item.newName,
            kind: .failed,
            note: reason,
            newURL: nil,
            bookmark: nil,
            reservedKey: nil
        )
    }

    static var exportDirectoryURL: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("Renamed", isDirectory: true)
    }

    private static func exportFolder() throws -> URL {
        let directory = exportDirectoryURL
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func uniqueExportName(base: String, ext: String, in directory: URL) -> String {
        let fileManager = FileManager.default
        var counter = 0
        while counter < 10_000 {
            let name = counter == 0 ? "\(base).\(ext)" : "\(base)-\(counter).\(ext)"
            if !fileManager.fileExists(atPath: directory.appendingPathComponent(name).path) {
                return name
            }
            counter += 1
        }
        return "\(base)-\(Int(Date().timeIntervalSince1970)).\(ext)"
    }
}
