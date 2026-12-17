import Cocoa

/// 类型筛选弹层
final class FilterPopoverView: StyledView {
    /// 一个筛选项
    struct Option {
        let kind: ClipKind?
        let title: String
        let icon: VectorIcon
    }

    static let options: [Option] = [Option(kind: nil, title: "全部类型", icon: .all)]
        + ClipKind.allCases.map { Option(kind: $0, title: $0.rawValue, icon: VectorIcon.forKind($0)) }

    /// 弹层中的一行
    private final class RowView: StyledView {
        let option: Option
        let iconView = NSImageView()
        let label = makeLabel("", size: 11.5, weight: .regular)
        let countLabel = NSTextField(labelWithString: "0")
        let countPill = StyledView()
        private var trackingArea: NSTrackingArea?
        var isHovered = false
        var isActive = false
        var palette: ThemePalette = .dark
        var onSelect: (() -> Void)?

        init(option: Option) {
            self.option = option
            super.init(frame: .zero)
            cornerRadius = 6

            countPill.cornerRadius = 7
            countLabel.font = .systemFont(ofSize: 9.5, weight: .medium)
            countLabel.alignment = .center
            countPill.addSubview(countLabel)

            addSubview(iconView)
            addSubview(label)
            addSubview(countPill)
        }

        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            iconView.frame = NSRect(x: 6, y: (bounds.height - 12) / 2, width: 12, height: 12)
            let countW = max(16, ceil(countLabel.fittingSize.width) + 8)
            countPill.frame = NSRect(x: bounds.width - countW - 6, y: (bounds.height - 14) / 2, width: countW, height: 14)
            countLabel.frame = NSRect(x: 0, y: 1, width: countW, height: 12)
            label.frame = NSRect(x: 26, y: (bounds.height - 15) / 2, width: bounds.width - countW - 36, height: 15)
        }

        /// 更新该行的计数与选中状态
        func refresh(count: Int, active: Bool, palette: ThemePalette) {
            self.isActive = active
            self.palette = palette
            countLabel.stringValue = "\(count)"
            label.stringValue = option.title
            applyColors()
            needsLayout = true
        }

        /// 按悬停与选中状态着色
        private func applyColors() {
            if isActive {
                fillColor = palette.active
                label.textColor = palette.textPrimary
                label.font = .systemFont(ofSize: 11.5, weight: .semibold)
                iconView.image = VectorIcon.check.image(size: 11.5, tint: palette.accent)
                countLabel.textColor = palette.accent
                countPill.fillColor = palette.accentSoft
            } else {
                fillColor = isHovered ? palette.hover : .clear
                label.textColor = isHovered ? palette.textPrimary : palette.textSecondary
                label.font = .systemFont(ofSize: 11.5, weight: .regular)
                iconView.image = option.icon.image(size: 11.5, tint: palette.textSecondary)
                countLabel.textColor = palette.textMuted
                countPill.fillColor = palette.hover
            }
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            trackingArea = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
            addTrackingArea(trackingArea!)
        }

        override func mouseEntered(with event: NSEvent) { isHovered = true; applyColors() }
        override func mouseExited(with event: NSEvent) { isHovered = false; applyColors() }
        override func mouseUp(with event: NSEvent) {
            guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
            onSelect?()
        }
    }

    private var rowViews: [RowView] = []
    var onSelectKind: ((ClipKind?) -> Void)?

    override init(frame frameRect: NSRect) {
        let height = CGFloat(Self.options.count) * 23 + CGFloat(Self.options.count - 1) + 6
        super.init(frame: NSRect(x: frameRect.origin.x, y: frameRect.origin.y, width: 142, height: height))
        cornerRadius = 9
        borderWidth = 1
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOffset = NSSize(width: 0, height: -6)
        layer?.shadowRadius = 14

        for option in Self.options {
            let row = RowView(option: option)
            row.onSelect = { [weak self] in self?.onSelectKind?(option.kind) }
            addSubview(row)
            rowViews.append(row)
        }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        var y: CGFloat = 3
        for row in rowViews {
            row.frame = NSRect(x: 3, y: y, width: bounds.width - 6, height: 23)
            y += 24
        }
    }

    /// 用当前数据刷新整个弹层
    func refresh(selectedKind: ClipKind?, store: ClipboardStore, palette: ThemePalette) {
        fillColor = palette.elevated
        borderColor = palette.borderStrong
        layer?.shadowOpacity = palette.effective == .dark ? 0.55 : 0.16
        for row in rowViews {
            row.refresh(count: store.count(for: row.option.kind), active: row.option.kind == selectedKind, palette: palette)
        }
    }
}
