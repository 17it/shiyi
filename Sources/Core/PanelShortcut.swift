import Cocoa
import Carbon

/// 主窗口的按键匹配和快捷键提示共用这份定义。
struct PanelShortcut {
    enum Action {
        case previous, next, cycle, search, close, paste, plainPaste, pin, pinImage, delete, undo, help
    }

    let action: Action
    let title: String
    let key: HotKeyShortcut

    init(_ action: Action, _ title: String, _ code: Int, _ modifiers: Int = 0) {
        self.action = action
        self.title = title
        key = HotKeyShortcut(keyCode: UInt32(code), carbonModifiers: UInt32(modifiers))
    }

    static let previous = PanelShortcut(.previous, "选择上一条 / 下一条", kVK_UpArrow)
    static let next = PanelShortcut(.next, "", kVK_DownArrow)
    static let search = PanelShortcut(.search, "聚焦搜索", kVK_ANSI_K, cmdKey)
    static let close = PanelShortcut(.close, "收起窗口", kVK_Escape)
    static let help = PanelShortcut(.help, "快捷键", kVK_ANSI_Slash, cmdKey)
    static let navigation = [previous, next, PanelShortcut(.cycle, "切换类型", kVK_Tab, shiftKey), search, close]
    static let paste = [
        PanelShortcut(.paste, "粘贴选中内容", kVK_Return),
        PanelShortcut(.plainPaste, "粘贴为纯文本", kVK_Return, optionKey)
    ]
    static let pins = [
        PanelShortcut(.pin, "置顶 / 取消置顶", kVK_ANSI_P, cmdKey),
        PanelShortcut(.pinImage, "贴屏图片", kVK_ANSI_P, shiftKey | cmdKey),
    ]
    static let undo = PanelShortcut(.undo, "撤销删除", kVK_ANSI_Z, cmdKey)
    private static let fixed = navigation + paste + pins + [undo, help]

    static func conflict(for candidate: HotKeyShortcut, other: HotKeyShortcut) -> String? {
        if candidate == other { return "与另一快捷键重复，请换一个组合" }
        if let existing = fixed.first(where: { $0.key == candidate }) {
            return "已用于「\(existing.title)」，请换一个组合"
        }
        return nil
    }

    var keys: [String] {
        let name: String
        switch Int(key.keyCode) {
        case kVK_Tab: name = "Tab"
        case kVK_Escape: name = "Esc"
        case kVK_Return: name = "↵"
        default: name = key.keyDisplayString
        }
        return key.modifierDisplayString.map(String.init) + [name]
    }

    static func match(_ event: NSEvent, delete: @autoclosure () -> HotKeyShortcut) -> Action? {
        let pressed = HotKeyShortcut.from(event: event)
        if pressed.keyCode == kVK_ANSI_KeypadEnter && pressed.carbonModifiers == 0 { return .paste }
        let character = event.charactersIgnoringModifiers?.uppercased()
        for shortcut in fixed where shortcut.key.carbonModifiers == pressed.carbonModifiers {
            switch shortcut.action {
            case .search, .pin, .pinImage, .undo, .help:
                if character == shortcut.key.keyDisplayString { return shortcut.action }
            default:
                if pressed == shortcut.key { return shortcut.action }
            }
        }
        return pressed.isValid && pressed == delete() ? .delete : nil
    }
}
