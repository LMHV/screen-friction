import Foundation

public enum AppNameSanitizer: Sendable {
    public static let defaultAppName = "Binance"
    public static let maxLength = 40

    public static func sanitize(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else {
            return defaultAppName
        }

        var buffer = String()
        buffer.reserveCapacity(min(raw.count, maxLength))
        var previousWasSpace = true

        for scalar in raw.unicodeScalars {
            if scalar.properties.isWhitespace {
                if !previousWasSpace {
                    buffer.append(" ")
                    previousWasSpace = true
                }
                continue
            }

            if isAllowedNonSpaceASCII(scalar) {
                buffer.append(Character(scalar))
                previousWasSpace = false
            }
        }

        let trimmed = buffer
            .trimmingCharacters(in: .whitespaces)
            .prefix(maxLength)
            .trimmingCharacters(in: .whitespaces)

        return trimmed.isEmpty ? defaultAppName : trimmed
    }

    public static func passKey(for appName: String) -> String {
        let sanitized = sanitize(appName)
        let hyphenated = sanitized
            .split(whereSeparator: { $0 == " " })
            .joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            .lowercased()

        return hyphenated.isEmpty ? defaultAppName.lowercased() : hyphenated
    }

    private static func isAllowedNonSpaceASCII(_ scalar: UnicodeScalar) -> Bool {
        let v = scalar.value
        return (v >= 0x30 && v <= 0x39) // 0-9
            || (v >= 0x41 && v <= 0x5A) // A-Z
            || (v >= 0x61 && v <= 0x7A) // a-z
            || v == 0x5F                // _
            || v == 0x2D                // -
    }
}
