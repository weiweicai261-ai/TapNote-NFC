import SwiftUI
import PassKit
import UniformTypeIdentifiers

struct ToolsView: View {
    @EnvironmentObject private var store: CardStore
    @Environment(\.openURL) private var openURL
    @AppStorage("tapnote.launchers.v1") private var saved: Data?
    @State private var editor: EntryLink?
    @State private var notice: ToolsNotice?
    @State private var choosingFile = false
    @State private var selectedFile: URL?
    @State private var wallet: WalletRequest?
    @State private var showGuide = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var entries: [EntryLink] {
        guard let saved else { return [] }
        return (try? JSONDecoder().decode([EntryLink].self, from: saved)) ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                if entries.isEmpty { readerPanel }
                entrancePanel
                if !entries.isEmpty { readerPanel }
                walletPanel
            }
            .padding(16)
        }
        .background(Color.tnBackground.ignoresSafeArea())
        .navigationTitle("通行")
        .navigationDestination(isPresented: $showGuide) { ReaderGuide() }
        #if DEBUG && targetEnvironment(simulator)
        .onAppear {
            if UserDefaults.standard.string(forKey: "TapNoteTab") == "guide" { showGuide = true }
        }
        #endif
        .navigationBarTitleDisplayMode(.large)
        .tint(Color.tnAccent)
        .sheet(item: $editor) { item in
            EntryEditor(item: item, editing: entries.contains { $0.id == item.id }) { updated in
                var list = entries
                if let index = list.firstIndex(where: { $0.id == updated.id }) {
                    list[index] = updated
                } else {
                    list.append(updated)
                }
                save(list)
            }
        }
        .alert(item: $notice, content: alert)
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [
            UTType(filenameExtension: "pkpass") ?? UTType(importedAs: "com.apple.pkpass")
        ]) { result in
            do {
                selectedFile = try result.get()
            } catch {
                reportFileError(error)
            }
        }
        .task(id: selectedFile) {
            guard let file = selectedFile else { return }
            defer { selectedFile = nil }
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    try PassFile.read(file)
                }.value
                try Task.checkCancellation()
                guard let pass = try? PKPass(data: data),
                      let controller = PKAddPassesViewController(pass: pass) else {
                    notice = .message("无法添加票券", "请向发行方索取完整、已签名的 .pkpass 文件。")
                    return
                }
                wallet = WalletRequest(controller: controller)
            } catch {
                reportFileError(error)
            }
        }
        .sheet(item: $wallet) { request in
            WalletPanel(controller: request.controller)
        }
    }

    private var readerPanel: some View {
        Button { showGuide = true } label: {
            HStack(alignment: .center, spacing: 13) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "text.viewfinder")
                        .font(.system(size: 23, weight: .medium))
                        .frame(width: 49, height: 49)
                        .foregroundStyle(Color.tnMint)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 15))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("只有实体卡？").font(.title3.bold())
                    Text("先查读卡器品牌和手机通行方式。")
                        .font(.subheadline).lineSpacing(2)
                        .foregroundStyle(.white.opacity(0.90)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.subheadline.bold()).foregroundStyle(Color.tnMint)
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [.tnInk, Color(red: 0.03, green: 0.39, blue: 0.30)],
                                       startPoint: .leading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 22))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("identifyReader")
    }

    private var entrancePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(entries.isEmpty ? "设置通行入口" : "我的通行入口")
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !entries.isEmpty {
                    Menu {
                        ForEach(EntryLink.Place.allCases, id: \.self) { place in
                            Button("添加\(place.title)入口", systemImage: place.icon) {
                                editor = EntryLink(place: place)
                            }
                        }
                    } label: {
                        Label("添加", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                }
            }
            if entries.isEmpty {
                Text("保存已获授权的网页或快捷指令。")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        addButton(.door)
                        addButton(.lift)
                    }
                    VStack(spacing: 12) {
                        addButton(.door)
                        addButton(.lift)
                    }
                }
                Label("保存入口不会复制卡片或开通权限。", systemImage: "info.circle")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(entries) { entry in
                    Divider()
                    entryRow(entry)
                }
            }
        }
        .padding(18)
        .background(Color.tnPanel, in: RoundedRectangle(cornerRadius: 22))
        .disabled(selectedFile != nil)
    }

    private func addButton(_ place: EntryLink.Place) -> some View {
        Button {
            editor = EntryLink(place: place)
        } label: {
            VStack(spacing: 10) {
                Image(systemName: place.icon)
                    .font(.system(size: 26, weight: .medium))
                    .frame(height: 32)
                    .accessibilityHidden(true)
                Text("设置\(place.title)").font(.headline).fixedSize()
            }
            .foregroundStyle(Color.tnAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 17)
            .background(Color.tnSoft, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(place == .door ? "addDoor" : "addLift")
    }

    private func entryRow(_ entry: EntryLink) -> some View {
        HStack(spacing: 8) {
            Button {
                notice = .open(entry)
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: entry.place.icon)
                        .font(.title3).foregroundStyle(Color.tnAccent)
                        .frame(width: 44, height: 44)
                        .background(Color.tnSoft, in: RoundedRectangle(cornerRadius: 13))
                    VStack(alignment: .leading, spacing: 5) {
                        Text("\(entry.place.title) · \(entry.mode.rawValue)")
                            .font(.headline).foregroundStyle(.primary)
                        Text(entry.value)
                            .font(.subheadline).foregroundStyle(.secondary)
                            .lineLimit(2).privacySensitive()
                    }
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("先核对内容，再确认是否打开")
            Menu {
                Button("编辑", systemImage: "pencil") { editor = entry }
                Button("删除", systemImage: "trash", role: .destructive) { notice = .remove(entry) }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("管理\(entry.place.title)入口")
        }
    }

    private var walletPanel: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Apple 钱包").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            if let help = URL(string: "https://support.apple.com/zh-cn/119941") {
                Link(destination: help) {
                    walletRow("住户钥匙指南", icon: "key.fill", action: "arrow.up.right",
                              detail: "收到邀请后，按指引添加钥匙。")
                }
            }
            Divider()
            Button {
                guard PKAddPassesViewController.canAddPasses() else {
                    notice = .message("钱包暂不可用", "当前设备无法添加票券，请检查“钱包”与设备限制。")
                    return
                }
                choosingFile = true
            } label: {
                walletRow(selectedFile == nil ? "添加票券文件" : "正在读取票券", icon: "wallet.pass",
                          action: "plus", detail: "选择已签名的 .pkpass 文件。普通票券不含门禁或电梯权限。")
            }
            .disabled(selectedFile != nil)
        }
        .buttonStyle(.plain)
        .padding(18)
        .background(Color.tnPanel, in: RoundedRectangle(cornerRadius: 22))
    }

    private func walletRow(_ title: String, icon: String, action: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.headline).foregroundStyle(Color.tnAccent)
                .frame(width: 40, height: 40)
                .background(Color.tnSoft, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    if action == "plus", selectedFile != nil {
                        ProgressView()
                    } else {
                        Image(systemName: action)
                            .font(.subheadline.bold()).foregroundStyle(Color.tnAccent)
                            .accessibilityHidden(true)
                    }
                }
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    private func save(_ list: [EntryLink]) {
        do {
            saved = list.isEmpty ? nil : try JSONEncoder().encode(list)
        } catch {
            notice = .message("无法保存入口", "请稍后重试。")
        }
    }

    private func alert(_ event: ToolsNotice) -> Alert {
        switch event {
        case .open(let entry):
            let action = entry.mode == .shortcut ? "运行快捷指令" : "打开物业网页"
            let detail = entry.mode == .shortcut
                ? "指令可能直接执行开门或呼梯操作，请先核对名称。"
                : "请先核对网站域名，确认这是物业提供的网址。"
            return Alert(
                title: Text("\(entry.place.title) · \(action)？"),
                message: Text(verbatim: "\(entry.value)\n\n\(detail)"),
                primaryButton: .default(Text(action)) {
                    guard entries.contains(entry), let url = entry.destination else {
                        notice = .message("入口不可用", "请重新检查并编辑入口。")
                        return
                    }
                    openURL(url) { accepted in
                        if !accepted {
                            notice = .message("无法打开", "请检查目标应用是否已安装、入口是否正确。")
                        }
                    }
                },
                secondaryButton: .cancel(Text("取消"))
            )
        case .remove(let entry):
            return Alert(
                title: Text("删除\(entry.place.title)入口？"),
                message: Text(verbatim: entry.value),
                primaryButton: .destructive(Text("删除")) {
                    save(entries.filter { $0.id != entry.id })
                },
                secondaryButton: .cancel(Text("取消"))
            )
        case .message(let title, let detail):
            return Alert(title: Text(title), message: Text(detail), dismissButton: .default(Text("好")))
        }
    }

    private func reportFileError(_ error: Error) {
        if error is CancellationError || (error as? CocoaError)?.code == .userCancelled { return }
        let detail = (error as? PassFile.Failure)?.errorDescription
            ?? "请确认文件已下载且可读取，然后重新选择。"
        notice = .message("无法读取票券", detail)
    }
}

