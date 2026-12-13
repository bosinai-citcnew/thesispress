import Foundation

/// 最簡單的 ZIP 寫入器（不壓縮）。Word 檔（.docx）其實就是一個 ZIP，用它來組裝。
public struct ZipWriter {
    private var data = Data()
    private var central = Data()
    private var count: UInt16 = 0

    public init() {}

    public mutating func add(path: String, contents: Data) {
        let name = Data(path.utf8)
        let crc = CRC32.checksum(contents)
        let offset = UInt32(data.count)
        let size = UInt32(contents.count)
        // 1980-01-01 00:00
        let dosTime: UInt16 = 0
        let dosDate: UInt16 = (0 << 9) | (1 << 5) | 1

        var local = Data()
        local.le32(0x04034b50)
        local.le16(20)          // 需要的版本
        local.le16(0x0800)      // 檔名是 UTF-8
        local.le16(0)           // 不壓縮
        local.le16(dosTime); local.le16(dosDate)
        local.le32(crc); local.le32(size); local.le32(size)
        local.le16(UInt16(name.count)); local.le16(0)
        local.append(name)
        data.append(local)
        data.append(contents)

        var c = Data()
        c.le32(0x02014b50)
        c.le16(20); c.le16(20)
        c.le16(0x0800); c.le16(0)
        c.le16(dosTime); c.le16(dosDate)
        c.le32(crc); c.le32(size); c.le32(size)
        c.le16(UInt16(name.count)); c.le16(0); c.le16(0)
        c.le16(0); c.le16(0); c.le32(0)
        c.le32(offset)
        c.append(name)
        central.append(c)
        count += 1
    }

    public mutating func add(path: String, text: String) { add(path: path, contents: Data(text.utf8)) }

    public func finish() -> Data {
        var out = data
        let cdOffset = UInt32(out.count)
        out.append(central)
        var end = Data()
        end.le32(0x06054b50)
        end.le16(0); end.le16(0)
        end.le16(count); end.le16(count)
        end.le32(UInt32(central.count)); end.le32(cdOffset)
        end.le16(0)
        out.append(end)
        return out
    }
}

/// 讀 ZIP 的目錄，取出「沒壓縮」或交給外部解壓的檔案。壓縮過的內容由 inflate 參數處理（App 用系統的解壓功能）。
public struct ZipReader {
    public struct Entry { public var name: String; public var method: UInt16; public var compressedSize: Int; public var size: Int; public var dataOffset: Int }
    public let data: Data
    public private(set) var entries: [String: Entry] = [:]

    public init?(_ data: Data) {
        self.data = data
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { return nil }
        // 從尾巴找目錄結束標記
        var eocd = -1
        var i = bytes.count - 22
        let stop = max(0, bytes.count - 22 - 65535)
        while i >= stop {
            if bytes[i] == 0x50, bytes[i + 1] == 0x4b, bytes[i + 2] == 0x05, bytes[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return nil }
        func u16(_ p: Int) -> Int { Int(bytes[p]) | Int(bytes[p + 1]) << 8 }
        func u32(_ p: Int) -> Int { u16(p) | u16(p + 2) << 16 }
        let total = u16(eocd + 10)
        var p = u32(eocd + 16)
        for _ in 0..<total {
            guard p + 46 <= bytes.count, u32(p) == 0x02014b50 else { break }
            let method = UInt16(u16(p + 10))
            let csize = u32(p + 20), size = u32(p + 24)
            let nlen = u16(p + 28), elen = u16(p + 30), clen = u16(p + 32)
            let localOff = u32(p + 42)
            guard p + 46 + nlen <= bytes.count else { break }
            let name = String(decoding: bytes[(p + 46)..<(p + 46 + nlen)], as: UTF8.self)
            if localOff + 30 <= bytes.count {
                let lnlen = u16(localOff + 26), lelen = u16(localOff + 28)
                let dataOff = localOff + 30 + lnlen + lelen
                entries[name] = Entry(name: name, method: method, compressedSize: csize, size: size, dataOffset: dataOff)
            }
            p += 46 + nlen + elen + clen
        }
    }

    /// inflate：把「deflate」壓縮的資料解開（原始 deflate，沒有 zlib 標頭）
    public func read(_ name: String, inflate: (Data, Int) -> Data?) -> Data? {
        guard let e = entries[name], e.dataOffset + e.compressedSize <= data.count else { return nil }
        let raw = data.subdata(in: (data.startIndex + e.dataOffset)..<(data.startIndex + e.dataOffset + e.compressedSize))
        switch e.method {
        case 0: return raw
        case 8: return inflate(raw, e.size)
        default: return nil
        }
    }
}

enum CRC32 {
    static let table: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }
    static func checksum(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        d.withUnsafeBytes { (buf: UnsafeRawBufferPointer) in
            for b in buf { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        }
        return c ^ 0xFFFFFFFF
    }
}

extension Data {
    mutating func le16(_ v: UInt16) { append(UInt8(v & 0xFF)); append(UInt8(v >> 8)) }
    mutating func le32(_ v: UInt32) { le16(UInt16(v & 0xFFFF)); le16(UInt16(v >> 16)) }
}

/// 從 PNG／JPEG／GIF 檔頭讀出圖片的像素大小（Word 檔需要知道圖片多大）
public enum ImageInfo {
    public static func pixelSize(_ d: Data) -> (w: Int, h: Int)? {
        let b = [UInt8](d.prefix(256 * 1024))
        if b.count > 24, b[0] == 0x89, b[1] == 0x50, b[2] == 0x4E, b[3] == 0x47 {
            let w = Int(b[16]) << 24 | Int(b[17]) << 16 | Int(b[18]) << 8 | Int(b[19])
            let h = Int(b[20]) << 24 | Int(b[21]) << 16 | Int(b[22]) << 8 | Int(b[23])
            return (w, h)
        }
        if b.count > 10, b[0] == 0x47, b[1] == 0x49, b[2] == 0x46 {
            return (Int(b[6]) | Int(b[7]) << 8, Int(b[8]) | Int(b[9]) << 8)
        }
        if b.count > 4, b[0] == 0xFF, b[1] == 0xD8 {
            var i = 2
            while i + 9 < b.count {
                guard b[i] == 0xFF else { i += 1; continue }
                let marker = b[i + 1]
                if marker == 0xD8 || marker == 0x01 || (0xD0...0xD7).contains(marker) { i += 2; continue }
                let len = Int(b[i + 2]) << 8 | Int(b[i + 3])
                if (0xC0...0xCF).contains(marker), marker != 0xC4, marker != 0xC8, marker != 0xCC {
                    let h = Int(b[i + 5]) << 8 | Int(b[i + 6])
                    let w = Int(b[i + 7]) << 8 | Int(b[i + 8])
                    return (w, h)
                }
                i += 2 + len
            }
        }
        return nil
    }

    public static func fileExtension(_ d: Data) -> String {
        let b = [UInt8](d.prefix(4))
        if b.count >= 4, b[0] == 0x89, b[1] == 0x50 { return "png" }
        if b.count >= 3, b[0] == 0x47, b[1] == 0x49 { return "gif" }
        if b.count >= 2, b[0] == 0xFF, b[1] == 0xD8 { return "jpeg" }
        return "png"
    }
}
