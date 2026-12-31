import Foundation
import Compression

enum IPAReadError: LocalizedError {
    case notAZip
    case missingInfoPlist
    case unsupportedCompression(UInt16)
    case corrupt(String)
    case badInfoPlist(String)

    var errorDescription: String? {
        switch self {
        case .notAZip:
            return "Not a valid IPA/ZIP file"
        case .missingInfoPlist:
            return "Info.plist not found in Payload/<App>.app"
        case .unsupportedCompression(let method):
            return "Unsupported zip compression method (\(method))"
        case .corrupt(let why):
            return "Damaged or unreadable zip: \(why)"
        case .badInfoPlist(let why):
            return "Could not read Info.plist: \(why)"
        }
    }
}

/// Reads values from an IPA without unpacking the whole file to disk.
///
/// The IPA is a ZIP file. This reader parses the ZIP central directory, finds
/// "Payload/<Something>.app/Info.plist", reads only that entry, inflates it in
/// memory, and parses the property list.
enum IPAReader {
    static func readMetadata(from url: URL) throws -> IPAMetadata {
        let zip: ZipFile
        do {
            zip = try ZipFile(url: url)
        } catch let error as IPAReadError {
            throw error
        } catch {
            throw IPAReadError.corrupt(error.localizedDescription)
        }

        let entries = try zip.centralDirectoryEntries()
        guard let entry = entries.first(where: { isAppInfoPlist($0.name) }) else {
            throw IPAReadError.missingInfoPlist
        }

        let data = try zip.extract(entry)
        let plist: Any
        do {
            plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            throw IPAReadError.badInfoPlist("not a valid property list")
        }
        guard let dict = plist as? [String: Any] else {
            throw IPAReadError.badInfoPlist("root object is not a dictionary")
        }

        func stringValue(_ key: String) -> String? {
            if let text = dict[key] as? String {
                return text.trimmedNonEmpty
            }
            if let number = dict[key] as? NSNumber {
                return number.stringValue.trimmedNonEmpty
            }
            return nil
        }

        return IPAMetadata(
            displayName: stringValue("CFBundleDisplayName"),
            bundleName: stringValue("CFBundleName"),
            version: stringValue("CFBundleShortVersionString"),
            build: stringValue("CFBundleVersion"),
            bundleID: stringValue("CFBundleIdentifier"),
            appFolderName: appFolderName(from: entry.name)
        )
    }

    /// True for paths like "Payload/Some App.app/Info.plist".
    static func isAppInfoPlist(_ path: String) -> Bool {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 3 else { return false }
        guard parts[0].lowercased() == "payload" else { return false }
        guard parts[1].lowercased().hasSuffix(".app") else { return false }
        return parts[2] == "Info.plist"
    }

    /// "Payload/Some App.app/Info.plist" -> "Some App"
    static func appFolderName(from path: String) -> String? {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 3 else { return nil }
        let folder = parts[1]
        guard folder.lowercased().hasSuffix(".app") else { return nil }
        let name = String(folder.dropLast(4))
        return name.trimmedNonEmpty
    }
}

struct ZipEntry: Sendable {
    let name: String
    let method: UInt16
    let compressedSize: UInt64
    let uncompressedSize: UInt64
    let localHeaderOffset: UInt64
}

/// Minimal read-only ZIP reader that uses random access on the file.
final class ZipFile {
    private let handle: FileHandle
    private let fileSize: UInt64
    private static let maxEntrySize = 32 * 1024 * 1024

    init(url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        fileSize = try handle.seekToEnd()
    }

    deinit {
        try? handle.close()
    }

