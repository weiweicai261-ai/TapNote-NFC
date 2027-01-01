import SwiftUI
import UniformTypeIdentifiers
import LocalAuthentication
import UIKit

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let bytes: Data
    init(_ data: Data) { bytes = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ArchiveProblem.malformed }
        _ = try CardFile.read(data)
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

private struct CardPairArt: View {
    var body: some View {
        ZStack {
            Circle().fill(Color.tnSoft.opacity(0.72)).frame(width: 170, height: 170)
            RoundedRectangle(cornerRadius: 15)
                .fill(LinearGradient(colors: [Color.tnMint, Color(red: 0.40, green: 0.82, blue: 0.69)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 132, height: 88)
                .overlay(alignment: .topLeading) {
                    Image(systemName: "house.fill").foregroundStyle(Color.tnInk).padding(13)
                }
                .rotationEffect(.degrees(-15)).offset(x: -31, y: -17)
            ZStack {
                LinearGradient(colors: [Color(red: 0.03, green: 0.48, blue: 0.38), Color.tnInk],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                ForEach(0..<6, id: \.self) { i in
                    let size = 42 + CGFloat(i) * 17
                    Circle().stroke(Color.tnMint.opacity(0.28), lineWidth: 1.3)
                        .frame(width: size, height: size).offset(x: 68, y: 38)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Image(systemName: "wave.3.right").font(.system(size: 21, weight: .medium))
                    Spacer()
                    Capsule().frame(width: 45, height: 5)
                    Capsule().frame(width: 28, height: 4).opacity(0.5)
                }
                .foregroundStyle(Color.tnMint)
                .frame(maxWidth: .infinity, alignment: .leading).padding(15)
            }
            .frame(width: 142, height: 94)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.tnMint.opacity(0.24)))
            .shadow(color: Color.tnInk.opacity(0.18), radius: 9, y: 8)
            .rotationEffect(.degrees(10)).offset(x: 28, y: 17)
            Image(systemName: "sparkle").font(.title2).offset(x: 72, y: -55)
            Image(systemName: "sparkle").font(.caption).offset(x: -84, y: 51)
        }
        .font(.headline).foregroundStyle(Color.tnAccent)
        .frame(width: 224, height: 182).accessibilityHidden(true)
    }
}

struct LibraryView: View {
    @EnvironmentObject private var store: CardStore
    @State private var phrase = ""
    @State private var favorites = false
    @State private var category: CardGroup?
    @State private var adding = false
    @State private var importing = false
    @State private var exporting = false
    @State private var exportDoc: BackupDocument?
    @State private var pending: CardFile?
    @State private var message: String?
    @State private var willExport = false
    @State private var confirmMerge = false
    @State private var alphabetical = false

    private var results: [LocalCard] {
        store.cards.filter { item in
            item.matches(phrase) && (!favorites || item.favorite) && (category == nil || item.group == category)
        }.sorted { first, second in
            if first.favorite != second.favorite { return first.favorite }
            if alphabetical { return first.title.localizedStandardCompare(second.title) == .orderedAscending }
            return first.created > second.created
        }
    }

