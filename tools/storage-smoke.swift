import Foundation

@main
struct StorageSmoke {
    static func main() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appending(path: "voice-companion-storage-smoke-\(UUID().uuidString)", directoryHint: .isDirectory)
        let historyURL = root.appending(path: "history.json", directoryHint: .notDirectory)
        let defaultsSuite = "voice-companion-storage-smoke-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsSuite)!

        defer {
            try? fileManager.removeItem(at: root)
            defaults.removePersistentDomain(forName: defaultsSuite)
        }

        let historyStore = HistoryStore(fileURL: historyURL, fileManager: fileManager)
        let audioStore = AudioRetentionStore(
            fileManager: fileManager,
            defaults: defaults,
            recordingsDirectory: root.appending(path: "Recordings", directoryHint: .isDirectory)
        )

        precondition(!audioStore.isEnabled)
        audioStore.isEnabled = true
        precondition(audioStore.isEnabled)

        let id = UUID()
        let audioFileName = try audioStore.save(samples: [0, 0.1, -0.1, 0], id: id)
        let audioURL = audioStore.recordingsDirectory.appending(path: audioFileName, directoryHint: .notDirectory)
        let audioData = try Data(contentsOf: audioURL)
        precondition(String(data: audioData.prefix(4), encoding: .ascii) == "RIFF")
        precondition(String(data: audioData.dropFirst(8).prefix(4), encoding: .ascii) == "WAVE")

        let record = TranscriptRecord(id: id, text: "A local test.", audioFileName: audioFileName)
        try historyStore.save([record])
        precondition(historyStore.load() == [record])

        try historyStore.deleteAll()
        try audioStore.deleteAll()
        precondition(historyStore.load().isEmpty)
        precondition(!fileManager.fileExists(atPath: audioStore.recordingsDirectory.path))

        print("Storage smoke test passed.")
    }
}
