import Foundation

/// Keeps final-stop latency low by transcribing completed speech chunks while recording.
/// Whisper contexts are not thread-safe, so this actor serializes every decode through one warm engine.
actor RollingTranscriptCoordinator {
    private let engine: WhisperEngine
    private let sampleRate = 16_000
    private let chunkDurationSeconds = 8
    private let overlapDurationSeconds = 1

    private var committedEnd = 0
    private var rawTranscript = ""
    private var isProcessing = false
    private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    init(engine: WhisperEngine) {
        self.engine = engine
    }

    func begin() {
        committedEnd = 0
        rawTranscript = ""
        isProcessing = false
        resumeIdleWaiters()
    }

    /// Processes at most one full chunk. Calls while a decode is in flight are intentionally ignored.
    func processAvailable(samples: [Float]) async {
        let chunkSize = chunkDurationSeconds * sampleRate
        guard !isProcessing, samples.count >= committedEnd + chunkSize else {
            return
        }

        isProcessing = true
        let end = committedEnd + chunkSize
        let start = max(0, committedEnd - overlapDurationSeconds * sampleRate)
        let chunk = Array(samples[start ..< end])

        defer {
            isProcessing = false
            resumeIdleWaiters()
        }

        do {
            let text = try await transcribe(chunk)
            rawTranscript = TranscriptMerger.merge(existing: rawTranscript, next: text)
            committedEnd = end
        } catch {
            // Keep the chunk uncommitted so the stop path can make one definitive retry.
        }
    }

    /// Waits for any rolling decode, then consumes all remaining audio and returns the joined transcript.
    func finish(samples: [Float]) async throws -> String {
        await waitUntilIdle()
        let chunkSize = chunkDurationSeconds * sampleRate

        while committedEnd < samples.count {
            isProcessing = true
            let end = min(samples.count, committedEnd + chunkSize)
            let start = max(0, committedEnd - overlapDurationSeconds * sampleRate)
            let chunk = Array(samples[start ..< end])

            do {
                let text = try await transcribe(chunk)
                rawTranscript = TranscriptMerger.merge(existing: rawTranscript, next: text)
                committedEnd = end
                isProcessing = false
                resumeIdleWaiters()
            } catch {
                isProcessing = false
                resumeIdleWaiters()
                throw error
            }
        }

        return rawTranscript
    }

    private func transcribe(_ samples: [Float]) async throws -> String {
        let speech = AudioSilenceTrimmer.trim(samples)
        guard !speech.isEmpty else {
            return ""
        }
        return try await engine.transcribe(samples: speech)
    }

    private func waitUntilIdle() async {
        guard isProcessing else {
            return
        }
        await withCheckedContinuation { continuation in
            idleWaiters.append(continuation)
        }
    }

    private func resumeIdleWaiters() {
        let waiters = idleWaiters
        idleWaiters.removeAll()
        waiters.forEach { $0.resume() }
    }
}

enum AudioSilenceTrimmer {
    /// A lightweight local VAD guard that removes only obvious leading/trailing silence.
    static func trim(_ samples: [Float], threshold: Float = 0.008, padding: Int = 3_200) -> [Float] {
        guard !samples.isEmpty else {
            return []
        }

        guard let first = samples.firstIndex(where: { abs($0) >= threshold }),
              let last = samples.lastIndex(where: { abs($0) >= threshold })
        else {
            return []
        }

        let start = max(0, first - padding)
        let end = min(samples.count, last + padding + 1)
        return Array(samples[start ..< end])
    }
}

enum TranscriptMerger {
    /// Removes only an exact normalized overlap introduced by the audio overlap window.
    static func merge(existing: String, next: String) -> String {
        let existingWords = existing.split(whereSeparator: \.isWhitespace)
        let nextWords = next.split(whereSeparator: \.isWhitespace)

        guard !existingWords.isEmpty else {
            return next.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !nextWords.isEmpty else {
            return existing.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let maximumOverlap = min(16, existingWords.count, nextWords.count)
        var overlap = 0
        for count in stride(from: maximumOverlap, through: 1, by: -1) {
            let suffix = existingWords.suffix(count).map(normalize)
            let prefix = nextWords.prefix(count).map(normalize)
            if suffix == prefix {
                overlap = count
                break
            }
        }

        let prefix = existing.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = nextWords.dropFirst(overlap).joined(separator: " ")
        guard !suffix.isEmpty else {
            return prefix
        }
        return prefix + " " + suffix
    }

    private static func normalize(_ word: Substring) -> String {
        word.lowercased().trimmingCharacters(in: .punctuationCharacters)
    }
}
