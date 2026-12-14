import SwiftUI
import AppKit
import PDFKit
import ThesisCore

/// 右邊的即時預覽：內容一改，停下來半秒後在背景重新排版
final class PreviewModel: ObservableObject {
    @Published var pdf: Data = Data()
    @Published var pageCount = 0
    @Published var rendering = false
    @Published var missingImages: [String] = []
    @Published var missingCitations: [String] = []
    @Published var cjkFontName = ""
    var pageLabels: [String: String] = [:]

    private let queue = DispatchQueue(label: "tw.thesispress.render", qos: .userInitiated)
    private var pending: DispatchWorkItem?
    private var generation = 0

    func schedule(_ doc: ThesisDocument, delay: Double = 0.6) {
        pending?.cancel()
        generation += 1
        let gen = generation
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            DispatchQueue.main.async { self.rendering = true }
            let composed = Composer.compose(doc)
            let result = PDFRenderer(composed, assets: doc.assets).render()
            let font = FontKit.cjkFamily(composed.template.cjkFont)
            DispatchQueue.main.async {
                guard gen == self.generation else { return }
                self.pdf = result.pdf
                self.pageCount = result.pageCount
                self.pageLabels = result.pageLabels
                self.missingImages = composed.missingAssets
                self.missingCitations = composed.missingCitations
                self.cjkFontName = font
                self.rendering = false
            }
        }
        pending = work
        queue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// 匯出用：直接排一次，拿到最新的結果
    static func renderNow(_ doc: ThesisDocument) -> (RenderResult, ComposedDocument) {
        let composed = Composer.compose(doc)
        return (PDFRenderer(composed, assets: doc.assets).render(), composed)
    }
}

struct PDFPreview: NSViewRepresentable {
    let data: Data

    final class Coordinator { var lastData = Data() }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displaysPageBreaks = true
        v.backgroundColor = NSColor.underPageBackgroundColor
        return v
    }

    func updateNSView(_ v: PDFView, context: Context) {
        guard data != context.coordinator.lastData, !data.isEmpty else { return }
        context.coordinator.lastData = data
        // 換內容時保持在原來那一頁
        let pageIndex: Int = {
            guard let doc = v.document, let p = v.currentPage else { return 0 }
            return doc.index(for: p)
        }()
        let point = v.currentDestination?.point
        guard let newDoc = PDFDocument(data: data) else { return }
        v.document = newDoc
        if let page = newDoc.page(at: min(pageIndex, max(newDoc.pageCount - 1, 0))) {
            if let pt = point { v.go(to: PDFDestination(page: page, at: pt)) } else { v.go(to: page) }
        }
    }
}
