import Cocoa
import Carbon

extension Launcher {
    /// 接收 Carbon 全局热键事件并切换面板显示
    func installHotKeyHandler() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            Unmanaged<Launcher>.fromOpaque(context).takeUnretainedValue().toggle()
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    func installPanelKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.window is ImageViewerPanel && (event.keyCode == 53 || event.keyCode == 49),
               event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                self.panel.dismissImage()
                self.panel.makeKeyAndOrderFront(nil)
                return nil
            }
            guard self.panel.isKeyWindow, event.window === self.panel,
                  (self.panel.firstResponder as? NSTextInputClient)?.hasMarkedText() != true,
                  let action = PanelShortcut.match(event, delete: self.deleteHotKeyStore.shortcut)
            else { return event }
            return self.performPanelAction(action) ? nil : event
        }
    }

    private func performPanelAction(_ action: PanelShortcut.Action) -> Bool {
        switch action {
        case .previous: move(-1)
        case .next: move(1)
        case .cycle: selectFilterKind(ClipKind.nextFilter(after: activeKind))
        case .search:
            panel.makeFirstResponder(input)
            updateSearchFocusRing(focused: true)
        case .close: handleEscape()
        case .paste:
            guard panel.firstResponder === table || panel.firstResponder === input.currentEditor() else { return false }
            launch()
        case .plainPaste: pasteSelected(plainText: true)
        case .pin: toggleCurrentPin()
        case .pinImage: pinSelectedImage()
        case .delete: deleteSelected()
        case .undo: undoDelete()
        case .help: toggleShortcutPopover()
        }
        return true
    }

    /// 搜索框内的按键命令：回车粘贴、Esc 收起
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): launch()
        case #selector(NSResponder.cancelOperation(_:)): handleEscape()
        default: return false
        }
        return true
    }

    /// Esc：优先关闭快捷键面板，否则收起窗口
    func handleEscape() {
        if shortcutPopover != nil {
            closeShortcutPopover()
        } else {
            panel.orderOut(nil)
        }
    }

    /// 上下移动选中行，到头后循环
    func move(_ delta: Int) {
        guard rowCount > 0 else { return }
        let current = max(0, table.selectedRow)
        let row = (current + delta + rowCount) % rowCount
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    @discardableResult
    /// 注册全局呼出热键，返回是否成功（失败通常是组合已被占用）
    func registerHotKey(_ shortcut: HotKeyShortcut) -> Bool {
        unregisterHotKey()
        let result = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            EventHotKeyID(signature: 0x58594C43, id: 1),
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        hotKeyRegistrationFailed = result != noErr
        return result == noErr
    }

    /// 注销全局呼出热键
    func unregisterHotKey() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
    }

    /// 录制快捷键期间暂停呼出热键
    func settingsDidPauseHotKey() {
        unregisterHotKey()
    }

    @discardableResult
    /// 设置页试探注册新组合，返回是否可用；成功即表示占用该组合
    func settingsDidRequestHotKey(_ shortcut: HotKeyShortcut) -> Bool {
        let ok = registerHotKey(shortcut)
        if ok { clearFooterWarning() }
        return ok
    }

    /// 呼出快捷键变更后同步菜单栏标题
    func settingsDidUpdateHotKey(_ shortcut: HotKeyShortcut) {
        openMenuItem?.title = "打开拾遗  \(shortcut.displayString)"
        filter()
    }
}
