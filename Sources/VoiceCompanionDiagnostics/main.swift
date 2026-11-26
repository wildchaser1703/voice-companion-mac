import Darwin
import Foundation
import WhisperBridge

struct Arguments {
    let modelPath: String
    let pcmPath: String?

    init?(_ arguments: [String]) {
        var modelPath: String?
        var pcmPath: String?
        var index = 0

        while index < arguments.count {
            switch arguments[index] {
            case "--model":
                index += 1
                guard index < arguments.count else { return nil }
                modelPath = arguments[index]
            case "--pcm":
                index += 1
                guard index < arguments.count else { return nil }
                pcmPath = arguments[index]
            default:
                return nil
            }
            index += 1
        }

        guard let modelPath else { return nil }
        self.modelPath = modelPath
        self.pcmPath = pcmPath
    }
}

guard let arguments = Arguments(Array(CommandLine.arguments.dropFirst())) else {
    fputs("Usage: VoiceCompanionDiagnostics --model <ggml-model.bin> [--pcm <16kHz-mono-f32le.raw>]\n", stderr)
    exit(64)
}

func takeError(_ error: inout UnsafeMutablePointer<CChar>?) -> String? {
    guard let pointer = error else { return nil }
    defer {
        vc_whisper_free_string(pointer)
        error = nil
    }
    return String(cString: pointer)
}

func loadSamples(from path: String?) throws -> [Float] {
    guard let path else {
        return [Float](repeating: 0, count: 16_000)
    }

    let data = try Data(contentsOf: URL(filePath: path))
    guard data.count.isMultiple(of: MemoryLayout<Float>.stride) else {
        throw NSError(domain: "VoiceCompanionDiagnostics", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "The PCM file must contain Float32 samples.",
        ])
    }

    return data.withUnsafeBytes { bytes in
        Array(bytes.bindMemory(to: Float.self))
    }
}

var error: UnsafeMutablePointer<CChar>?
let context = arguments.modelPath.withCString { vc_whisper_create($0, &error) }
guard let context else {
    fputs("Model load failed: \(takeError(&error) ?? "unknown error")\n", stderr)
    exit(1)
}
defer { vc_whisper_destroy(context) }

do {
    let samples = try loadSamples(from: arguments.pcmPath)
    let start = ContinuousClock.now
    let transcriptPointer = samples.withUnsafeBufferPointer { buffer in
        "en".withCString {
            vc_whisper_transcribe(context, buffer.baseAddress, Int32(buffer.count), $0, 8, &error)
        }
    }
    let elapsed = start.duration(to: .now)

    guard let transcriptPointer else {
        fputs("Transcription failed: \(takeError(&error) ?? "unknown error")\n", stderr)
        exit(1)
    }
    defer { vc_whisper_free_string(transcriptPointer) }

    let transcript = String(cString: transcriptPointer).trimmingCharacters(in: .whitespacesAndNewlines)
    print("Model loaded and local inference completed in \(elapsed).")
    print("Transcript: \(transcript.isEmpty ? "<silence>" : transcript)")
} catch {
    fputs("Diagnostics failed: \(error.localizedDescription)\n", stderr)
    exit(1)
}