    var body: some View {
        Group {
            if store.cards.isEmpty {
                welcome
            } else {
                cardList
                    .searchable(text: $phrase, placement: .navigationBarDrawer(displayMode: .always),
                                prompt: "搜索名称、备注或类型")
            }
        }
        .background(Color.tnBackground.ignoresSafeArea())
        .navigationTitle("我的卡包")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: store.cards.isEmpty) { _, empty in
            if empty { clearFilters() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !store.cards.isEmpty {
                    Menu {
                        Picker("排序", selection: $alphabetical) {
                            Text("最近添加").tag(false)
                            Text("按名称").tag(true)
                        }
                        Divider()
                        Button { importing = true } label: { Label("导入备份", systemImage: "square.and.arrow.down") }
                        Button { willExport = true } label: { Label("导出备份", systemImage: "square.and.arrow.up") }
                    } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("排序和备份")
                    Button { adding = true } label: { Image(systemName: "plus.circle.fill") }.accessibilityLabel("添加卡片")
                }
            }
        }
        .sheet(isPresented: $adding) { CardEditor(card: LocalCard(), onSaved: clearFilters) }
        .confirmationDialog("导出未加密的 JSON 文件？", isPresented: $willExport, titleVisibility: .visible) {
            Button("选择保存位置") {
                do {
                    exportDoc = BackupDocument(try CardFile(store.cards).encoded())
                    exporting = true
                } catch { message = error.localizedDescription }
            }
        } message: { Text("备份含名称、备注和已保存的标签内容，不含物业入口。请存放在可信位置。") }
        .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json,
                      defaultFilename: "TapNote-卡包备份") { outcome in
            if case .failure(let error) = outcome { message = error.localizedDescription }
            exportDoc = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { outcome in
            do {
                let url = try outcome.get()
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: CardFile.maxBytes + 1) ?? Data()
                let incoming = try CardFile.read(data)
                let count = incoming.additions(to: store.cards).count
                if count == 0 { message = "没有可新增的卡片。" }
                else { pending = incoming; confirmMerge = true }
            } catch { message = error.localizedDescription }
        }
        .confirmationDialog("合并备份？", isPresented: $confirmMerge, titleVisibility: .visible) {
            Button("导入 \(pending?.additions(to: store.cards).count ?? 0) 条新记录") {
                if let pending {
                    do { try store.merge(pending) } catch { message = error.localizedDescription }
                }
                pending = nil
            }
            Button("取消", role: .cancel) { pending = nil }
        } message: { Text("只新增本机没有的记录，已有记录保持不变。") }
        .alert("卡包提示", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(message ?? "") }
    }

    private var welcome: some View {
        ScrollView {
            VStack(spacing: 16) {
                CardPairArt().padding(.top, 10)
                Text("记下第一张卡").font(.title2.bold())
                Text("为门禁卡、电梯卡取个好记的名字，\n也可以从「扫卡」页保存标签信息。")
                    .font(.subheadline).lineSpacing(4).foregroundStyle(.secondary)
                Button { adding = true } label: {
                    Label("手动添加卡片", systemImage: "plus")
                }.buttonStyle(MainAction()).padding(.top, 10)
                Button { importing = true } label: {
                    Label("从备份导入", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                }
            }
            .multilineTextAlignment(.center).polishedPanel().padding(18)
            Label("卡包只保存资料，无法替代实体卡。", systemImage: "lock")
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 20)
        }
    }

    private var cardList: some View {
        let visible = results
        return List {
            Section {
                VStack(spacing: 12) {
                    ViewThatFits(in: .horizontal) {
                        categories
                        ScrollView(.horizontal, showsIndicators: false) { categories }
                    }
                    HStack {
                        Text("共 \(visible.count) 张").font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Button { favorites.toggle() } label: {
                            Label("只看收藏", systemImage: favorites ? "star.fill" : "star")
                                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                                .foregroundStyle(favorites ? Color.tnAccent : Color.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(favorites ? .isSelected : [])
                    }
                }
            }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            if visible.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        SmallBadge(name: favorites ? "star" : "magnifyingglass")
                        Text("没有符合条件的卡片").font(.headline)
                        Button("清除筛选，查看全部", action: clearFilters).buttonStyle(.borderless)
                            .frame(minHeight: 44)
                    }.frame(maxWidth: .infinity).padding(.vertical, 25)
                }.listRowBackground(Color.tnPanel)
            } else {
                Section {
                    ForEach(visible) { card in
                        NavigationLink { CardDetail(id: card.id) } label: { CardRow(card: card) }
                            .swipeActions(edge: .leading) {
                                Button {
                                    var changed = card
                                    changed.favorite.toggle()
                                    do { try store.save(changed) } catch { message = error.localizedDescription }
                                } label: { Label(card.favorite ? "取消收藏" : "收藏", systemImage: "star") }
                                .tint(.orange)
                            }
                    }
                } footer: {
                    Text("向右滑动可收藏置顶。卡包只保存资料，无法替代实体卡。")
                }.listRowBackground(Color.tnPanel)
            }
        }
        .listSectionSpacing(8).scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private var categories: some View {
        HStack(spacing: 6) {
            filter("全部", active: category == nil) { category = nil }
            ForEach(CardGroup.allCases) { group in
                filter(group.rawValue, active: category == group) { category = group }
            }
        }
    }

    private func clearFilters() {
        phrase = ""
        category = nil
        favorites = false
    }

    private func filter(_ text: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.subheadline.weight(.medium)).fixedSize()
                .foregroundStyle(active ? Color.tnPanel : Color.primary)
                .padding(.horizontal, 11).padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(active ? Color.tnAccent : Color.tnPanel, in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }
}

