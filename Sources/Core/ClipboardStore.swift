import Cocoa
import CryptoKit

enum ClipKind: String, Codable, CaseIterable {
    case text = "文字", image = "图片", file = "文件", link = "链接", email = "邮箱", color = "颜色", other = "其他"
}
struct ClipItem: Codable {
    let payloads: [[String: Data]]
    let date: Date
    let source: String
    var isPinned: Bool

    init(payloads: [[String: Data]], date: Date, source: String, isPinned: Bool = false) {
        self.payloads = payloads
        self.date = date
        self.source = source
        self.isPinned = isPinned
    }

    enum CodingKeys: String, CodingKey {
        case payloads, date, source, isPinned
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        payloads = try container.decode([[String: Data]].self, forKey: .payloads)
        date = try container.decode(Date.self, forKey: .date)
        source = try container.decode(String.self, forKey: .source)
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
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
final class ClipboardStore {
    static let defaultRetentionDays = 30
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
    var enabled: Bool {
        get { defaults.object(forKey: "clipboardEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "clipboardEnabled") }
    }
    var retentionDays: Int {
        get { let value = defaults.integer(forKey: "clipboardRetentionDays"); return value > 0 ? min(value, 365) : Self.defaultRetentionDays }
        set { defaults.set(max(1, min(newValue, 365)), forKey: "clipboardRetentionDays"); trim() }
    }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = []
        if let data = defaults.data(forKey: "clipboardItemsV2"), let saved = try? PropertyListDecoder().decode([ClipItem].self, from: data) { items = saved }
        trim()
    }
    func record(_ item: ClipItem) {
        guard enabled, item.size <= 20_000_000 else { return }
        let fingerprint = item.fingerprint
        let wasPinned = item.isPinned || items.contains { $0.fingerprint == fingerprint && $0.isPinned }
        items.removeAll { $0.fingerprint == fingerprint }
        var inserted = item
        inserted.isPinned = wasPinned
        items.insert(inserted, at: 0)
        trim()
    }
    @discardableResult
    func togglePin(fingerprint: String) -> Bool {
        guard let idx = items.firstIndex(where: { $0.fingerprint == fingerprint }) else { return false }
        items[idx].isPinned.toggle()
        save()
        return items[idx].isPinned
    }
    func remove(fingerprint: String) {
        items.removeAll { $0.fingerprint == fingerprint }
        save()
    }
    func count(for kind: ClipKind?) -> Int {
        guard let kind else { return items.count }
        return items.reduce(0) { $0 + ($1.kind == kind ? 1 : 0) }
    }
    func clear() { items = []; save() }
    @discardableResult
    func purgeExpired(now: Date = Date()) -> Bool {
        let cutoff = retentionCutoff(from: now)
        guard items.contains(where: { !$0.isPinned && $0.date < cutoff }) else { return false }
        trim(now: now)
        return true
    }
    private func retentionCutoff(from now: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -retentionDays, to: now) ?? now.addingTimeInterval(-Double(retentionDays) * 86_400)
    }
    private func trim(now: Date = Date()) {
        let cutoff = retentionCutoff(from: now)
        let pinned = items.filter { $0.isPinned }
        var bytes = 0
        let kept = items.filter { !$0.isPinned && $0.date >= cutoff }.prefix { item in bytes += item.size; return bytes <= 100_000_000 }
        items = pinned + Array(kept)
        save()
    }
    private func save() { if let data = try? PropertyListEncoder().encode(items) { defaults.set(data, forKey: "clipboardItemsV2") } }
    func search(_ query: String, kind: ClipKind? = nil) -> [ClipItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let results = items.filter { item in
            guard kind == nil || item.kind == kind else { return false }
            if q.isEmpty { return true }
            let plain = (item.title + " " + item.text + " " + item.source + " " + item.files.map { $0.path }.joined(separator: " ")).lowercased()
            return plain.contains(q) || item.pinyinInitials.contains(q)
        }
        // 钉住的记录永远排在最前，其余按时间倒序
        return results.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.date > b.date
        }
    }
}
