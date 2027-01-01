import SwiftUI
import PhotosUI

struct ReaderGuide: View {
    @State private var picked: PhotosPickerItem?
    @State private var busy = false
    @State private var typed = ""
    @FocusState private var focused: Bool
    @State private var brands: [ReaderBrand]?
    @State private var failed = false
    @Environment(\.scenePhase) private var phase

    private func lookup() {
        focused = false
        guard !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        failed = false
        brands = ReaderBrand.identify([typed])
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 13) {
                    GroupTitle(title: "看刷卡区附近的品牌字样", symbol: "text.viewfinder")
                    Text("选择一张只拍到品牌的照片，或输入设备上的文字。电梯厂牌和读卡器品牌可能不同。")
                        .font(.subheadline).foregroundStyle(.secondary).lineSpacing(3)
                    PhotosPicker(selection: $picked, matching: .images) {
                        Label(busy ? "正在本机识别…" : "从照片识别品牌",
                              systemImage: "photo.on.rectangle.angled")
                    }
                    .buttonStyle(MainAction()).disabled(busy)
                    HStack(spacing: 8) {
                        TextField("例如 海康威视、HID", text: $typed)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .accessibilityIdentifier("brandName").focused($focused)
                            .onSubmit(lookup).submitLabel(.search)
                            .onChange(of: typed) { _, value in
                                if value.count > 80 { typed = String(value.prefix(80)) }
                                if !busy { brands = nil; failed = false }
                            }
                            .padding(.horizontal, 13).frame(minHeight: 48)
                            .background(Color.tnBackground, in: RoundedRectangle(cornerRadius: 14))
                            .disabled(busy)
                        Button("查找", action: lookup)
                            .accessibilityIdentifier("findBrand")
                            .font(.headline).frame(minWidth: 54, minHeight: 48)
                            .disabled(busy || typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Label("请避开人脸、住址、卡号和二维码。触记不保存或上传照片。", systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.polishedPanel()

                if failed {
                    Text("照片无法识别。请裁剪出清晰的品牌文字，或直接输入品牌名。")
                        .font(.subheadline).polishedPanel()
                } else if let brands {
                    resultPanel(brands)
                }
                VStack(alignment: .leading, spacing: 13) {
                    GroupTitle(title: "怎样才能用手机通行？", symbol: "key")
                    step("1", "确认设备支持手机钥匙", "查看读卡器旁是否写有住户 App、蓝牙开门或 Apple 钱包。只有 NFC 标志还不能确定。")
                    Divider()
                    step("2", "检查已有住户权限", "在官方应用中查看是否能自助激活。大门和电梯楼层的权限可能分别发放。")
                    Divider()
                    step("3", "使用已开通的钥匙", "收到住户钥匙邀请后按提示添加到钱包。已有的官方网页或快捷指令可在「通行」中保存。")
                    if let help = URL(string: "https://support.apple.com/zh-cn/119941") {
                        Link(destination: help) {
                            Label("查看 Apple 住户钥匙指南", systemImage: "arrow.up.right.square")
                                .font(.subheadline.weight(.medium)).frame(minHeight: 44)
                        }
                    }
                }.polishedPanel()
                Text("只有实体卡时，请继续使用原卡。品牌识别只提供查找方向，不会复制卡片或开通通行权限。")
                    .font(.footnote).foregroundStyle(.secondary).lineSpacing(3).padding(.horizontal, 4)
            }.padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.tnBackground.ignoresSafeArea())
        .navigationTitle("识别读卡器").navigationBarTitleDisplayMode(.inline)
        .task(id: picked) {
            guard let picked else { return }
            busy = true
            focused = false
            typed = ""
            failed = false
            brands = nil
            defer {
                if !Task.isCancelled {
                    busy = false
                    self.picked = nil
                }
            }
            do {
                guard let data = try await picked.loadTransferable(type: Data.self) else {
                    throw ReaderPhoto.PhotoError.invalid
                }
                try Task.checkCancellation()
                let result = try await Task.detached(priority: .userInitiated) {
                    try ReaderPhoto.identify(data)
                }.value
                try Task.checkCancellation()
                brands = result
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .onChange(of: phase) { _, state in
            if state == .background { picked = nil; busy = false; typed = ""; brands = nil; failed = false }
        }
    }

    private func resultPanel(_ matches: [ReaderBrand]) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            if matches.isEmpty {
                GroupTitle(title: "没有匹配到品牌", symbol: "magnifyingglass")
                Text("目前可匹配 \(ReaderBrand.directory.count) 个常见品牌。请对准读卡器上的文字，纯图形标志无法识别。")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                GroupTitle(title: "可能匹配的品牌", symbol: "magnifyingglass")
                ForEach(matches) { brand in
                    if let url = brand.storeURL {
                        Link(destination: url) {
                            HStack(spacing: 6) {
                                Text(brand.name).font(.headline)
                                Spacer()
                                Text(brand.name == "亲邻" ? "查看亲邻开门" : "在 App Store 搜索")
                                    .font(.subheadline)
                                Image(systemName: "arrow.up.right").font(.caption.bold())
                            }.frame(minHeight: 44)
                        }.accessibilityIdentifier("brand-" + brand.name)
                    }
                }
                Text(matches.contains { $0.name == "亲邻" }
                     ? "亲邻开门需要物业审核授权。请核对设备与开发者信息。"
                     : "请核对开发者和设备型号。匹配品牌不代表小区已启用手机通行。")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }.polishedPanel()
    }

    private func step(_ number: String, _ title: String, _ note: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.subheadline.bold()).foregroundStyle(Color.tnAccent)
                .frame(width: 27, height: 27).background(Color.tnSoft, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(note).font(.subheadline).foregroundStyle(.secondary).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
