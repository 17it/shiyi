import Cocoa

/// 两种图片窗口共用显示、捏合、双击与拖动入口。
final class ImageCanvas: NSImageView {
    struct Anchor {
        let point: NSPoint
        let fraction: NSPoint

        init(point: NSPoint, frame: NSRect) {
            self.point = point
            fraction = NSPoint(x: (point.x - frame.minX) / frame.width,
                               y: (point.y - frame.minY) / frame.height)
        }
    }

    private var pinchStart: (zoom: CGFloat, anchor: Anchor)?
    private var dragStart: NSPoint?
    var fitScale: CGFloat = 1
    private(set) var zoom: CGFloat = 1
    var onZoom: ((String) -> Void)?
    var onWindowZoom: ((CGFloat, Anchor) -> Void)?

    init(image: NSImage, frame: NSRect) {
        super.init(frame: frame)
        self.image = image
        imageScaling = .scaleProportionallyUpOrDown
    }

    required init?(coder: NSCoder) { nil }

    /// 绑定到整个窗口内容，包含图片周围的留白。
    func install(in window: NSWindow, content: NSView) {
        window.styleMask.insert(.resizable)
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.contentView = content
        content.addGestureRecognizer(NSMagnificationGestureRecognizer(target: self, action: #selector(pinch(_:))))
    }

    func reportZoom(_ value: CGFloat) {
        zoom = value
        onZoom?("\(Int((value * 100).rounded()))%")
    }

    @objc private func pinch(_ gesture: NSMagnificationGestureRecognizer) {
        guard let window, let view = gesture.view else { return }
        if gesture.state == .began { window.makeKeyAndOrderFront(nil) }
        let point = view.convert(gesture.location(in: view), to: nil)
        handlePinch(gesture.state, magnification: gesture.magnification, at: point)
    }

    /// 手势变化量相对开始时的比例计算，整个过程中固定图片上的同一点。
    func handlePinch(_ phase: NSGestureRecognizer.State, magnification: CGFloat, at point: NSPoint) {
        if phase == .began, let window {
            let factor = enclosingScrollView?.magnification ?? zoom
            pinchStart = (factor, Anchor(point: window.convertPoint(toScreen: point), frame: window.frame))
        }
        guard let start = pinchStart else { return }
        switch phase {
        case .began, .changed, .ended:
            applyZoom(start.zoom * (1 + magnification), at: start.anchor)
            if phase == .ended { pinchStart = nil }
        case .cancelled, .failed:
            pinchStart = nil
        default: break
        }
    }

    private func applyZoom(_ factor: CGFloat, at anchor: Anchor) {
        if let scroll = enclosingScrollView, let window {
            let center = scroll.contentView.convert(window.convertPoint(fromScreen: anchor.point), from: nil)
            scroll.setMagnification(min(scroll.maxMagnification, max(scroll.minMagnification, factor)),
                                    centeredAt: center)
            reportZoom(scroll.magnification)
        } else {
            onWindowZoom?(factor, anchor)
        }
    }

    override func resetCursorRects() {
        addCursorRect(visibleRect, cursor: .openHand)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if enclosingScrollView == nil {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
        if event.clickCount == 2 {
            let enlarge = enclosingScrollView != nil && abs(zoom - fitScale) < 0.001
            let point = enlarge ? window.convertPoint(toScreen: event.locationInWindow)
                                : NSPoint(x: window.frame.midX, y: window.frame.midY)
            applyZoom(enlarge ? max(1, fitScale * 2) : fitScale, at: Anchor(point: point, frame: window.frame))
            return
        }
        guard enclosingScrollView != nil else {
            window.performDrag(with: event)
            return
        }
        dragStart = convert(event.locationInWindow, from: nil)
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart, let scroll = enclosingScrollView else { return }
        let point = convert(event.locationInWindow, from: nil)
        let clip = scroll.contentView
        var bounds = clip.bounds
        bounds.origin.x += dragStart.x - point.x
        bounds.origin.y += dragStart.y - point.y
        clip.scroll(to: clip.constrainBoundsRect(bounds).origin)
        scroll.reflectScrolledClipView(clip)
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
        NSCursor.openHand.set()
    }
}
