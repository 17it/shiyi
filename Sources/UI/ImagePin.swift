import Cocoa

/// 把剪贴板图片固定在屏幕上的悬浮小窗：可拖动、右键菜单控制大小与透明度
final class ImagePinPanel: NSPanel {
    private let imageView = NSImageView(frame: .zero)
    private let originalSize: NSSize
    private(set) var zoomFactor: CGFloat = 1
    private(set) var opacityLevel: CGFloat = 1
    private let zoomBadge = PinBadgeLabel(text: "100%")
    private let opacityBadge = PinBadgeLabel(text: "不透明")

    /// 关闭窗口时回调（供调用方清理引用）
    var onClose: (() -> Void)?

    init(image: NSImage, palette: ThemePalette) {
        // 初始尺寸不超过 600px，保持宽高比
        let maxSide: CGFloat = 600
        let size = image.size
        var w = size.width
        var h = size.height
        let scale = min(1, maxSide / max(w, h))
        w *= scale
        h *= scale
        originalSize = NSSize(width: max(w, 60), height: max(h, 60))

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true // 系统级背景拖动，比手动 setFrameOrigin 流畅
        hidesOnDeactivate = false

        let content = PinContentView(frame: NSRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height))
        content.wantsLayer = true
        content.layer?.cornerRadius = 10
        content.layer?.masksToBounds = true
        content.layer?.backgroundColor = NSColor(calibratedWhite: 0.12, alpha: 0.9).cgColor
        content.panel = self
        content.palette = palette
        imageView.image = image
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.frame = content.bounds
        imageView.autoresizingMask = [.width, .height]
        content.addSubview(imageView)

        // 左上角状态徽章：已固定 / 缩放 / 透明度
        var bx: CGFloat = 8
        let fixedBadge = PinBadgeLabel(text: "已固定")
        fixedBadge.accent = true
        for badge in [fixedBadge, zoomBadge, opacityBadge] {
            badge.setFill()
            badge.frame = NSRect(x: bx, y: 8, width: badge.idealWidth, height: 18)
            content.addSubview(badge)
            bx += badge.idealWidth + 5
        }
        contentView = content

        // 出现在屏幕右上区域，多张依次错开
        if let screen = NSScreen.main {
            let index = ScreenPinCounter.next()
            let origin = NSPoint(
                x: screen.visibleFrame.maxX - frame.width - 40 - CGFloat(index % 5) * 30,
                y: screen.visibleFrame.maxY - frame.height - 40 - CGFloat(index % 5) * 30
            )
            setFrameOrigin(origin)
        }
    }

    func setOpacity(_ value: CGFloat) {
        opacityLevel = value
        alphaValue = value
        opacityBadge.setText(value == 1 ? "不透明" : "\(Int(value * 100))% 半透明")
    }

    /// 以初始大小为基准缩放（factor 为 1 时恢复原始尺寸）
    func setZoom(_ factor: CGFloat) {
        var frame = self.frame
        let newW = originalSize.width * factor
        let newH = originalSize.height * factor
        frame.origin.x -= (newW - frame.width) / 2
        frame.origin.y -= (newH - frame.height) / 2
        frame.size = NSSize(width: newW, height: newH)
        setFrame(frame, display: true)
        zoomFactor = factor
        zoomBadge.setText("\(Int(factor * 100))%")
    }
}

/// 固定窗口计数，用于多张图错开摆放
private enum ScreenPinCounter {
    private static var count = 0
    static func next() -> Int { count += 1; return count }
}

/// 图片左上角的迷你状态徽章
final class PinBadgeLabel: NSView {
    private let label: NSTextField
    var accent = false

    init(text: String) {
        label = makeLabel(text, size: 9.5, weight: .semibold, color: .white)
        super.init(frame: NSRect(x: 0, y: 0, width: 40, height: 18))
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.06, alpha: 0.7).cgColor
        layer?.cornerRadius = 5
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        label.frame = NSRect(x: 7, y: 2.5, width: label.frame.width, height: 13)
        addSubview(label)
    }

    required init?(coder: NSCoder) { nil }

    var idealWidth: CGFloat { label.frame.width + 14 }

    func setText(_ text: String) {
        label.stringValue = text
        label.sizeToFit()
        frame.size = NSSize(width: idealWidth, height: 18)
        label.frame = NSRect(x: 7, y: 2.5, width: label.frame.width, height: 13)
    }

    func setFill() {
        if accent {
            layer?.backgroundColor = NSColor(hex: 0x5b7cfa).cgColor
            layer?.borderColor = NSColor.clear.cgColor
        }
    }
}

