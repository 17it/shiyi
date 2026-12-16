import Cocoa
import Carbon
let suite = "shiyi.clipboard.tests.\(UUID().uuidString)"
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
let board = NSPasteboard.withUniqueName()
defer { board.releaseGlobally() }
func capture(_ payloads: [[NSPasteboard.PasteboardType: Data]]) -> ClipItem {
    board.clearContents()
    board.writeObjects(payloads.map { payload in let item = NSPasteboardItem(); for (key, value) in payload { item.setData(value, forType: key) }; return item })
    return ClipItem.capture(board, source: "测试应用")!
}
let store = ClipboardStore(defaults: defaults)
let samples: [(String, ClipKind)] = [("你好", .text), ("https://example.com", .link), ("person@example.com", .email), ("#aabbcc", .color)]
for (text, kind) in samples {
    let clip = capture([[.string: Data(text.utf8)]])
    assert(clip.kind == kind)
    store.record(clip)
    assert(clip.restore(to: board))
    assert(board.string(forType: .string) == text)
}
let png = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!
let image = capture([[.png: png]])
assert(image.kind == .image && image.image != nil)
assert(image.restore(to: board) && board.data(forType: .png) == png)
store.record(image)
let files = capture([[.fileURL: Data("file:///tmp/first.txt".utf8)], [.fileURL: Data("file:///tmp/second.csv".utf8)]])
assert(files.kind == .file && files.files.count == 2)
assert(files.restore(to: board) && board.pasteboardItems?.count == 2)
store.record(files)
let rich = capture([[.string: Data("rich".utf8), .rtf: Data("{\\rtf1 rich}".utf8)]])
assert(rich.restore(to: board) && board.data(forType: .rtf) != nil)
store.record(rich)
store.record(rich)
assert(store.items.count == 7)
assert(store.search("FIRST", kind: .file).count == 1)
assert(store.search("", kind: .image).count == 1)
assert(store.count(for: nil) == 7)
assert(store.count(for: .image) == 1)
assert(store.togglePin(fingerprint: rich.fingerprint) == true)
assert(store.items.first?.isPinned == true)
store.record(ClipItem(payloads: rich.payloads, date: Date(), source: "测试应用"))
assert(store.items.first?.isPinned == true)
// 相同文本即使附加格式不同也应去重，并更新来源与时间
let same = capture([[.string: Data("你好".utf8), .rtf: Data("{\\rtf1 你好}".utf8)]])
store.record(same)
assert(store.items.filter { $0.fingerprint == same.fingerprint }.count == 1)
assert(store.items.filter { $0.fingerprint == same.fingerprint }.first?.source == "测试应用")
assert(store.items.filter { $0.text == "你好" }.count == 1)
// 文本仅首尾空白不同也应视为同一内容
let trailing = capture([[.string: Data("你好\n".utf8)]])
store.record(trailing)
assert(store.items.filter { $0.text == "你好\n" }.count == 1)
assert(store.items.filter { $0.text.hasPrefix("你好") }.count == 1)
assert(store.togglePin(fingerprint: rich.fingerprint) == false)
store.enabled = false
store.record(image)
assert(store.items.filter { $0.text == "你好\n" }.count == 1)
store.enabled = true
let reloaded = ClipboardStore(defaults: defaults)
assert(reloaded.items.count == 7 && reloaded.items.filter { $0.text == "你好\n" }.count == 1)
// 拼音首字母搜索：中文内容可用首字母命中
store.clear()
store.record(capture([[.string: Data("会议纪要：下周三评审".utf8)]]))
assert(!store.search("hyjy", kind: nil).isEmpty)
assert(store.search("psj", kind: nil).isEmpty)
// 纯文本粘贴：富文本被丢弃，只保留 string
board.clearContents()
assert(rich.restorePlainText(to: board))
assert(board.string(forType: .string) == "rich")
assert(board.data(forType: .rtf) == nil)
board.clearContents()
let sensitive = NSPasteboardItem()
sensitive.setString("secret", forType: .string)
sensitive.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
board.writeObjects([sensitive])
assert(ClipItem.capture(board, source: "测试") == nil)
store.clear()
assert(ClipboardStore(defaults: defaults).items.isEmpty)

