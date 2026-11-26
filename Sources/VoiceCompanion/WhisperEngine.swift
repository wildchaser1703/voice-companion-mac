import Foundation
import WhisperBridge

enum WhisperEngineError: LocalizedError {
    case modelNotFound
    case modelLoadFailed(String)
    case transcriptionFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelNotFound:
            return "The local Whisper model was not found. Run the build setup again to install it."
        case let .modelLoadFailed(message), let .transcriptionFailed(message):
            return message
        }
    }
}

actor WhisperEngine {
    private var context: OpaquePointer?
    private(set) var modelURL: URL?

    func load(modelURL: URL) throws {
        if let context {
            vc_whisper_destroy(context)
            self.context = nil
        }

        var errorPointer: UnsafeMutablePointer<CChar>?
        let createdContext = modelURL.path.withCString { path in
            vc_whisper_create(path, &errorPointer)
        }

        guard let createdContext else {
            let message = takeError(&errorPointer) ?? "The selected model could not be loaded."
            throw WhisperEngineError.modelLoadFailed(message)
        }

        self.context = createdContext
        self.modelURL = modelURL
    }

    func transcribe(samples: [Float], language: String = "en") throws -> String {
        guard let context else {
            throw WhisperEngineError.modelNotFound
        }

        var errorPointer: UnsafeMutablePointer<CChar>?
        let threadCount = Int32(max(1, min(8, ProcessInfo.processInfo.activeProcessorCount - 2)))

        let resultPointer = samples.withUnsafeBufferPointer { samplesBuffer in
            language.withCString { languagePointer in
                vc_whisper_transcribe(
                    context,
                    samplesBuffer.baseAddress,
                    Int32(samplesBuffer.count),
                    languagePointer,
                    threadCount,
                    &errorPointer
                )
            }
        }

        guard let resultPointer else {
            let message = takeError(&errorPointer) ?? "Whisper could not create a transcript."
            throw WhisperEngineError.transcriptionFailed(message)
        }

        defer { vc_whisper_free_string(resultPointer) }
        return String(cString: resultPointer)
    }

    private func takeError(_ pointer: inout UnsafeMutablePointer<CChar>?) -> String? {
        guard let errorPointer = pointer else {
            return nil
        }

        let message = String(cString: errorPointer)
        vc_whisper_free_string(errorPointer)
        pointer = nil
        return message
    }
}
