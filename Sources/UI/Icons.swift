import Cocoa

/// 全部矢量图标，在 24×24 网格上绘制
enum VectorIcon {
    case all, text, image, file, link, email, color, other
    case check, search, chevronDown, sun, moon, monitor, inbox
    case pin, pinFilled, copy, settings, trash, close

    /// 记录类型对应的图标
    static func forKind(_ kind: ClipKind?) -> VectorIcon {
        switch kind {
        case .none: return .all
        case .some(.text): return .text
        case .some(.image): return .image
        case .some(.file): return .file
        case .some(.link): return .link
        case .some(.email): return .email
        case .some(.color): return .color
        case .some(.other): return .other
        }
    }

    /// 渲染为指定尺寸的图片
    func image(size: CGFloat = 13, lineWidth: CGFloat = 2.0, tint: NSColor? = nil) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            let scale = min(rect.width, rect.height) / 24.0
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            ctx.scaleBy(x: scale, y: scale)
            let strokeColor = tint ?? .labelColor
            strokeColor.setStroke()
            strokeColor.setFill()
            drawPath(strokeWidth: lineWidth)
            ctx.restoreGState()
            return true
        }
        img.isTemplate = (tint == nil)
        return img
    }

    /// 设置路径线宽与圆角连接
    private func configure(_ path: NSBezierPath, width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
    }

    /// 各图标的路径绘制
    private func drawPath(strokeWidth: CGFloat) {
        let p = NSBezierPath()
        configure(p, width: strokeWidth)

        switch self {
        case .all:
            p.move(to: NSPoint(x: 12, y: 3))
            p.line(to: NSPoint(x: 14.2, y: 9.8))
            p.line(to: NSPoint(x: 21, y: 12))
            p.line(to: NSPoint(x: 14.2, y: 14.2))
            p.line(to: NSPoint(x: 12, y: 21))
            p.line(to: NSPoint(x: 9.8, y: 14.2))
            p.line(to: NSPoint(x: 3, y: 12))
            p.line(to: NSPoint(x: 9.8, y: 9.8))
            p.close()
            p.stroke()
        case .text:
            p.move(to: NSPoint(x: 4, y: 7))
            p.line(to: NSPoint(x: 4, y: 5))
            p.line(to: NSPoint(x: 20, y: 5))
            p.line(to: NSPoint(x: 20, y: 7))
            p.move(to: NSPoint(x: 9, y: 19))
            p.line(to: NSPoint(x: 15, y: 19))
            p.move(to: NSPoint(x: 12, y: 5))
            p.line(to: NSPoint(x: 12, y: 19))
            p.stroke()
        case .image:
            let box = NSBezierPath(roundedRect: NSRect(x: 3, y: 4, width: 18, height: 16), xRadius: 2, yRadius: 2)
            configure(box, width: strokeWidth)
            box.stroke()
            NSBezierPath(ovalIn: NSRect(x: 7, y: 8, width: 3, height: 3)).fill()
            p.move(to: NSPoint(x: 21, y: 15))
            p.line(to: NSPoint(x: 16.5, y: 10.5))
            p.line(to: NSPoint(x: 6, y: 20))
            p.stroke()
        case .file:
            p.move(to: NSPoint(x: 14, y: 3))
            p.line(to: NSPoint(x: 7, y: 3))
            p.curve(to: NSPoint(x: 5, y: 5), controlPoint1: NSPoint(x: 5.9, y: 3), controlPoint2: NSPoint(x: 5, y: 3.9))
            p.line(to: NSPoint(x: 5, y: 19))
            p.curve(to: NSPoint(x: 7, y: 21), controlPoint1: NSPoint(x: 5, y: 20.1), controlPoint2: NSPoint(x: 5.9, y: 21))
            p.line(to: NSPoint(x: 17, y: 21))
            p.curve(to: NSPoint(x: 19, y: 19), controlPoint1: NSPoint(x: 18.1, y: 21), controlPoint2: NSPoint(x: 19, y: 20.1))
            p.line(to: NSPoint(x: 19, y: 8))
            p.close()
            p.move(to: NSPoint(x: 14, y: 3))
            p.line(to: NSPoint(x: 14, y: 8))
            p.line(to: NSPoint(x: 19, y: 8))
            p.stroke()
        case .link:
            p.move(to: NSPoint(x: 10, y: 13))
            p.curve(to: NSPoint(x: 17.07, y: 13), controlPoint1: NSPoint(x: 12, y: 15), controlPoint2: NSPoint(x: 15.07, y: 15))
            p.line(to: NSPoint(x: 19.07, y: 11))
            p.curve(to: NSPoint(x: 12, y: 3.93), controlPoint1: NSPoint(x: 21, y: 9), controlPoint2: NSPoint(x: 14, y: 2))
            p.line(to: NSPoint(x: 10.5, y: 5.43))
            p.move(to: NSPoint(x: 14, y: 11))
            p.curve(to: NSPoint(x: 6.93, y: 11), controlPoint1: NSPoint(x: 12, y: 9), controlPoint2: NSPoint(x: 8.93, y: 9))
            p.line(to: NSPoint(x: 4.93, y: 13))
            p.curve(to: NSPoint(x: 12, y: 20.07), controlPoint1: NSPoint(x: 3, y: 15), controlPoint2: NSPoint(x: 10, y: 22))
            p.line(to: NSPoint(x: 13.5, y: 18.57))
            p.stroke()
        case .email:
            let box = NSBezierPath(roundedRect: NSRect(x: 3, y: 5, width: 18, height: 14), xRadius: 2, yRadius: 2)
            configure(box, width: strokeWidth)
            box.stroke()
            p.move(to: NSPoint(x: 3, y: 7))
            p.line(to: NSPoint(x: 12, y: 13))
            p.line(to: NSPoint(x: 21, y: 7))
            p.stroke()
        case .color:
            let circle = NSBezierPath(ovalIn: NSRect(x: 3, y: 3, width: 18, height: 18))
            configure(circle, width: strokeWidth)
            circle.stroke()
            p.move(to: NSPoint(x: 12, y: 3))
            p.line(to: NSPoint(x: 12, y: 21))
            p.move(to: NSPoint(x: 3, y: 12))
            p.line(to: NSPoint(x: 21, y: 12))
            p.stroke()
        case .other:
            NSBezierPath(ovalIn: NSRect(x: 4.5, y: 10.5, width: 3, height: 3)).fill()
            NSBezierPath(ovalIn: NSRect(x: 10.5, y: 10.5, width: 3, height: 3)).fill()
            NSBezierPath(ovalIn: NSRect(x: 16.5, y: 10.5, width: 3, height: 3)).fill()
        case .check:
            configure(p, width: 2.6)
            p.move(to: NSPoint(x: 20, y: 6))
            p.line(to: NSPoint(x: 9, y: 17))
            p.line(to: NSPoint(x: 4, y: 12))
            p.stroke()
        case .search:
            let circle = NSBezierPath(ovalIn: NSRect(x: 4, y: 4, width: 14, height: 14))
            configure(circle, width: strokeWidth)
            circle.stroke()
            p.move(to: NSPoint(x: 20, y: 20))
            p.line(to: NSPoint(x: 16.5, y: 16.5))
            p.stroke()
        case .inbox:
            // 收件盘：外框下沿 + 托盘折线
            let tray = NSBezierPath()
            tray.move(to: NSPoint(x: 3, y: 13))
            tray.line(to: NSPoint(x: 3, y: 19))
            tray.line(to: NSPoint(x: 21, y: 19))
            tray.line(to: NSPoint(x: 21, y: 13))
            tray.move(to: NSPoint(x: 3, y: 13))
            tray.line(to: NSPoint(x: 8, y: 13))
            tray.line(to: NSPoint(x: 10, y: 16))
            tray.line(to: NSPoint(x: 14, y: 16))
            tray.line(to: NSPoint(x: 16, y: 13))
            tray.line(to: NSPoint(x: 21, y: 13))
            configure(tray, width: strokeWidth)
            tray.lineJoinStyle = .round
            tray.stroke()
        case .chevronDown:
            configure(p, width: 2.2)
            p.move(to: NSPoint(x: 6, y: 9))
            p.line(to: NSPoint(x: 12, y: 15))
            p.line(to: NSPoint(x: 18, y: 9))
            p.stroke()
        case .sun:
            let circle = NSBezierPath(ovalIn: NSRect(x: 8, y: 8, width: 8, height: 8))
            configure(circle, width: strokeWidth)
            circle.stroke()
            let rays: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (12, 2, 12, 4), (12, 20, 12, 22),
                (4.93, 4.93, 6.34, 6.34), (17.66, 17.66, 19.07, 19.07),
                (2, 12, 4, 12), (20, 12, 22, 12),
                (4.93, 19.07, 6.34, 17.66), (17.66, 6.34, 19.07, 4.93),
            ]
            for (x1, y1, x2, y2) in rays {
                p.move(to: NSPoint(x: x1, y: y1))
                p.line(to: NSPoint(x: x2, y: y2))
            }
            p.stroke()
        case .moon:
            p.move(to: NSPoint(x: 21, y: 12.79))
            p.curve(to: NSPoint(x: 12, y: 21), controlPoint1: NSPoint(x: 20.5, y: 17.4), controlPoint2: NSPoint(x: 16.7, y: 21))
            p.curve(to: NSPoint(x: 3, y: 12), controlPoint1: NSPoint(x: 7.03, y: 21), controlPoint2: NSPoint(x: 3, y: 16.97))
            p.curve(to: NSPoint(x: 11.21, y: 3), controlPoint1: NSPoint(x: 3, y: 7.3), controlPoint2: NSPoint(x: 6.6, y: 3.5))
            p.curve(to: NSPoint(x: 13.79, y: 10.21), controlPoint1: NSPoint(x: 9.8, y: 6.1), controlPoint2: NSPoint(x: 11.2, y: 8.8))
            p.curve(to: NSPoint(x: 21, y: 12.79), controlPoint1: NSPoint(x: 16.0, y: 11.4), controlPoint2: NSPoint(x: 18.6, y: 12.6))
            p.close()
            p.stroke()
        case .monitor:
            let screen = NSBezierPath(roundedRect: NSRect(x: 2, y: 3, width: 20, height: 14), xRadius: 2, yRadius: 2)
            configure(screen, width: strokeWidth)
            screen.stroke()
            p.move(to: NSPoint(x: 8, y: 21))
            p.line(to: NSPoint(x: 16, y: 21))
            p.move(to: NSPoint(x: 12, y: 17))
            p.line(to: NSPoint(x: 12, y: 21))
            p.stroke()
        case .pin, .pinFilled:
            // 图钉：头部多边形 + 下方针杆
            let head: [(CGFloat, CGFloat)] = [(8, 3), (16, 3), (16, 9), (18.5, 12), (5.5, 12), (8, 9)]
            p.move(to: NSPoint(x: head[0].0, y: head[0].1))
            for pt in head.dropFirst() { p.line(to: NSPoint(x: pt.0, y: pt.1)) }
            p.close()
            if case .pinFilled = self { p.fill() }
            p.stroke()
            p.move(to: NSPoint(x: 12, y: 12))
            p.line(to: NSPoint(x: 12, y: 20))
            p.stroke()
        case .close:
            configure(p, width: strokeWidth)
            p.move(to: NSPoint(x: 6, y: 6))
            p.line(to: NSPoint(x: 18, y: 18))
            p.move(to: NSPoint(x: 18, y: 6))
            p.line(to: NSPoint(x: 6, y: 18))
            p.stroke()
        case .copy:
            let front = NSBezierPath(roundedRect: NSRect(x: 9, y: 9, width: 11, height: 11), xRadius: 2, yRadius: 2)
            configure(front, width: strokeWidth)
            front.stroke()
            p.move(to: NSPoint(x: 5, y: 15))
            p.line(to: NSPoint(x: 5, y: 5))
            p.curve(to: NSPoint(x: 7, y: 3), controlPoint1: NSPoint(x: 5, y: 3.9), controlPoint2: NSPoint(x: 5.9, y: 3))
            p.line(to: NSPoint(x: 17, y: 3))
            p.stroke()
        case .settings:
            // 齿轮：外圈 + 8 个宽齿 + 中孔，避免与主题太阳的细放射线混淆
            let ring = NSBezierPath(ovalIn: NSRect(x: 5.5, y: 5.5, width: 13, height: 13))
            configure(ring, width: strokeWidth)
            ring.stroke()
            let center = NSBezierPath(ovalIn: NSRect(x: 9.75, y: 9.75, width: 4.5, height: 4.5))
            configure(center, width: strokeWidth)
            center.stroke()
            for i in 0..<8 {
                let angle = CGFloat(i) * .pi / 4.0
                let tooth = NSBezierPath()
                tooth.move(to: NSPoint(x: 12 + cos(angle) * 6.2, y: 12 + sin(angle) * 6.2))
                tooth.line(to: NSPoint(x: 12 + cos(angle) * 9.8, y: 12 + sin(angle) * 9.8))
                configure(tooth, width: strokeWidth * 2.2)
                tooth.stroke()
            }
            p.stroke()
        case .trash:
            p.move(to: NSPoint(x: 3, y: 6))
            p.line(to: NSPoint(x: 21, y: 6))
            p.move(to: NSPoint(x: 8, y: 6))
            p.line(to: NSPoint(x: 8, y: 4))
            p.line(to: NSPoint(x: 16, y: 4))
            p.line(to: NSPoint(x: 16, y: 6))
            p.move(to: NSPoint(x: 19, y: 6))
            p.line(to: NSPoint(x: 18, y: 20))
            p.line(to: NSPoint(x: 6, y: 20))
            p.line(to: NSPoint(x: 5, y: 6))
            p.stroke()
        }
    }
}
