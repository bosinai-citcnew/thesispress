import SwiftUI
import UniformTypeIdentifiers
import ThesisCore

extension UTType {
    /// 論文檔（.thesis）：裡面是 JSON，圖片也一起存進去
    static let thesisDocument = UTType(exportedAs: "tw.thesispress.thesis", conformingTo: .json)
}

struct ThesisFile: FileDocument {
    static var readableContentTypes: [UTType] { [.thesisDocument, .json] }
    static var writableContentTypes: [UTType] { [.thesisDocument] }

    var document: ThesisDocument

    /// 新文件：範本還沒選（templateID 是空的），打開時會先請使用者選範本
    init() {
        document = ThesisDocument(templateID: "")
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        document = try ThesisDocument.decode(data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try document.encoded())
    }
}
