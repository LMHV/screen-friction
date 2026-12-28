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

            if isAllowedNonSpaceScalar(scalar) {
                buffer.append(Character(scalar))
                previousWasSpace = false
            }
        }

        let trimmed = buffer
            .trimmingCharacters(in: .whitespaces)
            .prefix(maxLength)
            .trimmingCharacters(in: .whitespaces)

        let hasAlphanumeric = trimmed.unicodeScalars.contains {
            CharacterSet.alphanumerics.contains($0)
        }
        return hasAlphanumeric ? trimmed : defaultAppName
    }

    public static func passKey(for appName: String) -> String {
        let sanitized = sanitize(appName)
        let folded = sanitized.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        let hyphenated = folded
            .split(whereSeparator: { $0 == " " })
            .joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
            .lowercased()

        return hyphenated.isEmpty ? defaultAppName.lowercased() : hyphenated
    }

    private static func isAllowedNonSpaceScalar(_ scalar: UnicodeScalar) -> Bool {
        if CharacterSet.alphanumerics.contains(scalar) {
            return true
        }
        return scalar.value == 0x5F || scalar.value == 0x2D // _ or -
    }
}
