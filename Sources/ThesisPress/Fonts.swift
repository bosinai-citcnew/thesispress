import AppKit
import ThesisCore

/// 字型：英文用範本指定的字型（通常是 Times New Roman），中文字自動改用標楷體或細明體。
enum FontKit {
    static let kaiCandidates = ["BiauKai", "DFKai-SB", "標楷體", "BiauKaiTC", "Kaiti TC", "STKaiti", "Kaiti SC"]
    static let mingCandidates = ["PMingLiU", "LiSong Pro", "Songti TC", "Apple LiSung", "STSong", "Songti SC"]
    static let fallback = ["PingFang TC", "Heiti TC", "Hiragino Sans GB"]

    private static var cache: [CJKFontKind: String] = [:]
    private static let lock = NSLock()

    /// 這台 Mac 上實際找到的中文字型家族名稱
    static func cjkFamily(_ kind: CJKFontKind) -> String {
        lock.lock(); defer { lock.unlock() }
        if let c = cache[kind] { return c }
        let families = Set(NSFontManager.shared.availableFontFamilies)
        let list = (kind == .kai ? kaiCandidates : mingCandidates) + fallback
        let found = list.first { families.contains($0) } ?? "PingFang TC"
        cache[kind] = found
        return found
    }

    static func cjkHasBold(_ family: String) -> Bool {
        let members = NSFontManager.shared.availableMembers(ofFontFamily: family) ?? []
        return members.contains { m in
            guard m.count > 3, let traits = m[3] as? UInt else { return false }
            return NSFontTraitMask(rawValue: traits).contains(.boldFontMask)
        }
    }

    static func latin(_ name: String, size: CGFloat, bold: Bool, italic: Bool) -> NSFont {
        var f = NSFont(name: name, size: size) ?? NSFont(name: "Times New Roman", size: size) ?? NSFont(name: "Times", size: size) ?? NSFont.systemFont(ofSize: size)
        let fm = NSFontManager.shared
        if bold { f = fm.convert(f, toHaveTrait: .boldFontMask) }
        if italic { f = fm.convert(f, toHaveTrait: .italicFontMask) }
        return f
    }

    /// 英文字型 + 中文字型（中文字自動換成中文字型）
    static func font(_ t: ThesisTemplate, size: CGFloat, bold: Bool = false, italic: Bool = false) -> NSFont {
        let base = latin(t.latinFont, size: size, bold: bold, italic: italic)
        let family = cjkFamily(t.cjkFont)
        var cjk = NSFontDescriptor(fontAttributes: [.family: family])
        if bold, cjkHasBold(family) { cjk = cjk.withSymbolicTraits(.bold) }
        let desc = base.fontDescriptor.addingAttributes([.cascadeList: [cjk]])
        return NSFont(descriptor: desc, size: size) ?? base
    }

    /// 中文字型沒有粗體時，粗體中文字要用描邊模擬
    static func needsFakeBold(_ t: ThesisTemplate) -> Bool { !cjkHasBold(cjkFamily(t.cjkFont)) }

    static func isCJK(_ u: Unicode.Scalar) -> Bool {
        let v = u.value
        return (0x2E80...0x9FFF).contains(v) || (0xF900...0xFAFF).contains(v) || (0xFF00...0xFFEF).contains(v) || (0x3000...0x303F).contains(v)
    }
}
