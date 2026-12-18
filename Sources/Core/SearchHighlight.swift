import Foundation

enum SearchHighlight {
    /// 计算当前搜索词在文本中的命中区间：优先字面命中；未命中时回退拼音首字母子序列匹配
    static func matchRanges(in text: String, query: String) -> [NSRange] {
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

    static func snippet(in ocr: String, query: String) -> String? {
        guard !query.isEmpty, !ocr.isEmpty else { return nil }
        let lines = ocr.split(separator: "\n", omittingEmptySubsequences: true).map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let candidate = lines.first { $0.localizedCaseInsensitiveContains(query) }
            ?? lines.first { !pinyinMatchRanges($0, query: query.lowercased()).isEmpty }
            ?? lines.joined(separator: " ")
        let ranges = matchRanges(in: candidate, query: query)
        guard let first = ranges.first else { return nil }
        // 若命中位置偏后，裁剪前文并加省略号，保证窄列表里能直接看到高亮词
        let ns = candidate as NSString
        if first.location > 10 {
            let start = ns.rangeOfComposedCharacterSequence(at: first.location - 6).location
            return "…" + ns.substring(from: start)
        }
        return candidate
    }

    private static var pinyinInitialCache: [Character: Character] = [:]

    /// 单个字符的拼音首字母（仅中文等非 ASCII 字母需要转换，结果缓存）
    private static func pinyinInitial(of ch: Character) -> Character? {
        if let cached = Self.pinyinInitialCache[ch] { return cached }
        let m = NSMutableString(string: String(ch))
        CFStringTransform(m, nil, kCFStringTransformMandarinLatin, false)
        CFStringTransform(m, nil, kCFStringTransformStripCombiningMarks, false)
        let initial = (m as String).lowercased().first
        Self.pinyinInitialCache[ch] = initial
        return initial
    }

    /// 在文本中按顺序找出首字母恰好组成 query 的字符位置（子序列贪心匹配）
    private static func pinyinMatchRanges(_ text: String, query: String) -> [NSRange] {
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
        guard qi == query.endIndex else { return [] }
        return matched.map { NSRange($0, in: text) }
    }
}