    func centralDirectoryEntries() throws -> [ZipEntry] {
        guard fileSize >= 22 else { throw IPAReadError.notAZip }

        // The end-of-central-directory record sits in the last 22 + 65535 (+20 for ZIP64) bytes.
        let tailLength = Int(min(fileSize, UInt64(22 + 65_535 + 20)))
        let tailStart = fileSize - UInt64(tailLength)
        let tail = try readData(at: tailStart, count: tailLength)

        var eocdIndex = -1
        var i = tail.count - 22
        while i >= 0 {
            if tail.byte(at: i) == 0x50, tail.byte(at: i + 1) == 0x4B,
               tail.byte(at: i + 2) == 0x05, tail.byte(at: i + 3) == 0x06 {
                eocdIndex = i
                break
            }
            i -= 1
        }
        guard eocdIndex >= 0 else { throw IPAReadError.notAZip }

        var totalEntries = UInt64(tail.u16(at: eocdIndex + 10))
        var directorySize = UInt64(tail.u32(at: eocdIndex + 12))
        var directoryOffset = UInt64(tail.u32(at: eocdIndex + 16))

        // ZIP64 end-of-central-directory record.
        if totalEntries == 0xFFFF || directorySize == 0xFFFFFFFF || directoryOffset == 0xFFFFFFFF {
            let locatorIndex = eocdIndex - 20
            if locatorIndex >= 0, tail.u32(at: locatorIndex) == 0x07064B50 {
                let recordOffset = tail.u64(at: locatorIndex + 8)
                if recordOffset <= fileSize, fileSize - recordOffset >= 56 {
                    let record = try readData(at: recordOffset, count: 56)
                    if record.u32(at: 0) == 0x06064B50 {
                        totalEntries = record.u64(at: 32)
                        directorySize = record.u64(at: 40)
                        directoryOffset = record.u64(at: 48)
                    }
                }
            }
        }

        guard directorySize > 0 else { throw IPAReadError.corrupt("empty central directory") }
        guard directorySize <= 128 * 1024 * 1024 else { throw IPAReadError.corrupt("central directory is too large") }
        guard directoryOffset <= fileSize, directorySize <= fileSize - directoryOffset else {
            throw IPAReadError.corrupt("central directory is outside the file")
        }

        let directory = try readData(at: directoryOffset, count: Int(directorySize))
        var entries: [ZipEntry] = []
        entries.reserveCapacity(Int(min(totalEntries, 4096)))

        var position = 0
        while position + 46 <= directory.count {
            guard directory.u32(at: position) == 0x02014B50 else { break }
            let method = directory.u16(at: position + 10)
            var compressedSize = UInt64(directory.u32(at: position + 20))
            var uncompressedSize = UInt64(directory.u32(at: position + 24))
            let nameLength = Int(directory.u16(at: position + 28))
            let extraLength = Int(directory.u16(at: position + 30))
            let commentLength = Int(directory.u16(at: position + 32))
            var localOffset = UInt64(directory.u32(at: position + 42))

            let nameStart = position + 46
            let extraStart = nameStart + nameLength
            let nextPosition = extraStart + extraLength + commentLength
            guard nextPosition <= directory.count else { break }

            // ZIP64 extra field: sizes and offset are 0xFFFFFFFF in the normal header.
            if compressedSize == 0xFFFFFFFF || uncompressedSize == 0xFFFFFFFF || localOffset == 0xFFFFFFFF {
                var cursor = extraStart
                let extraEnd = extraStart + extraLength
                while cursor + 4 <= extraEnd {
                    let headerID = directory.u16(at: cursor)
                    let fieldSize = Int(directory.u16(at: cursor + 2))
                    let fieldEnd = cursor + 4 + fieldSize
                    if headerID == 0x0001 {
                        var p = cursor + 4
                        if uncompressedSize == 0xFFFFFFFF, p + 8 <= fieldEnd {
                            uncompressedSize = directory.u64(at: p)
                            p += 8
                        }
                        if compressedSize == 0xFFFFFFFF, p + 8 <= fieldEnd {
                            compressedSize = directory.u64(at: p)
                            p += 8
                        }
                        if localOffset == 0xFFFFFFFF, p + 8 <= fieldEnd {
                            localOffset = directory.u64(at: p)
                            p += 8
                        }
                        break
                    }
                    cursor = fieldEnd
                }
            }

            let nameData = directory.subdata(in: nameStart..<extraStart)
            let name = String(data: nameData, encoding: .utf8)
                ?? String(data: nameData, encoding: .isoLatin1)
                ?? ""
            entries.append(ZipEntry(
                name: name,
                method: method,
                compressedSize: compressedSize,
                uncompressedSize: uncompressedSize,
                localHeaderOffset: localOffset
            ))
            position = nextPosition
        }

        if entries.isEmpty {
            throw IPAReadError.corrupt("no zip entries found")
        }
        return entries
    }

