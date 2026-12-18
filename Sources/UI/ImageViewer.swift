import Cocoa
#if canImport(VisionKit)
import VisionKit
#endif

/// 直接使用详情里的图片，缩放和触控板滚动交给 AppKit；macOS 13+ 支持实况文本识别与框选复制。
final class ImageViewerPanel: NSWindow {
    private var liveTextController: AnyObject?
    private let actionBar = OCRFloatingBar()

    init(image: NSImage, area: NSRect) {
        let size = image.size
        let scale = min(1, area.width * 0.86 / size.width, area.height * 0.8 / size.height)
        let bounds = NSRect(x: 0, y: 0, width: max(320, ceil(size.width * scale)),
                            height: max(220, ceil(size.height * scale)))
        super.init(contentRect: bounds, styleMask: [.titled, .closable],
                   backing: .buffered, defer: false)
        contentMinSize = NSSize(width: 180, height: 120)
        title = "图片预览"
        animationBehavior = .none
        setFrameOrigin(NSPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2))

        let scroll = ImageScrollView(frame: bounds)
        scroll.contentView = CenteredClipView(frame: bounds)
        scroll.backgroundColor = .windowBackgroundColor
        // 由同一个识别器处理整次手势，避免与滚动视图的自动缩放重复。
        scroll.allowsMagnification = false
        scroll.minMagnification = scale / 4
        scroll.maxMagnification = 16
        let canvas = ImageCanvas(image: image, frame: NSRect(origin: .zero, size: size))
        canvas.fitScale = scale
        canvas.toolTip = "拖选图片文字可复制 · 双指缩放 · 拖动查看 · 双击放大或还原"
        scroll.documentView = canvas
        canvas.install(in: self, content: scroll)
        canvas.onZoom = { [weak self] zoom in
            self?.title = "图片预览 · \(zoom)"
        }
        scroll.magnification = scale
        canvas.reportZoom(scale)
        let clip = scroll.contentView
        clip.scroll(to: clip.constrainBoundsRect(clip.bounds).origin)

        actionBar.isHidden = true
        scroll.floatingBar = actionBar
        scroll.addSubview(actionBar)
        setupLiveText(image: image, canvas: canvas)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if mods == [.command], let key = event.charactersIgnoringModifiers?.lowercased() {
            if key == "c" {
                if copySelectedText() { return true }
            } else if key == "a" {
                if selectAllText() { return true }
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    private func setupLiveText(image: NSImage, canvas: ImageCanvas) {
        #if canImport(VisionKit)
        guard #available(macOS 13.0, *) else { return }
        guard ImageAnalyzer.isSupported,
              image.cgImage(forProposedRect: nil, context: nil, hints: nil) != nil else { return }
        let controller = LiveTextOverlayController(image: image, canvas: canvas)
        controller.onSelectionStateChanged = { [weak self] hasSelection, hasAnyText in
            guard let self else { return }
            self.actionBar.update(hasSelection: hasSelection, hasAnyText: hasAnyText)
            (self.contentView as? ImageScrollView)?.layoutFloatingBar()
        }
        actionBar.onCopySelected = { [weak self] in
            if self?.copySelectedText() == true {
                self?.actionBar.flashCopied("已复制选中 ✓")
            }
        }
        actionBar.onCopyAll = { [weak self] in
            if self?.copyAllText() == true {
                self?.actionBar.flashCopied("已复制全部文字 ✓")
            }
        }
        liveTextController = controller
        controller.start()
        #endif
    }

    @discardableResult
    private func copySelectedText() -> Bool {
        #if canImport(VisionKit)
        if #available(macOS 13.0, *), let controller = liveTextController as? LiveTextOverlayController {
            return controller.copySelection()
        }
        #endif
        return false
    }

    @discardableResult
    private func copyAllText() -> Bool {
        #if canImport(VisionKit)
        if #available(macOS 13.0, *), let controller = liveTextController as? LiveTextOverlayController {
            return controller.copyAllText()
        }
        #endif
        return false
    }

    @discardableResult
    private func selectAllText() -> Bool {
        #if canImport(VisionKit)
        if #available(macOS 13.0, *), let controller = liveTextController as? LiveTextOverlayController {
            return controller.selectAll()
        }
        #endif
        return false
    }
}

#if canImport(VisionKit)
/// macOS 13+ 原生 VisionKit 实况文本叠加层：离线识别图片文字并支持直接框选、右键与 ⌘C 复制。
@available(macOS 13.0, *)
private final class LiveTextOverlayController: NSObject, ImageAnalysisOverlayViewDelegate {
    private let image: NSImage
    private weak var canvas: ImageCanvas?
    private let overlay = ImageAnalysisOverlayView()
    private let analyzer = ImageAnalyzer()
    private var analysisTask: Task<Void, Never>?
    var onSelectionStateChanged: ((_ hasSelection: Bool, _ hasAnyText: Bool) -> Void)?

