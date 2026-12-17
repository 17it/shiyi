import Cocoa

/// 用户选择的主题模式
enum ThemeMode: String, Codable, CaseIterable {
    case light
    case dark
    case system
}

/// 实际生效的主题
enum EffectiveTheme: String {
    case light
    case dark
}

/// 一套主题用到的全部颜色
struct ThemePalette {
    let effective: EffectiveTheme
    let panel: NSColor
    let sidebar: NSColor
    let elevated: NSColor
    let hover: NSColor
    let active: NSColor
    let input: NSColor
    let code: NSColor
    let borderSubtle: NSColor
    let borderStrong: NSColor
    let textPrimary: NSColor
    let textSecondary: NSColor
    let textMuted: NSColor
    let accent: NSColor
    let accentSoft: NSColor
    let accentBorder: NSColor
    let kbdBg: NSColor
    let kbdBorder: NSColor
    let success: NSColor
    let successSoft: NSColor
    let successBorder: NSColor
    let danger: NSColor
    let dangerSoft: NSColor
    let dangerBorder: NSColor
    let warning: NSColor
    let warningSoft: NSColor
    let warningBorder: NSColor
    let vermilion: NSColor
    let vermilionSoft: NSColor
    let vermilionBorder: NSColor

    static let dark = ThemePalette(
        effective: .dark,
        panel: NSColor(hex: 0x13161c),
        sidebar: NSColor(hex: 0x101319),
        elevated: NSColor(hex: 0x1a1f28),
        hover: NSColor(white: 1, alpha: 0.05),
        active: NSColor(hex: 0x5b7cfa, alpha: 0.16),
        input: NSColor(hex: 0x181c24),
        code: NSColor(hex: 0x0e1116),
        borderSubtle: NSColor(white: 1, alpha: 0.075),
        borderStrong: NSColor(white: 1, alpha: 0.14),
        textPrimary: NSColor(hex: 0xf1f4f9),
        textSecondary: NSColor(hex: 0x98a2b3),
        textMuted: NSColor(hex: 0x667085),
        accent: NSColor(hex: 0x5b7cfa),
        accentSoft: NSColor(hex: 0x5b7cfa, alpha: 0.16),
        accentBorder: NSColor(hex: 0x5b7cfa, alpha: 0.42),
        kbdBg: NSColor(white: 1, alpha: 0.07),
        kbdBorder: NSColor(white: 1, alpha: 0.12),
        success: NSColor(hex: 0x34d399),
        successSoft: NSColor(hex: 0x10b981, alpha: 0.14),
        successBorder: NSColor(hex: 0x10b981, alpha: 0.32),
        danger: NSColor(hex: 0xf87171),
        dangerSoft: NSColor(hex: 0xef4444, alpha: 0.14),
        dangerBorder: NSColor(hex: 0xef4444, alpha: 0.35),
        warning: NSColor(hex: 0xfbbf24),
        warningSoft: NSColor(hex: 0xf59e0b, alpha: 0.15),
        warningBorder: NSColor(hex: 0xf59e0b, alpha: 0.35),
        vermilion: NSColor(hex: 0xff8787),
        vermilionSoft: NSColor(hex: 0xff8787, alpha: 0.14),
        vermilionBorder: NSColor(hex: 0xff8787, alpha: 0.38)
    )

    static let light = ThemePalette(
        effective: .light,
        panel: NSColor(hex: 0xffffff),
        sidebar: NSColor(hex: 0xf6f8fc),
        elevated: NSColor(hex: 0xffffff),
        hover: NSColor(hex: 0x0f172a, alpha: 0.045),
        active: NSColor(hex: 0x3566ff, alpha: 0.11),
        input: NSColor(hex: 0xf1f4f9),
        code: NSColor(hex: 0xf6f8fb),
        borderSubtle: NSColor(hex: 0x0f172a, alpha: 0.08),
        borderStrong: NSColor(hex: 0x0f172a, alpha: 0.16),
        textPrimary: NSColor(hex: 0x101828),
        textSecondary: NSColor(hex: 0x475467),
        textMuted: NSColor(hex: 0x98a2b3),
        accent: NSColor(hex: 0x3566ff),
        accentSoft: NSColor(hex: 0x3566ff, alpha: 0.12),
        accentBorder: NSColor(hex: 0x3566ff, alpha: 0.35),
        kbdBg: NSColor(hex: 0xeef2f8),
        kbdBorder: NSColor(hex: 0x0f172a, alpha: 0.12),
        success: NSColor(hex: 0x059669),
        successSoft: NSColor(hex: 0xdcfce7),
        successBorder: NSColor(hex: 0xa7f3d0),
        danger: NSColor(hex: 0xdc2626),
        dangerSoft: NSColor(hex: 0xfee2e2),
        dangerBorder: NSColor(hex: 0xfecaca),
        warning: NSColor(hex: 0xd97706),
        warningSoft: NSColor(hex: 0xfef3c7),
        warningBorder: NSColor(hex: 0xfde68a),
        vermilion: NSColor(hex: 0xc92a2a),
        vermilionSoft: NSColor(hex: 0xc92a2a, alpha: 0.08),
        vermilionBorder: NSColor(hex: 0xc92a2a, alpha: 0.30)
    )

