import Cocoa
import Carbon

/// 应用主控制器：持有面板、列表、详情与设置窗口，负责剪贴板轮询、快捷键和全部交互调度。面板内容视图是翻转坐标系（y 轴向下）
final class Launcher: NSObject, NSApplicationDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, SettingsWindowDelegate {
    let defaults = CommandLine.arguments.contains("--render-preview") ? UserDefaults(suiteName: "shiyi.design-preview")! : .standard
    lazy var clipboard = ClipboardStore(defaults: defaults)
    lazy var hotKeyStore = HotKeyStore(defaults: defaults)
    lazy var deleteHotKeyStore = HotKeyStore(defaults: defaults, storageKey: "deleteHotKey", fallback: .deleteDefault)
    lazy var themeStore = ThemeStore(defaults: defaults)

    var clipboardResults: [ClipItem] = []
    var deletedItems: [ClipItem] = []
    private var pinnedImagePanels: [String: ImagePinPanel] = [:]

    var activeKind: ClipKind? = nil
    var clipboardTimer: Timer?
    var lastChange = NSPasteboard.general.changeCount
    var settingsController: SettingsWindowController?
    var settingsWindow: NSWindow? { settingsController?.window }

    var panel: ClipboardPanel!
    private var hasPositionedPanel = false
    private let glassView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 800, height: 548))
    private let rootView = StyledView(frame: NSRect(x: 0, y: 0, width: 800, height: 548))

    // Topbar (macOS Spotlight 风格开放式搜索栏)
    private let topbar = StyledView(frame: NSRect(x: 0, y: 0, width: 800, height: 56))
    private let topbarLine = StyledView(frame: NSRect(x: 16, y: 55.5, width: 768, height: 0.5))
    private let searchIconView = NSImageView(frame: NSRect(x: 20, y: 19, width: 18, height: 18))
    let input = NSTextField(frame: NSRect(x: 48, y: 15, width: 616, height: 26))
    private let searchKbd = StyledView(frame: NSRect(x: 672, y: 18, width: 38, height: 20))
    private let clearSearchX = HoverIconButton(frame: NSRect(x: 682, y: 16, width: 24, height: 24))
    private let searchKbdLabel = makeLabel("⌘ K", size: 10.5, weight: .medium)
    private let themeBtn = HoverIconButton(frame: NSRect(x: 720, y: 14, width: 28, height: 28))
    private let settingsBtn = HoverIconButton(frame: NSRect(x: 756, y: 14, width: 28, height: 28))
    private var popoverClickMonitor: Any?

    // Category Filter Pill Bar (横向胶囊分类栏，类 macOS 应用程序弹框)
    private let categoryBar = FlippedView(frame: NSRect(x: 0, y: 56, width: 800, height: 42))
    private let categoryLine = StyledView(frame: NSRect(x: 16, y: 41.5, width: 768, height: 0.5))
    private var categoryPills: [(kind: ClipKind?, title: String, button: PillButton)] = []

    // Main Split
    private let sidebar = StyledView(frame: NSRect(x: 0, y: 98, width: 268, height: 410))
    private let sidebarDivider = StyledView(frame: NSRect(x: 267.5, y: 8, width: 0.5, height: 394))
    private let listHeaderTitle = makeLabel("全部记录", size: 10.5, weight: .semibold)
    private let countLabel = makeLabel("0 条", size: 10.5, weight: .medium)
    private let listScroll = NSScrollView(frame: NSRect(x: 8, y: 30, width: 252, height: 374))
    let table = HistoryTableView()
    // 列表空状态：图标 + 主文案 + 副文案 + 清空搜索，成一组居中
    private let emptyIcon = NSImageView(frame: NSRect(x: 119, y: 132, width: 30, height: 30))
    private var emptyIconKind: VectorIcon = .search
    private let emptyMain = makeLabel("", size: 12.5, weight: .medium)
    private let emptySub = makeLabel("", size: 10.5, weight: .regular)
    private let clearSearchBtn = PillButton(frame: NSRect(x: 84, y: 218, width: 100, height: 26))

    // Detail Pane
    private let detailPane = StyledView(frame: NSRect(x: 268, y: 98, width: 532, height: 410))
    private let detailHeader = StyledView(frame: NSRect(x: 0, y: 0, width: 532, height: 58))
    private let detailHeaderLine = StyledView(frame: NSRect(x: 14, y: 57.5, width: 504, height: 0.5))
    private let detailBadgesWrap = FlippedView(frame: NSRect(x: 14, y: 9, width: 410, height: 18))
    private let detailTitle = makeLabel("", size: 14.5, weight: .semibold)
    private let pinBtn = HoverIconButton(frame: NSRect(x: 422, y: 12, width: 28, height: 28))
    private let quickCopyBtn = HoverIconButton(frame: NSRect(x: 456, y: 12, width: 28, height: 28))
    private let screenPinBtn = HoverIconButton(frame: NSRect(x: 490, y: 12, width: 28, height: 28))

    private let previewCard = StyledView(frame: NSRect(x: 14, y: 66, width: 504, height: 336))
    private let previewScroll = NSScrollView(frame: NSRect(x: 1, y: 1, width: 502, height: 334))
    private let preview = NSTextView()
    private let previewImage = ClickableImageView(frame: NSRect(x: 14, y: 14, width: 476, height: 308))
    private let colorSwatch = StyledView(frame: NSRect(x: 14, y: 294, width: 28, height: 28))
    private let previewTagPill = StyledView(frame: .zero)
    private let previewTagLabel = makeLabel("纯文本", size: 9.5, weight: .medium)


    // Footer
    private let footer = StyledView(frame: NSRect(x: 0, y: 508, width: 800, height: 40))
    private let footerLine = StyledView(frame: NSRect(x: 16, y: 0, width: 768, height: 0.5))
    private let brandLogo = StyledView(frame: NSRect(x: 16, y: 10.5, width: 19, height: 19))
    private let brandText = makeLabel("拾遗", size: 11.5, weight: .semibold)
    private let shortcutsWrap = FlippedView(frame: NSRect(x: 140, y: 10, width: 420, height: 20))
    private var kbdChips: [(pill: StyledView, label: NSTextField)] = []
    private var shortcutTexts: [NSTextField] = []
    private let warningLabel = makeLabel("", size: 10.5, weight: .medium)
    let copyButton = PillButton(frame: NSRect(x: 688, y: 7, width: 96, height: 26))
    private let shortcutBtn = PillButton(frame: NSRect(x: 576, y: 7, width: 102, height: 26))
    private var shortcutPopover: ShortcutPopoverView?

    var hotKey: EventHotKeyRef?
    var hotKeyRegistrationFailed = false
    // 强引用保住 NSRunningApplication 实例（NSWorkspace 可能提前释放后台应用的实例，weak 会被意外置 nil）
    var previousApp: NSRunningApplication?
    var workspaceObserver: Any?
    var keyMonitor: Any?
    var hasPromptedAccessibility = false
    var menuItem: NSStatusItem!
    var openMenuItem: NSMenuItem!

    var clipboardStore: ClipboardStore { clipboard }
    var isHotKeyRegistrationFailed: Bool { hotKeyRegistrationFailed }

    /// 启动入口：构建面板与状态栏、注册热键、开始轮询，然后显示面板
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        themeStore.onChange = { [weak self] in
            self?.applyTheme()
            self?.settingsController?.applyTheme()
        }
        themeStore.startObservingSystem()

        setupPanel()
        setupStatusBar()
        installHotKeyHandler()
        installPanelKeyMonitor()
        applyTheme()

        if CommandLine.arguments.contains("--render-preview") {
            runPreviewCapture()
            return
        }

        let registered = registerHotKey(hotKeyStore.shortcut)
        clipboard.onOCRUpdated = { [weak self] in
            guard let self, self.panel.isVisible,
                  !self.input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            self.filter()
        }
        clipboard.prewarmPinyin()
        clipboard.prewarmImageOCR()
        observeWorkspaceActivation()
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in self?.pollClipboard() }
        filter()
        let launchSource = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        if launchSource != keyAELaunchedAsLogInItem {
            show()
        }
        if !registered {
            showFooterWarning("快捷键 \(hotKeyStore.shortcut.displayString) 被占用，可在设置中修改")
        }
    }

    /// 构建悬浮面板，以及顶栏、分类胶囊栏、列表与详情、底栏；支持拖拽移动、边缘缩放，并在失去焦点时自动收起
    private func setupPanel() {
        // nonactivatingPanel：呼出面板时不激活本应用——不抢焦点、不进 ⌘Tab 列表、无激活节流
        panel = ClipboardPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 548), styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        panel.minSize = NSSize(width: 680, height: 440)
        panel.maxSize = NSSize(width: 1400, height: 960)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.title = "拾遗"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.onCancel = { [weak self] in self?.handleEscape() }
        // 点击面板外（焦点转移到其他应用/窗口）时自动收起，与 Esc 行为一致
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.panel.isVisible, !self.panel.isViewingImage else { return }
            self.closeShortcutPopover()
            self.panel.orderOut(nil)
        }
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResizeNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            self?.layoutPanelContent()
        }

        // macOS 原生毛玻璃弹框底座：用 maskImage 精准裁切四角，避免无边框窗口四角露白
        glassView.material = .hudWindow
        glassView.blendingMode = .behindWindow
        glassView.state = .active
        glassView.autoresizingMask = [.width, .height]
        glassView.maskImage = makeRoundedGlassMask(cornerRadius: 24)
        glassView.wantsLayer = true
        glassView.layer?.cornerRadius = 24
        glassView.layer?.cornerCurve = .continuous
        glassView.layer?.masksToBounds = true

        rootView.autoresizingMask = [.width, .height]
        rootView.cornerRadius = 24
        rootView.borderWidth = 1
        rootView.wantsLayer = true
        rootView.layer?.masksToBounds = true
        glassView.addSubview(rootView)
        panel.contentView = glassView

        setupTopbar()
        setupCategoryBar()
        setupMainSplit()
        setupFooter()
        layoutPanelContent()
    }

    /// 响应窗口缩放，重新布局顶栏、分类胶囊栏、侧栏、详情区与底栏
    private func layoutPanelContent() {
        let w = max(680, glassView.bounds.width)
        let h = max(440, glassView.bounds.height)
        rootView.frame = NSRect(x: 0, y: 0, width: w, height: h)

        // Topbar
        topbar.frame = NSRect(x: 0, y: 0, width: w, height: 56)
        topbarLine.frame = NSRect(x: 16, y: 55.5, width: w - 32, height: 0.5)
        settingsBtn.frame = NSRect(x: w - 44, y: 14, width: 28, height: 28)
        themeBtn.frame = NSRect(x: w - 80, y: 14, width: 28, height: 28)
        searchKbd.frame = NSRect(x: w - 128, y: 18, width: 38, height: 20)
        clearSearchX.frame = NSRect(x: w - 118, y: 16, width: 24, height: 24)
        input.frame = NSRect(x: 48, y: 15, width: max(120, w - 184), height: 26)

        // Category Bar
        categoryBar.frame = NSRect(x: 0, y: 56, width: w, height: 42)
        categoryLine.frame = NSRect(x: 16, y: 41.5, width: w - 32, height: 0.5)
        if !categoryPills.isEmpty {
            let inset: CGFloat = 16
            let gap: CGFloat = 8
            let count = CGFloat(categoryPills.count)
            let pillW = floor((w - inset * 2 - gap * (count - 1)) / count)
            for (index, entry) in categoryPills.enumerated() {
                let x = inset + CGFloat(index) * (pillW + gap)
                entry.button.frame = NSRect(x: x, y: 7, width: pillW, height: 28)
            }
        }

        // Main Split
        let splitH = max(200, h - 98 - 40)
        let sidebarW = min(320, max(240, floor(w * 0.335)))
        let detailW = w - sidebarW

        sidebar.frame = NSRect(x: 0, y: 98, width: sidebarW, height: splitH)
        sidebarDivider.frame = NSRect(x: sidebarW - 0.5, y: 8, width: 0.5, height: max(0, splitH - 16))
        listHeaderTitle.frame = NSRect(x: 16, y: 10, width: 120, height: 14)
        countLabel.frame = NSRect(x: sidebarW - 94, y: 10, width: 80, height: 14)
        listScroll.frame = NSRect(x: 8, y: 30, width: sidebarW - 16, height: max(0, splitH - 36))
        if let col = table.tableColumns.first {
            col.width = max(200, listScroll.bounds.width - 2)
        }
        table.sizeLastColumnToFit()

        let emptyCenterY = max(80, (splitH - 110) / 2)
        emptyIcon.frame = NSRect(x: (sidebarW - 30) / 2, y: emptyCenterY, width: 30, height: 30)
        emptyMain.frame = NSRect(x: 16, y: emptyCenterY + 38, width: sidebarW - 32, height: 17)
        emptySub.frame = NSRect(x: 18, y: emptyCenterY + 58, width: sidebarW - 36, height: 16)
        let clearW = clearSearchBtn.frame.width
        clearSearchBtn.frame = NSRect(x: (sidebarW - clearW) / 2, y: emptyCenterY + 86, width: clearW, height: 26)

        detailPane.frame = NSRect(x: sidebarW, y: 98, width: detailW, height: splitH)
        detailHeader.frame = NSRect(x: 0, y: 0, width: detailW, height: 58)
        layoutDetailHeader()

        let cardW = max(200, detailW - 28)
        let cardH = max(120, splitH - 74)
        previewCard.frame = NSRect(x: 14, y: 66, width: cardW, height: cardH)
        previewScroll.frame = NSRect(x: 1, y: 1, width: cardW - 2, height: cardH - 2)
        preview.frame = NSRect(x: 0, y: 0, width: cardW - 2, height: max(cardH - 2, preview.frame.height))
        previewImage.frame = NSRect(x: 14, y: 14, width: max(40, cardW - 28), height: max(40, cardH - 28))
        colorSwatch.frame = NSRect(x: 14, y: max(14, cardH - 42), width: 28, height: 28)
        layoutPreviewTag()

        // Footer
        footer.frame = NSRect(x: 0, y: h - 40, width: w, height: 40)
        footerLine.frame = NSRect(x: 16, y: 0, width: w - 32, height: 0.5)
        copyButton.frame = NSRect(x: w - 112, y: 7, width: 96, height: 26)
        shortcutBtn.frame = NSRect(x: w - 224, y: 7, width: 102, height: 26)
        warningLabel.frame = NSRect(x: 90, y: 12, width: max(160, w - 330), height: 16)

        if let popover = shortcutPopover {
            popover.frame.origin = NSPoint(x: w - popover.frame.width - 16, y: h - 46 - popover.frame.height)
        }
        panel.invalidateShadow()
    }

    /// 顶栏：macOS 开放式搜索栏（大字号无框输入）+ 右侧圆形主题与设置按钮
    private func setupTopbar() {
        rootView.addSubview(topbar)
        topbar.addSubview(topbarLine)
        topbar.addSubview(searchIconView)

        input.placeholderString = "搜索剪贴板历史..."
        input.font = .systemFont(ofSize: 17, weight: .regular)
        input.isBordered = false
        input.focusRingType = .none
        input.drawsBackground = false
        input.delegate = self
        topbar.addSubview(input)

        searchKbd.cornerRadius = 6
        searchKbd.borderWidth = 0.75
        searchKbdLabel.frame = NSRect(x: 0, y: 3, width: 38, height: 14)
        searchKbdLabel.alignment = .center
        searchKbd.addSubview(searchKbdLabel)
        topbar.addSubview(searchKbd)

        clearSearchX.cornerRadius = 12
        clearSearchX.borderWidth = 0
        clearSearchX.icon = .close
        clearSearchX.iconSize = 10
        clearSearchX.toolTip = "清空搜索"
        clearSearchX.isHidden = true
        clearSearchX.onClick = { [weak self] in
            _ = self?.input.abortEditing()   // 废弃字段编辑器中的编辑副本，显示立即清空
            self?.input.stringValue = ""
            self?.filter()
            self?.panel.makeFirstResponder(self?.input)
        }
        topbar.addSubview(clearSearchX)

        themeBtn.cornerRadius = 14
        themeBtn.borderWidth = 0.75
        themeBtn.icon = .moon
        themeBtn.iconSize = 13
        themeBtn.toolTip = "切换明暗主题"
        themeBtn.onClick = { [weak self] in self?.themeStore.toggleLightDark() }
        topbar.addSubview(themeBtn)

        settingsBtn.cornerRadius = 14
        settingsBtn.borderWidth = 0.75
        settingsBtn.icon = .settings
        settingsBtn.iconSize = 13
        settingsBtn.toolTip = "设置"
        settingsBtn.onClick = { [weak self] in self?.openSettings() }
        topbar.addSubview(settingsBtn)
    }

    /// 分类胶囊栏：仿 macOS 应用程序弹框的横向圆润胶囊筛选条
    private func setupCategoryBar() {
        rootView.addSubview(categoryBar)
        categoryBar.addSubview(categoryLine)

        let specs: [(ClipKind?, String)] = [(nil, "全部")] + ClipKind.allCases.map { ($0, $0.rawValue) }
        for (kind, title) in specs {
            let btn = PillButton(frame: .zero)
            btn.cornerRadius = 14
            btn.borderWidth = 0.75
            btn.label.stringValue = title
            btn.label.font = .systemFont(ofSize: 12, weight: .medium)
            btn.onClick = { [weak self] in self?.selectFilterKind(kind) }
            categoryBar.addSubview(btn)
            categoryPills.append((kind: kind, title: title, button: btn))
        }
    }

    /// 刷新分类胶囊的选中态、主题配色与数量提示
    private func refreshCategoryPills() {
        let p = themeStore.palette
        for entry in categoryPills {
            let isSelected = entry.kind == activeKind
            let count = clipboard.count(for: entry.kind)
            entry.button.toolTip = "\(entry.title)（\(count) 条）"
            entry.button.label.font = .systemFont(ofSize: 12, weight: isSelected ? .semibold : .medium)
            if isSelected {
                entry.button.normalFill = p.pillActiveFill
                entry.button.hoverFill = p.pillActiveFill
                entry.button.normalBorder = p.effective == .light ? p.accentBorder : p.borderStrong
                entry.button.hoverBorder = p.effective == .light ? p.accentBorder : p.borderStrong
                let activeText: NSColor = p.effective == .light ? p.accent : .white
                entry.button.normalTextColor = activeText
                entry.button.hoverTextColor = activeText
                entry.button.glowColor = p.effective == .light ? NSColor(white: 0, alpha: 0.08) : nil
                entry.button.glowWidth = p.effective == .light ? 3 : 0
            } else {
                entry.button.normalFill = p.pillFill
                entry.button.hoverFill = p.pillHoverFill
                entry.button.normalBorder = p.pillBorder
                entry.button.hoverBorder = p.borderStrong
                entry.button.normalTextColor = p.textSecondary
                entry.button.hoverTextColor = p.textPrimary
                entry.button.glowColor = nil
                entry.button.glowWidth = 0
            }
            entry.button.applyVisualState()
        }
    }

    /// 左侧列表与右侧详情：表头、空状态、预览卡与操作按钮
    private func setupMainSplit() {
        rootView.addSubview(sidebar)
        sidebar.addSubview(sidebarDivider)

        listHeaderTitle.frame = NSRect(x: 16, y: 10, width: 120, height: 14)
        sidebar.addSubview(listHeaderTitle)
        countLabel.frame = NSRect(x: 174, y: 10, width: 80, height: 14)
        countLabel.alignment = .right
        sidebar.addSubview(countLabel)

        listScroll.hasVerticalScroller = true
        listScroll.autohidesScrollers = true
        listScroll.drawsBackground = false
        listScroll.borderType = .noBorder
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("clipboard"))
        column.width = 250
        table.addTableColumn(column)
        table.style = .plain
        table.headerView = nil
        table.backgroundColor = .clear
        table.intercellSpacing = NSSize(width: 0, height: 2)
        table.rowHeight = 46
        table.focusRingType = .none
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.doubleAction = #selector(launch)
        table.onConfirm = { [weak self] in self?.launch() }
        table.onEscape = { [weak self] in self?.handleEscape() }
        listScroll.documentView = table
        table.sizeLastColumnToFit()
        sidebar.addSubview(listScroll)

        updateEmptyIcon()
        emptyMain.alignment = .center
        emptyMain.frame = NSRect(x: 20, y: 170, width: 228, height: 17)
        emptySub.alignment = .center
        emptySub.lineBreakMode = .byTruncatingTail
        emptySub.frame = NSRect(x: 22, y: 190, width: 224, height: 16)

        clearSearchBtn.cornerRadius = 13
        clearSearchBtn.icon = .close
        clearSearchBtn.iconSize = 10
        clearSearchBtn.borderWidth = 0.75
        clearSearchBtn.label.stringValue = "清空搜索"
        clearSearchBtn.label.font = .systemFont(ofSize: 10.5, weight: .medium)
        // 宽度随文字自适应并在侧栏居中
        let clearW = ceil(clearSearchBtn.label.fittingSize.width) + 10 + 5 + 22
        clearSearchBtn.frame = NSRect(x: (268 - clearW) / 2, y: 218, width: clearW, height: 26)
        clearSearchBtn.onClick = { [weak self] in
            _ = self?.input.abortEditing()   // 同上
            self?.input.stringValue = ""
            self?.filter()
            self?.panel.makeFirstResponder(self?.input)
        }
        for view in [emptyIcon, emptyMain, emptySub, clearSearchBtn] { sidebar.addSubview(view) }

        rootView.addSubview(detailPane)
        detailPane.addSubview(detailHeader)
        detailHeader.addSubview(detailHeaderLine)
        detailHeader.addSubview(detailBadgesWrap)
        detailTitle.frame = NSRect(x: 14, y: 31, width: 410, height: 20)
        detailHeader.addSubview(detailTitle)

        screenPinBtn.cornerRadius = 14
        screenPinBtn.borderWidth = 0.75
        screenPinBtn.icon = .monitor
        screenPinBtn.iconSize = 13
        screenPinBtn.isHidden = true
        screenPinBtn.onClick = { [weak self] in self?.pinSelectedImage() }
        detailHeader.addSubview(screenPinBtn)

        pinBtn.cornerRadius = 14
        pinBtn.borderWidth = 0.75
        pinBtn.icon = .pin
        pinBtn.iconSize = 13
        pinBtn.toolTip = "置顶（⌘P）"
        pinBtn.onClick = { [weak self] in self?.toggleCurrentPin() }
        detailHeader.addSubview(pinBtn)

        quickCopyBtn.cornerRadius = 14
        quickCopyBtn.borderWidth = 0.75
        quickCopyBtn.icon = .copy
        quickCopyBtn.iconSize = 13
        quickCopyBtn.toolTip = "仅复制"
        quickCopyBtn.onClick = { [weak self] in self?.copyCurrentOnly() }
        detailHeader.addSubview(quickCopyBtn)

        previewCard.cornerRadius = 14
        previewCard.borderWidth = 0.75
        previewScroll.hasVerticalScroller = true
        previewScroll.autohidesScrollers = true
        previewScroll.drawsBackground = false
        preview.isEditable = false
        preview.isSelectable = true
        preview.drawsBackground = false
        preview.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        preview.textContainerInset = NSSize(width: 14, height: 14)
        preview.isVerticallyResizable = true
        preview.autoresizingMask = [.width]
        preview.textContainer?.widthTracksTextView = true
        previewScroll.documentView = preview
        previewCard.addSubview(previewScroll)

        previewImage.toolTip = "点击快速查看"
        previewImage.onClick = { [weak self] in
            guard let self, let image = self.previewImage.image else { return }
            self.panel.showImage(image)
        }
        previewImage.imageScaling = .scaleProportionallyUpOrDown
        previewImage.isHidden = true
        previewImage.wantsLayer = true
        previewImage.layer?.cornerRadius = 10
        previewImage.layer?.cornerCurve = .continuous
        previewImage.layer?.masksToBounds = true
        previewCard.addSubview(previewImage)

        colorSwatch.cornerRadius = 8
        colorSwatch.borderWidth = 1
        colorSwatch.isHidden = true
        previewCard.addSubview(colorSwatch)

        previewTagPill.cornerRadius = 8
        previewTagLabel.frame = NSRect(x: 6, y: 1.5, width: 100, height: 12)
        previewTagPill.addSubview(previewTagLabel)
        previewCard.addSubview(previewTagPill)
        detailPane.addSubview(previewCard)
    }

    /// 底栏：品牌、常用键帽提示、快捷键面板按钮与粘贴按钮
    private func setupFooter() {
        rootView.addSubview(footer)
        footer.addSubview(footerLine)

        // 朱砂方印"拾"字：矢量绘制，19px 下依然清晰
        brandLogo.cornerRadius = 5.5
        brandLogo.fillColor = NSColor(hex: 0xc92a2a)
        let brandChar = makeLabel("拾", size: 12, weight: .bold, color: .white)
        brandChar.alignment = .center
        brandChar.frame = NSRect(x: 0, y: 2, width: 19, height: 15)
        brandLogo.addSubview(brandChar)
        footer.addSubview(brandLogo)

        brandText.frame = NSRect(x: 41, y: 12, width: 40, height: 16)
        footer.addSubview(brandText)

        footer.addSubview(shortcutsWrap)
        buildFooterShortcuts()

        warningLabel.frame = NSRect(x: 90, y: 12, width: 450, height: 16)
        warningLabel.alignment = .center
        warningLabel.isHidden = true
        footer.addSubview(warningLabel)

        copyButton.cornerRadius = 13
        copyButton.label.stringValue = "粘贴内容 ↵"
        copyButton.label.font = .systemFont(ofSize: 11.5, weight: .semibold)
        copyButton.wantsLayer = true
        copyButton.layer?.shadowOffset = NSSize(width: 0, height: -2)
        copyButton.layer?.shadowRadius = 6
        copyButton.onClick = { [weak self] in self?.launch() }
        footer.addSubview(copyButton)

        shortcutBtn.cornerRadius = 13
        shortcutBtn.borderWidth = 0.75
        shortcutBtn.label.stringValue = "⌘/ 快捷键"
        shortcutBtn.label.font = .systemFont(ofSize: 10.5, weight: .medium)
        shortcutBtn.onClick = { [weak self] in self?.toggleShortcutPopover() }
        footer.addSubview(shortcutBtn)
    }

    /// 底栏键帽只列最常用的两项，其余收进快捷键面板
    private func buildFooterShortcuts() {
        // 常用项只留两条，其余收进快捷键面板（footer 右侧 ⌘/ 或按钮）
        let items: [([String], String)] = [
            (["↑", "↓"], "选择"),
            (["Esc"], "收起"),
        ]
        var x: CGFloat = 68
        for (keys, desc) in items {
            for key in keys {
                let w: CGFloat = max(16, CGFloat(key.count) * 10 + 6)
                let pill = StyledView(frame: NSRect(x: x, y: 2, width: w, height: 16))
                pill.cornerRadius = 4
                pill.borderWidth = 1
                let lbl = makeLabel(key, size: 9.5, weight: .regular)
                lbl.alignment = .center
                lbl.frame = NSRect(x: 0, y: 1.5, width: w, height: 13)
                pill.addSubview(lbl)
                shortcutsWrap.addSubview(pill)
                kbdChips.append((pill, lbl))
                x += w + 3
            }
            let textLbl = makeLabel(desc, size: 10, weight: .regular)
            textLbl.frame = NSRect(x: x + 1, y: 2.5, width: 26, height: 14)
            shortcutsWrap.addSubview(textLbl)
            shortcutTexts.append(textLbl)
            x += 36
        }
    }

    /// 按当前调色板为全部控件着色；两套主题共用同一套布局尺寸
    func applyTheme() {
        let p = themeStore.palette
        glassView.appearance = NSAppearance(named: p.effective == .dark ? .darkAqua : .aqua)
        glassView.material = .hudWindow
        rootView.fillColor = p.glassOverlay
        rootView.borderColor = p.glassBorder

        topbar.fillColor = .clear
        topbarLine.fillColor = p.borderSubtle
        categoryLine.fillColor = p.borderSubtle

        searchIconView.image = VectorIcon.search.image(size: 18, tint: p.textSecondary)
        input.textColor = p.textPrimary
        if let ph = input.placeholderString {
            input.placeholderAttributedString = NSAttributedString(
                string: ph,
                attributes: [.foregroundColor: p.textMuted, .font: NSFont.systemFont(ofSize: 17, weight: .regular)]
            )
        }
        clearSearchX.normalFill = p.pillFill
        clearSearchX.hoverFill = p.pillHoverFill
        clearSearchX.normalTint = p.textSecondary
        clearSearchX.hoverTint = p.textPrimary
        searchKbd.fillColor = p.kbdBg
        searchKbd.borderColor = p.kbdBorder
        searchKbdLabel.textColor = p.textMuted

        shortcutBtn.normalFill = p.pillFill
        shortcutBtn.hoverFill = p.pillHoverFill
        shortcutBtn.normalBorder = p.pillBorder
        shortcutBtn.hoverBorder = p.borderStrong
        shortcutBtn.normalTextColor = p.textSecondary
        shortcutBtn.hoverTextColor = p.textPrimary

        themeBtn.icon = p.effective == .dark ? .moon : .sun
        themeBtn.normalFill = p.pillFill
        themeBtn.hoverFill = p.pillHoverFill
        themeBtn.normalBorder = p.pillBorder
        themeBtn.hoverBorder = p.borderStrong
        themeBtn.normalTint = p.textSecondary
        themeBtn.hoverTint = p.textPrimary

        sidebar.fillColor = .clear
        sidebarDivider.fillColor = p.borderSubtle
        listHeaderTitle.textColor = p.textMuted
        clearSearchBtn.normalFill = p.pillFill
        clearSearchBtn.hoverFill = p.pillHoverFill
        clearSearchBtn.normalBorder = p.pillBorder
        clearSearchBtn.hoverBorder = p.borderStrong
        clearSearchBtn.normalTextColor = p.textSecondary
        clearSearchBtn.hoverTextColor = p.textPrimary
        refreshScreenPinButton()
        countLabel.textColor = p.textMuted
        updateEmptyIcon()
        emptyMain.textColor = p.textSecondary
        emptySub.textColor = p.textMuted

        detailPane.fillColor = .clear
        detailHeader.fillColor = .clear
        detailHeaderLine.fillColor = p.borderSubtle
        detailTitle.textColor = p.textPrimary

        for btn in [pinBtn, quickCopyBtn, settingsBtn] {
            btn.normalFill = p.pillFill
            btn.hoverFill = p.pillHoverFill
            btn.normalBorder = p.pillBorder
            btn.hoverBorder = p.borderStrong
            btn.normalTint = p.textSecondary
            btn.hoverTint = p.textPrimary
        }

        previewCard.fillColor = p.cardGlassFill
        previewCard.borderColor = p.borderSubtle
        // 暗色模式下给白色截图一个深色底，避免刺眼
        previewImage.layer?.backgroundColor = p.effective == .dark
            ? NSColor(calibratedWhite: 0.16, alpha: 1).cgColor
            : NSColor.clear.cgColor
        preview.textColor = p.textPrimary
        previewTagPill.fillColor = p.hover
        previewTagLabel.textColor = p.textMuted

        footer.fillColor = .clear
        footerLine.fillColor = p.borderSubtle
        brandText.textColor = p.textPrimary
        warningLabel.textColor = p.warning

        for (pill, lbl) in kbdChips {
            pill.fillColor = p.kbdBg
            pill.borderColor = p.kbdBorder
            lbl.textColor = p.textSecondary
        }
        for lbl in shortcutTexts { lbl.textColor = p.textMuted }

        copyButton.normalFill = p.accent
        copyButton.hoverFill = p.accent.blended(withFraction: 0.12, of: .white) ?? p.accent
        copyButton.normalTextColor = .white
        copyButton.hoverTextColor = .white
        copyButton.layer?.shadowColor = p.accent.cgColor
        copyButton.layer?.shadowOpacity = p.effective == .dark ? 0.35 : 0.22

        refreshCategoryPills()
        let selectedRow = table.selectedRow
        table.reloadData()
        if selectedRow >= 0 && selectedRow < clipboardResults.count {
            table.selectRowIndexes(IndexSet(integer: selectedRow), byExtendingSelection: false)
        }
        updatePreview()
    }

    /// 菜单栏图标与菜单项（打开、设置、退出）
    private func setupStatusBar() {
        menuItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let iconURL = Bundle.main.url(forResource: "icon", withExtension: "svg"),
           let iconImage = NSImage(contentsOf: iconURL) {
            iconImage.size = NSSize(width: 18, height: 18)
            iconImage.isTemplate = true
            menuItem.button?.image = iconImage
        } else {
            menuItem.button?.title = "拾遗"
        }
        menuItem.button?.toolTip = "拾遗"
        menuItem.button?.setAccessibilityLabel("拾遗")

        let menu = NSMenu()
        openMenuItem = NSMenuItem(title: "打开拾遗  \(hotKeyStore.shortcut.displayString)", action: #selector(toggle), keyEquivalent: "")
        openMenuItem.target = self
        menu.addItem(openMenuItem)
        menu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出", action: #selector(quit), keyEquivalent: "q").target = self
        menuItem.menu = menu
    }

    /// 接收 Carbon 全局热键事件并切换面板显示
    private func installHotKeyHandler() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            Unmanaged<Launcher>.fromOpaque(context).takeUnretainedValue().toggle()
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// 面板内快捷键：⌘K 聚焦搜索、⌘P 置顶、⌘Z 撤销删除、⌥↵ 纯文本粘贴、⇧⌘P 贴屏、⌘/ 快捷键面板、⌃X 删除
    private func installPanelKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.window is ImageViewerPanel && (event.keyCode == 53 || event.keyCode == 49),
               event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                self.panel.dismissImage()
                self.panel.makeKeyAndOrderFront(nil)
                return nil
            }
            guard self.panel.isKeyWindow else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "k" {
                self.panel.makeFirstResponder(self.input)
                self.updateSearchFocusRing(focused: true)
                return nil
            }
            if mods == [.command], event.charactersIgnoringModifiers?.lowercased() == "p" {
                self.toggleCurrentPin()
                return nil
            }
            if mods == [.command], event.charactersIgnoringModifiers?.lowercased() == "z" {
                self.undoDelete()
                return nil
            }
            if mods == [.option], event.keyCode == UInt16(kVK_Return) {
                self.pasteSelected(plainText: true)
                return nil
            }
            if mods == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "p" {
                self.pinSelectedImage()
                return nil
            }
            if mods == [.command], event.charactersIgnoringModifiers == "/" {
                self.toggleShortcutPopover()
                return nil
            }
            if HotKeyShortcut.from(event: event) == self.deleteHotKeyStore.shortcut {
                self.deleteSelected()
                return nil
            }
            return event
        }
    }

    /// 记录最近一次的前台应用，粘贴时回到该应用
    private func observeWorkspaceActivation() {
        if let front = NSWorkspace.shared.frontmostApplication, AutoPaster.shouldTrack(processIdentifier: front.processIdentifier) {
            previousApp = front
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  AutoPaster.shouldTrack(processIdentifier: app.processIdentifier) else { return }
            self?.previousApp = app
        }
    }

    /// 监听点击：落在弹层和触发按钮之外时关闭弹层
    private func installPopoverMonitor() {
        if let popoverClickMonitor { NSEvent.removeMonitor(popoverClickMonitor) }
        popoverClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let popover = self.shortcutPopover else { return event }
            let pt = self.rootView.convert(event.locationInWindow, from: nil)
            if !popover.frame.contains(pt) && !self.shortcutBtn.frame.contains(pt) {
                self.closeShortcutPopover()
            }
            return event
        }
    }

    /// 打开或关闭快捷键速查面板（锚在底栏上方）
    private func toggleShortcutPopover() {
        if shortcutPopover != nil {
            closeShortcutPopover()
        } else {
            let popover = ShortcutPopoverView(palette: themeStore.palette, deleteKeyDisplay: deleteHotKeyStore.shortcut.displayString)
            // 翻转坐标系：y 从顶部起算，锚在底栏上方
            popover.frame = NSRect(x: rootView.bounds.width - popover.frame.width - 16, y: rootView.bounds.height - 46 - popover.frame.height, width: popover.frame.width, height: popover.frame.height)
            rootView.addSubview(popover)
            shortcutPopover = popover
            installPopoverMonitor()
        }
    }

    /// 关闭快捷键面板并移除点击监听
    private func closeShortcutPopover() {
        shortcutPopover?.removeFromSuperview()
        shortcutPopover = nil
        if let monitor = popoverClickMonitor {
            NSEvent.removeMonitor(monitor)
            popoverClickMonitor = nil
        }
    }

    /// 切换类型筛选并刷新列表
    func selectFilterKind(_ kind: ClipKind?) {
        activeKind = kind
        listHeaderTitle.stringValue = kind?.rawValue ?? "全部记录"
        filter()
    }

    /// 列表的核心刷新：按搜索词与类型筛选，尽量保持选中项，并更新计数、空状态与按钮可用性
    func filter() {
        let selectedFingerprint = clipboardResults.indices.contains(table.selectedRow) ? clipboardResults[table.selectedRow].fingerprint : nil
        let query = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        clipboardResults = clipboard.search(query, kind: activeKind)
        table.reloadData()
        if let selectedFingerprint, let idx = clipboardResults.firstIndex(where: { $0.fingerprint == selectedFingerprint }) {
            table.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
        } else if !clipboardResults.isEmpty {
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        countLabel.stringValue = "\(clipboardResults.count) 条"
        let isEmpty = clipboardResults.isEmpty
        let noResult = isEmpty && !query.isEmpty
        for view in [emptyIcon, emptyMain, emptySub] { view.isHidden = !isEmpty }
        if noResult {
            emptyMain.stringValue = "未拾得相关片段"
            emptySub.stringValue = noResultText(for: query)
        } else if activeKind != nil {
            emptyMain.stringValue = "未拾得相关片段"
            emptySub.stringValue = "该类型暂无记录"
        } else {
            emptyMain.stringValue = "暂无剪贴板记录"
            emptySub.stringValue = "复制内容后将自动出现在这里"
        }
        // 完全无记录用收件盘，搜索/筛选无结果用放大镜
        emptyIconKind = (query.isEmpty && activeKind == nil) ? .inbox : .search
        updateEmptyIcon()
        clearSearchBtn.isHidden = !noResult
        let hasQuery = !query.isEmpty
        searchKbd.isHidden = hasQuery
        clearSearchX.isHidden = !hasQuery
        copyButton.isEnabled = !clipboardResults.isEmpty
        pinBtn.isEnabled = !clipboardResults.isEmpty
        quickCopyBtn.isEnabled = !clipboardResults.isEmpty
        refreshCategoryPills()
        updatePreview()
    }

    /// 搜索框聚焦时切换放大镜图标色
    private func updateSearchFocusRing(focused: Bool) {
        let p = themeStore.palette
        searchIconView.image = VectorIcon.search.image(size: 18, tint: focused ? p.accent : p.textSecondary)
    }

    func controlTextDidBeginEditing(_ obj: Notification) { updateSearchFocusRing(focused: true) }
    func controlTextDidEndEditing(_ obj: Notification) { updateSearchFocusRing(focused: false) }
    func controlTextDidChange(_ obj: Notification) { filter() }

    /// 搜索框内的按键命令：上下选择、回车粘贴、Esc 收起
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): move(1)
        case #selector(NSResponder.moveUp(_:)): move(-1)
        case #selector(NSResponder.insertNewline(_:)): launch()
        case #selector(NSResponder.cancelOperation(_:)): handleEscape()
        default: return false
        }
        return true
    }

    /// Esc：优先关闭快捷键面板，否则收起窗口
    private func handleEscape() {
        if shortcutPopover != nil {
            closeShortcutPopover()
        } else {
            panel.orderOut(nil)
        }
    }



    /// 删除选中记录（⌃X）：进入撤销栈（最多保留 10 条）并给出提示
    private func deleteSelected() {
        guard clipboardResults.indices.contains(table.selectedRow) else { return }
        let item = clipboardResults[table.selectedRow]
        clipboard.remove(fingerprint: item.fingerprint)
        deletedItems.append(item)
        if deletedItems.count > 10 { deletedItems.removeFirst(deletedItems.count - 10) }
        filter()
        flashFooter("已删除，⌘Z 可撤销", isInfo: true)
    }

    /// 恢复最近一次删除的记录（⌘Z）
    private func undoDelete() {
        guard let item = deletedItems.popLast() else { return }
        clipboard.record(item)
        filter()
        flashFooter("已恢复删除的记录 ✓", isInfo: true)
    }

    /// 上下移动选中行，到头后循环
    func move(_ delta: Int) {
        guard rowCount > 0 else { return }
        let current = max(0, table.selectedRow)
        let row = (current + delta + rowCount) % rowCount
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    var rowCount: Int { clipboardResults.count }
    func numberOfRows(in tableView: NSTableView) -> Int { rowCount }

    /// 列表行使用自定义的选中与悬停绘制
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rv = HistoryRowView()
        rv.palette = themeStore.palette
        return rv
    }

    /// 构建列表行：类型图标、首行标题（带搜索高亮）、副信息与右对齐的时间、置顶标记
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let p = themeStore.palette
        let clip = clipboardResults[row]
        let rowWidth = tableColumn?.width ?? tableView.bounds.width
        let cell = FlippedView(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 46))

        let typeColors = p.typeColors(for: clip.kind)
        let iconBox = StyledView(frame: NSRect(x: 9, y: 11, width: 24, height: 24))
        iconBox.cornerRadius = 7
        iconBox.fillColor = typeColors.bg
        let iconView = NSImageView(frame: NSRect(x: 6, y: 6, width: 12, height: 12))
        iconView.image = VectorIcon.forKind(clip.kind).image(size: 12, tint: typeColors.fg)
        iconBox.addSubview(iconView)
        cell.addSubview(iconBox)

        let titleWidth = rowWidth - 41 - (clip.isPinned ? 26 : 10)
        let title = makeLabel("", size: 12, weight: .semibold, color: p.textPrimary)
        let displayTitle = ocrMatchedSnippet(for: clip) ?? clip.title
        title.attributedStringValue = highlightedString(displayTitle, base: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: p.textPrimary,
        ], highlight: p.accent)
        title.frame = NSRect(x: 41, y: 6, width: titleWidth, height: 16)
        title.autoresizingMask = .width
        title.cell?.truncatesLastVisibleLine = true
        title.cell?.wraps = false
        cell.addSubview(title)

        if clip.isPinned {
            let pinView = NSImageView(frame: NSRect(x: rowWidth - 20, y: 8.5, width: 11, height: 11))
            pinView.autoresizingMask = .minXMargin
            pinView.image = VectorIcon.pinFilled.image(size: 11, tint: p.vermilion)
            cell.addSubview(pinView)
        }

        // 时间固定右对齐显示，类型/大小/来源从左侧开始，放不下时优先省略中间信息
        let timeText = clip.date.formatted(date: .omitted, time: .shortened)
        let timeLabel = makeLabel(timeText, size: 10, weight: .regular, color: p.textMuted)
        timeLabel.sizeToFit()
        let timeW = ceil(timeLabel.frame.width) + 2
        let rightEdge = rowWidth - 10 - (clip.isPinned ? 16 : 0)
        timeLabel.frame = NSRect(x: rightEdge - timeW, y: 24, width: timeW, height: 14)
        timeLabel.autoresizingMask = .minXMargin
        timeLabel.cell?.truncatesLastVisibleLine = true
        timeLabel.cell?.wraps = false
        cell.addSubview(timeLabel)

        let subText = "\(clip.kind.rawValue) · \(formatByteCount(clip.size)) · \(clip.source)"
        let sub = makeLabel(subText, size: 10, weight: .regular, color: p.textMuted)
        sub.frame = NSRect(x: 41, y: 24, width: rightEdge - timeW - 51, height: 14)
        sub.autoresizingMask = .width
        sub.cell?.truncatesLastVisibleLine = true
        sub.cell?.wraps = false
        cell.addSubview(sub)
        return cell
    }

    /// 计算当前搜索词在文本中的命中区间：优先字面命中；未命中时回退拼音首字母子序列匹配
    private func matchRanges(in text: String, query: String) -> [NSRange] {
        guard !query.isEmpty, let storage = text as NSString? else { return [] }
        var ranges: [NSRange] = []
        var range = NSRange(location: 0, length: storage.length)
        while range.location < storage.length {
            let found = storage.range(of: query, options: [.caseInsensitive], range: range)
            guard found.length > 0 else { break }
            ranges.append(found)
            range.location = found.location + found.length
            range.length = storage.length - range.location
        }
        return ranges.isEmpty ? pinyinMatchRanges(text, query: query.lowercased()) : ranges
    }

    /// 把当前搜索词在文本中的出现位置高亮：主题色实底 + 白字，类似选中态
    /// 字面未命中但拼音首字母命中的（如搜 "gj" 命中"关键词"），逐字高亮对应汉字
    private func highlightedString(_ text: String, base: [NSAttributedString.Key: Any], highlight: NSColor) -> NSAttributedString {
        let attr = NSMutableAttributedString(string: text, attributes: base)
        let query = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        for found in matchRanges(in: text, query: query) {
            attr.addAttributes([
                .backgroundColor: highlight,
                .foregroundColor: NSColor.white,
            ], range: found)
        }
        return attr
    }

    /// 搜索图片时提取包含命中词的 OCR 文字片段，避免左侧列表全是“图片”难以区分
    private func ocrMatchedSnippet(for item: ClipItem) -> String? {
        guard item.kind == .image else { return nil }
        let query = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        let ocr = clipboard.ocrText(for: item)
        guard !ocr.isEmpty else { return nil }
        let lines = ocr.split(separator: "\n", omittingEmptySubsequences: true).map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let candidate = lines.first { !matchRanges(in: $0, query: query).isEmpty } ?? lines.joined(separator: " ")
        let ranges = matchRanges(in: candidate, query: query)
        guard let first = ranges.first else { return nil }
        // 若命中位置偏后，裁剪前文并加省略号，保证窄列表里能直接看到高亮词
        let ns = candidate as NSString
        if first.location > 10 {
            let start = max(0, first.location - 6)
            return "…" + ns.substring(from: start)
        }
        return candidate
    }

    private static var pinyinInitialCache: [Character: Character] = [:]

    /// 单个字符的拼音首字母（仅中文等非 ASCII 字母需要转换，结果缓存）
    private func pinyinInitial(of ch: Character) -> Character? {
        if let cached = Self.pinyinInitialCache[ch] { return cached }
        let m = NSMutableString(string: String(ch))
        CFStringTransform(m, nil, kCFStringTransformMandarinLatin, false)
        CFStringTransform(m, nil, kCFStringTransformStripCombiningMarks, false)
        let initial = (m as String).lowercased().first
        Self.pinyinInitialCache[ch] = initial
        return initial
    }

    /// 在文本中按顺序找出首字母恰好组成 query 的字符位置（子序列贪心匹配）
    private func pinyinMatchRanges(_ text: String, query: String) -> [NSRange] {
        guard query.allSatisfy({ $0.isLetter }) else { return [] }
        var qi = query.startIndex
        var matched: [Range<String.Index>] = []
        for i in text.indices where qi < query.endIndex {
            let ch = text[i]
            guard ch.isLetter else { continue }
            let initial = ch.isASCII ? Character(ch.lowercased()) : (pinyinInitial(of: ch) ?? "\0")
            if initial == query[qi] {
                matched.append(i..<text.index(after: i))
                qi = query.index(after: qi)
            }
        }
        return matched.map { NSRange($0, in: text) }
    }

    /// 置顶或取消置顶当前选中的记录（⌘P）
    private func toggleCurrentPin() {
        guard clipboardResults.indices.contains(table.selectedRow) else { return }
        let item = clipboardResults[table.selectedRow]
        clipboard.togglePin(fingerprint: item.fingerprint)
        filter()
        updatePreview()
    }

    /// 只写回剪贴板，不自动粘贴
    private func copyCurrentOnly() {
        guard clipboardResults.indices.contains(table.selectedRow) else { return }
        let item = clipboardResults[table.selectedRow]
        guard item.restore(to: .general) else { return }
        lastChange = NSPasteboard.general.changeCount
        clipboard.record(ClipItem(payloads: item.payloads, date: Date(), source: item.source, isPinned: item.isPinned))
        filter()
        flashFooter("已复制到剪贴板 ✓", isInfo: true, after: 1.5)
    }

    /// 显示提示并在指定秒数后自动恢复底部快捷键区
    /// 搜索词先截到 12 个字符，仍放不下时继续缩短，保证左右引号完整显示
    private func noResultText(for query: String) -> String {
        let head = "没有找到包含「"
        let tail = "」的记录"
        func fits(_ text: String) -> Bool {
            emptySub.stringValue = text
            return ceil(emptySub.fittingSize.width) <= emptySub.frame.width
        }
        var keyword = String(query.prefix(12))
        if fits(head + keyword + tail) { return head + keyword + tail }
        while !keyword.isEmpty, !fits(head + keyword + "…" + tail) { keyword.removeLast() }
        return head + keyword + "…" + tail
    }

    /// 按空状态的类型切换列表空态图标
    private func updateEmptyIcon() {
        emptyIcon.image = emptyIconKind.image(size: 30, tint: themeStore.palette.textMuted.withAlphaComponent(0.45))
    }

    /// 显示提示，并在指定秒数后恢复底栏键帽
    private func flashFooter(_ text: String, isInfo: Bool = false, after seconds: TimeInterval = 2.5) {
        showFooterWarning(text, isInfo: isInfo)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.clearFooterWarning()
        }
    }

    /// 在底栏显示提示：isInfo 用成功色，否则用警示色；期间隐藏键帽
    private func showFooterWarning(_ text: String, isInfo: Bool = false) {
        let p = themeStore.palette
        warningLabel.textColor = isInfo ? p.success : p.warning
        warningLabel.stringValue = text
        warningLabel.isHidden = false
        shortcutsWrap.isHidden = true
    }

    /// 隐藏提示并恢复底栏键帽
    private func clearFooterWarning() {
        warningLabel.isHidden = true
        shortcutsWrap.isHidden = false
    }

    /// 回车：粘贴选中内容
    @objc func launch() { pasteSelected(plainText: false) }

    /// 贴屏开关：未贴屏则把选中的图片贴到屏幕（可拖动、右键菜单控制），已贴屏则取消贴屏
    func pinSelectedImage() {
        guard clipboardResults.indices.contains(table.selectedRow),
              clipboardResults[table.selectedRow].kind == .image,
              let image = previewImage.image else {
            flashFooter("仅图片记录可贴屏")
            return
        }
        let key = clipboardResults[table.selectedRow].fingerprint
        if let pin = pinnedImagePanels[key] {
            pin.dismissPin()
            return
        }
        let pin = ImagePinPanel(image: image, palette: themeStore.palette)
        pinnedImagePanels[key] = pin
        pin.onClose = { [weak self] in
            self?.pinnedImagePanels.removeValue(forKey: key)
            self?.updatePreview()
        }
        panel.orderOut(nil)
        pin.makeKeyAndOrderFront(nil)
        updatePreview()
    }

    /// 同步贴屏按钮的激活态与 tooltip（无选中记录时按未贴屏默认态）
    private func refreshScreenPinButton() {
        let p = themeStore.palette
        var pinned = false
        if clipboardResults.indices.contains(table.selectedRow) {
            let item = clipboardResults[table.selectedRow]
            pinned = item.kind == .image && pinnedImagePanels[item.fingerprint] != nil
        }
        screenPinBtn.normalFill = pinned ? p.vermilionSoft : p.pillFill
        screenPinBtn.hoverFill = pinned ? p.vermilionSoft : p.pillHoverFill
        screenPinBtn.normalBorder = pinned ? p.vermilionBorder : p.pillBorder
        screenPinBtn.hoverBorder = pinned ? p.vermilionBorder : p.borderStrong
        screenPinBtn.normalTint = pinned ? p.vermilion : p.textSecondary
        screenPinBtn.hoverTint = p.textPrimary
        screenPinBtn.toolTip = pinned ? "取消贴屏" : "贴到屏幕"
        screenPinBtn.applyVisualState()
    }

    /// 写回剪贴板并粘贴到原应用；plainText 为真时丢弃富文本只写纯文本。原应用已退出时留在面板并提示
    func pasteSelected(plainText: Bool) {
        guard clipboardResults.indices.contains(table.selectedRow) else { return }
        let item = clipboardResults[table.selectedRow]
        let restored = plainText ? item.restorePlainText(to: .general) : item.restore(to: .general)
        guard restored else { showFooterWarning("复制失败，请重试"); return }
        lastChange = NSPasteboard.general.changeCount
        clipboard.record(ClipItem(payloads: item.payloads, date: Date(), source: item.source, isPinned: item.isPinned))
        filter()
        closeShortcutPopover()
        // 目标应用已退出时不再静默粘贴，面板留在原处给出明确提示
        if let target = previousApp, !target.isTerminated {
            panel.orderOut(nil)
            if AutoPaster.isAccessibilityGranted {
                AutoPaster.activateAndPaste(to: target)
            } else {
                AutoPaster.activate(target)
                if !hasPromptedAccessibility {
                    hasPromptedAccessibility = true
                    AutoPaster.promptAccessibilityPermission()
                }
            }
        } else {
            showFooterWarning("未能自动粘贴：原应用已关闭，内容已复制 ✓", isInfo: true)
        }
    }

    /// 定时轮询系统剪贴板（0.7 秒），有变化且允许记录时入库
    func pollClipboard() {
        let board = NSPasteboard.general
        guard board.changeCount != lastChange else { return }
        lastChange = board.changeCount
        guard clipboard.enabled, let item = ClipItem.capture(board, source: NSWorkspace.shared.frontmostApplication?.localizedName ?? "未知应用") else { return }
        clipboard.record(item)
        filter()
    }

    func tableViewSelectionDidChange(_ notification: Notification) { updatePreview() }

    private func layoutDetailHeader() {
        let detailW = detailPane.bounds.width
        let hasSelection = clipboardResults.indices.contains(table.selectedRow)
        let isImage = hasSelection && previewImage.image != nil
        let actionReserve: CGFloat = isImage ? 124 : 90
        let headerContentW = max(140, detailW - 14 - actionReserve)
        detailBadgesWrap.frame = NSRect(x: 14, y: 9, width: headerContentW, height: 18)
        detailTitle.frame = NSRect(x: 14, y: hasSelection ? 31 : 10, width: headerContentW, height: 20)
        detailHeaderLine.frame = NSRect(x: 14, y: hasSelection ? 57.5 : 38.5, width: max(0, detailW - 28), height: 0.5)
        pinBtn.frame.origin = NSPoint(x: detailW - (isImage ? 110 : 76), y: 12)
        quickCopyBtn.frame.origin = NSPoint(x: detailW - (isImage ? 76 : 42), y: 12)
        screenPinBtn.frame.origin = NSPoint(x: detailW - 42, y: 12)

        for badge in detailBadgesWrap.subviews {
            badge.isHidden = badge.frame.maxX > headerContentW
        }
    }

    /// 刷新右侧详情：徽章、操作按钮、预览内容（图片、颜色、文本）与搜索高亮
    func updatePreview() {
        let p = themeStore.palette
        detailBadgesWrap.subviews.forEach { $0.removeFromSuperview() }

        guard clipboardResults.indices.contains(table.selectedRow) else {
            detailTitle.stringValue = "内容预览"
            previewTagLabel.stringValue = "空"
            layoutPreviewTag()
            preview.string = "选择一条记录以查看内容"
            preview.font = .systemFont(ofSize: 12, weight: .regular)
            preview.textColor = p.textMuted
            previewImage.image = nil
            previewImage.isHidden = true
            colorSwatch.isHidden = true
            previewScroll.isHidden = false
            layoutDetailHeader()
            // 无选中项时不保留操作按钮（置灰也不留）
            pinBtn.isHidden = true
            quickCopyBtn.isHidden = true
            screenPinBtn.isHidden = true
            refreshScreenPinButton()
            pinBtn.normalTint = p.textSecondary
            pinBtn.icon = .pin
            return
        }

        let item = clipboardResults[table.selectedRow]
        let timeShort = item.date.formatted(date: .omitted, time: .shortened)
        let sizeStr = formatByteCount(item.size)

        let kind = item.kind
        var badges = [kind.rawValue]
        if kind == .text { badges.append("\(item.text.count) 字") }
        badges += [item.source, timeShort, sizeStr]
        let kindColors = p.typeColors(for: kind)
        var bx: CGFloat = 0
        for (index, text) in badges.enumerated() {
            // 类型徽章与列表图标同色系，其余徽章用中性样式
            let useKindColor = index == 0
            let lbl = makeLabel(text, size: 9.5, weight: .medium, color: useKindColor ? kindColors.fg : p.textSecondary)
            lbl.sizeToFit()
            let textW = ceil(lbl.frame.width)
            let w = textW + 12
            let pill = StyledView(frame: NSRect(x: bx, y: 0, width: w, height: 17))
            pill.cornerRadius = 8.5
            pill.borderWidth = 0.75
            pill.fillColor = useKindColor ? kindColors.bg : p.pillFill
            pill.borderColor = useKindColor ? kindColors.fg.withAlphaComponent(0.3) : p.pillBorder
            lbl.frame = NSRect(x: 6, y: 2, width: textW, height: 13)
            pill.addSubview(lbl)
            detailBadgesWrap.addSubview(pill)
            bx += w + 5
        }

        // 状态徽章（已置顶 / 已贴屏）：单色图标 + 文字，垂直居中（不用 emoji，基线不稳）；
        // 放不下时整枚省略，不挤到下一行
        var statusBadges: [(String, VectorIcon)] = []
        if item.isPinned { statusBadges.append(("已置顶", .pinFilled)) }
        if item.kind == .image && pinnedImagePanels[item.fingerprint] != nil { statusBadges.append(("已贴屏", .monitor)) }
        for (text, iconKind) in statusBadges {
            let icon = NSImageView(frame: NSRect(x: 6, y: 3.5, width: 10, height: 10))
            icon.image = iconKind.image(size: 10, tint: p.vermilion)
            let lbl = makeLabel(text, size: 9.5, weight: .semibold, color: p.vermilion)
            lbl.sizeToFit()
            let textW = ceil(lbl.frame.width)
            let w = 6 + 10 + 0 + textW + 6
            let pill = StyledView(frame: NSRect(x: bx, y: 0, width: w, height: 17))
            pill.cornerRadius = 8.5
            pill.borderWidth = 0.75
            pill.fillColor = p.vermilionSoft
            pill.borderColor = p.vermilionBorder
            lbl.frame = NSRect(x: 16, y: 2, width: textW, height: 13)
            pill.addSubview(icon)
            pill.addSubview(lbl)
            detailBadgesWrap.addSubview(pill)
            bx += w + 5
        }

        detailTitle.stringValue = item.title
        pinBtn.icon = item.isPinned ? .pinFilled : .pin
        pinBtn.normalTint = item.isPinned ? p.vermilion : p.textSecondary
        pinBtn.hoverTint = item.isPinned ? p.warning : p.textPrimary
        pinBtn.applyVisualState()

        previewTagLabel.stringValue = item.previewTag
        layoutPreviewTag()

        let image = item.kind == .image ? item.image : nil
        previewImage.image = image
        previewImage.isHidden = image == nil
        previewScroll.isHidden = image != nil

        if item.kind == .color, let color = parseHexColor(item.text) {
            colorSwatch.fillColor = color
            colorSwatch.borderColor = p.borderStrong
            colorSwatch.isHidden = false
        } else {
            colorSwatch.isHidden = true
        }

        var body = item.text
        if item.kind == .file {
            body = item.files.map { $0.path + (FileManager.default.fileExists(atPath: $0.path) ? "" : "（文件已移动或删除）") }.joined(separator: "\n")
        }
        if body.isEmpty && image == nil {
            body = "保留原始格式，回车可直接粘贴。⌥↵ 可粘贴为纯文本。"
        }
        preview.string = image == nil ? String(body.prefix(50_000)) : ""
        preview.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        preview.textColor = p.textPrimary
        preview.frame = NSRect(x: 0, y: 0, width: previewScroll.bounds.width, height: previewScroll.bounds.height)
        layoutDetailHeader()
        pinBtn.isHidden = false
        quickCopyBtn.isHidden = false
        screenPinBtn.isHidden = image == nil
        refreshScreenPinButton()
        if image == nil {
            let display = String(body.prefix(50_000))
            let query = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let p2 = themeStore.palette
            for found in matchRanges(in: display, query: query) {
                preview.textStorage?.addAttributes([
                    .backgroundColor: p2.accent,
                    .foregroundColor: NSColor.white,
                ], range: found)
            }
        }
    }

    /// 预览卡右上角格式标签的定位
    private func layoutPreviewTag() {
        previewTagLabel.sizeToFit()
        let textW = ceil(previewTagLabel.frame.width)
        let w = textW + 10
        previewTagPill.frame = NSRect(x: previewCard.bounds.width - w - 8, y: 7, width: w, height: 16)
        previewTagLabel.frame = NSRect(x: 5, y: 1.5, width: textW, height: 13)
    }


    /// 把 #rgb 或 #rrggbb 解析为颜色
    private func parseHexColor(_ raw: String) -> NSColor? {
        let hex = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hex.hasPrefix("#") else { return nil }
        let body = String(hex.dropFirst())
        guard body.count == 6 || body.count == 3, let val = UInt32(body, radix: 16) else { return nil }
        if body.count == 6 { return NSColor(hex: val) }
        let r = CGFloat((val >> 8) & 0xF) / 15.0
        let g = CGFloat((val >> 4) & 0xF) / 15.0
        let b = CGFloat(val & 0xF) / 15.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }

    /// 收起面板并打开设置窗口
    @objc func openSettings() {
        closeShortcutPopover()
        if settingsController == nil {
            settingsController = SettingsWindowController(delegate: self, themeStore: themeStore)
        }
        panel.orderOut(nil)
        settingsController!.show()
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

    /// 设置变更后同步剪贴板计数并刷新列表
    func settingsDidUpdateClipboardOptions() {
        lastChange = NSPasteboard.general.changeCount
        filter()
    }

    /// 设置页清空历史后的回调
    func settingsDidClearHistory() {
        deletedItems.removeAll()
        PinContextMenu.close()
        for pin in pinnedImagePanels.values { pin.orderOut(nil) }
        pinnedImagePanels.removeAll()
        clipboard.clear()
        filter()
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

    /// 显示面板并聚焦搜索框；首次居中，用户拖拽后保留上次位置
    func show() {
        if let front = NSWorkspace.shared.frontmostApplication, AutoPaster.shouldTrack(processIdentifier: front.processIdentifier) {
            previousApp = front
        }
        if !hasPositionedPanel {
            panel.center()
            hasPositionedPanel = true
        }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(input)
        updateSearchFocusRing(focused: true)
    }

    /// 呼出或收起面板；呼出时清空搜索、清理过期记录并选中最上面一条
    @objc func toggle() {
        if panel.isVisible {
            panel.dismissImage()
            closeShortcutPopover()
            panel.orderOut(nil)
        } else {
            input.stringValue = ""
            clipboard.purgeExpired()
            table.selectRowIndexes(IndexSet(), byExtendingSelection: false)
            filter()
            if !clipboardResults.isEmpty { table.scrollRowToVisible(0) }
            show()
        }
    }



    /// 退出应用
    @objc func quit() { NSApp.terminate(nil) }
}

private final class ClickableImageView: NSImageView {
    var onClick: (() -> Void)?

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        guard event.clickCount == 1 else { return }
        onClick?()
    }
}
