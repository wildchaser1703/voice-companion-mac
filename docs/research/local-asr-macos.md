# Local ASR choice for the Mac dictation app

## Decision

Use **`whisper.cpp` with an English-only Whisper model** as the version-one speech engine. Build a native Swift/SwiftUI menu-bar app, capture microphone PCM with `AVAudioEngine`, and call `whisper.cpp` through a thin C/Objective-C bridge. Keep the model warm while the app is running; run it on Metal first, then profile Core ML only if profiling shows it is needed.

This is the clearest fit for the non-negotiables: no paid service, no runtime upload, macOS 15.3.1 support, and predictable ownership of model files. `whisper.cpp` has a C API, supports macOS/Apple Silicon, and explicitly supports Metal, Core ML, and VAD. [whisper.cpp README](https://github.com/ggml-org/whisper.cpp/blob/master/README.md) · [C API](https://raw.githubusercontent.com/ggml-org/whisper.cpp/master/include/whisper.h)

Both `whisper.cpp` and OpenAI's Whisper code/model weights are MIT-licensed, so this personal app can be built at no license cost. Preserve the copyright/license notices if the app is ever shared. [whisper.cpp license](https://raw.githubusercontent.com/ggml-org/whisper.cpp/master/LICENSE) · [Whisper license](https://raw.githubusercontent.com/openai/whisper/main/LICENSE)

## Engine comparison

| Candidate | Decision | Why |
| --- | --- | --- |
| `whisper.cpp` | **Use for v1** | Fully local inference under the app's control; a lightweight C API; Apple-Silicon acceleration; VAD and a real-time example. |
| `SFSpeechRecognizer` | Do not use as primary engine | Apple documents that `requiresOnDeviceRecognition` works only if the selected recognizer reports `supportsOnDeviceRecognition`; otherwise it requires a network. That conditional cannot meet a hard local-only guarantee. [Apple documentation](https://developer.apple.com/documentation/speech/sfspeechrecognizer/supportsondevicerecognition) |
| `SpeechAnalyzer` / `SpeechTranscriber` | Reconsider after a macOS upgrade | Apple's newer API is explicitly on-device and designed for low-latency transcription, but the current Mac is on macOS 15.3.1. It should not be the dependency for v1 without upgrading and verifying runtime availability and English (India) assets. [Apple WWDC25 session](https://developer.apple.com/videos/play/wwdc2025/277/) · [SpeechAnalyzer documentation](https://developer.apple.com/documentation/speech/speechanalyzer) |

## Model plan

Start with **`base.en`**. It is the best initial latency candidate for English-only dictation. Evaluate **`small.en`** immediately afterward only if your own Indian-English recordings show unacceptable errors. Do not assume either model is accurate enough until tested with the speaker, microphone, and vocabulary that matter here.

| Model | `whisper.cpp` disk / memory | Intended role |
| --- | --- | --- |
| `base.en` | 142 MiB / about 388 MiB | Default first benchmark and likely low-latency setting. |
| `small.en` | 466 MiB / about 852 MiB | Accuracy fallback; still comfortable on this 24 GB Mac. |
| `medium.en` | 1.5 GiB / about 2.1 GiB | Only test if `small.en` materially fails; likely harms the one-second target. |
| `large` family | 2.9 GiB / about 3.9 GiB | Out of scope for v1 latency. |

The size figures are from the upstream runtime. OpenAI's model documentation also says English-only variants tend to perform better for English-only use, especially `tiny.en` and `base.en`; performance varies by hardware and speech, so those are not latency or Indian-English accuracy guarantees. [whisper.cpp model sizes](https://github.com/ggml-org/whisper.cpp/blob/master/README.md#memory-usage) · [Whisper model documentation](https://github.com/openai/whisper/blob/main/README.md#available-models-and-languages)

## Meeting the “under one second after stop” goal

Treat it as a **measured best-effort acceptance target**, not a promise for every recording length.

1. Load `base.en` at app startup, after the user has chosen/downloaded it; never load it after the stop hotkey.
2. Capture in memory as 16 kHz mono Float32 PCM. The `whisper.cpp` C interface accepts raw Float32 PCM and defines 16 kHz as its sample rate. [C API](https://raw.githubusercontent.com/ggml-org/whisper.cpp/master/include/whisper.h)
3. Start hidden rolling transcription while the user speaks. Upstream's `whisper-stream` sample transcribes microphone audio continuously every 500 ms, so stopping can finalize only the unprocessed tail rather than starting a full batch job. [stream example](https://github.com/ggml-org/whisper.cpp/tree/master/examples/stream)
4. Use VAD to omit leading/trailing silence; upstream documents a VAD model and tuning controls. [VAD documentation](https://github.com/ggml-org/whisper.cpp/blob/master/README.md#voice-activity-detection-vad)
5. On the second `Option + Space`, stop capture, commit the stable segments, perform the final tail decode, and then paste. Keep the transcript hidden until it is final if that is the desired experience.

Longer recordings, cold starts, noisy audio, or a promotion to `small.en` may miss one second. The acceptance test must therefore record wall-clock time from the stop hotkey to text being ready, separately for 5-, 15-, 30-, and 60-second clips. Measure word error rate against a manually checked transcript from at least 30 real Indian-English clips before choosing the shipped model.

## Native integration and privacy plan

1. Build a non-sandboxed personal Swift/SwiftUI menu-bar app. Embed `whisper.cpp` as a source-built static library/XCFramework; upstream also documents an XCFramework package pattern. [integration example](https://github.com/ggml-org/whisper.cpp/blob/master/README.md#swift-package-manager)
2. Add an `AudioCapture` component (`AVAudioEngine` + format converter), a `TranscriptionEngine` wrapper, and a serial voice-session state machine: `idle → recording → finalizing → delivering → idle`.
3. Use `Option + Space` as the default toggle: first press starts; key release does nothing; second press finalizes. Do not change Spotlight's `Command + Space` binding.
4. Require only the permissions that are needed: microphone permission for capture and Accessibility/Input Monitoring for the system-wide trigger/delivery. macOS requires `NSMicrophoneUsageDescription` for microphone access; Accessibility trust can be checked and requested with `AXIsProcessTrustedWithOptions`, and event taps are the Core Graphics mechanism for global key events. [microphone permission](https://developer.apple.com/documentation/bundleresources/information-property-list/nsmicrophoneusagedescription) · [Accessibility trust](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) · [event tap](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate(tap:place:options:eventsofinterest:callback:userinfo:))
5. Store transcript history locally; keep raw audio in memory and discard it after successful transcription unless the user explicitly enables audio retention. "Delete all history" must erase both stores. Do not add cloud fallback, analytics, or a speech-recognition service in v1.
6. Insert text conservatively: preserve the clipboard, paste into the previously focused non-sensitive control, then restore the clipboard only if it has not changed. Secure/password fields must be rejected rather than bypassed.

## First benchmark gate

Before UI work, create a small local benchmark harness that logs only timing and an opt-in reference transcript:

- 30 clips: quiet room, normal speaking rate, natural Indian English, the user's real study vocabulary.
- Compare `base.en` then `small.en`.
- Report model-load time, streaming partial latency, stop-to-final-text latency, and word error rate.
- Choose `base.en` only if it meets the target accuracy; otherwise choose `small.en` and accept/measure the latency trade-off.

No claim in this note substitutes for that benchmark; upstream model-size and platform documentation does not establish accuracy or sub-second latency for this particular speaker and Mac.