    init(image: NSImage, canvas: ImageCanvas) {
        self.image = image
        self.canvas = canvas
        super.init()
        overlay.frame = canvas.bounds
        overlay.autoresizingMask = [.width, .height]
        overlay.trackingImageView = canvas
        overlay.preferredInteractionTypes = [.textSelection, .dataDetectors]
        overlay.isSupplementaryInterfaceHidden = true
        overlay.delegate = self
        canvas.addSubview(overlay)
    }

    deinit {
        analysisTask?.cancel()
    }

    private var recognizedText: String {
        (overlay.analysis?.transcript ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func start() {
        let imageToAnalyze = image
        analysisTask = Task { [weak self] in
            guard let self else { return }
            let config = ImageAnalyzer.Configuration([.text])
            guard let analysis = try? await self.analyzer.analyze(imageToAnalyze, orientation: .up, configuration: config),
                  !Task.isCancelled else { return }
            await MainActor.run {
                self.overlay.analysis = analysis
                self.onSelectionStateChanged?(self.overlay.hasActiveTextSelection, !self.recognizedText.isEmpty)
            }
        }
    }

    func textSelectionDidChange(_ overlayView: ImageAnalysisOverlayView) {
        onSelectionStateChanged?(overlayView.hasActiveTextSelection, !recognizedText.isEmpty)
    }

    func copySelection() -> Bool {
        if #available(macOS 14.0, *) {
            let selected = overlay.selectedText
            if !selected.isEmpty {
                let board = NSPasteboard.general
                board.clearContents()
                return board.setString(selected, forType: .string)
            }
        }
        guard overlay.hasActiveTextSelection else { return false }
        let before = NSPasteboard.general.changeCount
        if NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil),
           NSPasteboard.general.changeCount != before {
            return true
        }
        func copyFromSubviews(of view: NSView) -> Bool {
            for sub in view.subviews {
                if sub.responds(to: #selector(NSText.copy(_:))) {
                    _ = NSApp.sendAction(#selector(NSText.copy(_:)), to: sub, from: nil)
                    if NSPasteboard.general.changeCount != before { return true }
                }
                if copyFromSubviews(of: sub) { return true }
            }
            return false
        }
        return copyFromSubviews(of: overlay)
    }

    func copyAllText() -> Bool {
        let text = recognizedText
        guard !text.isEmpty else { return false }
        let board = NSPasteboard.general
        board.clearContents()
        return board.setString(text, forType: .string)
    }

    func selectAll() -> Bool {
        if #available(macOS 14.0, *) {
            let full = overlay.text
            guard !full.isEmpty else { return false }
            overlay.selectedRanges = [full.startIndex..<full.endIndex]
            return true
        }
        guard !recognizedText.isEmpty else { return false }
        return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
    }
}
#endif

/// 图片预览底部悬浮文字操作条：识别到文字或框选文字时出现，支持一键复制选中/全部文字。
private final class OCRFloatingBar: NSView {
    override var isFlipped: Bool { true }
    private let glass = NSVisualEffectView()
    private let copySelBtn = PillButton(frame: .zero)
    private let divider = StyledView(frame: .zero)
    private let copyAllBtn = PillButton(frame: .zero)
    private let toastLabel = makeLabel("", size: 11.5, weight: .medium, color: .labelColor)
    private var hasSelection = false
    private var hasAnyText = false
    private var isFlashing = false
    private var toastTimer: Timer?
    var onCopySelected: (() -> Void)?
    var onCopyAll: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.2
        layer?.shadowRadius = 12
        layer?.shadowOffset = NSSize(width: 0, height: -4)

        glass.material = .hudWindow
        glass.blendingMode = .withinWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 17
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.layer?.borderWidth = 0.75
        addSubview(glass)

        copySelBtn.cornerRadius = 13
        copySelBtn.icon = .copy
        copySelBtn.iconSize = 11.5
        copySelBtn.label.stringValue = "复制"
        copySelBtn.label.font = .systemFont(ofSize: 11.5, weight: .semibold)
        copySelBtn.onClick = { [weak self] in self?.onCopySelected?() }
        glass.addSubview(copySelBtn)

        glass.addSubview(divider)

        copyAllBtn.cornerRadius = 13
        copyAllBtn.icon = .text
        copyAllBtn.iconSize = 11.5
        copyAllBtn.label.stringValue = "复制全部文字"
        copyAllBtn.label.font = .systemFont(ofSize: 11.5, weight: .medium)
        copyAllBtn.onClick = { [weak self] in self?.onCopyAll?() }
        glass.addSubview(copyAllBtn)

