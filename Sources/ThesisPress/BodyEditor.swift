import SwiftUI
import AppKit
import ThesisCore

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

    /// 在游標位置插入引用。英文論文前面補一個空格。
    func insertCitation(_ markup: String, chinese: Bool) {
        guard let tv = textView, !markup.isEmpty else { return }
        tv.window?.makeFirstResponder(tv)
        let r = tv.selectedRange()
        let ns = tv.string as NSString
        var s = markup
        if !chinese, r.location > 0, r.location <= ns.length {
            let prev = ns.substring(with: NSRange(location: r.location - 1, length: 1))
            if prev != " " && prev != "\n" && prev != "(" { s = " " + s }
        }
        replace(r, with: s, select: false)
        tv.setSelectedRange(NSRange(location: r.location + (s as NSString).length, length: 0))
    }

    /// 選取的文字；沒有選取時用游標所在的那一段
    func selectionOrParagraph() -> (range: NSRange, text: String)? {
        guard let tv = textView else { return nil }
        let ns = tv.string as NSString
        var r = tv.selectedRange()
        if r.length == 0 {
            guard ns.length > 0 else { return nil }
            r = ns.paragraphRange(for: NSRange(location: min(r.location, ns.length), length: 0))
            // 不要把結尾的換行算進去
            while r.length > 0, ns.character(at: NSMaxRange(r) - 1) == 10 { r.length -= 1 }
            if r.length > 0 { tv.setSelectedRange(r) }
        }
        let text = ns.substring(with: r)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (r, text)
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
    var onPasteImage: ((Data, Int) -> Void)?
    var onContextAction: ((String) -> Void)?

    /// 右鍵選單：最常用的動作放最上面
    override func menu(for event: NSEvent) -> NSMenu? {
        let base = super.menu(for: event) ?? NSMenu()
        guard onContextAction != nil else { return base }
        let menu = NSMenu()
        func add(_ title: String, _ id: String, _ icon: String? = nil, to m: NSMenu) {
            let item = NSMenuItem(title: title, action: #selector(runContextItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            if let i = icon { item.image = NSImage(systemSymbolName: i, accessibilityDescription: nil) }
            m.addItem(item)
        }
        let ai = NSMenu()
        for a in AIAction.allCases { add(a.name, "ai." + a.rawValue, a.icon, to: ai) }
        let aiItem = NSMenuItem(title: "AI 協作", action: nil, keyEquivalent: "")
        aiItem.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
        aiItem.submenu = ai
        menu.addItem(aiItem)
        add("插入引用…", "cite", "quote.opening", to: menu)
        menu.addItem(.separator())
        add("設成章標題", "h1", nil, to: menu)
        add("設成節標題", "h2", nil, to: menu)
        add("設成小節", "h3", nil, to: menu)
        add("改回一般段落", "h0", nil, to: menu)
        add("粗體", "bold", "bold", to: menu)
        menu.addItem(.separator())
        add("插入圖片…", "image", "photo", to: menu)
        add("插入表格", "table", "tablecells", to: menu)
        menu.addItem(.separator())
        for item in base.items {
            base.removeItem(item)
            menu.addItem(item)
        }
        return menu
    }

    @objc func runContextItem(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String { onContextAction?(id) }
    }

    /// 從 Word、Google 文件、網頁貼上時，把標題、粗體、清單、表格轉成標記；只有圖片時插入成圖
    override func paste(_ sender: Any?) {
        let pb = NSPasteboard.general
        if let md = RichText.markup(from: pb), !md.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            insertText(md, replacementRange: selectedRange())
            return
        }
        let hasText = pb.availableType(from: [.string]) != nil
        if !hasText, let handler = onPasteImage, let img = NSImage(pasteboard: pb),
           let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            handler(png, selectedRange().location)
            return
        }
        if hasText, let plain = pb.string(forType: .string), plain.contains("\n") {
            // 純文字也幫忙認出「第一章」這類標題
            insertText(Markup.guessHeadings(plain), replacementRange: selectedRange())
            return
        }
        super.paste(sender)
    }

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
    var onPasteImage: (Data, Int) -> Void = { _, _ in }
    var onContextAction: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        let tv = DropTextView(usingTextLayoutManager: false)
        tv.minSize = NSSize(width: 0, height: 0)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.size = NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude)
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
        tv.onPasteImage = onPasteImage
        tv.onContextAction = onContextAction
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
        tv.onPasteImage = onPasteImage
        tv.onContextAction = onContextAction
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

        static let citeRegex = try! NSRegularExpression(pattern: "\\[-?@[^\\[\\]\\n]+\\]|(?<![A-Za-z0-9_\\[\\-@.])@[A-Za-z][A-Za-z0-9_:\\-]*[0-9][a-z]?")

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
            // 引用 [@代號] 用紫色
            for m in Self.citeRegex.matches(in: tv.string, range: all) {
                lm.addTemporaryAttribute(.foregroundColor, value: NSColor.systemPurple, forCharacterRange: m.range)
            }
        }
    }
}
