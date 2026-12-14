import SwiftUI
import AppKit
import Security
import ThesisCore

/// API 金鑰只存在 macOS 鑰匙圈，不寫進論文檔、不寫進設定檔
enum KeyStore {
    static let service = "tw.thesispress.ai-key"

    static func get(_ p: AIProvider) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: p.rawValue,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data,
              let s = String(data: d, encoding: .utf8), !s.isEmpty else { return nil }
        return s
    }

    @discardableResult
    static func set(_ key: String, for p: AIProvider) -> Bool {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        remove(p)
        guard !k.isEmpty else { return true }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: p.rawValue,
                                kSecAttrLabel as String: "論文排版小幫手：\(p.name) API 金鑰",
                                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked,
                                kSecValueData as String: Data(k.utf8)]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func remove(_ p: AIProvider) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: p.rawValue]
        SecItemDelete(q as CFDictionary)
    }

    static func has(_ p: AIProvider) -> Bool { get(p) != nil }
}

/// 選哪一家、用哪個模型：存在一般設定（不含金鑰）
enum AIPrefs {
    static var provider: AIProvider {
        get { AIProvider(rawValue: UserDefaults.standard.string(forKey: "ai.provider") ?? "") ?? .claude }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "ai.provider") }
    }
    static func model(_ p: AIProvider) -> String {
        let s = UserDefaults.standard.string(forKey: "ai.model.\(p.rawValue)") ?? ""
        return s.isEmpty ? p.defaultModel : s
    }
    static func setModel(_ m: String, for p: AIProvider) {
        let t = m.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == p.defaultModel { UserDefaults.standard.removeObject(forKey: "ai.model.\(p.rawValue)") }
        else { UserDefaults.standard.set(t, forKey: "ai.model.\(p.rawValue)") }
    }
}

let aiPrivacyNote = "只有你按下「送出」時，才會把你選取的那段文字和這次的指令送到你選的那一家。不會送出姓名、學校、摘要或其他章節，App 也不會記錄或回傳任何資料。用網頁版時，文字只會複製到剪貼簿，由你自己貼上。"

/// 設定三家的金鑰和模型
struct AISettingsSheet: View {
    var onClose: () -> Void
    @State private var provider: AIProvider = AIPrefs.provider
    @State private var keyInput = ""
    @State private var model = ""
    @State private var saved: [AIProvider: Bool] = [:]
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AI 設定").font(.title2).bold()
            Text("用自己的 API 金鑰，就能在 App 裡直接拿到結果；沒有金鑰也可以用網頁版（會幫你複製文字並打開網站）。")
                .font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            Picker("", selection: $provider) {
                ForEach(AIProvider.allCases) { p in Text(p.name).tag(p) }
            }
            .pickerStyle(.segmented).labelsHidden()
            .onChange(of: provider) { _ in load() }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: saved[provider] == true ? "checkmark.seal.fill" : "key")
                            .foregroundColor(saved[provider] == true ? .green : .secondary)
                        Text(saved[provider] == true ? "\(provider.name) 的金鑰已經存在鑰匙圈" : "還沒有 \(provider.name) 的金鑰")
                        Spacer()
                        Button("去 \(provider.company) 申請金鑰") { NSWorkspace.shared.open(provider.keyPage) }
                            .buttonStyle(.link)
                    }
                    HStack {
                        SecureField(saved[provider] == true ? "貼上新的金鑰可以取代舊的" : "在這裡貼上 API 金鑰", text: $keyInput)
                            .textFieldStyle(.roundedBorder)
                        Button("儲存") {
                            if KeyStore.set(keyInput, for: provider) {
                                keyInput = ""; note = "已經存到鑰匙圈。"
                            } else { note = "存不進鑰匙圈，請再試一次。" }
                            refresh()
                        }
                        .disabled(keyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        if saved[provider] == true {
                            Button("刪除金鑰", role: .destructive) { KeyStore.remove(provider); note = "已經從鑰匙圈刪除。"; refresh() }
                        }
                    }
                    HStack {
                        Text("模型")
                        TextField(provider.defaultModel, text: $model).textFieldStyle(.roundedBorder)
                            .onSubmit { AIPrefs.setModel(model, for: provider) }
                        Button("用預設") { model = provider.defaultModel; AIPrefs.setModel(model, for: provider) }
                    }
                    Text("模型名稱各家會更新；如果出現「找不到模型」，到 \(provider.company) 的說明頁查新的名稱貼在這裡。")
                        .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(6)
            }
            if let n = note { Text(n).font(.callout).foregroundColor(.green) }
            Label {
                Text(aiPrivacyNote + " 金鑰只存在這台 Mac 的鑰匙圈，不會寫進論文檔。")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: { Image(systemName: "lock.shield") }
                .font(.caption).foregroundColor(.secondary)
            Text("使用 API 會由那一家依用量向你的帳戶收費。更新 App 之後第一次使用，Mac 可能會問要不要讓 App 讀取鑰匙圈，按「永遠允許」即可。")
                .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("完成") { AIPrefs.setModel(model, for: provider); AIPrefs.provider = provider; onClose() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 560)
        .onAppear { load() }
    }

    func load() { model = AIPrefs.model(provider); keyInput = ""; note = nil; refresh() }
    func refresh() { for p in AIProvider.allCases { saved[p] = KeyStore.has(p) } }
}

