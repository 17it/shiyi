import Cocoa
import Carbon
import ApplicationServices

enum AutoPaster {
    static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func promptAccessibilityPermission() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        promptAccessibilityPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func shouldTrack(processIdentifier: pid_t, ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier) -> Bool {
        processIdentifier > 0 && processIdentifier != ownProcessIdentifier
    }

    static func pasteKeyEvents(source: CGEventSource? = CGEventSource(stateID: .combinedSessionState)) -> (keyDown: CGEvent, keyUp: CGEvent)? {
        let keyCode = CGKeyCode(kVK_ANSI_V)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return nil
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        return (keyDown, keyUp)
    }

    static func postPasteShortcut() {
        guard let events = pasteKeyEvents() else { return }
        events.keyDown.post(tap: .cghidEventTap)
        events.keyUp.post(tap: .cghidEventTap)
    }

    @discardableResult
    static func activate(_ targetApp: NSRunningApplication?) -> Bool {
        if let targetApp, !targetApp.isTerminated {
            if #available(macOS 14.0, *) {
                NSApp.yieldActivation(to: targetApp)
                targetApp.activate()
            } else {
                targetApp.activate(options: .activateIgnoringOtherApps)
            }
            return true
        }
        NSApp.hide(nil)
        return false
    }

    static func activateAndPaste(to targetApp: NSRunningApplication?) {
        if activate(targetApp), let targetApp {
            waitForActivation(of: targetApp, remainingAttempts: 20) {
                postPasteShortcut()
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                postPasteShortcut()
            }
        }
    }

    private static func waitForActivation(of targetApp: NSRunningApplication, remainingAttempts: Int, completion: @escaping () -> Void) {
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == targetApp.processIdentifier {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: completion)
            return
        }
        guard remainingAttempts > 0, !targetApp.isTerminated else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            waitForActivation(of: targetApp, remainingAttempts: remainingAttempts - 1, completion: completion)
        }
    }
}