private enum ToolsNotice: Identifiable {
    case open(EntryLink), remove(EntryLink), message(String, String)
    var id: String {
        switch self {
        case .open(let entry): return "open-" + entry.id.uuidString
        case .remove(let entry): return "remove-" + entry.id.uuidString
        case .message(let title, _): return title
        }
    }
}

private struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: EntryLink
    let editing: Bool
    let onSave: (EntryLink) -> Void

    private var normalized: EntryLink {
        var copy = item
        copy.value = item.value.trimmingCharacters(in: .whitespacesAndNewlines)
        return copy
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("在哪里使用？") {
                    Picker("用途", selection: $item.place) {
                        ForEach(EntryLink.Place.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.tnPanel)
                Section {
                    Picker("方式", selection: $item.mode) {
                        ForEach(EntryLink.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: item.mode) { _, _ in item.value = "" }
                    Text(item.mode == .shortcut
                         ? "在 iPhone 的“快捷指令”中找到已获授权的指令，填入它的完整名称。"
                         : "粘贴物业提供的公开网址。请先确认你的账号已有通行权限。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    TextField(item.mode == .shortcut ? "快捷指令名称" : "https://example.com/door",
                              text: $item.value)
                        .accessibilityIdentifier("entryValue")
                        .keyboardType(item.mode == .shortcut ? .default : .URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .privacySensitive()
                    if !normalized.value.isEmpty && normalized.destination == nil {
                        Text(item.mode == .shortcut ? "请填写不含链接、卡号或凭据的指令名称。" : "请填写有效的公开 HTTPS 地址，不含登录信息、参数或片段。")
                            .font(.footnote).foregroundStyle(.red)
                    }
                } header: {
                    Text("用什么打开？")
                } footer: {
                    Text("请勿填写卡号、密码或私人登录链接。")
                }
                .listRowBackground(Color.tnPanel)
            }
            .scrollContentBackground(.hidden)
            .background(Color.tnBackground)
            .navigationTitle("\(editing ? "编辑" : "设置")\(item.place.title)入口")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard normalized.destination != nil else { return }
                        onSave(normalized)
                        dismiss()
                    }
                    .accessibilityIdentifier("saveEntry")
                    .disabled(normalized.destination == nil)
                }
            }
        }
        .tint(Color.tnAccent)
    }
}