private final class PinContentView: NSView {
    weak var panel: ImagePinPanel?
    var palette: ThemePalette = .dark

    override var acceptsFirstResponder: Bool { false }

    /// 按住拖动：交给系统拖动循环（WindowServer 合成），流畅且可靠
    override func mouseDown(with event: NSEvent) {
        panel?.makeKeyAndOrderFront(nil)
        panel?.performDrag(with: event)
    }

    /// 右键：弹出设计稿样式的上下文菜单
    override func rightMouseDown(with event: NSEvent) {
        guard let panel else { return }
        var point = NSEvent.mouseLocation
        if let window {
            point = window.convertToScreen(NSRect(origin: event.locationInWindow, size: .zero)).origin
        }
        PinContextMenu.show(for: panel, at: point, palette: palette)
    }
}

/// 固定图片右键菜单：自绘面板（头部状态 + 分组 + 勾选项 + 危险项）
enum PinContextMenu {
    private static var current: (panel: NSPanel, view: ContextMenuView)?
    private static var contextMenuMonitor: Any?

    static func show(for pin: ImagePinPanel, at point: NSPoint, palette: ThemePalette) {
        close()
        let view = ContextMenuView(palette: palette, zoom: pin.zoomFactor, opacity: pin.opacityLevel)
        let menuPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: view.frame.width, height: view.frame.height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        menuPanel.isOpaque = false
        menuPanel.backgroundColor = .clear
        menuPanel.hasShadow = true
        menuPanel.level = .floating + 1
        menuPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        menuPanel.contentView = view

        var origin = point
        // 用光标所在的屏幕（多显示器时与主屏可见区域不同）
        let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
        if let screen {
            let vf = screen.visibleFrame
            let w = view.frame.width
            let h = view.frame.height
            // 默认菜单左上角贴着光标（右下方展开）；右侧放不下则移到光标左侧
            var x = point.x + 2
            if x + w > vf.maxX - 8 { x = point.x - w - 6 }
            x = max(x, vf.minX + 8)
            // Cocoa 坐标 origin 为左下角：菜单顶部贴光标；下方放不下则翻转到光标上方
            var y = point.y - h - 4
            if y < vf.minY + 8 { y = point.y + 6 }
            y = min(y, vf.maxY - h - 8)
            origin = NSPoint(x: x, y: y)
        }
        menuPanel.setFrameOrigin(origin)
        menuPanel.makeKeyAndOrderFront(nil)
        current = (menuPanel, view)

        view.onAction = { [weak menuPanel, weak pin] action in
            switch action {
            case .scale100: pin?.setZoom(1)
            case .scale50: pin?.setZoom(0.5)
            case .opacity100: pin?.setOpacity(1)
            case .opacity60: pin?.setOpacity(0.6)
            case .close:
                menuPanel?.orderOut(nil)
                pin?.orderOut(nil)
                pin?.onClose?()
            }
            close()
        }
        installCloseMonitor()
    }

    static func close() {
        current?.panel.orderOut(nil)
        current = nil
        if let monitor = contextMenuMonitor {
            NSEvent.removeMonitor(monitor)
            contextMenuMonitor = nil
        }
    }

