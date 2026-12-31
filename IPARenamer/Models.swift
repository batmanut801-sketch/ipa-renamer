import Foundation

/// Values read from Payload/<Something>.app/Info.plist inside an IPA.
struct IPAMetadata: Sendable {
    var displayName: String?
    var bundleName: String?
    var version: String?
    var build: String?
    var bundleID: String?
    var appFolderName: String?

    /// Best real app name: display name, then bundle name, then the .app folder name.
    var appName: String {
        if let value = displayName?.trimmedNonEmpty { return value }
        if let value = bundleName?.trimmedNonEmpty { return value }
        if let value = appFolderName?.trimmedNonEmpty { return value }
        return "Unknown"
    }

    static let sample = IPAMetadata(
        displayName: "Example App",
        bundleName: "ExampleApp",
        version: "1.2.3",
        build: "45",
        bundleID: "com.example.app",
        appFolderName: "ExampleApp"
    )
}

extension String {
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// One piece of information that a naming preset can use.
enum PresetField: String, Codable, CaseIterable, Identifiable {
    case name
    case bundleName
    case version
    case build
    case bundleID

    var id: String { rawValue }

    var label: String {
        switch self {
        case .name: return "Name"
        case .bundleName: return "Bundle Name"
        case .version: return "Version"
        case .build: return "Build"
        case .bundleID: return "Bundle ID"
        }
    }

    var detail: String {
        switch self {
        case .name: return "Display name, then bundle name, then .app folder"
        case .bundleName: return "CFBundleName"
        case .version: return "CFBundleShortVersionString"
        case .build: return "CFBundleVersion"
        case .bundleID: return "CFBundleIdentifier"
        }
    }

    func value(for meta: IPAMetadata) -> String? {
        switch self {
        case .name:
            return meta.appName.trimmedNonEmpty
        case .bundleName:
            return meta.bundleName?.trimmedNonEmpty
                ?? meta.appFolderName?.trimmedNonEmpty
                ?? meta.displayName?.trimmedNonEmpty
        case .version:
            return meta.version?.trimmedNonEmpty
        case .build:
            return meta.build?.trimmedNonEmpty
        case .bundleID:
            return meta.bundleID?.trimmedNonEmpty
        }
    }
}

/// A naming pattern: fields in order, a separator, and an optional prefix and suffix.
struct Preset: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var fields: [PresetField]
    var separator: String
    var prefix: String
    var suffix: String
    var isBuiltIn: Bool

    var summary: String {
        let parts = fields.map { $0.label }
        let gap = separator.isEmpty ? " " : separator
        let joined = parts.joined(separator: gap)
        let base = prefix + joined + suffix
        return base.isEmpty ? "(empty)" : base
    }

    static func builtIn(id: String, name: String, fields: [PresetField], separator: String) -> Preset {
        Preset(
            id: UUID(uuidString: id) ?? UUID(),
            name: name,
            fields: fields,
            separator: separator,
            prefix: "",
            suffix: "",
            isBuiltIn: true
        )
    }

    static let builtIns: [Preset] = [
        builtIn(id: "11111111-1111-1111-1111-111111111111", name: "Name-Version-Build", fields: [.name, .version, .build], separator: "-"),
        builtIn(id: "22222222-2222-2222-2222-222222222222", name: "Name-Version", fields: [.name, .version], separator: "-"),
        builtIn(id: "33333333-3333-3333-3333-333333333333", name: "Name (Bundle Name)", fields: [.bundleName], separator: "-"),
        builtIn(id: "44444444-4444-4444-4444-444444444444", name: "BundleID-Version", fields: [.bundleID, .version], separator: "-"),
        builtIn(id: "55555555-5555-5555-5555-555555555555", name: "Name_Version_Build", fields: [.name, .version, .build], separator: "_"),
        builtIn(id: "66666666-6666-6666-6666-666666666666", name: "Name.Version.Build", fields: [.name, .version, .build], separator: "."),
        builtIn(id: "77777777-7777-7777-7777-777777777777", name: "BundleID-Version-Build", fields: [.bundleID, .version, .build], separator: "-")
    ]
}

/// One IPA file that the user picked from the Files app.
struct SelectedIPA: Identifiable {
    let id: UUID
    var url: URL
    var bookmark: Data?
    var metadata: IPAMetadata?
    var error: String?

    init(id: UUID = UUID(), url: URL, bookmark: Data? = nil) {
        self.id = id
        self.url = url
        self.bookmark = bookmark
    }

    var originalName: String { url.lastPathComponent }
}

/// One line in the in-app log and in Logs.txt.
struct LogEntry: Identifiable, Codable {
    enum Kind: String, Codable {
        case renamed
        case moved
        case deleted
        case failed
        case skipped
        case info
    }

    let id: UUID
    let date: Date
    let kind: Kind
    let message: String
}
