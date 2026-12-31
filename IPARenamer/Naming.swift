import Foundation

/// Builds the new file name for an IPA from a preset.
enum Naming {
    /// Returns a safe file name that ends in ".ipa".
    static func fileName(for meta: IPAMetadata, preset: Preset) -> String {
        let parts: [String] = preset.fields.compactMap { field in
            guard let value = field.value(for: meta)?.trimmedNonEmpty else { return nil }
            let clean = sanitizePart(value)
            return clean.isEmpty ? nil : clean
        }
        let joined = parts.joined(separator: sanitizeSeparator(preset.separator))
        let base = sanitize(preset.prefix + joined + preset.suffix)
        return (base.isEmpty ? "IPA" : base) + ".ipa"
    }

    /// Replaces characters that are not safe in a file name on iOS.
    static func sanitizePart(_ raw: String) -> String {
        var out = ""
        for scalar in raw.unicodeScalars {
            if scalar == "/" || scalar == ":" || scalar == "\\" {
                out.append("-")
            } else if scalar.value < 0x20 || scalar.value == 0x7F {
                continue
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sanitizeSeparator(_ raw: String) -> String {
        var out = ""
        for scalar in raw.unicodeScalars {
            if scalar == "/" || scalar == ":" || scalar == "\\" || scalar.value < 0x20 || scalar.value == 0x7F {
                continue
            }
            out.unicodeScalars.append(scalar)
        }
        return out
    }

    /// Cleans the full base name: no path characters, no leading dot, not too long.
    static func sanitize(_ raw: String) -> String {
        var out = sanitizePart(raw)
        while out.hasPrefix(".") {
            out.removeFirst()
        }
        out = out.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.count > 180 {
            out = String(out.prefix(180)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return out
    }
}