    private static func installCloseMonitor() {
        if let contextMenuMonitor { NSEvent.removeMonitor(contextMenuMonitor) }
        contextMenuMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            guard let (menuPanel, view) = current else { return event }
            let pt = view.convert(event.locationInWindow, from: nil)
            if !view.bounds.contains(pt) { close() }
            _ = menuPanel
            return event
        }
    }

    final class ContextMenuView: StyledView {
        enum Action { case scale100, scale50, opacity100, opacity60, close }
        var onAction: ((Action) -> Void)?
        private let palette: ThemePalette
        private let zoom: CGFloat
        private let opacity: CGFloat

        init(palette: ThemePalette, zoom: CGFloat, opacity: CGFloat) {
            self.palette = palette
            self.zoom = zoom
            self.opacity = opacity
            // 头部 38 + 大小组 20+60 + 分隔 12 + 透明组 20+60 + 分隔 12 + 关闭 30 + 底部 8
            let height: CGFloat = 260
            super.init(frame: NSRect(x: 0, y: 0, width: 228, height: height))

            cornerRadius = 12
            borderWidth = 1
            fillColor = palette.elevated
            borderColor = palette.borderSubtle

            // 头部：圆点 + 标题 + 状态胶囊
            let dot = StyledView(frame: NSRect(x: 14, y: 17, width: 7, height: 7))
            dot.cornerRadius = 3.5
            dot.fillColor = palette.accent
            addSubview(dot)
            let title = makeLabel("固定图片", size: 11, weight: .semibold, color: palette.textPrimary)
            title.frame = NSRect(x: 27, y: 13, width: 90, height: 15)
            addSubview(title)
            let state = makeLabel("\(Int(zoom * 100))% · \(opacity == 1 ? "不透明" : "60% 半透明")", size: 9.5, weight: .semibold, color: palette.accent)
            state.sizeToFit()
            let stateW = ceil(state.frame.width) + 12
            let statePill = StyledView(frame: NSRect(x: 228 - stateW - 10, y: 11, width: stateW, height: 19))
            statePill.cornerRadius = 5
            statePill.fillColor = palette.accentSoft
            statePill.borderWidth = 1
            statePill.borderColor = palette.accentBorder
            state.frame = NSRect(x: 6, y: 2.5, width: state.frame.width, height: 14)
            statePill.addSubview(state)
            addSubview(statePill)
            let line = StyledView(frame: NSRect(x: 0, y: 38, width: 228, height: 1))
            line.fillColor = palette.borderSubtle
            addSubview(line)

            var y: CGFloat = 44
            addGroupLabel("显示大小", y: &y)
            addItem("恢复 100% 大小", checked: zoom == 1, y: &y) { .scale100 }
            addItem("缩至 50%", checked: zoom == 0.5, y: &y) { .scale50 }
            addSeparator(y: &y)
            addGroupLabel("背景透明度", y: &y)
            addItem("恢复不透明", checked: opacity == 1, y: &y) { .opacity100 }
            addItem("半透明 60%", checked: opacity == 0.6, y: &y) { .opacity60 }
            addSeparator(y: &y)
            addItem("关闭此图", checked: false, y: &y, danger: true) { .close }
        }

        required init?(coder: NSCoder) { nil }

        private func addGroupLabel(_ text: String, y: inout CGFloat) {
            let label = makeLabel(text, size: 9, weight: .semibold, color: palette.textMuted)
            label.frame = NSRect(x: 14, y: y + 4, width: 150, height: 12)
            addSubview(label)
            y += 20
        }

        private func addSeparator(y: inout CGFloat) {
            let sep = StyledView(frame: NSRect(x: 6, y: y + 4, width: 216, height: 1))
            sep.fillColor = palette.borderSubtle
            addSubview(sep)
            y += 12
        }

        private func addItem(_ title: String, checked: Bool, y: inout CGFloat, danger: Bool = false, action: @escaping () -> Action) {
            let row = ContextRowView(palette: palette, title: title, checked: checked, danger: danger)
            row.frame = NSRect(x: 6, y: y, width: 216, height: 28)
            row.onClick = { [weak self] in
                self?.onAction?(action())
            }
            addSubview(row)
            y += 30
        }
    }

    private final class ContextRowView: StyledView {
        private var trackingArea: NSTrackingArea?
        private let palette: ThemePalette
        private let danger: Bool
        private let checkView: NSImageView
        private let label: NSTextField
        var onClick: (() -> Void)?

        init(palette: ThemePalette, title: String, checked: Bool, danger: Bool) {
            self.palette = palette
            self.danger = danger
            let tint = danger ? palette.danger : (checked ? palette.accent : palette.textMuted)
            checkView = NSImageView(frame: NSRect(x: 8, y: 8, width: 12, height: 12))
            checkView.image = checked ? VectorIcon.check.image(size: 11, tint: tint) : nil
            label = makeLabel(title, size: 11.5, weight: checked ? .semibold : .regular, color: danger ? palette.danger : palette.textSecondary)
            label.frame = NSRect(x: 26, y: 7, width: 170, height: 14)
            super.init(frame: .zero)
            fillColor = .clear
            cornerRadius = 7
            addSubview(checkView)
            addSubview(label)
        }

        required init?(coder: NSCoder) { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let trackingArea { removeTrackingArea(trackingArea) }
            let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self)
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) { fillColor = danger ? palette.dangerSoft : palette.hover }
        override func mouseExited(with event: NSEvent) { fillColor = .clear }
        override func mouseUp(with event: NSEvent) { onClick?() }
    }
}
