import SwiftUI
import AppKit

/// 讓工具列按鈕可以操作編輯區（設成章標題、插入圖表、選取某段文字）
final class EditorController {
    weak var textView: NSTextView?

    /// 把選取的每一行設成某一層標題；level 0 代表改回一般段落
    func setHeading(_ level: Int) {
        guard let tv = textView else { return }
        let ns = tv.string as NSString
        let lineRange = ns.lineRange(for: tv.selectedRange())
        let block = ns.substring(with: lineRange)
        var lines = block.components(separatedBy: "\n")
        let endsWithNewline = block.hasSuffix("\n")
        if endsWithNewline { lines.removeLast() }
        let changed = lines.map { line -> String in
            var l = line
            while l.hasPrefix("#") { l.removeFirst() }
            l = l.trimmingCharacters(in: .whitespaces)
            if l.isEmpty { return line }
            return level == 0 ? l : String(repeating: "#", count: level) + " " + l
        }
        let replacement = changed.joined(separator: "\n") + (endsWithNewline ? "\n" : "")
        replace(lineRange, with: replacement, select: true)
    }

    /// 在游標所在行的下一行插入一整行
    func insertLine(_ text: String, at index: Int? = nil) {
        guard let tv = textView else { return }
        let ns = tv.string as NSString
        let loc = min(index ?? tv.selectedRange().location, ns.length)
        let lineEnd = ns.lineRange(for: NSRange(location: loc, length: 0))
        var insertAt = NSMaxRange(lineEnd)
        var s = text
        if insertAt > 0, insertAt <= ns.length, ns.character(at: insertAt - 1) != 10 { s = "\n" + s }
        if lineEnd.length == 0 && loc == ns.length { insertAt = ns.length }
        if !s.hasSuffix("\n") { s += "\n" }
        replace(NSRange(location: insertAt, length: 0), with: s, select: false)
        tv.setSelectedRange(NSRange(location: insertAt + (s as NSString).length - 1, length: 0))
    }

    /// 選取的文字前後加上記號（粗體、斜體）
    func wrap(_ mark: String) {
        guard let tv = textView else { return }
        let r = tv.selectedRange()
        let ns = tv.string as NSString
        let selected = r.length > 0 ? ns.substring(with: r) : ""
        replace(r, with: mark + selected + mark, select: false)
        tv.setSelectedRange(NSRange(location: r.location + (mark as NSString).length, length: (selected as NSString).length))
    }

    func select(_ range: NSRange) {
        guard let tv = textView, NSMaxRange(range) <= (tv.string as NSString).length else { return }
        tv.window?.makeFirstResponder(tv)
        tv.setSelectedRange(range)
        tv.scrollRangeToVisible(range)
        tv.showFindIndicator(for: range)
    }

    func replace(_ range: NSRange, with s: String, select: Bool) {
        guard let tv = textView else { return }
        if tv.shouldChangeText(in: range, replacementString: s) {
            tv.textStorage?.replaceCharacters(in: range, with: s)
            tv.didChangeText()
            if select { tv.setSelectedRange(NSRange(location: range.location, length: (s as NSString).length)) }
        }
    }
}

/// 可以把檔案拖進來的文字框
final class DropTextView: NSTextView {
    var onDropFiles: (([URL], Int) -> Void)?

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            let point = convert(sender.draggingLocation, from: nil)
            let index = characterIndexForInsertion(at: point)
            onDropFiles?(urls, index)
            return true
        }
        return super.performDragOperation(sender)
    }
}

/// 內文編輯區：一般文字框，標題、圖、表的那幾行會用顏色標出來
struct BodyEditor: NSViewRepresentable {
    @Binding var text: String
    let controller: EditorController
    var fontSize: CGFloat = 14
    var onDropFiles: ([URL], Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        let tv = DropTextView(usingTextLayoutManager: false)
        tv.minSize = NSSize(width: 0, height: 0)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.containerSize = NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude)
        tv.isRichText = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.font = NSFont.systemFont(ofSize: fontSize)
        tv.textContainerInset = NSSize(width: 10, height: 10)
        tv.autoresizingMask = [.width]
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.textContainer?.widthTracksTextView = true
        tv.registerForDraggedTypes([.fileURL])
        tv.delegate = context.coordinator
        tv.string = text
        tv.onDropFiles = onDropFiles
        scroll.documentView = tv
        scroll.hasVerticalScroller = true
        controller.textView = tv
        context.coordinator.highlight(tv)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tv = scroll.documentView as? DropTextView else { return }
        context.coordinator.parent = self
        tv.onDropFiles = onDropFiles
        controller.textView = tv
        if tv.string != text {
            let sel = tv.selectedRange()
            tv.string = text
            let len = (text as NSString).length
            tv.setSelectedRange(NSRange(location: min(sel.location, len), length: 0))
            context.coordinator.highlight(tv)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: BodyEditor
        init(_ p: BodyEditor) { parent = p }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
            highlight(tv)
        }

        func highlight(_ tv: NSTextView) {
            guard let lm = tv.layoutManager else { return }
            let ns = tv.string as NSString
            let all = NSRange(location: 0, length: ns.length)
            lm.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
            lm.removeTemporaryAttribute(.backgroundColor, forCharacterRange: all)
            ns.enumerateSubstrings(in: all, options: [.byLines]) { line, range, _, _ in
                guard let l = line?.trimmingCharacters(in: .whitespaces) else { return }
                var color: NSColor?
                var bg: NSColor?
                if l.hasPrefix("#") { color = .systemBlue; bg = NSColor.systemBlue.withAlphaComponent(0.08) }
                else if l.hasPrefix("[圖]") || l.hasPrefix("[表]") || l.lowercased().hasPrefix("[figure]") || l.lowercased().hasPrefix("[table]") { color = .systemGreen }
                else if l.hasPrefix("|") { color = .secondaryLabelColor }
                else if l == "[換頁]" { color = .systemOrange }
                if let c = color { lm.addTemporaryAttribute(.foregroundColor, value: c, forCharacterRange: range) }
                if let b = bg { lm.addTemporaryAttribute(.backgroundColor, value: b, forCharacterRange: range) }
            }
        }
    }
}
