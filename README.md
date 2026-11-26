# Voice Companion for Mac

Voice Companion is a private macOS menu-bar app for local voice dictation and read-aloud. It uses an English Whisper model directly on the Mac—there is no API key, subscription, cloud transcription, analytics, or runtime audio upload.

## What it does

- Press **Option + Space** once to start dictation; release the keys and speak.
- Press **Option + Space** again to stop. The final text is transcribed locally and pasted into the app you were using.
- The app records only for the active voice session. Raw audio stays in memory and is discarded after transcription unless **Save source audio locally** is explicitly enabled in Setup.
- Completed transcripts are kept locally until **Delete All History** is chosen.
- Select text in a normal app and use **Read Selected Text Aloud** from the Voice Companion menu to hear it through a local macOS voice.

## Build and run

This checkout has been prepared for an Apple-silicon Mac with macOS 15 or newer, Swift command-line tools, CMake, FFmpeg, and Git.

```zsh
./tools/build-app.sh
open "./dist/VoiceCompanion.app"
```

The build script downloads the free `base.en` model once if it is absent, compiles `whisper.cpp` with Metal acceleration, bundles the model in the app, and ad-hoc signs the result. After that, normal dictation is offline.

## First launch

1. Open the menu-bar app.
2. In the app menu, choose **Allow Accessibility Access** and enable Voice Companion in **System Settings → Privacy & Security → Accessibility**.
3. When you first dictate, allow microphone access.
4. Focus a normal text field in any app, press Option + Space, speak, and press Option + Space again.

Some password and protected fields cannot safely accept system-wide insertion. Voice Companion refuses delivery there rather than bypassing macOS protections. If an app changes focus or blocks paste, the transcript is copied to the clipboard for manual pasting.

For a concise permission and cross-app verification flow, see
[docs/FIRST_RUN_CHECKLIST.md](docs/FIRST_RUN_CHECKLIST.md).

## Validate the local engine

```zsh
./tools/run-diagnostics.sh
```

It produces a local Mac voice sample, converts it to 16 kHz PCM, and verifies that the bundled engine transcribes it. It never sends the sample off the Mac.

To exercise the local history/audio-retention store independently:

```zsh
./tools/run-storage-smoke.sh
```

To benchmark the installed build's bundled model on local 5-, 15-, 30-, and
60-second synthetic clips:

```zsh
./tools/benchmark-latency.sh
```

It reports both full-clip engine time and the app-shaped, worst-case rolling
stop tail. This is a latency check, not an accuracy benchmark. Use ordinary
recordings of your own Indian English to decide whether the default `base.en`
model needs to be upgraded later.

## Install for personal use

After building, copy the app to a user-owned application directory:

```zsh
./tools/install-local.sh /Users/your-name/Applications
```

Use the actual macOS account path in place of `your-name`.

## Privacy and data locations

- Transcript history: `~/Library/Application Support/VoiceCompanion/history.json`
- Model bundled in the app: `VoiceCompanion.app/Contents/Resources/Models/ggml-base.en.bin`
- Source audio: not written to disk by default. If you enable audio retention, recordings are stored under `~/Library/Application Support/VoiceCompanion/Recordings/` and are removed by **Delete All History**.

Delete history from the menu at any time. Deleting the app does not automatically delete its local transcript history.

## Third-party licensing

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