struct CardEditor: View {
    @EnvironmentObject private var store: CardStore
    @Environment(\.dismiss) private var dismiss
    @State private var card: LocalCard
    @State private var problem: String?
    let onSaved: () -> Void

    init(card: LocalCard, onSaved: @escaping () -> Void = {}) {
        _card = State(initialValue: card)
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("卡片名称") {
                    TextField("例如 北门、住宅电梯", text: $card.title)
                        .accessibilityIdentifier("cardTitle")
                    Picker("分类", selection: $card.group) {
                        ForEach(CardGroup.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag($0) }
                    }
                    Toggle("收藏置顶", isOn: $card.favorite)
                }
                Section {
                    TextField("记下用途或补办方式", text: $card.note, axis: .vertical).lineLimit(4...8)
                } header: { Text("备注") } footer: {
                    if card.title.count > 50 || card.note.count > 1000 {
                        Text("名称最多 50 字，备注最多 1,000 字。").foregroundStyle(.red)
                    } else {
                        Text("请勿记录门禁密码、卡号或个人凭证。")
                    }
                }
                if !card.records.isEmpty {
                    Section("公开内容") {
                        ForEach(card.records.indices, id: \.self) { index in Text(card.records[index]) }
                        Button("移除这些内容", role: .destructive) { card.records.removeAll() }
                    }
                }
            }
            .navigationTitle(store.cards.contains { $0.id == card.id } ? "编辑卡片" : "新建卡片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard card.valid else { return }
                        card.title = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        do {
                            try store.save(card)
                            dismiss()
                            onSaved()
                        } catch { problem = error.localizedDescription }
                    }.accessibilityIdentifier("saveCard").disabled(!card.valid)
                }
            }
            .alert("未能保存", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }
}

struct CardDetail: View {
    let id: UUID
    @EnvironmentObject private var store: CardStore
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var deleting = false

