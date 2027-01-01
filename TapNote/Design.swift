import SwiftUI
import UIKit

extension Color {
    private static func pair(_ day: UInt32, _ night: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            let value = trait.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat((value >> 16) & 255) / 255,
                           green: CGFloat((value >> 8) & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }

    static let tnBackground = pair(0xF1F6F4, 0x0B1717)
    static let tnPanel = pair(0xFFFFFF, 0x152525)
    static let tnAccent = pair(0x006957, 0x75E7BC)
    static let tnSoft = pair(0xDAF3E9, 0x1A4037)
    static let tnMint = Color(red: 0.68, green: 0.98, blue: 0.82)
    static let tnInk = Color(red: 0.02, green: 0.18, blue: 0.17)
}

struct MainAction: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var inverse = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(inverse ? Color.tnInk : Color.tnPanel)
            .background(inverse ? Color.tnMint : Color.tnAccent,
                        in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.43)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

extension View {
    func polishedPanel() -> some View {
        self.padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.tnPanel, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
    }
}

struct SmallBadge: View {
    let name: String
    var body: some View {
        Image(systemName: name)
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(Color.tnAccent)
            .frame(width: 44, height: 44)
            .background(Color.tnSoft, in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

struct CardRow: View {
    let card: LocalCard
    var body: some View {
        HStack(spacing: 13) {
            SmallBadge(name: card.group.symbol)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(card.title).lineLimit(1).font(.headline)
                    if card.favorite {
                        Image(systemName: "star.fill").font(.caption2)
                            .foregroundStyle(.orange).accessibilityLabel("已收藏")
                    }
                }
                Text(card.group.rawValue + " · " + card.technology)
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(card.created, format: .dateTime.month(.twoDigits).day(.twoDigits))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.padding(.vertical, 4).contentShape(Rectangle())
    }
}

// Repeated superellipses echo the antenna embedded inside an NFC tag.
struct AntennaArt: View {
    var body: some View {
        Canvas { ctx, size in
            let unit = min(size.width / 210, size.height / 190)
            ctx.translateBy(x: size.width * 0.54, y: size.height * 0.52)
            ctx.rotate(by: .degrees(-25))
            ctx.scaleBy(x: unit, y: unit)
            for index in 0..<19 {
                let delta = CGFloat(index) * 6.0
                let area = CGRect(x: -26 - delta, y: -17 - delta,
                                  width: 52 + delta * 2, height: 34 + delta * 2)
                let loop = Path(roundedRect: area, cornerRadius: 12 + delta * 0.78)
                ctx.stroke(loop, with: .color(.tnMint.opacity(0.90 - Double(index) * 0.046)),
                           lineWidth: index < 4 ? 2.4 : 1.25)
            }
            ctx.fill(Path(roundedRect: CGRect(x: -10, y: -7, width: 20, height: 14),
                          cornerRadius: 4), with: .color(.tnMint))
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct GroupTitle: View {
    let title: String
    let symbol: String
    var body: some View {
        Label(title, systemImage: symbol).font(.headline).foregroundStyle(Color.tnAccent)
    }
}
