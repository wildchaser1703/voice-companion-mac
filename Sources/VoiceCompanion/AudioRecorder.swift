import AVFoundation
import Foundation

enum AudioRecorderError: LocalizedError {
    case microphoneDenied
    case unavailableInput
    case notRecording

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            return "Microphone access is required before a dictation can start."
        case .unavailableInput:
            return "No microphone input is currently available."
        case .notRecording:
            return "There is no active recording to stop."
        }
    }
}

/// Captures microphone audio as the 16 kHz mono Float32 PCM expected by Whisper.
final class AudioRecorder {
    private let engine = AVAudioEngine()
    private let samplesLock = NSLock()
    private let converterLock = NSLock()
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 16_000,
        channels: 1,
        interleaved: false
    )!

    private var converter: AVAudioConverter?
    private var samples: [Float] = []
    private var tapInstalled = false

    var isRecording: Bool {
        engine.isRunning
    }

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    continuation.resume(returning: granted)
                }
            }
        default:
            return false
        }
    }

    func start() throws {
        guard !engine.isRunning else {
            return
        }

        let inputNode = engine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw AudioRecorderError.unavailableInput
        }

        converterLock.lock()
        converter = AVAudioConverter(from: inputFormat, to: targetFormat)
        converterLock.unlock()
        samplesLock.lock()
        samples.removeAll(keepingCapacity: true)
        samplesLock.unlock()

        inputNode.installTap(onBus: 0, bufferSize: 2_048, format: inputFormat) { [weak self] buffer, _ in
            self?.append(buffer)
        }
        tapInstalled = true

        engine.prepare()
        do {
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            tapInstalled = false
            converterLock.lock()
            converter = nil
            converterLock.unlock()
            throw error
        }
    }

    func stop() throws -> [Float] {
        guard engine.isRunning || tapInstalled else {
            throw AudioRecorderError.notRecording
        }

        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        engine.stop()
        converterLock.lock()
        converter = nil
        converterLock.unlock()

        samplesLock.lock()
        defer { samplesLock.unlock() }
        return samples
    }

    func snapshot() -> [Float] {
        samplesLock.lock()
        defer { samplesLock.unlock() }
        return samples
    }

    private func append(_ inputBuffer: AVAudioPCMBuffer) {
        converterLock.lock()
        defer { converterLock.unlock() }
        guard let converter else {
            return
        }

        let ratio = targetFormat.sampleRate / inputBuffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(inputBuffer.frameLength) * ratio).rounded(.up)) + 32
        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
            return
        }

        // `convert(to:from:)` cannot perform sample-rate conversion on macOS.
        // Use the input-block API so Core Audio can resample arbitrary microphone
        // formats (for example, 48 kHz) to Whisper's 16 kHz PCM format.
        var suppliedInput = false
        var conversionError: NSError?
        let status = converter.convert(to: outputBuffer, error: &conversionError) { _, inputStatus in
            if suppliedInput {
                inputStatus.pointee = .noDataNow
                return nil
            }

            suppliedInput = true
            inputStatus.pointee = .haveData
            return inputBuffer
        }

        guard conversionError == nil else {
            return
        }

        switch status {
        case .haveData, .inputRanDry, .endOfStream:
            break
        case .error:
            return
        @unknown default:
            return
        }

        guard outputBuffer.frameLength > 0, let channelData = outputBuffer.floatChannelData else {
            return
        }

        let convertedSamples = Array(UnsafeBufferPointer(start: channelData[0], count: Int(outputBuffer.frameLength)))
        samplesLock.lock()
        samples.append(contentsOf: convertedSamples)
        samplesLock.unlock()
    }
}
