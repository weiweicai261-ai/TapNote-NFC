import SwiftUI
import LocalAuthentication
import UIKit

@main
struct TapNoteApp: App {
    @StateObject private var cards = CardStore()
    @StateObject private var nfc = NFCService()
    var body: some Scene {
        WindowGroup {
            HomeShell()
                .environmentObject(cards)
                .environmentObject(nfc)
                .tint(Color.tnAccent)
                .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }
}

private enum Destination: String, Hashable {
    case scan, cards, write, tools
    static var opening: Destination {
        #if DEBUG && targetEnvironment(simulator)
        if let name = UserDefaults.standard.string(forKey: "TapNoteTab") {
            if name == "guide" { return .tools }
            if let target = Destination(rawValue: name) { return target }
        }
        #endif
        return .scan
    }
}

private struct HomeShell: View {
    @EnvironmentObject private var store: CardStore
    @EnvironmentObject private var nfc: NFCService
    @AppStorage("tapnote.lock") private var useLock = false
    @Environment(\.scenePhase) private var phase
    @State private var tab = Destination.opening
    @State private var locked = true
    @State private var checking = false
    @State private var lockIssue: String?
    @State private var authContext: LAContext?

    var body: some View {
        Group {
            if useLock && locked {
                VStack(spacing: 20) {
                    Image(systemName: "lock.shield.fill").font(.system(size: 64)).foregroundStyle(Color.tnAccent)
                    Text("触记已锁定").font(.title2.bold())
                    if let lockIssue { Text(lockIssue).font(.subheadline).foregroundStyle(.secondary) }
                    Button("解锁卡包", action: unlock).buttonStyle(MainAction()).disabled(checking)
                }
                .padding(38)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.tnBackground.ignoresSafeArea())
            } else {
                TabView(selection: $tab) {
                    NavigationStack { ScannerPage(tab: $tab) }
                        .tabItem { Label("扫卡", systemImage: "viewfinder") }.tag(Destination.scan)
                    NavigationStack { LibraryView() }
                        .tabItem { Label("卡包", systemImage: "rectangle.stack.fill") }.tag(Destination.cards)
                    NavigationStack { WriterView() }
                        .tabItem { Label("写标签", systemImage: "square.and.pencil") }.tag(Destination.write)
                    NavigationStack { ToolsView() }
                        .tabItem { Label("通行", systemImage: "door.left.hand.open") }.tag(Destination.tools)
                }
                .alert("操作提醒", isPresented: Binding(
                    get: { nfc.issue != nil || store.problem != nil || nfc.writeNotice != nil },
                    set: { if !$0 { nfc.issue = nil; store.problem = nil; nfc.writeNotice = nil } }
                )) { Button("知道了", role: .cancel) {} } message: {
                    Text(nfc.issue ?? store.problem ?? nfc.writeNotice ?? "")
                }
            }
        }
        .onChange(of: useLock) { _, _ in locked = false }
        .onChange(of: phase) { _, state in
            guard state == .background else { return }
            authContext?.invalidate()
            authContext = nil
            checking = false
            if useLock {
                locked = true
                nfc.reading = nil
            }
        }
    }

    private func unlock() {
        let context = LAContext()
        authContext = context
        checking = true
        lockIssue = nil
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "查看本机卡片和物业入口") { ok, _ in
            DispatchQueue.main.async {
                guard authContext === context else { return }
                checking = false
                authContext = nil
                if ok { locked = false }
                else { lockIssue = "未能完成验证，请使用面容 ID 或设备密码重试。" }
            }
        }
    }
}

private struct ScannerPage: View {
    @EnvironmentObject private var store: CardStore
    @EnvironmentObject private var nfc: NFCService
    @Binding var tab: Destination
    @State private var showInfo = false
    @State private var showAbout = false
    @State private var manual = false
    private var recent: [LocalCard] {
        Array(store.cards.sorted { $0.created > $1.created }.prefix(4))
    }

