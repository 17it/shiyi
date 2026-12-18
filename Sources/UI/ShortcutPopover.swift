import Cocoa

/// 快捷键速查弹层：按分组列出全部面板内快捷键
final class ShortcutPopoverView: StyledView {
    /// 一条快捷键：说明与键帽
    private struct Row {
        let title: String
        let keys: [String]
    }
    /// 一个分组：标题与若干条快捷键
    private struct Group {
        let title: String
        let rows: [Row]
    }

    private let header = makeLabel("快捷键", size: 11.5, weight: .semibold)
    private let palette: ThemePalette

    /// 构建分组数据；删除快捷键为自定义项，传入当前显示串
    init(palette: ThemePalette, deleteKeyDisplay: String) {
        self.palette = palette
        let groups: [Group] = [
            Group(title: "导航", rows: [
                Row(title: "选择上一条 / 下一条", keys: ["↑", "↓"]),
                Row(title: "聚焦搜索", keys: ["⌘", "K"]),
                Row(title: "收起窗口", keys: ["Esc"]),
            ]),
            Group(title: "粘贴", rows: [
                Row(title: "粘贴选中内容", keys: ["↵"]),
                Row(title: "粘贴为纯文本", keys: ["⌥", "↵"]),
            ]),
            Group(title: "管理", rows: [
                Row(title: "置顶 / 取消置顶", keys: ["⌘", "P"]),
                Row(title: "贴屏图片", keys: ["⇧", "⌘", "P"]),
                Row(title: "删除选中记录", keys: [deleteKeyDisplay]),
                Row(title: "撤销删除", keys: ["⌘", "Z"]),
            ]),
        ]
        // 布局：header 32 + 每组 (标题 24 + 行数 × 30) + 底部留白 10
        var height: CGFloat = 32 + 8
        for group in groups { height += 24 + CGFloat(group.rows.count) * 30 }
        height += 10
        super.init(frame: NSRect(x: 0, y: 0, width: 292, height: height))

        cornerRadius = 14
        borderWidth = 1
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOffset = NSSize(width: 0, height: -8)
        layer?.shadowRadius = 18
        layer?.shadowOpacity = palette.effective == .dark ? 0.5 : 0.16
        apply(palette)

        // StyledView 为翻转坐标系：y 从顶部向下增长
        header.frame = NSRect(x: 14, y: 10, width: 120, height: 16)
        addSubview(header)

        var y: CGFloat = 34
        for group in groups {
            let title = makeLabel(group.title, size: 10, weight: .semibold, color: palette.textMuted)
            title.frame = NSRect(x: 14, y: y, width: 200, height: 14)
            addSubview(title)
            y += 22
            for row in group.rows {
                let rowView = buildRow(row, palette: palette)
                rowView.frame = NSRect(x: 10, y: y, width: 272, height: 26)
                addSubview(rowView)
                y += 30
            }
            y += 4
        }
    }

    required init?(coder: NSCoder) { nil }

    /// 支持悬停高亮的行
    private final class HoverRowView: StyledView {
        private var trackingArea: NSTrackingArea?
        var normalFill: NSColor = .clear
        var hoverFill: NSColor = .clear {
            didSet { if !isHovered { fillColor = normalFill } }
        }
        private var isHovered = false

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self)
            addTrackingArea(area)
            trackingArea = area
        }
        override func mouseEntered(with event: NSEvent) { isHovered = true; fillColor = hoverFill }
        override func mouseExited(with event: NSEvent) { isHovered = false; fillColor = normalFill }
    }

    /// 构建一行：左侧说明文字，右侧键帽
    private func buildRow(_ row: Row, palette: ThemePalette) -> StyledView {
        let view = HoverRowView()
        view.cornerRadius = 6
        view.normalFill = palette.hover
        view.hoverFill = palette.elevated
        view.fillColor = palette.hover
        let label = makeLabel(row.title, size: 11, weight: .regular, color: palette.textPrimary)
        label.sizeToFit()
        let textW = ceil(label.frame.width)
        label.frame = NSRect(x: 10, y: 6, width: textW, height: 14)
        view.addSubview(label)

        var x: CGFloat = 262
        for key in row.keys.reversed() {
            let w = max(20, CGFloat(key.count) * 9 + 10)
            x -= w + 4
            let chip = StyledView(frame: NSRect(x: x, y: 5, width: w, height: 16))
            chip.cornerRadius = 4
            chip.borderWidth = 1
            chip.fillColor = palette.kbdBg
            chip.borderColor = palette.kbdBorder
            let keyLabel = makeLabel(key, size: 9.5, weight: .regular, color: palette.textSecondary)
            keyLabel.alignment = .center
            keyLabel.frame = NSRect(x: 0, y: 1.5, width: w, height: 13)
            chip.addSubview(keyLabel)
            view.addSubview(chip)
        }
        return view
    }

    /// 菜单底色与标题颜色
    private func apply(_ p: ThemePalette) {
        fillColor = p.elevated
        borderColor = p.borderStrong
        header.textColor = p.textPrimary
    }
}
