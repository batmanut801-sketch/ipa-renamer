import Foundation
import CryptoKit

/// Facts about one picked IPA that Find Duplicates needs.
struct DuplicateFileInfo: Sendable {
    let id: UUID
    let url: URL
    let name: String
    let size: Int64
    let hash: String?
    let bundleID: String?
    let version: String?
}

/// One copy inside a duplicate group.
struct DuplicateCopy: Identifiable, Sendable {
    let id: UUID
    let url: URL
    let name: String
    let size: Int64
    let keep: Bool
}

/// A set of files that are duplicates of each other. One copy is kept; the other copies can be deleted.
struct DuplicateGroup: Identifiable, Sendable {
    enum Reason: Sendable {
        case sameContent
        case sameAppVersion

        var title: String {
            switch self {
            case .sameContent: return "Same file content"
            case .sameAppVersion: return "Same bundle ID and version"
            }
        }

        var detail: String {
            switch self {
            case .sameContent:
                return "These files are exact copies of each other."
            case .sameAppVersion:
                return "These files have the same bundle ID and version, but different file content."
            }
        }
    }

    let id: String
    let reason: Reason
    let copies: [DuplicateCopy]

    var keepCopy: DuplicateCopy? { copies.first(where: { $0.keep }) }
    var deleteCopies: [DuplicateCopy] { copies.filter { !$0.keep } }
    var keepName: String { keepCopy?.name ?? "the kept copy" }
}

/// The full result of a duplicate scan.
struct DuplicatePlan: Sendable {
    let groups: [DuplicateGroup]

    var deleteCopies: [DuplicateCopy] { groups.flatMap { $0.deleteCopies } }
    var deleteCount: Int { deleteCopies.count }
    var freedBytes: Int64 { deleteCopies.reduce(0) { $0 + $1.size } }
    var freedText: String { DuplicateFinder.formatBytes(freedBytes) }

    static let empty = DuplicatePlan(groups: [])
}

enum DuplicateFinder {
    /// Groups duplicates. The first file in each group is kept.
    ///
    /// Two files count as duplicates when they have the same file content (SHA-256 hash),
    /// or the same bundle ID and version. Files that match each other through a chain of
    /// such matches are placed in one group, so no file is shown in two groups.
    static func plan(from files: [DuplicateFileInfo]) -> DuplicatePlan {
        let count = files.count
        guard count > 1 else { return .empty }

        // Union-find over file indexes.
        var parent = Array(0..<count)
        func find(_ start: Int) -> Int {
            var x = start
            while parent[x] != x {
                parent[x] = parent[parent[x]]
                x = parent[x]
            }
            return x
        }
        func union(_ a: Int, _ b: Int) {
            let rootA = find(a)
            let rootB = find(b)
            if rootA != rootB { parent[rootB] = rootA }
        }

        // 1. Same file content (SHA-256 hash).
        var firstByHash: [String: Int] = [:]
        for (index, file) in files.enumerated() {
            guard let hash = file.hash, !hash.isEmpty else { continue }
            if let first = firstByHash[hash] {
                union(index, first)
            } else {
                firstByHash[hash] = index
            }
        }

        // 2. Same bundle ID and version.
        var firstByVersion: [String: Int] = [:]
        for (index, file) in files.enumerated() {
            guard let bundleID = file.bundleID?.trimmedNonEmpty,
                  let version = file.version?.trimmedNonEmpty else { continue }
            let key = "\(bundleID.lowercased())|\(version)"
            if let first = firstByVersion[key] {
                union(index, first)
            } else {
                firstByVersion[key] = index
            }
        }

        // Collect the groups, in the order of their first file.
        var membersByRoot: [Int: [Int]] = [:]
        var rootOrder: [Int] = []
        for index in 0..<count {
            let root = find(index)
            if membersByRoot[root] == nil { rootOrder.append(root) }
            membersByRoot[root, default: []].append(index)
        }

        var groups: [DuplicateGroup] = []
        for root in rootOrder {
            guard let indices = membersByRoot[root], indices.count > 1 else { continue }
            let infos = indices.map { files[$0] }
            let hashes = Set(infos.compactMap { file -> String? in
                guard let hash = file.hash, !hash.isEmpty else { return nil }
                return hash
            })
            let allHashed = infos.allSatisfy { file in
                guard let hash = file.hash, !hash.isEmpty else { return false }
                return true
            }
            let reason: DuplicateGroup.Reason = (allHashed && hashes.count == 1) ? .sameContent : .sameAppVersion
            let copies = infos.enumerated().map { position, file in
                DuplicateCopy(id: file.id, url: file.url, name: file.name, size: file.size, keep: position == 0)
            }
            let groupID: String
            if reason == .sameContent, let hash = hashes.first {
                groupID = "content-\(hash)"
            } else {
                groupID = "version-\(root)"
            }
            groups.append(DuplicateGroup(id: groupID, reason: reason, copies: copies))
        }

        return DuplicatePlan(groups: groups)
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 bytes" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: bytes)
    }
}

/// Reads the hash and size of a file. SHA-256 is computed in 1 MB chunks so large IPAs do not use much memory.
enum DuplicateScanner {
    struct Inspection: Sendable {
        let size: Int64
        let hash: String?
    }

    static func inspect(url: URL) -> Inspection {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        return Inspection(size: size, hash: hashFile(at: url))
    }

    static func hashFile(at url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        let chunkSize = 1024 * 1024
        while true {
            guard let data = try? handle.read(upToCount: chunkSize), !data.isEmpty else { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