    @Environment(\.dynamicTypeSize) private var size
    private var readerStatus: String {
        #if targetEnvironment(simulator)
        return "模拟器不支持 NFC"
        #else
        return nfc.available ? "设备支持 NFC 读卡" : "读卡器暂不可用"
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                    TapMark()
                    Text("触记").font(.title.bold())
                    Text("NFC").font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(Color.tnAccent)
                    Spacer()
                    Button { showInfo = true } label: {
                        Image(systemName: "gearshape").font(.title3).foregroundStyle(.primary)
                            .frame(width: 44, height: 44).background(Color.tnPanel, in: Circle())
                    }.accessibilityLabel("设备与设置")
                }
                VStack(alignment: .leading, spacing: 13) {
                    Label(readerStatus, systemImage: nfc.available ? "wave.3.right" : "info.circle")
                        .font(.footnote.weight(.semibold)).foregroundStyle(Color.tnMint)
                    Text("识别卡片").font(.system(.title, design: .rounded, weight: .bold))
                    Text(nfc.available ? "点「开始扫描」，将卡片\n贴近 iPhone 顶部。" : "请在支持 NFC 的\niPhone 上扫描卡片。")
                        .font(.subheadline).lineSpacing(3).foregroundStyle(.white.opacity(0.92))
                    Button {
                        if nfc.available { nfc.scan() } else { showInfo = true }
                    } label: {
                        Label(nfc.available ? (nfc.busy ? "正在扫描…" : "开始扫描") : "查看设备要求",
                              systemImage: nfc.available ? "viewfinder" : "info.circle")
                    }
                    .buttonStyle(MainAction(inverse: true)).disabled(nfc.busy).padding(.top, 9)
                }
                .padding(22).frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(.white)
                .background(alignment: .topTrailing) {
                    if size <= .xLarge {
                        AntennaArt().frame(width: 166, height: 160).offset(x: 25, y: -1)
                    }
                }
                .background(LinearGradient(colors: [.tnInk, Color(red: 0.02, green: 0.40, blue: 0.32)],
                                           startPoint: .leading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
                .shadow(color: .tnInk.opacity(0.09), radius: 10, y: 6)

                let arrangement = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                arrangement {
                    shortcut("手动记卡", "记录用途和备注", "plus.rectangle.on.rectangle", false) { manual = true }
                    shortcut("通行入口", "小区门禁与电梯", "door.left.hand.open", true) { tab = .tools }
                }
                HStack {
                    Text("最近保存").font(.title3.bold())
                    Spacer()
                    Button { tab = .cards } label: {
                        HStack(spacing: 3) {
                            Text("查看卡包")
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }.font(.subheadline)
                    }
                }.padding(.top, 3)
                if store.cards.isEmpty {
                    HStack(alignment: .top, spacing: 13) {
                        SmallBadge(name: "rectangle.stack")
                        VStack(alignment: .leading, spacing: 6) {
                            Text("还没有保存的卡片").font(.headline)
                            Text("扫描后点「存入卡包」，或手动记下卡片用途。保存记录不能代替刷卡。")
                                .font(.subheadline).foregroundStyle(.secondary).lineSpacing(3)
                        }
                    }.polishedPanel()
                } else {
                    VStack(spacing: 10) {
                        ForEach(recent) { card in
                            NavigationLink {
                                CardDetail(id: card.id)
                            } label: { CardRow(card: card) }.buttonStyle(.plain)
                            if card.id != recent.last?.id { Divider() }
                        }
                    }.polishedPanel()
                }
                VStack(spacing: 3) {
                    Label("卡片资料仅保存在本机", systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button {
                        showAbout = true
                    } label: {
                        HStack(spacing: 6) {
                            Text("作者 " + ProjectInfo.author + "  ·  GitHub 仓库")
                            Image(systemName: "chevron.right").font(.caption2.bold())
                        }.font(.footnote.weight(.medium)).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("showProject")
                }.frame(maxWidth: .infinity)
            }.padding(.horizontal, 18).padding(.top, 9).padding(.bottom, 24)
        }
        .background(Color.tnBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showInfo) { SettingsSheet() }
        .sheet(isPresented: $showAbout) { AboutView() }
        #if DEBUG && targetEnvironment(simulator)
        .onAppear { if UserDefaults.standard.string(forKey: "TapNoteTab") == "about" { showAbout = true } }
        #endif
        .sheet(isPresented: $manual) { CardEditor(card: LocalCard()) }
        .sheet(item: $nfc.reading) { item in ReadingDetail(reading: item) }
    }

    private func shortcut(_ title: String, _ note: String, _ symbol: String, _ indigo: Bool,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                        .foregroundStyle(indigo ? Color(red: 0.44, green: 0.43, blue: 0.97) : Color.tnAccent)
                        .frame(width: 38, height: 38)
                        .background(indigo ? Color.indigo.opacity(0.1) : Color.tnSoft, in: RoundedRectangle(cornerRadius: 12))
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                }.padding(.bottom, 5)
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.tnPanel, in: RoundedRectangle(cornerRadius: 22))
        }.buttonStyle(.plain)
    }
}

