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
    private let rootView = StyledView(frame: NSRect(x: 0, y: 0, width: 780, height: 510))

    // Topbar
    private let topbar = StyledView(frame: NSRect(x: 0, y: 0, width: 780, height: 44))
    private let topbarLine = StyledView(frame: NSRect(x: 0, y: 43, width: 780, height: 1))
    private let searchBox = StyledView(frame: NSRect(x: 10, y: 7, width: 580, height: 30))
    private let searchIconView = NSImageView(frame: NSRect(x: 9, y: 8.5, width: 13, height: 13))
    let input = NSTextField(frame: NSRect(x: 27, y: 6, width: 507, height: 18))
    private let searchKbd = StyledView(frame: NSRect(x: 540, y: 6.5, width: 34, height: 17))
    private let clearSearchX = HoverIconButton(frame: NSRect(x: 544, y: 5, width: 20, height: 20))
    private let searchKbdLabel = makeLabel("⌘ K", size: 10, weight: .regular)
    private let filterBtn = StyledView(frame: NSRect(x: 594, y: 7, width: 106, height: 30))
    private let filterBtnIcon = NSImageView(frame: NSRect(x: 8, y: 9, width: 12, height: 12))
    private let filterBtnLabel = makeLabel("全部类型", size: 11.5, weight: .medium)
    private let filterChevron = NSImageView(frame: NSRect(x: 88, y: 10, width: 10, height: 10))
    private let themeBtn = HoverIconButton(frame: NSRect(x: 706, y: 8, width: 28, height: 28))
    private let filterPopover = FilterPopoverView(frame: NSRect(x: 592, y: 43, width: 142, height: 196))
    private var popoverClickMonitor: Any?

    // Main Split
    private let sidebar = StyledView(frame: NSRect(x: 0, y: 44, width: 260, height: 428))
    private let sidebarDivider = StyledView(frame: NSRect(x: 259, y: 0, width: 1, height: 428))
    private let listHeaderTitle = makeLabel("全部记录", size: 10, weight: .semibold)
    private let countLabel = makeLabel("0 条", size: 10, weight: .semibold)
    private let listScroll = NSScrollView(frame: NSRect(x: 6, y: 27, width: 248, height: 393))
    let table = HistoryTableView()
    // 列表空状态：图标 + 主文案 + 副文案 + 清空搜索，成一组居中
    private let emptyIcon = NSImageView(frame: NSRect(x: 115, y: 136, width: 30, height: 30))
    private var emptyIconKind: VectorIcon = .search
    private let emptyMain = makeLabel("", size: 12.5, weight: .medium)
    private let emptySub = makeLabel("", size: 10.5, weight: .regular)
    private let clearSearchBtn = PillButton(frame: NSRect(x: 80, y: 222, width: 100, height: 26))

    // Detail Pane
    private let detailPane = StyledView(frame: NSRect(x: 260, y: 44, width: 520, height: 428))
    private let detailHeader = StyledView(frame: NSRect(x: 0, y: 0, width: 520, height: 58))
    private let detailHeaderLine = StyledView(frame: NSRect(x: 0, y: 57, width: 520, height: 1))
    private let detailBadgesWrap = FlippedView(frame: NSRect(x: 12, y: 9, width: 424, height: 18))
    private let detailTitle = makeLabel("", size: 14.5, weight: .semibold)
    private let pinBtn = HoverIconButton(frame: NSRect(x: 412, y: 9, width: 28, height: 28))
    private let quickCopyBtn = HoverIconButton(frame: NSRect(x: 446, y: 9, width: 28, height: 28))
    private let screenPinBtn = HoverIconButton(frame: NSRect(x: 480, y: 9, width: 28, height: 28))

    private let previewCard = StyledView(frame: NSRect(x: 12, y: 62, width: 496, height: 358))
    private let previewScroll = NSScrollView(frame: NSRect(x: 1, y: 1, width: 494, height: 356))
    private let preview = NSTextView()
    private let previewImage = ClickableImageView(frame: NSRect(x: 16, y: 16, width: 464, height: 326))
    private let colorSwatch = StyledView(frame: NSRect(x: 14, y: 244, width: 28, height: 28))
    private let previewTagPill = StyledView(frame: .zero)
    private let previewTagLabel = makeLabel("纯文本", size: 9, weight: .regular)


    // Footer
    private let footer = StyledView(frame: NSRect(x: 0, y: 472, width: 780, height: 38))
    private let footerLine = StyledView(frame: NSRect(x: 0, y: 0, width: 780, height: 1))
    private let brandLogo = StyledView(frame: NSRect(x: 10, y: 9.5, width: 19, height: 19))
    private let brandText = makeLabel("拾遗", size: 11.5, weight: .semibold)
    private let shortcutsWrap = FlippedView(frame: NSRect(x: 150, y: 9, width: 520, height: 20))
    private var kbdChips: [(pill: StyledView, label: NSTextField)] = []
    private var shortcutTexts: [NSTextField] = []
    private let warningLabel = makeLabel("", size: 10.5, weight: .medium)
    let copyButton = PillButton(frame: NSRect(x: 644, y: 6, width: 92, height: 26))
    private let settingsBtn = HoverIconButton(frame: NSRect(x: 742, y: 8, width: 28, height: 28))
    private let shortcutBtn = PillButton(frame: NSRect(x: 536, y: 6, width: 100, height: 26))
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
        clipboard.prewarmPinyin()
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

    /// 构建悬浮面板，以及顶栏、列表与详情、底栏；并在失去键盘焦点时自动收起
    private func setupPanel() {
        // nonactivatingPanel：呼出面板时不激活本应用——不抢焦点、不进 ⌘Tab 列表、无激活节流
        panel = ClipboardPanel(contentRect: NSRect(x: 0, y: 0, width: 780, height: 510), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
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
            self.closeFilterPopover()
            self.closeShortcutPopover()
            self.panel.orderOut(nil)
        }

        rootView.cornerRadius = 14
        rootView.borderWidth = 1
        rootView.wantsLayer = true
        rootView.layer?.masksToBounds = true
        panel.contentView = rootView

        setupTopbar()
        setupMainSplit()
        setupFooter()

        filterPopover.isHidden = true
        filterPopover.onSelectKind = { [weak self] kind in
            self?.selectFilterKind(kind)
        }
        rootView.addSubview(filterPopover)
    }

    /// 顶栏：搜索框（⌘K 徽标与 × 清除按钮）、类型筛选、主题与设置按钮
    private func setupTopbar() {
        rootView.addSubview(topbar)
        topbar.addSubview(topbarLine)

        searchBox.cornerRadius = 8
        searchBox.borderWidth = 1
        searchBox.addSubview(searchIconView)

        input.placeholderString = "搜索剪贴板历史..."
        input.font = .systemFont(ofSize: 12)
        input.isBordered = false
        input.focusRingType = .none
        input.drawsBackground = false
        input.delegate = self
        searchBox.addSubview(input)

        searchKbd.cornerRadius = 4
        searchKbd.borderWidth = 1
        searchKbdLabel.frame = NSRect(x: 0, y: 2, width: 34, height: 13)
        searchKbdLabel.alignment = .center
        searchKbd.addSubview(searchKbdLabel)
        searchBox.addSubview(searchKbd)

        clearSearchX.icon = .close
        clearSearchX.iconSize = 9
        clearSearchX.toolTip = "清空搜索"
        clearSearchX.isHidden = true
        clearSearchX.onClick = { [weak self] in
            _ = self?.input.abortEditing()   // 废弃字段编辑器中的编辑副本，显示立即清空
            self?.input.stringValue = ""
            self?.filter()
            self?.panel.makeFirstResponder(self?.input)
        }
        searchBox.addSubview(clearSearchX)
        topbar.addSubview(searchBox)

        filterBtn.cornerRadius = 8
        filterBtn.borderWidth = 1
        filterBtn.addSubview(filterBtnIcon)
        filterBtnLabel.frame = NSRect(x: 25, y: 7.5, width: 56, height: 15)
        filterBtn.addSubview(filterBtnLabel)
        filterBtn.addSubview(filterChevron)
        let filterClick = NSClickGestureRecognizer(target: self, action: #selector(toggleFilterPopover))
        filterBtn.addGestureRecognizer(filterClick)
        topbar.addSubview(filterBtn)

        themeBtn.icon = .moon
        themeBtn.iconSize = 13
        themeBtn.toolTip = "切换明暗主题"
        themeBtn.onClick = { [weak self] in self?.themeStore.toggleLightDark() }
        topbar.addSubview(themeBtn)

        settingsBtn.icon = .settings
        settingsBtn.iconSize = 13
        settingsBtn.toolTip = "设置"
        settingsBtn.onClick = { [weak self] in self?.openSettings() }
        topbar.addSubview(settingsBtn)
    }

    /// 左侧列表与右侧详情：表头、空状态、预览卡与操作按钮
    private func setupMainSplit() {
        rootView.addSubview(sidebar)
        sidebar.addSubview(sidebarDivider)

        listHeaderTitle.frame = NSRect(x: 10, y: 8, width: 120, height: 14)
        sidebar.addSubview(listHeaderTitle)
        countLabel.frame = NSRect(x: 170, y: 8, width: 80, height: 14)
        countLabel.alignment = .right
        sidebar.addSubview(countLabel)

        listScroll.hasVerticalScroller = true
        listScroll.autohidesScrollers = true
        listScroll.drawsBackground = false
        listScroll.borderType = .noBorder
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("clipboard"))
        column.width = 247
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
        emptyMain.frame = NSRect(x: 16, y: 174, width: 228, height: 17)
        emptySub.alignment = .center
        emptySub.lineBreakMode = .byTruncatingTail
        emptySub.frame = NSRect(x: 18, y: 194, width: 224, height: 16)

        clearSearchBtn.cornerRadius = 7
        clearSearchBtn.icon = .close
        clearSearchBtn.iconSize = 10
        clearSearchBtn.borderWidth = 1
        clearSearchBtn.label.stringValue = "清空搜索"
        clearSearchBtn.label.font = .systemFont(ofSize: 10.5, weight: .medium)
        // 宽度随文字自适应并在侧栏居中
        let clearW = ceil(clearSearchBtn.label.fittingSize.width) + 10 + 5 + 20
        clearSearchBtn.frame = NSRect(x: (260 - clearW) / 2, y: 222, width: clearW, height: 26)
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
        detailTitle.frame = NSRect(x: 12, y: 31, width: 424, height: 20)
        detailHeader.addSubview(detailTitle)

        screenPinBtn.icon = .monitor
        screenPinBtn.iconSize = 13
        screenPinBtn.isHidden = true
        screenPinBtn.onClick = { [weak self] in self?.pinSelectedImage() }
        detailHeader.addSubview(screenPinBtn)

        pinBtn.icon = .pin
        pinBtn.iconSize = 13
        pinBtn.toolTip = "置顶（⌘P）"
        pinBtn.onClick = { [weak self] in self?.toggleCurrentPin() }
        detailHeader.addSubview(pinBtn)

        quickCopyBtn.icon = .copy
        quickCopyBtn.iconSize = 13
        quickCopyBtn.toolTip = "仅复制"
        quickCopyBtn.onClick = { [weak self] in self?.copyCurrentOnly() }
        detailHeader.addSubview(quickCopyBtn)

        previewCard.cornerRadius = 8
        previewCard.borderWidth = 1
        previewScroll.hasVerticalScroller = true
        previewScroll.autohidesScrollers = true
        previewScroll.drawsBackground = false
        preview.isEditable = false
        preview.isSelectable = true
        preview.drawsBackground = false
        preview.font = .monospacedSystemFont(ofSize: 11.5, weight: .regular)
        preview.textContainerInset = NSSize(width: 12, height: 12)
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
        previewImage.layer?.cornerRadius = 8
        previewImage.layer?.masksToBounds = true
        previewCard.addSubview(previewImage)

        colorSwatch.cornerRadius = 6
        colorSwatch.borderWidth = 1
        colorSwatch.isHidden = true
        previewCard.addSubview(colorSwatch)

        previewTagPill.cornerRadius = 4
        previewTagLabel.frame = NSRect(x: 5, y: 1.5, width: 100, height: 12)
        previewTagPill.addSubview(previewTagLabel)
        previewCard.addSubview(previewTagPill)
        detailPane.addSubview(previewCard)

    }

    /// 底栏：品牌、常用键帽提示、快捷键面板按钮与粘贴按钮
    private func setupFooter() {
        rootView.addSubview(footer)
        footer.addSubview(footerLine)

        // 朱砂方印"拾"字：矢量绘制，19px 下依然清晰
        brandLogo.cornerRadius = 5
        brandLogo.fillColor = NSColor(hex: 0xc92a2a)
        let brandChar = makeLabel("拾", size: 12, weight: .bold, color: .white)
        brandChar.alignment = .center
        brandChar.frame = NSRect(x: 0, y: 2, width: 19, height: 15)
        brandLogo.addSubview(brandChar)
        footer.addSubview(brandLogo)

        brandText.frame = NSRect(x: 35, y: 11, width: 40, height: 16)
        footer.addSubview(brandText)

        footer.addSubview(shortcutsWrap)
        buildFooterShortcuts()

        warningLabel.frame = NSRect(x: 90, y: 11, width: 460, height: 16)
        warningLabel.alignment = .center
        warningLabel.isHidden = true
        footer.addSubview(warningLabel)

        copyButton.cornerRadius = 7
        copyButton.label.stringValue = "粘贴内容 ↵"
        copyButton.label.font = .systemFont(ofSize: 11, weight: .semibold)
        copyButton.wantsLayer = true
        copyButton.layer?.shadowOffset = NSSize(width: 0, height: -2)
        copyButton.layer?.shadowRadius = 6
        copyButton.onClick = { [weak self] in self?.launch() }
        footer.addSubview(copyButton)

        shortcutBtn.cornerRadius = 7
        shortcutBtn.borderWidth = 1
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
        rootView.fillColor = p.panel
        rootView.borderColor = p.borderSubtle

        topbar.fillColor = p.panel
        topbarLine.fillColor = p.borderSubtle

        searchBox.fillColor = p.input
        let isSearching = panel.firstResponder === input.currentEditor()
        searchBox.borderColor = isSearching ? p.accentBorder : p.borderSubtle
        searchBox.glowColor = isSearching ? p.accentSoft : nil
        searchBox.glowWidth = isSearching ? 2 : 0
        searchIconView.image = VectorIcon.search.image(size: 13, tint: p.textMuted)
        input.textColor = p.textPrimary
        if let ph = input.placeholderString {
            input.placeholderAttributedString = NSAttributedString(
                string: ph,
                attributes: [.foregroundColor: p.textMuted, .font: NSFont.systemFont(ofSize: 12)]
            )
        }
        clearSearchX.normalFill = .clear
        clearSearchX.hoverFill = p.hover
        clearSearchX.normalTint = p.textMuted
        clearSearchX.hoverTint = p.textPrimary
        searchKbd.fillColor = p.kbdBg
        searchKbd.borderColor = p.kbdBorder
        searchKbdLabel.textColor = p.textMuted

        filterBtn.fillColor = p.input
        filterBtn.borderColor = p.borderSubtle
        filterBtnIcon.image = VectorIcon.forKind(activeKind).image(size: 11.5, tint: p.textSecondary)
        filterBtnLabel.textColor = p.textPrimary
        filterChevron.image = VectorIcon.chevronDown.image(size: 10, tint: p.textSecondary)

        shortcutBtn.normalFill = p.input
        shortcutBtn.hoverFill = p.elevated
        shortcutBtn.normalBorder = p.borderSubtle
        shortcutBtn.hoverBorder = p.borderStrong
        shortcutBtn.normalTextColor = p.textSecondary
        shortcutBtn.hoverTextColor = p.textPrimary
        themeBtn.icon = p.effective == .dark ? .moon : .sun
        themeBtn.normalFill = p.input
        themeBtn.hoverFill = p.elevated
        themeBtn.normalBorder = p.borderSubtle
        themeBtn.hoverBorder = p.borderStrong
        themeBtn.normalTint = p.textSecondary
        themeBtn.hoverTint = p.textPrimary

        sidebar.fillColor = p.sidebar
        sidebarDivider.fillColor = p.borderSubtle
        listHeaderTitle.textColor = p.textMuted
        clearSearchBtn.normalFill = .clear
        clearSearchBtn.hoverFill = p.hover
        clearSearchBtn.normalBorder = p.borderSubtle
        clearSearchBtn.hoverBorder = p.borderStrong
        clearSearchBtn.normalTextColor = p.textSecondary
        clearSearchBtn.hoverTextColor = p.textPrimary
        refreshScreenPinButton()
        countLabel.textColor = p.textMuted
        updateEmptyIcon()
        emptyMain.textColor = p.textSecondary
        emptySub.textColor = p.textMuted

        detailPane.fillColor = p.panel
        detailHeader.fillColor = p.panel
        detailHeaderLine.fillColor = p.borderSubtle
        detailTitle.textColor = p.textPrimary

        for btn in [pinBtn, quickCopyBtn, settingsBtn] {
            btn.normalFill = p.input
            btn.hoverFill = p.elevated
            btn.normalBorder = p.borderSubtle
            btn.hoverBorder = p.borderStrong
            btn.normalTint = p.textSecondary
            btn.hoverTint = p.textPrimary
        }

        previewCard.fillColor = p.code
        previewCard.borderColor = p.borderSubtle
        // 暗色模式下给白色截图一个深色底，避免刺眼
        previewImage.layer?.backgroundColor = p.effective == .dark
            ? NSColor(calibratedWhite: 0.16, alpha: 1).cgColor
            : NSColor.clear.cgColor
        preview.textColor = p.textPrimary
        previewTagPill.fillColor = p.hover
        previewTagLabel.textColor = p.textMuted


        footer.fillColor = p.panel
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
        copyButton.layer?.shadowOpacity = p.effective == .dark ? 0.35 : 0.25

        filterPopover.refresh(selectedKind: activeKind, store: clipboard, palette: p)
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

    /// 打开或关闭类型筛选弹层
    @objc private func toggleFilterPopover() {
        if filterPopover.isHidden {
            filterPopover.refresh(selectedKind: activeKind, store: clipboard, palette: themeStore.palette)
            filterPopover.isHidden = false
            installPopoverMonitor()
        } else {
            closeFilterPopover()
        }
    }

    /// 关闭筛选弹层；两个弹层都关闭时移除点击监听
    private func closeFilterPopover() {
        filterPopover.isHidden = true
        if shortcutPopover == nil, let monitor = popoverClickMonitor {
            NSEvent.removeMonitor(monitor)
            popoverClickMonitor = nil
        }
    }

    /// 监听点击：落在弹层和触发按钮之外时关闭弹层
    private func installPopoverMonitor() {
        if let popoverClickMonitor { NSEvent.removeMonitor(popoverClickMonitor) }
        popoverClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, !self.filterPopover.isHidden || self.shortcutPopover != nil else { return event }
            let pt = self.rootView.convert(event.locationInWindow, from: nil)
            if !self.filterPopover.frame.contains(pt) && !self.filterBtn.frame.contains(pt) {
                self.closeFilterPopover()
            }
            if let popover = self.shortcutPopover, !popover.frame.contains(pt) && !self.shortcutBtn.frame.contains(pt) {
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
            popover.frame = NSRect(x: rootView.bounds.width - popover.frame.width - 16, y: rootView.bounds.height - 43 - popover.frame.height, width: popover.frame.width, height: popover.frame.height)
            rootView.addSubview(popover)
            shortcutPopover = popover
            installPopoverMonitor()
        }
    }

    /// 关闭快捷键面板；两个弹层都关闭时移除点击监听
    private func closeShortcutPopover() {
        shortcutPopover?.removeFromSuperview()
        shortcutPopover = nil
        if filterPopover.isHidden, let monitor = popoverClickMonitor {
            NSEvent.removeMonitor(monitor)
            popoverClickMonitor = nil
        }
    }

    /// 切换类型筛选并刷新列表
    func selectFilterKind(_ kind: ClipKind?) {
        activeKind = kind
        filterBtnLabel.stringValue = kind?.rawValue ?? "全部类型"
        filterBtnIcon.image = VectorIcon.forKind(kind).image(size: 11.5, tint: themeStore.palette.textSecondary)
        closeFilterPopover()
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
        if !filterPopover.isHidden {
            filterPopover.refresh(selectedKind: activeKind, store: clipboard, palette: themeStore.palette)
        }
        updatePreview()
    }

    /// 搜索框聚焦时的高亮描边
    private func updateSearchFocusRing(focused: Bool) {
        let p = themeStore.palette
        searchBox.borderColor = focused ? p.accentBorder : p.borderSubtle
        searchBox.glowColor = focused ? p.accentSoft : nil
        searchBox.glowWidth = focused ? 2 : 0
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

    /// Esc：依次关闭快捷键面板、筛选弹层，最后收起窗口
    private func handleEscape() {
        if shortcutPopover != nil {
            closeShortcutPopover()
        } else if !filterPopover.isHidden {
            closeFilterPopover()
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
        let rowWidth = max(240, tableView.bounds.width)
        let cell = FlippedView(frame: NSRect(x: 0, y: 0, width: rowWidth, height: 46))

        let typeColors = p.typeColors(for: clip.kind)
        let iconBox = StyledView(frame: NSRect(x: 7, y: 7, width: 24, height: 24))
        iconBox.cornerRadius = 6
        iconBox.fillColor = typeColors.bg
        let iconView = NSImageView(frame: NSRect(x: 6, y: 6, width: 12, height: 12))
        iconView.image = VectorIcon.forKind(clip.kind).image(size: 12, tint: typeColors.fg)
        iconBox.addSubview(iconView)
        cell.addSubview(iconBox)

        let titleWidth = rowWidth - 39 - (clip.isPinned ? 26 : 8)
        let title = makeLabel("", size: 12, weight: .semibold, color: p.textPrimary)
        title.attributedStringValue = highlightedString(clip.title, base: [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: p.textPrimary,
        ], highlight: p.accent)
        title.frame = NSRect(x: 39, y: 6, width: titleWidth, height: 16)
        title.cell?.truncatesLastVisibleLine = true
        title.cell?.wraps = false
        cell.addSubview(title)

        if clip.isPinned {
            let pinView = NSImageView(frame: NSRect(x: rowWidth - 19, y: 8.5, width: 11, height: 11))
            pinView.image = VectorIcon.pinFilled.image(size: 11, tint: p.vermilion)
            cell.addSubview(pinView)
        }

        // 时间固定右对齐显示，类型/大小/来源从左侧开始，放不下时优先省略中间信息
        let timeText = clip.date.formatted(date: .omitted, time: .shortened)
        let timeLabel = makeLabel(timeText, size: 10, weight: .regular, color: p.textMuted)
        timeLabel.sizeToFit()
        let timeW = ceil(timeLabel.frame.width) + 2
        let rightEdge = rowWidth - 8 - (clip.isPinned ? 16 : 0)
        timeLabel.frame = NSRect(x: rightEdge - timeW, y: 24, width: timeW, height: 14)
        timeLabel.cell?.truncatesLastVisibleLine = true
        timeLabel.cell?.wraps = false
        cell.addSubview(timeLabel)

        let subText = "\(clip.kind.rawValue) · \(formatByteCount(clip.size)) · \(clip.source)"
        let sub = makeLabel(subText, size: 10, weight: .regular, color: p.textMuted)
        sub.frame = NSRect(x: 39, y: 24, width: rightEdge - timeW - 51, height: 14)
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
        screenPinBtn.normalFill = pinned ? p.vermilionSoft : p.input
        screenPinBtn.hoverFill = pinned ? p.vermilionSoft : p.elevated
        screenPinBtn.normalBorder = pinned ? p.vermilionBorder : p.borderSubtle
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
        closeFilterPopover()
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
            pinBtn.frame.origin.x = 446
            quickCopyBtn.frame.origin.x = 480
            // 无选中项时不保留操作按钮（置灰也不留）
            pinBtn.isHidden = true
            quickCopyBtn.isHidden = true
            screenPinBtn.isHidden = true
            refreshScreenPinButton()
            pinBtn.normalTint = p.textSecondary
            pinBtn.icon = .pin
            detailTitle.frame = NSRect(x: 12, y: 8, width: 424, height: 20)
            detailHeaderLine.frame = NSRect(x: 0, y: 36, width: 520, height: 1)
            return
        }

        let item = clipboardResults[table.selectedRow]
        let timeShort = item.date.formatted(date: .omitted, time: .shortened)
        let sizeStr = formatByteCount(item.size)

        var badges: [(String, Bool)] = [
            (item.kind.rawValue, true),
        ]
        // 仅文本类记录显示字数（列表副标题已精简，字数信息移至详情徽章）
        if item.kind == .text { badges.append(("\(item.text.count) 字", false)) }
        badges.append(contentsOf: [
            (item.source, false),
            (timeShort, false),
            (sizeStr, false),
        ])
        let hasPinnedBadge = item.isPinned

        let kindColors = p.typeColors(for: item.kind)
        var bx: CGFloat = 0
        for (index, (text, _)) in badges.enumerated() {
            // 类型徽章与列表图标同色系，其余徽章用中性样式
            let useKindColor = index == 0
            let lbl = makeLabel(text, size: 9.5, weight: .medium, color: useKindColor ? kindColors.fg : p.textSecondary)
            lbl.sizeToFit()
            let textW = ceil(lbl.frame.width)
            let w = textW + 12
            if bx + w > detailBadgesWrap.bounds.width { break }
            let pill = StyledView(frame: NSRect(x: bx, y: 0, width: w, height: 17))
            pill.cornerRadius = 5
            pill.borderWidth = 1
            pill.fillColor = useKindColor ? kindColors.bg : p.hover
            pill.borderColor = useKindColor ? kindColors.fg.withAlphaComponent(0.3) : p.borderSubtle
            lbl.frame = NSRect(x: 6, y: 2, width: textW, height: 13)
            pill.addSubview(lbl)
            detailBadgesWrap.addSubview(pill)
            bx += w + 5
        }

        // 状态徽章（已置顶 / 已贴屏）：单色图标 + 文字，垂直居中（不用 emoji，基线不稳）；
        // 放不下时整枚省略，不挤到下一行
        var statusBadges: [(String, VectorIcon)] = []
        if hasPinnedBadge { statusBadges.append(("已置顶", .pinFilled)) }
        if item.kind == .image && pinnedImagePanels[item.fingerprint] != nil { statusBadges.append(("已贴屏", .monitor)) }
        for (text, iconKind) in statusBadges {
            let icon = NSImageView(frame: NSRect(x: 6, y: 3.5, width: 10, height: 10))
            icon.image = iconKind.image(size: 10, tint: p.vermilion)
            let lbl = makeLabel(text, size: 9.5, weight: .semibold, color: p.vermilion)
            lbl.sizeToFit()
            let textW = ceil(lbl.frame.width)
            let w = 6 + 10 + 0 + textW + 6
            if bx + w <= detailBadgesWrap.bounds.width {
                let pill = StyledView(frame: NSRect(x: bx, y: 0, width: w, height: 17))
                pill.cornerRadius = 5
                pill.borderWidth = 1
                pill.fillColor = p.vermilionSoft
                pill.borderColor = p.vermilionBorder
                lbl.frame = NSRect(x: 16, y: 2, width: textW, height: 13)
                pill.addSubview(icon)
                pill.addSubview(lbl)
                detailBadgesWrap.addSubview(pill)
                bx += w + 5
            }
        }

        detailTitle.frame = NSRect(x: 12, y: 31, width: 424, height: 20)
        detailHeaderLine.frame = NSRect(x: 0, y: 57, width: 520, height: 1)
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
        preview.frame = NSRect(x: 0, y: 0, width: 494, height: 356)
        // 图片记录三按钮并列，其他类型两按钮右对齐（贴屏按钮隐藏不占位）
        pinBtn.frame.origin.x = image != nil ? 412 : 446
        quickCopyBtn.frame.origin.x = image != nil ? 446 : 480
        screenPinBtn.frame.origin.x = 480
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
        closeFilterPopover()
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

    /// 居中显示面板并聚焦搜索框
    func show() {
        if let front = NSWorkspace.shared.frontmostApplication, AutoPaster.shouldTrack(processIdentifier: front.processIdentifier) {
            previousApp = front
        }
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(input)
        updateSearchFocusRing(focused: true)
    }

    /// 呼出或收起面板；呼出时清空搜索、清理过期记录并选中最上面一条
    @objc func toggle() {
        if panel.isVisible {
            panel.dismissImage()
            closeFilterPopover()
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