    func extract(_ entry: ZipEntry) throws -> Data {
        guard entry.compressedSize <= UInt64(ZipFile.maxEntrySize) else {
            throw IPAReadError.corrupt("Info.plist entry is too large")
        }
        guard entry.localHeaderOffset <= fileSize, fileSize - entry.localHeaderOffset >= 30 else {
            throw IPAReadError.corrupt("local header is outside the file")
        }
        let local = try readData(at: entry.localHeaderOffset, count: 30)
        guard local.u32(at: 0) == 0x04034B50 else {
            throw IPAReadError.corrupt("bad local file header")
        }
        let nameLength = UInt64(local.u16(at: 26))
        let extraLength = UInt64(local.u16(at: 28))
        let dataOffset = entry.localHeaderOffset + 30 + nameLength + extraLength
        let compressedSize = Int(entry.compressedSize)
        guard dataOffset <= fileSize, UInt64(compressedSize) <= fileSize - dataOffset else {
            throw IPAReadError.corrupt("entry data is outside the file")
        }

        let compressed = try readData(at: dataOffset, count: compressedSize)
        guard compressed.count == compressedSize else {
            throw IPAReadError.corrupt("entry data is truncated")
        }
        switch entry.method {
        case 0:
            return compressed
        case 8:
            let expected = Int(min(entry.uncompressedSize, UInt64(ZipFile.maxEntrySize)))
            return try inflate(compressed, expectedSize: expected)
        default:
            throw IPAReadError.unsupportedCompression(entry.method)
        }
    }

    /// Inflates raw DEFLATE data (ZIP method 8) in memory.
    private func inflate(_ input: Data, expectedSize: Int) throws -> Data {
        guard !input.isEmpty else { return Data() }
        let limit = ZipFile.maxEntrySize
        var capacity = min(max(expectedSize + 65_536, 65_536), limit)
        while true {
            var output = Data(count: capacity)
            let written: Int = output.withUnsafeMutableBytes { destination in
                guard let destinationPointer = destination.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return input.withUnsafeBytes { source in
                    guard let sourcePointer = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    return compression_decode_buffer(destinationPointer, capacity, sourcePointer, input.count, nil, COMPRESSION_ZLIB)
                }
            }
            if written > 0 {
                return output.prefix(written)
            }
            if capacity >= limit {
                throw IPAReadError.corrupt("could not decompress Info.plist")
            }
            capacity = min(capacity * 2, limit)
        }
    }

    private func readData(at offset: UInt64, count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        guard offset <= fileSize, UInt64(count) <= fileSize - offset else {
            throw IPAReadError.corrupt("read is outside the file")
        }
        try handle.seek(toOffset: offset)
        guard let data = try handle.read(upToCount: count) else {
            throw IPAReadError.corrupt("read failed")
        }
        return data
    }
}

private extension Data {
    func byte(at index: Int) -> UInt8 {
        self[startIndex + index]
    }

    func u16(at index: Int) -> UInt16 {
        UInt16(byte(at: index)) | (UInt16(byte(at: index + 1)) << 8)
    }

    func u32(at index: Int) -> UInt32 {
        UInt32(byte(at: index))
            | (UInt32(byte(at: index + 1)) << 8)
            | (UInt32(byte(at: index + 2)) << 16)
            | (UInt32(byte(at: index + 3)) << 24)
    }

    func u64(at index: Int) -> UInt64 {
        UInt64(u32(at: index)) | (UInt64(u32(at: index + 4)) << 32)
    }
}
