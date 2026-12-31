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
    let build: String?
}

/// One copy inside a duplicate group.
struct DuplicateCopy: Identifiable, Sendable {
    let id: UUID
    let url: URL
    let name: String
    let size: Int64
    let version: String?
    let build: String?
    let keep: Bool

    /// Short text for the row, for example "Version 1.0 · Build 12". Nil when both values are missing.
    var versionBuildText: String? {
        var parts: [String] = []
        if let version = version { parts.append("Version \(version)") }
        if let build = build { parts.append("Build \(build)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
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
                return "These files are exact copies of each other. By default, the copy with the highest version and build is kept. Tap another copy to keep it instead."
            case .sameAppVersion:
                return "These files have the same bundle ID and version, but different file content. By default, the copy with the highest build is kept. Tap another copy to keep it instead."
            }
        }
    }

    let id: String
    let reason: Reason
    let copies: [DuplicateCopy]

    var keepCopy: DuplicateCopy? { copies.first(where: { $0.keep }) }
    var deleteCopies: [DuplicateCopy] { copies.filter { !$0.keep } }
    var keepName: String { keepCopy?.name ?? "the kept copy" }

    /// Returns the group with `copyID` marked KEEP and every other copy marked for removal.
    /// Returns the same group when `copyID` is not in the group or is already kept.
    func keeping(_ copyID: UUID) -> DuplicateGroup {
        guard keepCopy?.id != copyID, copies.contains(where: { $0.id == copyID }) else { return self }
        let updated = copies.map { copy -> DuplicateCopy in
            DuplicateCopy(
                id: copy.id,
                url: copy.url,
                name: copy.name,
                size: copy.size,
                version: copy.version,
                build: copy.build,
                keep: copy.id == copyID
            )
        }
        return DuplicateGroup(id: id, reason: reason, copies: updated)
    }
}

/// The full result of a duplicate scan.
struct DuplicatePlan: Sendable {
    let groups: [DuplicateGroup]

    var deleteCopies: [DuplicateCopy] { groups.flatMap { $0.deleteCopies } }
    var deleteCount: Int { deleteCopies.count }
    var freedBytes: Int64 { deleteCopies.reduce(0) { $0 + $1.size } }
    var freedText: String { DuplicateFinder.formatBytes(freedBytes) }

    static let empty = DuplicatePlan(groups: [])

    /// Returns the plan with `copyID` kept in the group `groupID`.
    /// All other copies in that group become copies to remove.
    func selectingKeep(copyID: UUID, inGroup groupID: String) -> DuplicatePlan {
        DuplicatePlan(groups: groups.map { group in
            group.id == groupID ? group.keeping(copyID) : group
        })
    }
}

enum DuplicateFinder {
    /// Groups duplicates. In each group the copy with the highest version and build is kept first;
    /// on a tie the first file is kept. `DuplicatePlan.selectingKeep(copyID:inGroup:)` changes the kept copy.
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

            // Keep the newest copy: highest version first, then highest build.
            // On a tie (same version and build) the first file stays kept.
            var keeperPosition = 0
            for position in 1..<infos.count {
                let current = infos[keeperPosition]
                let candidate = infos[position]
                if isNewer(
                    version: candidate.version,
                    build: candidate.build,
                    thanVersion: current.version,
                    build: current.build
                ) {
                    keeperPosition = position
                }
            }
            var ordered = [infos[keeperPosition]]
            for (position, file) in infos.enumerated() where position != keeperPosition {
                ordered.append(file)
            }

            let copies = ordered.enumerated().map { position, file in
                DuplicateCopy(
                    id: file.id,
                    url: file.url,
                    name: file.name,
                    size: file.size,
                    version: file.version?.trimmedNonEmpty,
                    build: file.build?.trimmedNonEmpty,
                    keep: position == 0
                )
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

    /// True when the first version + build is newer than the second.
    /// Version is compared first; build breaks a tie.
    static func isNewer(
        version: String?,
        build: String?,
        thanVersion otherVersion: String?,
        build otherBuild: String?
    ) -> Bool {
        let versionOrder = compare(version, otherVersion)
        if versionOrder != .orderedSame { return versionOrder == .orderedDescending }
        return compare(build, otherBuild) == .orderedDescending
    }

    /// Compares version or build strings. Separators such as "." split the value into components.
    /// Number parts compare as numbers, so "1.10" is newer than "1.9" and "1.2.0" equals "1.2".
    /// A missing or empty value is older than any value given.
    static func compare(_ lhs: String?, _ rhs: String?) -> ComparisonResult {
        let left = lhs?.trimmedNonEmpty
        let right = rhs?.trimmedNonEmpty
        switch (left, right) {
        case (nil, nil):
            return .orderedSame
        case (nil, _):
            return .orderedAscending
        case (_, nil):
            return .orderedDescending
        case let (left?, right?):
            let leftParts = components(of: left)
            let rightParts = components(of: right)
            let count = max(leftParts.count, rightParts.count)
            guard count > 0 else { return .orderedSame }
            for index in 0..<count {
                let a = index < leftParts.count ? leftParts[index] : [.number("0")]
                let b = index < rightParts.count ? rightParts[index] : [.number("0")]
                let order = compareTokens(a, b)
                if order != .orderedSame { return order }
            }
            return .orderedSame
        }
    }

    private enum VersionPart {
        case number(String)
        case text(String)
    }

    /// Splits a value into components at characters that are not letters or numbers,
    /// then splits each component into number and text runs. For example "1.0b10" gives
    /// [[number("1")], [number("0"), text("b"), number("10")]].
    private static func components(of value: String) -> [[VersionPart]] {
        var result: [[VersionPart]] = []
        var current: [VersionPart] = []
        var text = ""
        var textIsNumber: Bool?

        func flushComponent() {
            if let isNumber = textIsNumber, !text.isEmpty {
                current.append(isNumber ? .number(text) : .text(text))
            }
            text = ""
            textIsNumber = nil
            if !current.isEmpty {
                result.append(current)
                current = []
            }
        }

        for character in value {
            if character.isLetter || character.isNumber {
                let isNumber = character.isNumber
                if let expected = textIsNumber, expected != isNumber {
                    current.append(expected ? .number(text) : .text(text))
                    text = ""
                }
                text.append(character)
                textIsNumber = isNumber
            } else {
                flushComponent()
            }
        }
        flushComponent()
        return result
    }

    private static func compareTokens(_ lhs: [VersionPart], _ rhs: [VersionPart]) -> ComparisonResult {
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let a = index < lhs.count ? lhs[index] : .number("0")
            let b = index < rhs.count ? rhs[index] : .number("0")
            let order = comparePart(a, b)
            if order != .orderedSame { return order }
        }
        return .orderedSame
    }

    private static func comparePart(_ a: VersionPart, _ b: VersionPart) -> ComparisonResult {
        switch (a, b) {
        case let (.number(left), .number(right)):
            // Compare numbers without leading zeros: longer means bigger, then digit by digit.
            let l = left.drop(while: { $0 == "0" })
            let r = right.drop(while: { $0 == "0" })
            if l.count != r.count { return l.count < r.count ? .orderedAscending : .orderedDescending }
            if l == r { return .orderedSame }
            return l < r ? .orderedAscending : .orderedDescending
        default:
            let l = partText(a).lowercased()
            let r = partText(b).lowercased()
            if l == r { return .orderedSame }
            return l < r ? .orderedAscending : .orderedDescending
        }
    }

    private static func partText(_ part: VersionPart) -> String {
        switch part {
        case .number(let value), .text(let value): return value
        }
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
