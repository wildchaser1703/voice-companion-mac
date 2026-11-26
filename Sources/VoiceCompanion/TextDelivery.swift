import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

enum FocusedTargetSafety {
    /// Accessibility exposed a focused element and it is not marked as protected.
    case verifiedNonSensitive
    /// macOS identified the focused element as a password or protected field.
    case sensitive
    /// There is a frontmost app, but its focused element could not be inspected safely.
    case unverifiable
}

struct FocusedTextTarget {
    let processIdentifier: pid_t
    let focusedElement: AXUIElement?
    let safety: FocusedTargetSafety

    var isSensitive: Bool {
        if case .sensitive = safety {
            return true
        }
        return false
    }

    static func capture() -> FocusedTextTarget? {
        guard let application = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        let systemWide = AXUIElementCreateSystemWide()
        var rawElement: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &rawElement
        )
        let element = result == .success ? axElement(from: rawElement) : nil

        let safety: FocusedTargetSafety
        if let element {
            safety = Self.isSensitive(element) ? .sensitive : .verifiedNonSensitive
        } else {
            safety = .unverifiable
        }

        return FocusedTextTarget(
            processIdentifier: application.processIdentifier,
            focusedElement: element,
            safety: safety
        )
    }

    func representsSameFocusedElement(as other: FocusedTextTarget) -> Bool {
        guard let focusedElement, let otherElement = other.focusedElement else {
            return false
        }
        return CFEqual(focusedElement, otherElement)
    }

    private static func isSensitive(_ element: AXUIElement) -> Bool {
        let subrole = stringAttribute(kAXSubroleAttribute as CFString, of: element)
        if subrole == (kAXSecureTextFieldSubrole as String) {
            return true
        }

        let containsProtectedContent = boolAttribute("AXContainsProtectedContent" as CFString, of: element)
        return containsProtectedContent
    }

    private static func axElement(from value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private static func stringAttribute(_ attribute: CFString, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private static func boolAttribute(_ attribute: CFString, of element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else {
            return false
        }
        return (value as? NSNumber)?.boolValue ?? false
    }
}

enum TextDeliveryResult: Equatable {
    case pasted
    case copiedForManualPaste(String)
    case blockedSensitiveField
}

/// Delivers text with the platform's normal paste operation and restores the clipboard when safe.
@MainActor
final class TextDeliverer {
    private struct LastDelivery {
        let target: FocusedTextTarget
        let deliveredAt: Date
    }

    private var lastDelivery: LastDelivery?

    func deliver(_ text: String, to target: FocusedTextTarget?) -> TextDeliveryResult {
        guard let target else {
            copyForManualPaste(text)
            return .copiedForManualPaste("No active app was available; the transcript is on your clipboard.")
        }

        switch target.safety {
        case .sensitive:
            return .blockedSensitiveField
        case .unverifiable:
            copyForManualPaste(text)
            return .copiedForManualPaste("The original field could not be verified; the transcript is on your clipboard.")
        case .verifiedNonSensitive:
            break
        }

        guard let currentTarget = FocusedTextTarget.capture(),
              currentTarget.processIdentifier == target.processIdentifier
        else {
            copyForManualPaste(text)
            return .copiedForManualPaste("The active app changed while recording; the transcript is on your clipboard.")
        }

        switch currentTarget.safety {
        case .sensitive:
            return .blockedSensitiveField
        case .unverifiable:
            copyForManualPaste(text)
            return .copiedForManualPaste("The destination field could not be verified; the transcript is on your clipboard.")
        case .verifiedNonSensitive:
            break
        }

        guard currentTarget.representsSameFocusedElement(as: target) else {
            copyForManualPaste(text)
            return .copiedForManualPaste("The focused field changed while recording; the transcript is on your clipboard.")
        }

        let pasteboard = NSPasteboard.general
        let snapshot = ClipboardSnapshot(pasteboard: pasteboard)
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            return .copiedForManualPaste("The transcript could not be pasted automatically; it is on your clipboard.")
        }
        let pasteChangeCount = pasteboard.changeCount

        postCommandKey(CGKeyCode(9)) // ANSI V
        lastDelivery = LastDelivery(target: target, deliveredAt: .now)

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            if pasteboard.changeCount == pasteChangeCount {
                snapshot.restore(to: pasteboard)
            }
        }

        return .pasted
    }

    func undoMostRecentDelivery() -> Bool {
        guard let lastDelivery,
              Date.now.timeIntervalSince(lastDelivery.deliveredAt) <= 6,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == lastDelivery.target.processIdentifier
        else {
            return false
        }

        postCommandKey(CGKeyCode(6)) // ANSI Z
        self.lastDelivery = nil
        return true
    }

    private func copyForManualPaste(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func postCommandKey(_ keyCode: CGKeyCode) {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

private struct ClipboardSnapshot {
    private let items: [NSPasteboardItem]

    init(pasteboard: NSPasteboard) {
        items = (pasteboard.pasteboardItems ?? []).map { original in
            let copy = NSPasteboardItem()
            for type in original.types {
                if let data = original.data(forType: type) {
                    copy.setData(data, forType: type)
                }
            }
            return copy
        }
    }

    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        if !items.isEmpty {
            pasteboard.writeObjects(items)
        }
    }
}
