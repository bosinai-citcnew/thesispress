import AppKit
import Compression
import ThesisCore

enum ImportError: LocalizedError {
    case unreadable(String)
    case badLink
    case notShared
    case network(String)

    var errorDescription: String? {
        switch self {
        case .unreadable(let name): return "讀不出「\(name)」的內容。可以試著在 Word 另存成 .docx 再匯入。"
        case .badLink: return "這不像 Google 文件的連結。請在 Google 文件按「共用」→「複製連結」，再貼上來。"
        case .notShared: return "這份 Google 文件沒有開放給「知道連結的任何人」檢視，所以讀不到。請在 Google 文件按「共用」，把「一般存取權」改成「知道連結的任何人」，再試一次。"
        case .network(let m): return "連不上 Google：\(m)"
        }
    }
}

struct ImportResult {
    var text: String
    var images: [String: Data]
    var title: String?
}

enum Importer {
    static let documentExtensions: Set<String> = ["docx", "doc", "rtf", "txt", "md", "markdown", "text", "odt", "html", "htm"]
    /// 文獻檔：BibTeX、RIS、Zotero 的 CSL JSON、PubMed 的 .nbib（RIS 格式）
    static let referenceExtensions: Set<String> = ["bib", "bibtex", "ris", "json", "nbib", "enw"]
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "tif", "tiff", "heic", "bmp", "pdf"]

    /// 解開 ZIP 裡用 deflate 壓縮的資料
    static func inflate(_ data: Data, _ size: Int) -> Data? {
        if size == 0 { return Data() }
        if data.isEmpty { return nil }
        var out = Data(count: size)
        let n = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
                guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                      let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, size, s, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        return n == size ? out : nil
    }

    /// 給圖片一個不重複的名稱
    static func uniqueName(_ base: String, existing: Set<String>) -> String {
        let clean = base.replacingOccurrences(of: "|", with: "-").replacingOccurrences(of: " ", with: "-")
        if !existing.contains(clean) { return clean }
        let ext = (clean as NSString).pathExtension
        let stem = (clean as NSString).deletingPathExtension
        var i = 2
        while existing.contains("\(stem)-\(i).\(ext)") { i += 1 }
        return "\(stem)-\(i).\(ext)"
    }

    /// 圖片檔轉成 PNG／JPEG 資料（HEIC、TIFF、PDF 這類 Word 不一定看得懂的格式先轉成 PNG）
    static func imageData(_ url: URL) -> (Data, String)? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let ext = url.pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "gif"].contains(ext) { return (data, ext == "jpg" ? "jpeg" : ext) }
        guard let img = NSImage(data: data), let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { return nil }
        return (png, "png")
    }

    static func importDocument(_ url: URL, existing: Set<String>) throws -> ImportResult {
        let ext = url.pathExtension.lowercased()
        let name = url.lastPathComponent
        if ext == "docx" {
            guard let data = try? Data(contentsOf: url) else { throw ImportError.unreadable(name) }
            return try importDocx(data, name: name, existing: existing, prefix: nil)
        }
        if ["txt", "md", "markdown", "text"].contains(ext) {
            guard let data = try? Data(contentsOf: url), let s = decodeText(data) else { throw ImportError.unreadable(name) }
            return ImportResult(text: Markup.guessHeadings(s), images: [:], title: nil)
        }
        // .doc、.rtf、.odt、.html：交給 macOS 讀成純文字
        var attrs: NSDictionary?
        guard let a = try? NSAttributedString(url: url, options: [:], documentAttributes: &attrs) else {
            throw ImportError.unreadable(name)
        }
        // 保留標題、粗體、斜體、清單和表格
        let text = RichText.markup(a).replacingOccurrences(of: "\u{0C}", with: "\n[換頁]\n")
        return ImportResult(text: Markup.guessHeadings(text), images: [:], title: nil)
    }

    static func importDocx(_ data: Data, name: String, existing: Set<String>, prefix: String?) throws -> ImportResult {
        var p = prefix ?? "img"
        if prefix == nil {
            var k = 1
            while existing.contains(where: { $0.hasPrefix("doc\(k)-") }) { k += 1 }
            p = "doc\(k)-"
        }
        guard let r = DocxReader.read(data, imagePrefix: p, inflate: inflate) else { throw ImportError.unreadable(name) }
        return ImportResult(text: Markup.guessHeadings(r.body), images: r.images, title: r.title)
    }

    static func decodeText(_ d: Data) -> String? {
        if let s = String(data: d, encoding: .utf8) { return s }
        if d.count >= 2, (d[0] == 0xFF && d[1] == 0xFE) || (d[0] == 0xFE && d[1] == 0xFF), let s = String(data: d, encoding: .utf16) { return s }
        let big5 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5_HKSCS_1999.rawValue)))
        if let s = String(data: d, encoding: big5) { return s }
        return String(data: d, encoding: .macOSRoman)
    }

    // MARK: - Google 文件

    static func googleDocID(_ link: String) -> String? {
        let s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let r = s.range(of: "/document/d/([A-Za-z0-9_-]{20,})", options: .regularExpression) else { return nil }
        return String(s[r]).replacingOccurrences(of: "/document/d/", with: "")
    }

    /// 用分享連結下載 Google 文件（Word 格式）。不用登入，但文件要開放「知道連結的任何人」檢視。
    static func fetchGoogleDoc(_ link: String) async throws -> ImportResult {
        guard let id = googleDocID(link),
              let url = URL(string: "https://docs.google.com/document/d/\(id)/export?format=docx") else { throw ImportError.badLink }
        var req = URLRequest(url: url)
        req.timeoutInterval = 60
        let result: (Data, URLResponse)
        do { result = try await URLSession.shared.data(for: req) }
        catch { throw ImportError.network(error.localizedDescription) }
        let (data, resp) = result
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        // 沒開放的文件會被轉到登入頁（HTML），不是 ZIP
        guard status == 200, data.count > 4, data[0] == 0x50, data[1] == 0x4B else { throw ImportError.notShared }
        return try importDocx(data, name: "Google 文件", existing: [], prefix: "gdoc-img")
    }
}
