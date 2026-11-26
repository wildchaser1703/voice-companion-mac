import ApplicationServices
import CoreGraphics
import Foundation

/// A filtered event tap for Option + Space. It suppresses the shortcut so the active app
/// never receives an accidental non-breaking space.
final class OptionSpaceHotkey: @unchecked Sendable {
    var onToggle: (() -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isSuppressingSpaceKeyUp = false

    var isRunning: Bool {
        eventTap.map(CFMachPortIsValid) ?? false
    }

    static var accessibilityIsTrusted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func requestAccessibilityTrust() -> Bool {
        // This is the documented value of kAXTrustedCheckOptionPrompt. A literal avoids
        // importing the C global as shared mutable state under Swift 6 strict concurrency.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    func start() -> Bool {
        stop()

        guard Self.accessibilityIsTrusted else {
            return false
        }

        let eventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        let owner = Unmanaged.passUnretained(self).toOpaque()
        guard let eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: optionSpaceEventTapCallback,
            userInfo: owner
        ) else {
            return false
        }

        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)

        self.eventTap = eventTap
        self.runLoopSource = runLoopSource
        return true
    }

    func stop() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isSuppressingSpaceKeyUp = false
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            DispatchQueue.main.async { [weak self] in
                _ = self?.start()
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard keyCode == 49 else { // Space
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .keyDown:
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let hasOption = event.flags.contains(.maskAlternate)
            guard hasOption, !isRepeat else {
                return Unmanaged.passUnretained(event)
            }

            isSuppressingSpaceKeyUp = true
            DispatchQueue.main.async { [weak self] in
                self?.onToggle?()
            }
            return nil

        case .keyUp:
            guard isSuppressingSpaceKeyUp else {
                return Unmanaged.passUnretained(event)
            }
            isSuppressingSpaceKeyUp = false
            return nil

        default:
            return Unmanaged.passUnretained(event)
        }
    }
}

private func optionSpaceEventTapCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let hotkey = Unmanaged<OptionSpaceHotkey>.fromOpaque(userInfo).takeUnretainedValue()
    return hotkey.handle(type: type, event: event)
}