    var body: some View {
        Group {
            if let card = store.cards.first(where: { $0.id == id }) {
                List {
                    Section {
                        HStack {
                            SmallBadge(name: card.group.symbol)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(card.title).font(.title3.bold())
                                Text(card.group.rawValue).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                var changed = card
                                changed.favorite.toggle()
                                do { try store.save(changed) } catch { store.problem = error.localizedDescription }
                            } label: {
                                Image(systemName: card.favorite ? "star.fill" : "star").foregroundStyle(.orange)
                            }.accessibilityLabel(card.favorite ? "取消收藏" : "添加收藏")
                        }.padding(.vertical, 8)
                        if !card.note.isEmpty { Text(card.note).textSelection(.enabled) }
                    }
                    Section("本机记录") {
                        LabeledContent("类型", value: card.technology)
                        LabeledContent("状态", value: card.status)
                        if let n = card.capacity { LabeledContent("容量", value: "\(n) 字节") }
                        LabeledContent("添加时间", value: card.created.formatted(date: .numeric, time: .shortened))
                    }
                    if !card.records.isEmpty {
                        Section("公开内容摘要") {
                            ForEach(card.records.indices, id: \.self) { i in Text(card.records[i]).textSelection(.enabled) }
                        }
                    }
                    Section {
                        ShareLink(item: "类型 \(card.technology)\n状态 \(card.status)\n容量 " +
                                  (card.capacity.map { "\($0) 字节" } ?? "未知")) {
                            Label("分享技术摘要", systemImage: "square.and.arrow.up")
                        }
                    } footer: { Text("摘要只含类型、状态和容量，不含卡名、备注或标签正文。") }
                    Button("删除记录", role: .destructive) { deleting = true }
                }
                .scrollContentBackground(.hidden).background(Color.tnBackground)
                .toolbar { ToolbarItem(placement: .primaryAction) { Button("编辑") { editing = true } } }
                .sheet(isPresented: $editing) { CardEditor(card: card) }
                .confirmationDialog("从卡包删除这条记录？", isPresented: $deleting, titleVisibility: .visible) {
                    Button("确认删除", role: .destructive) {
                        do { try store.remove(id); dismiss() } catch { store.problem = error.localizedDescription }
                    }
                } message: { Text("此操作不会改动实体标签。") }
            } else { EmptyView() }
        }.navigationTitle("卡片详情").navigationBarTitleDisplayMode(.inline)
    }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: CardStore
    @EnvironmentObject private var nfc: NFCService
    @AppStorage("tapnote.lock") private var lock = false
    @State private var verifying = false
    @State private var confirmClear = false
    @State private var showAbout = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("系统", value: "iOS " + UIDevice.current.systemVersion)
                    LabeledContent("读卡器", value: nfc.available ? "当前可用" : "暂不可用")
                    LabeledContent("实体门禁卡模拟", value: "不支持")
                } header: { Text("设备") } footer: { Text("扫描还需要应用获得读卡权限。如果每次扫描都中断，请确认安装时保留了 NFC 读卡权限（TAG）。") }

                Section("常见问题") {
                    DisclosureGroup("贴上去没反应怎么办？") {
                        Text("取下金属或磁吸配件，一次只把一张卡贴近 iPhone 顶部。触记可识别部分符合 ISO 14443 或 ISO 15693 标准的标签。低频卡（125 kHz）、部分加密卡和专用卡可能读不到。")
                    }
                    DisclosureGroup("如何用手机开门或选楼层？") {
                        Text("在「通行」中识别设备品牌，查看是否支持手机钥匙。大门和电梯权限可能分开发放。已有官方链接或快捷指令可以直接添加。")
                    }
                    DisclosureGroup("为什么不能写入？") {
                        Text("请使用自己的空白标签，例如 NTAG213。它需要已格式化为 NDEF，并被识别为可写的 Ultralight 类型。如果已有内容、容量不足或无法确认状态，触记会停止写入。")
                    }
                }

                Section {
                    Toggle("应用锁", isOn: Binding(get: { lock }, set: verify)).disabled(verifying)
                } header: { Text("隐私") } footer: { Text("开启后，每次从后台返回时都要用面容 ID 或设备密码解锁。卡片资料只保存在本机，未加密的导出备份不受应用锁保护。") }

                Section {
                    Button { showAbout = true } label: {
                        HStack(spacing: 12) {
                            TapMark()
                            VStack(alignment: .leading, spacing: 5) {
                                Text("关于触记").font(.headline).foregroundStyle(.primary)
                                Text(ProjectInfo.author + " · GitHub 仓库").font(.footnote)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption)
                        }.padding(.vertical, 4)
                    }
                }
                Section {
                    Button("清空卡包与物业入口", role: .destructive) { confirmClear = true }
                } footer: { Text("不影响实体卡、系统钱包或快捷指令。") }
            }
            .navigationTitle("设备与设置").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .sheet(isPresented: $showAbout) { AboutView() }
            .confirmationDialog("永久删除本机记录和入口？", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("永久删除", role: .destructive) {
                    do {
                        try store.clear()
                        UserDefaults.standard.removeObject(forKey: "tapnote.launchers.v1")
                        dismiss()
                    } catch { problem = error.localizedDescription }
                }
            }
            .alert("未能完成操作", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("好", role: .cancel) {}
            } message: { Text(problem ?? "") }
        }
    }

    private func verify(_ enabled: Bool) {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            problem = "请先为 iPhone 设置锁屏密码。"
            return
        }
        verifying = true
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "更改触记应用锁设置") { success, _ in
            DispatchQueue.main.async {
                verifying = false
                if success { lock = enabled }
                else { problem = "未通过设备验证，请检查面容 ID 或设备密码。" }
            }
        }
    }
}
