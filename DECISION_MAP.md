# Local Voice Companion — Decision Map

Goal: build a zero-cost, local macOS companion that offers Wispr-Flow-like system-wide dictation and, if desired, text read-aloud and speaking-practice feedback.

## #1: Product boundary

Type: Grilling

### Question

Is the first release primarily **dictation** (the Wispr-Flow-like interaction), **read aloud**, or both? Does speaking-practice feedback belong in the first release?

### Answer

Resolved: version one prioritizes local system-wide dictation. Version two adds read aloud/text-to-speech. Speaking-practice feedback is deferred until the core dictation workflow is reliable.

## #2: Trigger behavior

Blocked by: #1
Type: Grilling

### Question

Should the trigger be press-and-hold Space alone, a safer chord such as Fn/Option + Space, or a configurable alternative? What behavior should a tap versus a hold have?

### Answer

Resolved: use **Option + Space** as the default toggle trigger, leaving macOS Spotlight's Command + Space shortcut unchanged. The first press starts recording; releasing both keys leaves the session recording; the next press ends recording, transcribes, and inserts text. The shortcut remains configurable in a future settings screen.

## #3: Language and accuracy target

Blocked by: #1
Type: Grilling

### Question

Which spoken languages, accents, and specialist vocabulary must work in the first release, and is low latency or maximum accuracy more important?

### Answer

Resolved: English only in version one, optimized for the user's natural Indian English accent. Target a final transcript in one second or less after stopping. Model selection must be benchmarked on representative recordings before it is finalised.

## #4: Local model and native integration

Blocked by: #1, #3
Type: Research

### Question

Which offline ASR engine and model size deliver suitable quality and latency on this Mac, and how should it integrate with the native app?

### Answer

Resolved: use a native Swift/SwiftUI menu-bar app with AVAudioEngine, a thin bridge to `whisper.cpp`, and macOS Accessibility/Input Monitoring only for the global trigger and delivery. Start with the local English-only `base.en` model, Metal acceleration, a warm model instance, rolling transcription, and VAD; benchmark `small.en` only if real Indian-English recordings show a material accuracy problem. The under-one-second target is best-effort and must be measured for 5-, 15-, 30-, and 60-second recordings.

## #5: Privacy, storage, and safe boundaries

Type: Grilling

### Question

Should recordings and transcripts be kept for study review, and for how long? How should sensitive fields be handled?

### Answer

Resolved: runtime processing is local-only and must not depend on a paid API. Sensitive fields are excluded by design. Completed transcripts are saved locally by default; source-audio retention is opt-in and off by default. A single local “Delete all history” control removes both transcript and retained-audio data.

## #6: First-release experience

Blocked by: #1, #2, #4, #5
Type: Prototype

### Question

What should the menu-bar UI, recording indicator, error path, transcript review, and optional read-aloud controls look like?

### Answer

Resolved: no transcript approval step in version one. On stop, the app finalizes and immediately pastes the original transcript into the previously focused non-sensitive field, then shows an Undo affordance and a short delivery confirmation. Text remains faithful to the spoken words, with capitalization and punctuation only. The visual state is: unobtrusive when idle; a small red floating indicator while recording; a spinner while finalizing; then a short green confirmation after paste. A later optional “clean up my speech” feature may create a separate grammar/rephrased polished draft but must never overwrite the original transcript.

## #7: Reliability and acceptance tests

Blocked by: #2, #3, #4, #5, #6
Type: Prototype

### Question

What measurable success criteria prove it works across the apps and sites used daily without losing text or leaking sensitive input?

### Answer

Resolved baseline acceptance gate:

- Toggle reliability: Option + Space starts and stops a session without inserting an unwanted space or opening Spotlight.
- Latency: measure the time from the stop trigger to final text ready. Target a median of one second or less for 5- and 15-second clips; record rather than assume results for 30- and 60-second clips.
- Accuracy: compare at least 30 manually checked, natural Indian-English recordings against their transcripts. Choose `base.en` or `small.en` based on correction burden as well as word-error rate.
- Delivery: automatically paste correctly in a native text app, Safari, Chrome, and one Electron app; if delivery cannot be confirmed, copy the final transcript to the clipboard and show a manual-paste notice rather than lose text.
- Privacy: no audio is retained unless audio retention is enabled; no network request is made during dictation; “Delete all history” permanently removes local transcript and retained-audio data.
- Safety: reject sensitive/secure fields, preserve the pre-existing clipboard, and never leave the microphone open after a session ends.