private struct ReadingDetail: View {
    let reading: TagReading
    @State private var includePublic = false
    @State private var draft: LocalCard?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("技术类型", value: reading.technology)
                    LabeledContent("读写状态", value: reading.ndefStatus)
                    if let capacity = reading.capacity { LabeledContent("标签容量", value: "\(capacity) 字节") }
                } footer: {
                    Text("这里显示系统允许读取的信息。读到标签不会让手机获得门禁或电梯权限。")
                }
                if !reading.records.isEmpty {
                    Section("公开内容") {
                        ForEach(reading.records.indices, id: \.self) { i in
                            Text(reading.records[i]).textSelection(.enabled)
                        }
                        Toggle("随卡片保存公开内容", isOn: $includePublic)
                    }
                }
                Button {
                    draft = LocalCard(title: reading.technology, group: .label,
                                      technology: reading.technology, status: reading.ndefStatus,
                                      capacity: reading.capacity, records: includePublic ? reading.records : [])
                } label: { Label("存入卡包", systemImage: "plus.rectangle.on.rectangle") }
                NavigationLink { ReaderGuide() } label: {
                    Label("查找手机通行方式", systemImage: "text.viewfinder")
                }
            }
            .navigationTitle("扫描结果").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .sheet(item: $draft) { item in
                CardEditor(card: item, onSaved: { dismiss() })
            }
        }
    }
}

private struct WriterView: View {
    @EnvironmentObject private var nfc: NFCService
    @State private var isWeb = false
    @State private var text = ""
    @State private var link = ""
    @State private var confirm = false
    private struct QRPreview: Identifiable {
        let id = UUID()
        let image: UIImage
        let source: String
    }

