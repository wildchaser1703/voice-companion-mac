# Voice Companion first-run checklist

The installed app is at `/Users/toshalimohapatra/Applications/VoiceCompanion.app`.
It is a menu-bar app, so after opening it, look for its waveform icon in the
menu bar rather than a Dock window.

## One-time setup

1. Open **Voice Companion**.
2. Open its menu-bar icon and choose **Allow Accessibility Access**. In
   **System Settings → Privacy & Security → Accessibility**, enable Voice
   Companion, then return to the app and choose **Refresh Permissions**.
3. Confirm that the menu reports **Global shortcut: Listening**. If it says
   **Unavailable**, quit and reopen the app after checking the Accessibility
   setting.
4. Focus an ordinary editable field, press **Option + Space**, and approve the
   macOS microphone prompt. The app does not open the microphone until that
   explicit action.

## Dictation check

Use a non-sensitive sentence such as:

> This is a local dictation check for my literary practice.

1. Focus an ordinary field in TextEdit.
2. Press **Option + Space**, release the keys, speak the sentence, then press
   **Option + Space** again.
3. Expect a red indicator while recording, an orange spinner while finalizing,
   and a green **Pasted** confirmation. The sentence should appear in the same
   field.
4. Repeat in Safari or Chrome and one Electron app you use regularly.

If focus changes, the target cannot be verified, or the field is protected,
Voice Companion does not inject text. It copies the transcript for an explicit
manual paste instead. Password and protected fields are refused before or at
delivery; do not use dictation for secrets.

## Privacy check

- The transcript list is local to
  `~/Library/Application Support/VoiceCompanion/history.json`.
- Source-audio saving starts disabled. Enable it only in **Open Setup →
  Privacy** if you specifically want recordings saved locally.
- **Delete All Local History** removes both the transcript file and retained
  recordings. Use it when you finish a study session.

## Optional read aloud

Select non-sensitive text in an app, open the Voice Companion menu, then
choose **Read Selected Text Aloud**. It requests the selected text through
Accessibility and speaks it with a local macOS English voice, preferring
Indian English when that voice is installed.
