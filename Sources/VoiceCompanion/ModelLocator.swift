import Foundation

enum ModelLocator {
    private static let fileName = "ggml-base.en.bin"

    static func locate() -> URL? {
        if let override = ProcessInfo.processInfo.environment["VOICE_COMPANION_MODEL_PATH"] {
            let url = URL(filePath: override)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }

        let bundleCandidates = [
            Bundle.main.url(forResource: "ggml-base.en", withExtension: "bin", subdirectory: "Models"),
            Bundle.main.resourceURL?.appending(path: "Models").appending(path: fileName),
        ].compactMap { $0 }

        let workingDirectoryCandidate = URL(filePath: FileManager.default.currentDirectoryPath)
            .appending(path: "Models")
            .appending(path: fileName)
        let applicationSupportCandidate = HistoryStore.defaultFileURL()
            .deletingLastPathComponent()
            .appending(path: "Models")
            .appending(path: fileName)

        return (bundleCandidates + [workingDirectoryCandidate, applicationSupportCandidate])
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