assert(ClipboardStore.retentionOptions.map(\.days) == [7, 15, 30, 90, 180, 365])
assert(ClipboardStore.retentionOptions.map(\.title) == ["7 天", "15 天", "30 天", "90 天", "半年", "一年"])
let retentionSuite = "shiyi.retention.tests.\(UUID().uuidString)"
let retentionDefaults = UserDefaults(suiteName: retentionSuite)!
defer { retentionDefaults.removePersistentDomain(forName: retentionSuite) }
retentionDefaults.set(500, forKey: "clipboardLimit")
let retentionStore = ClipboardStore(defaults: retentionDefaults)
assert(retentionStore.retentionDays == 30)
let now = Date()
let twoDaysAgo = Calendar.current.date(byAdding: .day, value: -2, to: now)!
let tenDaysAgo = Calendar.current.date(byAdding: .day, value: -10, to: now)!
let fortyDaysAgo = Calendar.current.date(byAdding: .day, value: -40, to: now)!
retentionStore.record(ClipItem(payloads: [[NSPasteboard.PasteboardType.string.rawValue: Data("40天前".utf8)]], date: fortyDaysAgo, source: "测试"))
retentionStore.record(ClipItem(payloads: [[NSPasteboard.PasteboardType.string.rawValue: Data("10天前".utf8)]], date: tenDaysAgo, source: "测试"))
retentionStore.record(ClipItem(payloads: [[NSPasteboard.PasteboardType.string.rawValue: Data("2天前".utf8)]], date: twoDaysAgo, source: "测试"))
assert(retentionStore.items.map(\.text) == ["2天前", "10天前"])
retentionStore.retentionDays = 7
assert(retentionStore.items.map(\.text) == ["2天前"])
assert(ClipboardStore(defaults: retentionDefaults).retentionDays == 7)
assert(ClipboardStore(defaults: retentionDefaults).items.map(\.text) == ["2天前"])
// 钉住的记录豁免按天清理
retentionStore.record(ClipItem(payloads: [[NSPasteboard.PasteboardType.string.rawValue: Data("钉住的老记录".utf8)]], date: fortyDaysAgo, source: "测试", isPinned: true))
retentionStore.retentionDays = 7
assert(retentionStore.items.filter { $0.isPinned }.map(\.text) == ["钉住的老记录"])
let threeDaysLater = Calendar.current.date(byAdding: .day, value: 3, to: now)!
assert(!retentionStore.purgeExpired(now: threeDaysLater))
let sixDaysLater = Calendar.current.date(byAdding: .day, value: 6, to: now)!
assert(retentionStore.purgeExpired(now: sixDaysLater))
assert(retentionStore.items.map(\.text) == ["钉住的老记录"])  // 钉住豁免清理
retentionStore.clear()
retentionStore.retentionDays = 0
assert(retentionStore.retentionDays == 1)
retentionStore.retentionDays = 999
assert(retentionStore.retentionDays == 365)

let hotKeyStore = HotKeyStore(defaults: defaults)
assert(hotKeyStore.shortcut == .default)
assert(hotKeyStore.shortcut.displayString == "⌥Space")
assert(hotKeyStore.shortcut.isValid)

let deleteKeyStore = HotKeyStore(defaults: defaults, storageKey: "deleteHotKey", fallback: .deleteDefault)
assert(deleteKeyStore.shortcut == .deleteDefault)
assert(deleteKeyStore.shortcut.displayString == "⌃X")
assert(deleteKeyStore.shortcut.isValid)
deleteKeyStore.shortcut = HotKeyShortcut(keyCode: UInt32(kVK_ANSI_D), carbonModifiers: UInt32(controlKey | shiftKey))
assert(deleteKeyStore.shortcut.displayString == "⌃⇧D")
deleteKeyStore.reset()
assert(deleteKeyStore.shortcut == .deleteDefault)

