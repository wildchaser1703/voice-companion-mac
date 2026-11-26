import AppKit
import SwiftUI

enum OverlayPresentation: Equatable {
    case requestingMicrophone
    case recording
    case finalizing
    case speaking
    case delivered
    case copiedForManualPaste
    case error(String)

    var title: String {
        switch self {
        case .requestingMicrophone:
            return "Allow microphone access"
        case .recording:
            return "Recording"
        case .finalizing:
            return "Transcribing locally"
        case .speaking:
            return "Reading selected text"
        case .delivered:
            return "Pasted"
        case .copiedForManualPaste:
            return "Copied — paste manually"
        case let .error(message):
            return message
        }
    }
}

@MainActor
final class OverlayController {
    private let panel: NSPanel
    private var generation = 0

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 228, height: 54),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
    }

    func show(_ presentation: OverlayPresentation, hideAfter: TimeInterval? = nil) {
        generation += 1
        let currentGeneration = generation
        panel.contentView = NSHostingView(rootView: StatusOverlayView(presentation: presentation))
        positionNearPointer()
        panel.orderFrontRegardless()

        guard let hideAfter else {
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + hideAfter) { [weak self] in
            guard let self, self.generation == currentGeneration else {
                return
            }
            self.hide()
        }
    }

    func hide() {
        generation += 1
        panel.orderOut(nil)
    }

    private func positionNearPointer() {
        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        guard let screen else {
            return
        }

        let x = min(max(pointer.x + 14, screen.visibleFrame.minX + 12), screen.visibleFrame.maxX - panel.frame.width - 12)
        let y = max(screen.visibleFrame.minY + 12, pointer.y - panel.frame.height - 18)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

private struct StatusOverlayView: View {
    let presentation: OverlayPresentation

    var body: some View {
        HStack(spacing: 10) {
            statusGlyph
                .frame(width: 22, height: 22)

            Text(presentation.title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
                .foregroundStyle(.primary)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(width: 228, height: 54)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }

    @ViewBuilder
    private var statusGlyph: some View {
        switch presentation {
        case .requestingMicrophone:
            ProgressView()
                .controlSize(.small)
                .tint(.orange)
        case .recording:
            HStack(spacing: 3) {
                ForEach([12, 21, 15, 24, 11], id: \.self) { height in
                    Capsule()
                        .fill(.red)
                        .frame(width: 3, height: CGFloat(height))
                }
            }
        case .finalizing:
            ProgressView()
                .controlSize(.small)
                .tint(.orange)
        case .speaking:
            Image(systemName: "speaker.wave.2.fill")
                .font(.system(size: 19))
                .foregroundStyle(.blue)
        case .delivered:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(.green)
        case .copiedForManualPaste:
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 19))
                .foregroundStyle(.orange)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 19))
                .foregroundStyle(.red)
        }
    }
}
