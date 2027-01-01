import SwiftUI

enum ProjectInfo {
    static let author = Bundle.main.object(forInfoDictionaryKey: "TapNoteAuthor") as? String ?? "KAY奶茶"
    static let repository = Bundle.main.object(forInfoDictionaryKey: "TapNoteRepository") as? String
        ?? "https://github.com/weiweicai261-ai/TapNote-NFC"
    static var version: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
        return "\(version) (\(build))"
    }
}

struct TapMark: View {
    var edge: CGFloat = 37
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.tnInk)
            ForEach(0..<3, id: \.self) { n in
                RoundedRectangle(cornerRadius: CGFloat(6 - n * 2))
                    .stroke(Color.tnMint, lineWidth: 1.65)
                    .frame(width: CGFloat(25 - n * 6), height: CGFloat(19 - n * 6))
                    .rotationEffect(.degrees(-19))
            }
        }
        .frame(width: 37, height: 37)
        .scaleEffect(edge / 37)
        .frame(width: edge, height: edge)
        .accessibilityHidden(true)
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("TapNote").font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(Color.tnMint)
                        Text("触记 NFC").font(.largeTitle.bold())
                        Text("版本 " + ProjectInfo.version).font(.subheadline.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.86))
                        Divider().overlay(.white.opacity(0.26))
                        HStack(spacing: 12) {
                            Text("作者").font(.subheadline).foregroundStyle(Color.tnMint)
                            Text(ProjectInfo.author).font(.headline)
                        }
                    }
                    .padding(22).frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(.white)
                    .background(alignment: .topTrailing) {
                        if size <= .xLarge { AntennaArt().frame(width: 159, height: 147).offset(x: 22, y: -6) }
                    }
                    .background(LinearGradient(colors: [.tnInk, Color(red: 0.02, green: 0.40, blue: 0.32)],
                                               startPoint: .leading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))

                    VStack(alignment: .leading, spacing: 15) {
                        GroupTitle(title: "GitHub 项目仓库", symbol: "chevron.left.forwardslash.chevron.right")
                        Text(verbatim: ProjectInfo.repository)
                            .font(.subheadline.monospaced()).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        if let url = URL(string: ProjectInfo.repository), url.scheme == "https", url.host == "github.com" {
                            Link(destination: url) {
                                Label("打开仓库", systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(MainAction())
                            HStack {
                                Link(destination: url.appending(path: "releases").appending(path: "latest")) {
                                    Label("发布版本", systemImage: "arrow.down.circle")
                                }
                                Spacer()
                                ShareLink(item: url) {
                                    Label("分享链接", systemImage: "square.and.arrow.up")
                                }
                            }
                            .font(.subheadline.weight(.medium)).frame(minHeight: 40)
                        }
                    }.polishedPanel()
                    VStack(alignment: .leading, spacing: 9) {
                        GroupTitle(title: "关于数据", symbol: "lock.shield")
                        Text("卡包存放在本机。读卡器照片仅供本机识别品牌，触记不上传照片。只有你主动打开链接或分享时，才会把相应内容交给其他应用。")
                            .lineSpacing(3).font(.subheadline).foregroundStyle(.secondary)
                    }.polishedPanel()
                }
                .padding(18)
            }
            .background(Color.tnBackground.ignoresSafeArea())
            .navigationTitle("关于触记").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