store.record(capture([[.string: Data("待删除".utf8)]]))
assert(store.search("待删除", kind: nil).count == 1)
store.remove(fingerprint: store.search("待删除", kind: nil)[0].fingerprint)
assert(store.search("待删除", kind: nil).isEmpty)
assert(ClipboardStore(defaults: defaults).search("待删除", kind: nil).isEmpty)

let noModifier = HotKeyShortcut(keyCode: UInt32(kVK_ANSI_V), carbonModifiers: 0)
assert(!noModifier.isValid)
let shiftOnly = HotKeyShortcut(keyCode: UInt32(kVK_ANSI_A), carbonModifiers: UInt32(shiftKey))
assert(!shiftOnly.isValid)
let modifierOnlyKey = HotKeyShortcut(keyCode: UInt32(kVK_Command), carbonModifiers: UInt32(cmdKey))
assert(!modifierOnlyKey.isValid)

let customCombo = HotKeyShortcut(
    keyCode: UInt32(kVK_ANSI_V),
    carbonModifiers: HotKeyShortcut.carbonModifiers(from: [.command, .shift, .capsLock])
)
assert(customCombo.isValid)
assert(customCombo.displayString == "⇧⌘V")
assert(HotKeyShortcut(keyCode: UInt32(kVK_ANSI_K), carbonModifiers: UInt32(controlKey | optionKey)).displayString == "⌃⌥K")
assert(HotKeyShortcut(keyCode: UInt32(kVK_F5), carbonModifiers: UInt32(optionKey)).displayString == "⌥F5")

hotKeyStore.shortcut = customCombo
assert(HotKeyStore(defaults: defaults).shortcut == customCombo)
hotKeyStore.shortcut = shiftOnly
assert(HotKeyStore(defaults: defaults).shortcut == customCombo)
hotKeyStore.reset()
assert(HotKeyStore(defaults: defaults).shortcut == .default)
defaults.set(Data("invalid".utf8), forKey: "toggleHotKey")
assert(HotKeyStore(defaults: defaults).shortcut == .default)

assert(!AutoPaster.shouldTrack(processIdentifier: 0, ownProcessIdentifier: 100))
assert(!AutoPaster.shouldTrack(processIdentifier: 100, ownProcessIdentifier: 100))
assert(AutoPaster.shouldTrack(processIdentifier: 200, ownProcessIdentifier: 100))
let pasteEvents = AutoPaster.pasteKeyEvents(source: nil)
assert(pasteEvents != nil)
if let pasteEvents {
    assert(pasteEvents.keyDown.type == .keyDown)
    assert(pasteEvents.keyUp.type == .keyUp)
    assert(pasteEvents.keyDown.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_V))
    assert(pasteEvents.keyUp.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_V))
    assert(pasteEvents.keyDown.flags.contains(.maskCommand))
    assert(pasteEvents.keyUp.flags.contains(.maskCommand))
}
_ = AutoPaster.isAccessibilityGranted

let themeStore = ThemeStore(defaults: defaults)
assert(themeStore.mode == .system)
themeStore.mode = .dark
assert(ThemeStore(defaults: defaults).mode == .dark)
assert(ThemeStore(defaults: defaults).effectiveTheme == .dark)
themeStore.toggleLightDark()
assert(themeStore.mode == .light)
assert(themeStore.effectiveTheme == .light)
assert(themeStore.palette.panel == ThemePalette.light.panel)

print("PASS: 文字/链接/邮箱/颜色/图片/多文件/富文本原格式恢复、去重、钉住豁免、筛选计数、暂停、保存恢复、敏感标记跳过、清空、按天保留与过期清理、自定义快捷键校验与持久化、明暗主题持久化、自动粘贴事件构造")