/// 對選取的文字使用 AI：潤飾、改學術語氣、翻譯、說明…
struct AIAssistSheet: View {
    let text: String
    let chineseDoc: Bool
    var startAction: AIAction = .polish
    var onApply: (String, Bool) -> Void      // 文字、true＝取代原文，false＝插在後面
    var onClose: () -> Void

    @State private var provider: AIProvider = AIPrefs.provider
    @State private var action: AIAction = .polish
    @State private var custom = ""
    @State private var working = false
    @State private var result = ""
    @State private var error: String?
    @State private var hasKey: [AIProvider: Bool] = [:]
    @State private var showSettings = false
    @State private var copied = false
    @State private var task: Task<Void, Never>?

    init(text: String, chineseDoc: Bool, startAction: AIAction = .polish,
         onApply: @escaping (String, Bool) -> Void, onClose: @escaping () -> Void) {
        self.text = text; self.chineseDoc = chineseDoc; self.startAction = startAction
        self.onApply = onApply; self.onClose = onClose
        _action = State(initialValue: startAction)
    }

    var actions: [AIAction] { AIAction.allCases }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI 協作").font(.title2).bold()
                Spacer()
                Button { showSettings = true } label: { Label("AI 設定", systemImage: "gearshape") }
            }
            HStack(spacing: 10) {
                Text("交給")
                Picker("", selection: $provider) {
                    ForEach(AIProvider.allCases) { p in
                        Text(p.name + (hasKey[p] == true ? "" : "（網頁版）")).tag(p)
                    }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            HStack(alignment: .top) {
                Text("要做")
                Picker("", selection: $action) {
                    ForEach(actions) { a in Label(a.name, systemImage: a.icon).tag(a) }
                }
                .labelsHidden().frame(width: 260)
                if action == .custom {
                    TextField("例如：幫我把這段改成三個重點", text: $custom).textFieldStyle(.roundedBorder)
                }
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 4) {
                    Text("會送出的文字（\(text.count) 字）").font(.caption).foregroundColor(.secondary)
                    ScrollView {
                        Text(text.isEmpty ? "（沒有選取文字）" : text)
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(height: result.isEmpty ? 120 : 70)
                }
            }
            Label(aiPrivacyNote, systemImage: "lock.shield")
                .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)

            if working {
                HStack { ProgressView().controlSize(.small); Text("\(provider.name) 處理中…") ; Spacer()
                    Button("停止") { task?.cancel(); working = false } }
            }
            if let e = error {
                Text(e).foregroundColor(.red).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            if !result.isEmpty {
                GroupBox {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(provider.name) 的結果（可以先修改再套用）").font(.caption).foregroundColor(.secondary)
                        TextEditor(text: $result).font(.system(size: 13)).frame(minHeight: 140)
                    }
                }
                Text("AI 的結果可能有錯，請自己讀過再用；學校如果有 AI 使用規定，請照規定註明。")
                    .font(.caption).foregroundColor(.orange)
            }
            HStack {
                Button("關閉", action: onClose).keyboardShortcut(.cancelAction)
                Spacer()
                if !result.isEmpty {
                    Button("複製") {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(result, forType: .string)
                    }
                    if action.replacesText {
                        Button("插在原文後面") { onApply(result, false) }
                        Button("取代選取的文字") { onApply(result, true) }.keyboardShortcut(.defaultAction)
                    }
                } else if hasKey[provider] == true {
                    Button("改用網頁版") { openWeb() }
                    Button("送出給 \(provider.name)") { send() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(working || text.isEmpty || (action == .custom && custom.trimmingCharacters(in: .whitespaces).isEmpty))
                } else {
                    Button("設定金鑰…") { showSettings = true }
                    Button("複製並打開 \(provider.name) 網頁") { openWeb() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(text.isEmpty || (action == .custom && custom.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
            if copied {
                Text("已經把指令和文字複製好了。到 \(provider.name) 網頁的對話框按 ⌘V 貼上送出，拿到結果後複製回來貼上即可。")
                    .font(.callout).foregroundColor(.green).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(22)
        .frame(width: 640)
        .onAppear { refreshKeys() }
        .onChange(of: provider) { p in AIPrefs.provider = p; error = nil; copied = false }
        .onChange(of: action) { _ in result = ""; error = nil; copied = false }
        .sheet(isPresented: $showSettings) {
            AISettingsSheet { showSettings = false; refreshKeys() }
        }
        .onDisappear { task?.cancel() }
    }

    func refreshKeys() { for p in AIProvider.allCases { hasKey[p] = KeyStore.has(p) } }

    func send() {
        guard let key = KeyStore.get(provider) else { error = AIError.noKey.localizedDescription; refreshKeys(); return }
        let p = provider, m = AIPrefs.model(provider)
        let instr = AIAssist.instruction(action, custom: custom)
        let t = text
        error = nil; working = true; result = ""
        task = Task {
            do {
                let r = try await AIAssist.send(provider: p, model: m, key: key, instruction: instr, text: t)
                await MainActor.run { result = AIAssist.tidy(r); working = false }
            } catch is CancellationError {
                await MainActor.run { working = false }
            } catch let e as URLError where e.code == .cancelled {
                await MainActor.run { working = false }
            } catch {
                await MainActor.run { self.error = error.localizedDescription; working = false }
            }
        }
    }

    func openWeb() {
        let prompt = AIAssist.webPrompt(action, custom: custom, text: text)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(prompt, forType: .string)
        NSWorkspace.shared.open(provider.website)
        copied = true
    }
}
