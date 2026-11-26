import Foundation

struct TranscriptRecord: Codable, Equatable, Identifiable {
    let id: UUID
    let createdAt: Date
    let text: String
    let audioFileName: String?

    init(id: UUID = UUID(), createdAt: Date = .now, text: String, audioFileName: String? = nil) {
        self.id = id
        self.createdAt = createdAt
        self.text = text
        self.audioFileName = audioFileName
    }
}

/// Keeps raw recordings off by default. When enabled, every stored WAV remains entirely local.
final class AudioRetentionStore {
    private static let enabledKey = "VoiceCompanion.audioRetentionEnabled"
    private let fileManager: FileManager
    private let defaults: UserDefaults
    private let recordingsDirectoryURL: URL

    init(
        fileManager: FileManager = .default,
        defaults: UserDefaults = .standard,
        recordingsDirectory: URL? = nil
    ) {
        self.fileManager = fileManager
        self.defaults = defaults
        recordingsDirectoryURL = recordingsDirectory ?? HistoryStore.defaultFileURL(fileManager: fileManager)
            .deletingLastPathComponent()
            .appending(path: "Recordings", directoryHint: .isDirectory)
    }

    var isEnabled: Bool {
        get { defaults.bool(forKey: Self.enabledKey) }
        set { defaults.set(newValue, forKey: Self.enabledKey) }
    }

    func save(samples: [Float], id: UUID) throws -> String {
        try fileManager.createDirectory(at: recordingsDirectory, withIntermediateDirectories: true)
        let fileName = "recording-\(id.uuidString).wav"
        let fileURL = recordingsDirectory.appending(path: fileName, directoryHint: .notDirectory)
        try WAVWriter.write(samples: samples, to: fileURL)
        return fileName
    }

    func deleteAll() throws {
        guard fileManager.fileExists(atPath: recordingsDirectory.path) else {
            return
        }
        try fileManager.removeItem(at: recordingsDirectory)
    }

    var recordingsDirectory: URL {
        recordingsDirectoryURL
    }
}

private enum WAVWriter {
    private static let sampleRate: UInt32 = 16_000
    private static let channelCount: UInt16 = 1
    private static let bitsPerSample: UInt16 = 32
    private static let audioFormat: UInt16 = 3 // IEEE Float

    static func write(samples: [Float], to fileURL: URL) throws {
        let dataSize = UInt32(samples.count * MemoryLayout<Float>.size)
        let byteRate = sampleRate * UInt32(channelCount) * UInt32(bitsPerSample / 8)
        let blockAlign = channelCount * (bitsPerSample / 8)

        var data = Data()
        data.append("RIFF".data(using: .ascii)!)
        data.appendLittleEndian(UInt32(36) + dataSize)
        data.append("WAVEfmt ".data(using: .ascii)!)
        data.appendLittleEndian(UInt32(16))
        data.appendLittleEndian(audioFormat)
        data.appendLittleEndian(channelCount)
        data.appendLittleEndian(sampleRate)
        data.appendLittleEndian(byteRate)
        data.appendLittleEndian(blockAlign)
        data.appendLittleEndian(bitsPerSample)
        data.append("data".data(using: .ascii)!)
        data.appendLittleEndian(dataSize)
        samples.withUnsafeBytes { bytes in
            data.append(contentsOf: bytes)
        }
        try data.write(to: fileURL, options: .atomic)
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { bytes in
            append(contentsOf: bytes)
        }
    }
}

final class HistoryStore {
    private let fileURL: URL
    private let fileManager: FileManager

    init(fileURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.fileURL = fileURL ?? Self.defaultFileURL(fileManager: fileManager)
    }

    func load() -> [TranscriptRecord] {
        guard let data = try? Data(contentsOf: fileURL),
              let records = try? JSONDecoder().decode([TranscriptRecord].self, from: data)
        else {
            return []
        }
        return records.sorted { $0.createdAt > $1.createdAt }
    }

    func save(_ records: [TranscriptRecord]) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(records)
        try data.write(to: fileURL, options: .atomic)
    }

    func deleteAll() throws {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return
        }
        try fileManager.removeItem(at: fileURL)
    }

    static func defaultFileURL(fileManager: FileManager = .default) -> URL {
        let applicationSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fileManager.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support", directoryHint: .isDirectory)
        return applicationSupport
            .appending(path: "VoiceCompanion", directoryHint: .isDirectory)
            .appending(path: "history.json", directoryHint: .notDirectory)
    }
}
