# Local Voice Companion — Ubiquitous Language

- **Dictation**: speech converted into text and delivered to the user's current text field.
- **Read aloud**: selected or supplied text converted into audible speech; this is distinct from dictation.
- **Trigger**: an intentional global input that starts or stops a voice session.
- **Toggle trigger**: a trigger where the first activation starts capture, releasing the keys does not end it, and the next activation ends capture.
- **Voice session**: one bounded capture from trigger start until stop, followed by transcription and optional delivery.
- **System-wide delivery**: inserting a completed transcript into the currently focused, non-sensitive application field.
- **Local-only**: audio, transcript, and inference remain on the Mac; a one-time download of development tools or model files is allowed, but no runtime speech request leaves the device.
- **Sensitive field**: a password, payment, or other protected input where the app must not record, read, or inject text.
- **Transcript history**: locally stored text from completed voice sessions, retained by default until the user clears it.
- **Audio retention**: optional local storage of source audio; it is disabled by default.
- **Delete all history**: a single local action that permanently removes stored transcripts and any retained audio.
- **Original transcript**: the faithful recognized wording, modified only for capitalization and punctuation in version one.
- **Polished draft**: a future, separately generated grammar/rephrase version that never overwrites the original transcript.
- **Delivery confirmation**: the short visible feedback shown after text is delivered to the focused app.
