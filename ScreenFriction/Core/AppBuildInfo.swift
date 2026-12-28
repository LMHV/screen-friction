import Foundation

public struct AppBuildInfo: Equatable, Sendable {
    public let version: String
    public let build: String
    public let commitSHA: String?

    public init(version: String, build: String, commitSHA: String? = nil) {
        let trimmedVersion = version.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBuild = build.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSHA = commitSHA?.trimmingCharacters(in: .whitespacesAndNewlines)

        self.version = trimmedVersion.isEmpty ? "0.0.0" : trimmedVersion
        self.build = trimmedBuild.isEmpty ? "0" : trimmedBuild
        self.commitSHA = (trimmedSHA?.isEmpty == false) ? trimmedSHA : nil
    }

    public static func current(bundle: Bundle = .main) -> AppBuildInfo {
        let info = bundle.infoDictionary ?? [:]
        return AppBuildInfo(
            version: (info["CFBundleShortVersionString"] as? String) ?? "",
            build: (info["CFBundleVersion"] as? String) ?? "",
            commitSHA: info["ScreenFrictionGitSHA"] as? String
        )
    }

    public var displayLabel: String {
        if let commitSHA {
            return "ScreenFriction · v\(version) (\(build) · \(commitSHA))"
        }
        return "ScreenFriction · v\(version) (\(build))"
    }
}
