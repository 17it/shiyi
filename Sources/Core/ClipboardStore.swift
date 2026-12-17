import Cocoa
import CryptoKit

/// 记录类型，按内容自动识别
enum ClipKind: String, Codable, CaseIterable {
    case text = "文字", image = "图片", file = "文件", link = "链接", email = "邮箱", color = "颜色", other = "其他"
}
/// 一条剪贴板记录：各格式的原始数据、时间、来源，以及置顶与贴屏两个状态；fingerprint 用于去重
struct ClipItem: Codable {
    let payloads: [[String: Data]]
    let date: Date
    let source: String
    var isPinned: Bool
    /// 贴屏状态按记录独立保存：每张图片只影响自己的按钮与徽章
    var isScreenPinned: Bool

    init(payloads: [[String: Data]], date: Date, source: String, isPinned: Bool = false, isScreenPinned: Bool = false) {
        self.payloads = payloads
        self.date = date
        self.source = source
        self.isPinned = isPinned
        self.isScreenPinned = isScreenPinned
    }

    var text: String {
        for payload in payloads {
            if let data = payload[NSPasteboard.PasteboardType.string.rawValue], let value = String(data: data, encoding: .utf8) { return value }
        }
        return ""
    }
    var files: [URL] { payloads.compactMap { $0[NSPasteboard.PasteboardType.fileURL.rawValue].flatMap { String(data: $0, encoding: .utf8) }.flatMap(URL.init(string:)) } }
    var image: NSImage? {
        for payload in payloads { for type in [NSPasteboard.PasteboardType.png, .tiff] { if let data = payload[type.rawValue], let image = NSImage(data: data) { return image } } }
        return nil
    }
    var kind: ClipKind {
        if !files.isEmpty { return .file }
        if payloads.contains(where: { $0[NSPasteboard.PasteboardType.png.rawValue] != nil || $0[NSPasteboard.PasteboardType.tiff.rawValue] != nil }) { return .image }
        if payloads.contains(where: { $0[NSPasteboard.PasteboardType.color.rawValue] != nil }) { return .color }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.range(of: "^#[0-9a-fA-F]{3}([0-9a-fA-F]{3})?([0-9a-fA-F]{2})?$", options: .regularExpression) != nil { return .color }
        if value.range(of: "^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$", options: .regularExpression) != nil { return .email }
        if let url = URL(string: value), ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") { return .link }
        if !value.isEmpty { return .text }
        return .other
    }
    var title: String {
        if !files.isEmpty { return files.map { $0.lastPathComponent }.joined(separator: "、") }
        if !text.isEmpty {
            // 列表行只展示首行内容片段，避免多行内容被压成一行后看起来"都一样"
            let firstLine = text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
            return String(firstLine.prefix(300))
        }
        return kind == .image ? "图片" : "\(kind.rawValue)内容"
    }
    /// 标题/正文/来源的拼音首字母串，供搜索匹配（如"会议" -> "hy"）
    var pinyinInitials: String {
        let sample = String((title + " " + text + " " + source).prefix(300))
        let mutable = NSMutableString(string: sample)
        CFStringTransform(mutable, nil, kCFStringTransformMandarinLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripCombiningMarks, false)
        let initials = (mutable as String).split(separator: " ").compactMap { $0.first }
        return initials.reduce(into: "") { $0.append($1) }.lowercased()
    }
    var previewTag: String {
        switch kind {
        case .text:
            if payloads.contains(where: { $0[NSPasteboard.PasteboardType.rtf.rawValue] != nil || $0[NSPasteboard.PasteboardType.html.rawValue] != nil }) {
                return "富文本 · UTF-8"
            }
            return "纯文本 · UTF-8"
        case .image:
            if payloads.contains(where: { $0[NSPasteboard.PasteboardType.png.rawValue] != nil }) { return "图片 · PNG" }
            return "图片 · TIFF"
        case .file:
            if files.count == 1, let ext = files.first?.pathExtension, !ext.isEmpty {
                return "\(ext.uppercased()) 文件"
            }
            return "文件引用"
        case .link: return "URL 链接"
        case .email: return "邮箱地址"
        case .color: return "颜色值"
        case .other: return "其他格式"
        }
    }
    var size: Int { payloads.reduce(0) { $0 + $1.values.reduce(0) { $0 + $1.count } } }
    var fingerprint: String {
        // 只对核心内容类型做指纹并归一化文本首尾空白，避免应用附加的私有格式和尾换行破坏去重
        let stringType = NSPasteboard.PasteboardType.string.rawValue
        let coreTypes = [stringType, NSPasteboard.PasteboardType.png.rawValue, NSPasteboard.PasteboardType.fileURL.rawValue]
        let normalize: (String, Data) -> Data = { key, data in
            guard key == stringType else { return data }
            let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            return Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        }
        let encode: ([String], [String: Data]) -> [Data] = { keys, payload in
            keys.map { Data($0.utf8) + normalize($0, payload[$0]!) } + [Data([0])]
        }
        let primary = payloads.map { encode($0.keys.filter { coreTypes.contains($0) }.sorted(), $0) }
        let groups = primary.allSatisfy(\.isEmpty) ? payloads.map { encode($0.keys.sorted(), $0) } : primary
        let data = groups.flatMap { $0 }.reduce(Data(), +)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    /// 把全部原始格式写回剪贴板
    @discardableResult func restore(to board: NSPasteboard) -> Bool {
        let entries = payloads.map { payload -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in payload { item.setData(data, forType: .init(type)) }
            return item
        }
        guard !entries.isEmpty else { return false }
        board.clearContents()
        return board.writeObjects(entries)
    }
    /// 仅以纯文本写回剪贴板，丢弃富文本/HTML 等格式（用于"粘贴为纯文本"）
    @discardableResult func restorePlainText(to board: NSPasteboard) -> Bool {
        let plain = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plain.isEmpty else { return false }
        board.clearContents()
        board.setString(plain, forType: .string)
        return true
    }
    /// 从剪贴板抓取一条记录；跳过标记为敏感或临时的内容，空文本或超过 20MB 时返回 nil
    static func capture(_ board: NSPasteboard, source: String) -> ClipItem? {
        let excluded = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType"]
        guard let entries = board.pasteboardItems, !entries.isEmpty else { return nil }
        var total = 0
        var payloads: [[String: Data]] = []
        for item in entries {
            guard !excluded.contains(where: { item.types.contains(.init($0)) }) else { return nil }
            var payload: [String: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    total += data.count
                    guard total <= 20_000_000 else { return nil }
                    payload[type.rawValue] = data
                }
            }
            if !payload.isEmpty { payloads.append(payload) }
        }
        guard !payloads.isEmpty else { return nil }
        let clip = ClipItem(payloads: payloads, date: Date(), source: source)
        if clip.kind == .text && clip.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        return clip
    }
}
/// 历史记录仓库：入库去重、过期清理、检索与持久化（UserDefaults）
final class ClipboardStore {
    static let defaultRetentionDays = 30
    /// UserDefaults 中的键名
    private enum StorageKey {
        static let items = "clipboardItems"
        static let enabled = "clipboardEnabled"
        static let retentionDays = "clipboardRetentionDays"
    }
    static let retentionOptions: [(days: Int, title: String)] = [
        (7, "7 天"),
        (15, "15 天"),
        (30, "30 天"),
        (90, "90 天"),
        (180, "半年"),
        (365, "一年"),
    ]
    private let defaults: UserDefaults
    private(set) var items: [ClipItem]
    /// 拼音首字母按内容指纹缓存：单次转换约 1.4ms，不缓存时每次按键都要全量重算
    private var pinyinCache: [String: String] = [:]
    var enabled: Bool {
        get { defaults.object(forKey: StorageKey.enabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: StorageKey.enabled) }
    }
    var retentionDays: Int {
        get { let value = defaults.integer(forKey: StorageKey.retentionDays); return value > 0 ? min(value, 365) : Self.defaultRetentionDays }
        set { defaults.set(max(1, min(newValue, 365)), forKey: StorageKey.retentionDays); trim() }
    }
    /// 读取已保存的记录并清理过期项
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = []
        if let data = defaults.data(forKey: StorageKey.items), let saved = try? PropertyListDecoder().decode([ClipItem].self, from: data) { items = saved }
        trim()
    }
    /// 入库：同内容去重后放到最前，保留原有的置顶与贴屏状态，随后清理超限记录
    func record(_ item: ClipItem) {
        guard enabled, item.size <= 20_000_000 else { return }
        let fingerprint = item.fingerprint
        let wasPinned = item.isPinned || items.contains { $0.fingerprint == fingerprint && $0.isPinned }
        let wasScreenPinned = item.isScreenPinned || items.contains { $0.fingerprint == fingerprint && $0.isScreenPinned }
        items.removeAll { $0.fingerprint == fingerprint }
        var inserted = item
        inserted.isPinned = wasPinned
        inserted.isScreenPinned = wasScreenPinned
        items.insert(inserted, at: 0)
        _ = pinyinInitials(of: inserted)
        trim()
    }
    @discardableResult
    /// 切换置顶状态，返回切换后的状态
    func togglePin(fingerprint: String) -> Bool {
        guard let idx = items.firstIndex(where: { $0.fingerprint == fingerprint }) else { return false }
        items[idx].isPinned.toggle()
        save()
        return items[idx].isPinned
    }
    @discardableResult
    /// 切换贴屏状态（仅内存，不落盘），返回切换后的状态
    func toggleScreenPin(fingerprint: String) -> Bool {
        guard let idx = items.firstIndex(where: { $0.fingerprint == fingerprint }) else { return false }
        items[idx].isScreenPinned.toggle()
        save()
        return items[idx].isScreenPinned
    }
    /// 按指纹删除单条记录
    func remove(fingerprint: String) {
        items.removeAll { $0.fingerprint == fingerprint }
        save()
    }
    /// 某类型的记录数，kind 为 nil 时统计全部
    func count(for kind: ClipKind?) -> Int {
        guard let kind else { return items.count }
        return items.reduce(0) { $0 + ($1.kind == kind ? 1 : 0) }
    }
    /// 清空全部历史
    func clear() { items = []; pinyinCache.removeAll(); save() }
    /// 后台预热已有记录的拼音首字母，避免启动后首次搜索卡顿；结果回主线程合并
    func prewarmPinyin() {
        // 已有的键在主线程取好，后台只读记录快照，结果回主线程合并，避免并发读写缓存
        let snapshot = items
        let known = Set(pinyinCache.keys)
        DispatchQueue.global(qos: .utility).async {
            var computed: [String: String] = [:]
            for item in snapshot where !known.contains(item.fingerprint) {
                computed[item.fingerprint] = item.pinyinInitials
            }
            DispatchQueue.main.async { self.pinyinCache.merge(computed) { _, new in new } }
        }
    }
    /// 读取缓存的拼音首字母，未命中时计算并写入缓存
    private func pinyinInitials(of item: ClipItem) -> String {
        let key = item.fingerprint
        if let cached = pinyinCache[key] { return cached }
        let value = item.pinyinInitials
        pinyinCache[key] = value
        return value
    }
    @discardableResult
    /// 清理过期记录，返回是否有变化（置顶记录不算过期）
    func purgeExpired(now: Date = Date()) -> Bool {
        let cutoff = retentionCutoff(from: now)
        guard items.contains(where: { !$0.isPinned && $0.date < cutoff }) else { return false }
        trim(now: now)
        return true
    }
    /// 保留天数对应的截止时间
    private func retentionCutoff(from now: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -retentionDays, to: now) ?? now.addingTimeInterval(-Double(retentionDays) * 86_400)
    }
    /// 清理超期与超量的记录，置顶记录豁免
    private func trim(now: Date = Date()) {
        let cutoff = retentionCutoff(from: now)
        let pinned = items.filter { $0.isPinned }
        var bytes = 0
        let kept = items.filter { !$0.isPinned && $0.date >= cutoff }.prefix { item in bytes += item.size; return bytes <= 100_000_000 }
        items = pinned + Array(kept)
        save()
    }
    /// 贴屏是内存级状态，落盘前统一归零，磁盘上不保留该字段的有效值
    private func save() {
        var persisted = items
        for i in persisted.indices { persisted[i].isScreenPinned = false }
        if let data = try? PropertyListEncoder().encode(persisted) { defaults.set(data, forKey: StorageKey.items) }
    }
    /// 检索：字面包含或拼音首字母命中；置顶记录排最前，其余按时间倒序
    func search(_ query: String, kind: ClipKind? = nil) -> [ClipItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let results = items.filter { item in
            guard kind == nil || item.kind == kind else { return false }
            if q.isEmpty { return true }
            let plain = (item.title + " " + item.text + " " + item.source + " " + item.files.map { $0.path }.joined(separator: " ")).lowercased()
            return plain.contains(q) || pinyinInitials(of: item).contains(q)
        }
        // 钉住的记录永远排在最前，其余按时间倒序
        return results.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.date > b.date
        }
    }
}