private enum PassFile {
    enum Failure: LocalizedError {
        case invalid, oversized
        var errorDescription: String? {
            switch self {
            case .invalid: return "请选择单个有效的 .pkpass 票券文件。"
            case .oversized: return "票券超过 10 MB，请向发行方核实文件。"
            }
        }
    }

    static func read(_ url: URL) throws -> Data {
        guard url.isFileURL, url.pathExtension.lowercased() == "pkpass" else { throw Failure.invalid }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true else { throw Failure.invalid }
        let limit = 10 * 1024 * 1024
        if let size = info.fileSize, size > limit { throw Failure.oversized }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while let chunk = try handle.read(upToCount: min(64 * 1024, limit + 1 - data.count)),
              !chunk.isEmpty {
            data.append(chunk)
            if data.count > limit { throw Failure.oversized }
        }
        guard !data.isEmpty else { throw Failure.invalid }
        return data
    }
}

private struct WalletRequest: Identifiable {
    let id = UUID()
    let controller: PKAddPassesViewController
}

private struct WalletPanel: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let controller: PKAddPassesViewController

    func makeCoordinator() -> Coordinator {
        Coordinator { dismiss() }
    }

    func makeUIViewController(context: Context) -> PKAddPassesViewController {
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: PKAddPassesViewController, context: Context) {}

    final class Coordinator: NSObject, PKAddPassesViewControllerDelegate {
        let finish: () -> Void
        init(finish: @escaping () -> Void) { self.finish = finish }
        func addPassesViewControllerDidFinish(_ controller: PKAddPassesViewController) {
            finish()
        }
    }
}
