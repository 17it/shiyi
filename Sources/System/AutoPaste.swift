import Cocoa
import Carbon
import ApplicationServices

/// 辅助功能权限与自动粘贴
enum AutoPaster {
    static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    /// 弹出系统的辅助功能授权提示，返回当前是否已授权
    static func promptAccessibilityPermission() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// 打开系统设置中的辅助功能页面
    static func openAccessibilitySettings() {
        promptAccessibilityPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 判断一个进程能否作为粘贴目标（排除自身与无效进程）
    static func shouldTrack(processIdentifier: pid_t, ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier) -> Bool {
        processIdentifier > 0 && processIdentifier != ownProcessIdentifier
    }

    /// 构造 ⌘V 的按下与松开事件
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

    /// 向系统发送 ⌘V
    static func postPasteShortcut() {
        guard let events = pasteKeyEvents() else { return }
        events.keyDown.post(tap: .cghidEventTap)
        events.keyUp.post(tap: .cghidEventTap)
    }

    @discardableResult
    /// 激活目标应用；目标不可用时改为隐藏自己。返回目标是否可用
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

    /// 激活目标应用，等它成为前台后发送 ⌘V；没有可用目标时延迟发送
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

    /// 轮询等待目标应用成为前台后再执行粘贴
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