    /// 各记录类型对应的底色与前景色
    func typeColors(for kind: ClipKind?) -> (bg: NSColor, fg: NSColor) {
        switch (effective, kind) {
        case (.dark, .none):
            return (accentSoft, accent)
        case (.light, .none):
            return (accentSoft, accent)
        case (.dark, .some(.text)):
            return (NSColor(hex: 0x5b7cfa, alpha: 0.15), NSColor(hex: 0x7c9aff))
        case (.light, .some(.text)):
            return (NSColor(hex: 0xe8efff), NSColor(hex: 0x3566ff))
        case (.dark, .some(.image)):
            return (NSColor(hex: 0x38bdf8, alpha: 0.15), NSColor(hex: 0x38bdf8))
        case (.light, .some(.image)):
            return (NSColor(hex: 0xe0f2fe), NSColor(hex: 0x0284c7))
        case (.dark, .some(.file)):
            return (NSColor(hex: 0xf59e0b, alpha: 0.15), NSColor(hex: 0xfbbf24))
        case (.light, .some(.file)):
            return (NSColor(hex: 0xfef3c7), NSColor(hex: 0xd97706))
        case (.dark, .some(.link)):
            return (NSColor(hex: 0x10b981, alpha: 0.15), NSColor(hex: 0x34d399))
        case (.light, .some(.link)):
            return (NSColor(hex: 0xdcfce7), NSColor(hex: 0x059669))
        case (.dark, .some(.email)):
            return (NSColor(hex: 0xec4899, alpha: 0.15), NSColor(hex: 0xf472b6))
        case (.light, .some(.email)):
            return (NSColor(hex: 0xfce7f3), NSColor(hex: 0xdb2777))
        case (.dark, .some(.color)):
            return (NSColor(hex: 0xf43f5e, alpha: 0.15), NSColor(hex: 0xfb7185))
        case (.light, .some(.color)):
            return (NSColor(hex: 0xffe4e6), NSColor(hex: 0xe11d48))
        case (.dark, .some(.other)):
            return (NSColor(hex: 0xa855f7, alpha: 0.15), NSColor(hex: 0xc084fc))
        case (.light, .some(.other)):
            return (NSColor(hex: 0xf3e8ff), NSColor(hex: 0x9333ea))
        }
    }
}

/// 主题状态：模式持久化、跟随系统切换、变更通知
final class ThemeStore {
    private static let storageKey = "shiyi_theme_mode"
    private let defaults: UserDefaults
    var onChange: (() -> Void)?
    private var appearanceObservation: NSKeyValueObservation?
    private var distributedObserver: NSObjectProtocol?

    var mode: ThemeMode {
        get {
            guard let raw = defaults.string(forKey: Self.storageKey),
                  let mode = ThemeMode(rawValue: raw) else {
                return .system
            }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.storageKey)
            applyToApplication()
            onChange?()
        }
    }

    var systemIsDark: Bool {
        if let app = NSApp {
            let prev = app.appearance
            if mode == .system {
                return app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            }
            _ = prev
        }
        return UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    var effectiveTheme: EffectiveTheme {
        switch mode {
        case .light: return .light
        case .dark: return .dark
        case .system: return systemIsDark ? .dark : .light
        }
    }

    var palette: ThemePalette {
        effectiveTheme == .dark ? .dark : .light
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 监听系统外观变化，跟随系统时通知刷新
    func startObservingSystem() {
        applyToApplication()
        appearanceObservation = NSApp?.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            guard let self, self.mode == .system else { return }
            DispatchQueue.main.async { self.onChange?() }
        }
        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.mode == .system else { return }
            self.applyToApplication()
            self.onChange?()
        }
    }

    /// 把主题模式应用到应用外观
    func applyToApplication() {
        guard let app = NSApp else { return }
        switch mode {
        case .dark: app.appearance = NSAppearance(named: .darkAqua)
        case .light: app.appearance = NSAppearance(named: .aqua)
        case .system: app.appearance = nil
        }
    }

    /// 在明与暗之间切换
    func toggleLightDark() {
        mode = effectiveTheme == .dark ? .light : .dark
    }

    deinit {
        appearanceObservation?.invalidate()
        if let distributedObserver {
            DistributedNotificationCenter.default().removeObserver(distributedObserver)
        }
    }
}

/// 十六进制颜色的便捷初始化
extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xff) / 255.0
        let g = CGFloat((hex >> 8) & 0xff) / 255.0
        let b = CGFloat(hex & 0xff) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}