        toastLabel.alignment = .center
        toastLabel.isHidden = true
        glass.addSubview(toastLabel)
        applyColors()
    }

    required init?(coder: NSCoder) { nil }

    func update(hasSelection: Bool, hasAnyText: Bool) {
        self.hasSelection = hasSelection
        self.hasAnyText = hasAnyText
        isHidden = !hasAnyText
        if !isFlashing {
            refreshLayout()
        }
    }

    func flashCopied(_ message: String) {
        toastTimer?.invalidate()
        isFlashing = true
        toastLabel.stringValue = message
        toastLabel.isHidden = false
        copySelBtn.isHidden = true
        divider.isHidden = true
        copyAllBtn.isHidden = true
        refreshLayout()
        toastTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.isFlashing = false
            self.toastLabel.isHidden = true
            self.refreshLayout()
            (self.superview as? ImageScrollView)?.layoutFloatingBar()
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func applyColors() {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let p = dark ? ThemePalette.dark : ThemePalette.light
        glass.layer?.borderColor = p.borderStrong.cgColor
        divider.fillColor = p.borderSubtle

        copySelBtn.normalFill = p.accent
        copySelBtn.hoverFill = p.accent.blended(withFraction: 0.12, of: .white) ?? p.accent
        copySelBtn.normalTextColor = .white
        copySelBtn.hoverTextColor = .white

        copyAllBtn.normalFill = .clear
        copyAllBtn.hoverFill = p.hover
        copyAllBtn.normalTextColor = p.textPrimary
        copyAllBtn.hoverTextColor = p.textPrimary

        toastLabel.textColor = p.success
    }

    func refreshLayout() {
        applyColors()
        let h: CGFloat = 34
        if isFlashing {
            toastLabel.sizeToFit()
            let w = max(112, ceil(toastLabel.frame.width) + 28)
            frame.size = NSSize(width: w, height: h)
            glass.frame = bounds
            toastLabel.frame = NSRect(x: 10, y: 9, width: w - 20, height: 16)
            return
        }
        if hasSelection {
            copySelBtn.isHidden = false
            divider.isHidden = false
            copyAllBtn.isHidden = false
            copySelBtn.frame = NSRect(x: 4, y: 4, width: 64, height: 26)
            divider.frame = NSRect(x: 73, y: 8, width: 0.5, height: 18)
            copyAllBtn.frame = NSRect(x: 78, y: 4, width: 106, height: 26)
            frame.size = NSSize(width: 188, height: h)
        } else {
            copySelBtn.isHidden = true
            divider.isHidden = true
            copyAllBtn.isHidden = false
            copyAllBtn.frame = NSRect(x: 4, y: 4, width: 108, height: 26)
            frame.size = NSSize(width: 116, height: h)
        }
        glass.frame = bounds
    }
}

/// 默认随窗口适配，手动缩放后保持用户选择的比例和视野中心。
private final class ImageScrollView: NSScrollView {
    weak var floatingBar: OCRFloatingBar?

    override func layout() {
        super.layout()
        layoutFloatingBar()
    }

    func layoutFloatingBar() {
        guard let bar = floatingBar, !bar.isHidden else { return }
        let x = (bounds.width - bar.frame.width) / 2
        let y = isFlipped ? max(14, bounds.height - bar.frame.height - 14) : 14
        bar.frame.origin = NSPoint(x: x, y: y)
    }

    override func setFrameSize(_ newSize: NSSize) {
        guard let canvas = documentView as? ImageCanvas, frame.size != newSize,
              newSize.width > 0, newSize.height > 0 else {
            super.setFrameSize(newSize)
            return
        }
        let fit = abs(magnification - canvas.fitScale) < 0.001
        let center = NSPoint(x: contentView.bounds.midX, y: contentView.bounds.midY)
        super.setFrameSize(newSize)
        let size = canvas.frame.size
        // 小图初始按原尺寸居中，保留初始留白，避免拖动一个像素就突然放大。
        let reference = size.width < 320 && size.height < 220 ? NSSize(width: 320, height: 220) : size
        canvas.fitScale = min(maxMagnification, newSize.width / reference.width, newSize.height / reference.height)
        minMagnification = min(canvas.fitScale / 4, magnification)
        if fit {
            magnification = canvas.fitScale
        }
        let clip = contentView
        var rect = clip.bounds
        rect.origin = NSPoint(x: center.x - rect.width / 2, y: center.y - rect.height / 2)
        clip.scroll(to: clip.constrainBoundsRect(rect).origin)
        reflectScrolledClipView(clip)
        canvas.reportZoom(magnification)
        layoutFloatingBar()
    }
}

/// 图片小于可见区域时沿对应方向居中。
private final class CenteredClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var result = super.constrainBoundsRect(proposedBounds)
        guard let documentView else { return result }
        let size = documentView.frame.size
        if result.width > size.width { result.origin.x = (size.width - result.width) / 2 }
        if result.height > size.height { result.origin.y = (size.height - result.height) / 2 }
        return result
    }
}
