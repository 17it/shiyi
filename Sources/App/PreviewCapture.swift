import Cocoa

// 开发辅助：--render-preview 参数下渲染各状态并导出截图（不参与正常启动流程）
extension Launcher {
    func runPreviewCapture() {
        clipboard.clear()
        let samples = [
            "https://www.example.com/design",
            "hello@example.com",
            "#5B7CFA",
            "项目会议记录\n把想法整理清楚，让每一次复制都有迹可循。\n\n本周计划\n1. 整理设计参考\n2. 确认交互细节\n3. 完成体验检查",
            "拾遗"
        ]
        for (index, text) in samples.enumerated() {
            clipboard.record(ClipItem(payloads: [[NSPasteboard.PasteboardType.string.rawValue: Data(text.utf8)]], date: Date(), source: "Safari浏览器", isPinned: index == 3))
        }
        filter()
        show()
        panel.contentView!.layoutSubtreeIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            /// 把视图渲染成 PNG 写到 /tmp
            func export(_ view: NSView, _ name: String) {
                view.layoutSubtreeIfNeeded()
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: rep)
                try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/tmp/" + name + ".png"))
            }
            self.themeStore.mode = .dark
            self.applyTheme()
            export(self.panel.contentView!, "shiyi-clipboard-preview")
            let initialSize = self.panel.frame.size
            self.panel.setContentSize(self.panel.minSize)
            export(self.panel.contentView!, "shiyi-clipboard-narrow")
            self.panel.setContentSize(self.panel.maxSize)
            export(self.panel.contentView!, "shiyi-clipboard-wide")
            self.panel.setContentSize(initialSize)
            self.themeStore.mode = .light
            self.applyTheme()
            export(self.panel.contentView!, "shiyi-clipboard-preview-light")
            self.themeStore.mode = .dark
            self.applyTheme()
            self.selectFilterKind(.email)
            assert(self.clipboardResults.count == 1 && self.clipboardResults[0].kind == .email)
            self.input.stringValue = "不存在的内容"
            self.filter()
            assert(self.clipboardResults.isEmpty && !self.copyButton.isEnabled)
            export(self.panel.contentView!, "shiyi-clipboard-empty")
            self.openSettings()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                export(self.settingsWindow!.contentView!, "shiyi-clipboard-settings")
                self.themeStore.mode = .light
                self.settingsController?.applyTheme()
                export(self.settingsWindow!.contentView!, "shiyi-clipboard-settings-light")
                self.themeStore.mode = .system
                self.clipboard.clear()
                print("PASS: 实际窗口渲染、键盘选择、类型筛选、明暗主题、空状态、设置页")
                NSApp.terminate(nil)
            }
        }
    }

}
