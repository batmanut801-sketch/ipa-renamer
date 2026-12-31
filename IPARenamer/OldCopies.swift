import Foundation

/// Moves removed duplicate copies to the app's "Old Copies" folder instead of deleting them.
///
/// The folder is `Documents/Old Copies`, so it shows in the Files app at
/// On My iPhone → IPARenamer → Old Copies. A name that is already taken gets `-1`, `-2`, and so on.
enum OldCopies {
    static let folderName = "Old Copies"

    static var folderURL: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(folderName, isDirectory: true)
    }

    /// Makes sure the Old Copies folder exists and returns it.
    static func folder() throws -> URL {
        let directory = folderURL
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Returns a free file name inside `directory`: Name.ipa, Name-1.ipa, Name-2.ipa, ...
    static func uniqueName(for name: String, in directory: URL) -> String {
        let fileManager = FileManager.default
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        func candidate(_ counter: Int) -> String {
            if counter == 0 { return name }
            return ext.isEmpty ? "\(base)-\(counter)" : "\(base)-\(counter).\(ext)"
        }
        var counter = 0
        while counter < 10_000 {
            let name = candidate(counter)
            if !fileManager.fileExists(atPath: directory.appendingPathComponent(name).path) {
                return name
            }
            counter += 1
        }
        let stamp = Int(Date().timeIntervalSince1970)
        return ext.isEmpty ? "\(base)-\(stamp)" : "\(base)-\(stamp).\(ext)"
    }

    /// Moves `url` into `directory` and returns the new location.
    /// Tries a move first. If the file is in another provider or folder where a move is not allowed,
    /// it copies the file and then removes the original.
    static func move(_ url: URL, into directory: URL) throws -> URL {
        let fileManager = FileManager.default
        let destination = directory.appendingPathComponent(uniqueName(for: url.lastPathComponent, in: directory))
        do {
            try fileManager.moveItem(at: url, to: destination)
            return destination
        } catch {
            // Cross-folder or provider moves can fail. Copy the file, then remove the original.
        }
        try fileManager.copyItem(at: url, to: destination)
        do {
            try fileManager.removeItem(at: url)
        } catch {
            // Undo the copy so a failed move does not leave two copies.
            try? fileManager.removeItem(at: destination)
            throw error
        }
        return destination
    }
}
