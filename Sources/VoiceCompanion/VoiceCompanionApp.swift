import AppKit
import SwiftUI

@main
struct VoiceCompanionApp: App {
    @StateObject private var state = VoiceAppState()

    var body: some Scene {
        MenuBarExtra {
            VoiceMenu(state: state)
        } label: {
            Label("Voice Companion", systemImage: state.phase.menuIcon)
        }

        Settings {
            SetupView(state: state)
        }
    }
}

private struct VoiceMenu: View {
    @ObservedObject var state: VoiceAppState

    var body: some View {
        Text(state.phase.statusText)
            .font(.headline)

        Button(state.isRecording ? "Stop Recording" : "Start Recording") {
            state.toggleRecording()
        }
        .disabled(state.isStartingRecording || state.isFinalizing || state.phase == .loadingModel)
        .keyboardShortcut(" ", modifiers: [.option])

        if !state.mostRecentTranscript.isEmpty {
            Button("Copy Most Recent Transcript") {
                state.copy(state.mostRecentTranscript)
            }
            Button("Undo Last Paste") {
                state.undoLastPaste()
            }
        }

        Divider()

        Button(state.isReadingAloud ? "Stop Reading Aloud" : "Read Selected Text Aloud") {
            if state.isReadingAloud {
                state.stopReadingAloud()
            } else {
                state.readSelectedTextAloud()
            }
        }

        Divider()

        if !state.isAccessibilityTrusted {
            Button("Allow Accessibility Access") {
                state.requestAccessibility()
            }
            Button("Open Accessibility Settings") {
                state.openAccessibilitySettings()
            }
        }

        Button("Refresh Permissions") {
            state.refreshPermissions()
        }

        Button("Open Setup Window") {
            state.openSetupWindow()
        }

        if !state.history.isEmpty {
            Divider()
            Menu("Recent transcripts") {
                ForEach(state.history.prefix(5)) { record in
                    Button(record.text.prefix(76) + (record.text.count > 76 ? "…" : "")) {
                        state.copy(record.text)
                    }
                }
                Divider()
                Button("Delete All History", role: .destructive) {
                    state.deleteAllHistory()
                }
            }
        }

        Divider()

        Button("Quit Voice Companion") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

struct SetupView: View {
    @ObservedObject var state: VoiceAppState
    @State private var sampleText = ""

    var body: some View {
        Form {
            Section("Voice Companion") {
                LabeledContent("Status", value: state.phase.statusText)
                LabeledContent("Shortcut", value: "Option + Space (toggle)")
                LabeledContent("Processing", value: "Local only")
                Text("After setup, you can close this window. Voice Companion keeps running from the menu bar.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Permissions") {
                LabeledContent("Accessibility", value: state.isAccessibilityTrusted ? "Allowed" : "Needed")
                LabeledContent("Global shortcut", value: state.isGlobalShortcutActive ? "Listening" : "Unavailable")
                LabeledContent("Microphone", value: state.isMicrophoneAuthorized ? "Allowed" : "Requested when recording starts")
                HStack {
                    Button("Allow Accessibility") {
                        state.requestAccessibility()
                    }
                    Button("Refresh") {
                        state.refreshPermissions()
                    }
                }
            }

            Section("Privacy") {
                Text("Transcript history stays on this Mac. Audio is held in memory only and is discarded after transcription unless you opt in below.")
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Save source audio locally", isOn: Binding(
                    get: { state.audioRetentionEnabled },
                    set: { state.setAudioRetention(enabled: $0) }
                ))
                Text(state.audioRetentionEnabled
                    ? "New recordings are saved locally until Delete All Local History is used."
                    : "Audio saving is off. No source recordings are written to disk.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Delete All Local History", role: .destructive) {
                    state.deleteAllHistory()
                }
            }

            Section("Read aloud") {
                Text("Select text in an app, then choose Read Selected Text Aloud from the menu bar. Speech is generated locally with a macOS voice.")
                    .fixedSize(horizontal: false, vertical: true)
                Button(state.isReadingAloud ? "Stop Reading" : "Read Selected Text") {
                    if state.isReadingAloud {
                        state.stopReadingAloud()
                    } else {
                        state.readSelectedTextAloud()
                    }
                }
            }

            Section("Try delivery") {
                TextField("Focus a field in another app, then use Option + Space", text: $sampleText)
                Button(state.isRecording ? "Stop Test Recording" : "Start Test Recording") {
                    state.toggleRecording()
                }
                .disabled(state.isStartingRecording || state.isFinalizing || state.phase == .loadingModel)
                Text("Focus an ordinary text field before starting. The menu-bar shortcut remains Option + Space; this button is only a first-run microphone check.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(width: 500)
    }
}