    @State private var qr: QRPreview?
    @State private var qrFailed = false
    @FocusState private var editing: Bool
    private var value: String { isWeb ? (DraftCheck.https(link)?.absoluteString ?? "") : text }
    private var content: TagContent? {
        if isWeb { return DraftCheck.https(link).map { .url($0) } }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || text.utf8.count > 2048 { return nil }
        return .text(text)
    }
    private var bytes: Int? { content.flatMap { NFCService.messageSize($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Text("把文字或网址写入空白标签，或生成二维码。")
                    .font(.subheadline).foregroundStyle(.secondary).lineSpacing(3)
                Picker("内容格式", selection: $isWeb) {
                    Text("文字").tag(false)
                    Text("网址").tag(true)
                }.pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 14) {
                    GroupTitle(title: isWeb ? "HTTPS 网址" : "写下标签内容", symbol: isWeb ? "link" : "text.alignleft")
                    if isWeb {
                        TextField("https://example.com", text: $link, axis: .vertical)
                            .keyboardType(.URL).textInputAutocapitalization(.never)
                            .autocorrectionDisabled().focused($editing).lineLimit(2...5)
                    } else {
                        TextField("例如，蓝色收纳盒里放着充电线", text: $text, axis: .vertical)
                            .focused($editing).lineLimit(5...10).accessibilityIdentifier("tagText")
                    }
                    Divider()
                    HStack {
                        Text(bytes.map { "预计占用 \($0) 字节" } ?? "输入后可预估大小")
                            .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        Button("清空") { if isWeb { link = "" } else { text = "" } }.disabled(isWeb ? link.isEmpty : text.isEmpty)
                            .font(.subheadline)
                    }
                    if isWeb && !link.isEmpty && content == nil {
                        Text("请填写完整的 HTTPS 地址，不能包含登录凭据。").foregroundStyle(.orange).font(.caption)
                    } else if !isWeb && text.utf8.count > 2048 {
                        Text("文字最多 2,048 字节。").foregroundStyle(.orange).font(.caption)
                    }
                }.polishedPanel()
                Button {
                    editing = false
                    confirm = true
                } label: { Label(nfc.available ? "写入空白标签" : "当前无法写入 NFC", systemImage: "wave.3.right") }
                    .buttonStyle(MainAction())
                    .disabled(bytes == nil || !nfc.available || nfc.busy || (bytes ?? 0) > 888)
                Button {
                    editing = false
                    guard let image = QRGenerator.render(value) else {
                        qrFailed = true
                        return
                    }
                    qr = QRPreview(image: UIImage(cgImage: image), source: value)
                } label: { Label("生成二维码", systemImage: "qrcode").frame(maxWidth: .infinity, minHeight: 40) }
                .accessibilityIdentifier("makeQR")
                .disabled(content == nil)
                .padding(.vertical, 5).background(Color.tnPanel, in: RoundedRectangle(cornerRadius: 16))
                if (bytes ?? 0) > 888 {
                    Text("内容超过可写容量，请缩短内容或改用二维码。").font(.footnote).foregroundStyle(.orange)
                }
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                    ForEach([144, 504, 888], id: \.self) { count in
                        HStack {
                            Text(count == 144 ? "NTAG213" : (count == 504 ? "NTAG215" : "NTAG216"))
                                .font(.subheadline.monospaced())
                            Spacer()
                            Text("\(count) B").font(.caption.monospacedDigit())
                        }
                        ProgressView(value: Double(min(bytes ?? 0, count)), total: Double(count))
                            .tint((bytes ?? 0) > count ? Color.orange : Color.tnAccent)
                    }
                    Text("实际可写容量以扫描结果为准。")
                        .font(.caption).foregroundStyle(.secondary)
                    }.padding(.top, 14)
                } label: {
                    GroupTitle(title: "标签能写多少字？", symbol: "memorychip")
                }.polishedPanel()
                Text("只写自己的空白 Type 2 标签。请移开门禁卡和银行卡，等校验完成再取走标签。")
                    .font(.footnote).lineSpacing(3).foregroundStyle(.secondary)
            }.padding(18)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.tnBackground.ignoresSafeArea())
        .navigationTitle("写入标签")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("完成") { editing = false } }
        }
        .confirmationDialog("准备写入 \(bytes ?? 0) 字节", isPresented: $confirm, titleVisibility: .visible) {
            Button("确认写入") { if let content { nfc.writeBlank(content) } }
            Button("取消", role: .cancel) {}
        } message: { Text("只靠近一张属于你的空白标签。任何拿到标签的人都可能读取这些内容。") }
        .alert("无法生成二维码", isPresented: $qrFailed) {
            Button("好", role: .cancel) {}
        } message: { Text("请缩短输入内容后再试。") }
        .sheet(item: $qr) { preview in
            NavigationStack {
                ScrollView {
                    VStack(spacing: 22) {
                        Image(uiImage: preview.image).interpolation(.none).resizable().scaledToFit().padding(24)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("由输入内容生成的二维码")
                            .accessibilityIdentifier("qrImage")
                        Text(preview.source).lineLimit(4).textSelection(.enabled)
                        ShareLink(item: Image(uiImage: preview.image),
                                  preview: SharePreview("触记二维码", image: Image(uiImage: preview.image))) {
                            Label("分享二维码", systemImage: "square.and.arrow.up")
                        }
                    }.padding(27)
                }
                .background(Color.tnBackground.ignoresSafeArea())
                .navigationTitle("本地二维码").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { qr = nil } } }
            }
        }
    }
}
