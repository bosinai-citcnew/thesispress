import SwiftUI
import ThesisCore

/// 有標題的多行輸入框
struct LabeledEditor: View {
    let title: String
    var hint: String = ""
    @Binding var text: String
    var minHeight: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            if !hint.isEmpty { Text(hint).font(.caption).foregroundColor(.secondary) }
            TextEditor(text: $text)
                .font(.system(size: 14))
                .frame(minHeight: minHeight)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
        }
    }
}

struct InfoPanel: View {
    @Binding var doc: ThesisDocument

    var body: some View {
        Form {
            Section(header: Text("中文").font(.headline)) {
                TextField("論文題目", text: $doc.meta.titleZh)
                TextField("研究生", text: $doc.meta.authorZh)
                TextField("指導教授", text: $doc.meta.advisorZh)
                TextField("學校", text: $doc.meta.school)
                TextField("系所", text: $doc.meta.department)
                Picker("學位", selection: $doc.meta.degree) {
                    Text("碩士").tag("碩士")
                    Text("博士").tag("博士")
                    Text("學士").tag("學士")
                }
                TextField("日期（例如：中華民國 115 年 6 月）", text: $doc.meta.dateZh)
            }
            Section(header: Text("English").font(.headline).padding(.top, 12)) {
                TextField("Title", text: $doc.meta.titleEn)
                TextField("Author", text: $doc.meta.authorEn)
                TextField("Advisor", text: $doc.meta.advisorEn)
                TextField("University", text: $doc.meta.schoolEn)
                TextField("Department", text: $doc.meta.departmentEn)
                TextField("Date (e.g. June 2026)", text: $doc.meta.dateEn)
            }
            Text("封面會用這裡的資料。中文範本以中文為主，英文範本以英文為主；沒填的欄位不會出現。")
                .font(.caption).foregroundColor(.secondary).padding(.top, 8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct AbstractPanel: View {
    @Binding var doc: ThesisDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LabeledEditor(title: "中文摘要", hint: "一行一段", text: $doc.abstractZh, minHeight: 160)
                TextField("中文關鍵詞（用頓號或逗號分開）", text: $doc.keywordsZh)
                LabeledEditor(title: "英文摘要 Abstract", text: $doc.abstractEn, minHeight: 160)
                TextField("Keywords (separate with commas)", text: $doc.keywordsEn)
                LabeledEditor(title: "誌謝", hint: "不需要的話留空，就不會出現這一頁", text: $doc.acknowledgments, minHeight: 120)
            }
            .padding(16)
        }
    }
}

struct ReferencesPanel: View {
    @Binding var doc: ThesisDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("參考文獻").font(.headline)
            Text("一行一筆，照 APA 等格式寫好就行。排版時會自動加上懸掛縮排；預設中文依筆畫、英文依字母排序（可在「版面」關掉）。")
                .font(.caption).foregroundColor(.secondary)
            TextEditor(text: $doc.references)
                .font(.system(size: 13))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
            Text("共 \(doc.referenceEntries.count) 筆").font(.caption).foregroundColor(.secondary)
        }
        .padding(16)
    }
}

struct AppendixPanel: View {
    @Binding var doc: ThesisDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("附錄").font(.headline)
            Text("寫法和內文一樣：# 開頭是附錄標題（例如「# 附錄一　問卷」），也可以放 [圖] 和 [表]。不需要就留空。")
                .font(.caption).foregroundColor(.secondary)
            TextEditor(text: $doc.appendix)
                .font(.system(size: 13))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
        }
        .padding(16)
    }
}

struct LayoutPanel: View {
    @Binding var doc: ThesisDocument
    let fontName: String

    var base: ThesisTemplate { ThesisTemplate.with(id: doc.templateID) }

    func cmBinding(_ key: WritableKeyPath<StyleOverrides, Double?>, _ fallback: Double) -> Binding<Double> {
        Binding(get: { doc.overrides[keyPath: key] ?? (fallback / ThesisTemplate.cm * 10).rounded() / 10 },
                set: { doc.overrides[keyPath: key] = $0 })
    }

    var body: some View {
        let t = doc.template
        Form {
            Text(base.summary).font(.callout).foregroundColor(.secondary).padding(.bottom, 8)

            Picker("紙張", selection: Binding(get: { doc.overrides.paper ?? base.paper }, set: { doc.overrides.paper = $0 })) {
                Text("A4").tag("A4")
                Text("Letter（美式）").tag("Letter")
            }
            Stepper(value: Binding(get: { doc.overrides.bodySize ?? base.bodySize }, set: { doc.overrides.bodySize = $0 }),
                    in: 9...16, step: 0.5) {
                Text("內文字級：\(t.bodySize, specifier: "%.1f") pt")
            }
            Picker("行距", selection: Binding(get: { doc.overrides.lineSpacing ?? base.lineSpacing }, set: { doc.overrides.lineSpacing = $0 })) {
                Text("單行").tag(1.0)
                Text("1.15 倍").tag(1.15)
                Text("1.2 倍").tag(1.2)
                Text("1.5 倍").tag(1.5)
                Text("2 倍").tag(2.0)
            }
            Group {
                Stepper(value: cmBinding(\.marginTopCM, base.marginTop), in: 1...5, step: 0.1) {
                    Text("上邊界：\(t.marginTop / ThesisTemplate.cm, specifier: "%.1f") 公分")
                }
                Stepper(value: cmBinding(\.marginBottomCM, base.marginBottom), in: 1...5, step: 0.1) {
                    Text("下邊界：\(t.marginBottom / ThesisTemplate.cm, specifier: "%.1f") 公分")
                }
                Stepper(value: cmBinding(\.marginLeftCM, base.marginLeft), in: 1...5, step: 0.1) {
                    Text("左邊界：\(t.marginLeft / ThesisTemplate.cm, specifier: "%.1f") 公分")
                }
                Stepper(value: cmBinding(\.marginRightCM, base.marginRight), in: 1...5, step: 0.1) {
                    Text("右邊界：\(t.marginRight / ThesisTemplate.cm, specifier: "%.1f") 公分")
                }
            }
            Toggle("參考文獻自動排序（中文依筆畫、英文依字母）",
                   isOn: Binding(get: { doc.overrides.sortReferences ?? base.sortReferences }, set: { doc.overrides.sortReferences = $0 }))

            HStack {
                Button("還原成範本預設值") { doc.overrides = StyleOverrides() }
                    .disabled(doc.overrides == StyleOverrides())
            }
            .padding(.top, 8)

            if !fontName.isEmpty {
                Text("中文字型：\(fontName)").font(.caption).foregroundColor(.secondary).padding(.top, 8)
            }
            Text("學校如果規定用標楷體而這台 Mac 沒有，預覽和 PDF 會用相近的字型代替；匯出的 Word 檔仍會指定標楷體，在學校電腦打開就會是標楷體。")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
