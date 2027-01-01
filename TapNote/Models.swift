import Foundation
import Combine

enum CardGroup: String, CaseIterable, Codable, Identifiable {
    case gate = "门禁", lift = "电梯", label = "标签", other = "其他"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .gate: return "door.left.hand.closed"
        case .lift: return "arrow.up.arrow.down"
        case .label: return "tag"
        case .other: return "square.stack"
        }
    }
}

struct LocalCard: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = ""
    var group: CardGroup = .other
    var note = ""
    var favorite = false
    var created = Date()
    var technology = "手动记录"
    var status = "未扫描"
    var capacity: Int?
    var records: [String] = []

    func matches(_ search: String) -> Bool {
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return needle.isEmpty || [title, note, group.rawValue, technology, status].contains {
            $0.localizedCaseInsensitiveContains(needle)
        }
    }

    var valid: Bool {
        let n = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return !n.isEmpty && title.count <= 50 && note.count <= 1000
            && technology.count <= 100 && status.count <= 200
            && records.count <= 32 && records.allSatisfy { $0.utf8.count <= 16_384 }
            && (capacity.map { (0...16_777_216).contains($0) } ?? true)
            && (0...4_102_444_800).contains(created.timeIntervalSince1970)
    }
}

enum ArchiveProblem: LocalizedError {
    case malformed, size, version, unavailable
    var errorDescription: String? {
        switch self {
        case .malformed: return "卡片内容不完整、格式不符或字段超出限制。原有记录保持不变。"
        case .size: return "卡包最多保存 500 条记录，文件不能超过 4 MB。"
        case .version: return "暂时无法识别这个版本的备份。"
        case .unavailable: return "无法读取本机卡包。请解锁设备重新打开应用，原文件已保留。"
        }
    }
}

struct CardFile: Codable {
    static let maxBytes = 4 * 1024 * 1024
    let format: String
    let version: Int
    var cards: [LocalCard]

    init(_ cards: [LocalCard]) {
        format = "TapNote"
        version = 1
        self.cards = cards
    }

    private func check() throws {
        guard format == "TapNote", version == 1 else { throw ArchiveProblem.version }
        guard cards.count <= 500 else { throw ArchiveProblem.size }
        guard Set(cards.map(\.id)).count == cards.count,
              cards.allSatisfy(\.valid) else { throw ArchiveProblem.malformed }
    }

    static func read(_ bytes: Data) throws -> Self {
        guard bytes.count <= maxBytes else { throw ArchiveProblem.size }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let contents = try? decoder.decode(Self.self, from: bytes) else {
            throw ArchiveProblem.malformed
        }
        try contents.check()
        return contents
    }

    func encoded() throws -> Data {
        try check()
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        let bytes = try enc.encode(self)
        guard bytes.count <= Self.maxBytes else { throw ArchiveProblem.size }
        return bytes
    }

    func additions(to existing: [LocalCard]) -> [LocalCard] {
        let ids = Set(existing.map(\.id))
        return cards.filter { !ids.contains($0.id) }
    }
}

enum DraftCheck {
    static func https(_ input: String) -> URL? {
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard raw.utf8.count <= 2048,
              raw.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              raw.rangeOfCharacter(from: .controlCharacters) == nil,
              !raw.contains("\\"),
              let parts = URLComponents(string: raw),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil,
              let url = parts.url, url.host != nil else { return nil }
        return url
    }
}

final class CardStore: ObservableObject {
    @Published private(set) var cards: [LocalCard] = []
    @Published var problem: String?
    private var blocked = false
    private let location: URL

    init(directory: URL? = nil) {
        let support = directory ?? URL.applicationSupportDirectory
        location = support.appendingPathComponent("TapNote", isDirectory: true)
            .appendingPathComponent("cards.json")
        do {
            let bytes = try Data(contentsOf: location)
            cards = try CardFile.read(bytes).cards
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // A new installation starts empty.
        } catch {
            blocked = true
            problem = ArchiveProblem.unavailable.localizedDescription
        }
    }

    private func persist(_ next: [LocalCard]) throws {
        guard !blocked else { throw ArchiveProblem.unavailable }
        let bytes = try CardFile(next).encoded()
        var folder = location.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try folder.setResourceValues(flags)
        #if os(iOS)
        try bytes.write(to: location, options: [.atomic, .completeFileProtection])
        #else
        try bytes.write(to: location, options: .atomic)
        #endif
        cards = next
    }

    func save(_ card: LocalCard) throws {
        var next = cards
        if let index = next.firstIndex(where: { $0.id == card.id }) {
            next[index] = card
        } else {
            next.insert(card, at: 0)
        }
        try persist(next)
    }

    func remove(_ id: UUID) throws {
        try persist(cards.filter { $0.id != id })
    }

    func merge(_ file: CardFile) throws {
        try persist(file.additions(to: cards) + cards)
    }

    func clear() throws {
        try persist([])
    }
}

struct EntryLink: Codable, Identifiable, Equatable {
    enum Place: String, Codable, CaseIterable {
        case door = "楼门", lift = "电梯"
        // Keep the original encoded value for entries already saved on the device.
        var title: String { self == .door ? "大门" : "电梯" }
        var icon: String { self == .door ? "door.left.hand.open" : "arrow.up.arrow.down" }
    }

    enum Mode: String, Codable, CaseIterable {
        case shortcut = "快捷指令", website = "物业网页"
    }

    var id = UUID()
    var place: Place = .door
    var mode: Mode = .shortcut
    var value = ""

    var destination: URL? {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, value.count <= 256,
              value.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        switch mode {
        case .shortcut:
            guard !value.contains("://"),
                  value.range(of: #"(?i)(^[0-9a-f]{8,}$|[0-9]{7,}|(token|secret|password|session)\s*[:=])"#,
                              options: .regularExpression) == nil,
                  var parts = URLComponents(string: "shortcuts://run-shortcut") else { return nil }
            parts.queryItems = [URLQueryItem(name: "name", value: value)]
            return parts.url
        case .website:
            guard value.lowercased().hasPrefix("https://"),
                  value.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
                  !value.contains("\\"),
                  let parts = URLComponents(string: value),
                  parts.scheme?.lowercased() == "https",
                  parts.user == nil, parts.password == nil,
                  parts.query == nil, parts.fragment == nil,
                  let host = parts.host, !host.isEmpty,
                  let url = parts.url else { return nil }
            // Show the exact host being opened. Reject encoded or ambiguous authorities.
            let authority = String(value.dropFirst(8).prefix(while: { $0 != "/" }))
            let expected = host + (parts.port.map { ":\($0)" } ?? "")
            guard authority.lowercased() == expected.lowercased(),
                  host.range(of: #"^[a-zA-Z0-9.-]+$"#, options: .regularExpression) != nil,
                  host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({
                      !$0.isEmpty && !$0.hasPrefix("-") && !$0.hasSuffix("-")
                  }),
                  (1...65535).contains(parts.port ?? 443) else { return nil }
            // Reject common credential and identifier patterns in a pasted path.
            guard parts.path.range(of: #"(?i)([0-9]{7,}|[a-z0-9_-]{32,}|[?#@;=]|/(token|secret|password|session|authcode)(/|$))"#,
                                   options: .regularExpression) == nil else { return nil }
            return url
        }
    }
}

/// Only known brand names leave the recognizer. Card numbers, URLs and QR content are never retained.
struct ReaderBrand: Identifiable, Equatable {
    let name: String
    let aliases: [String]
    var id: String { name }
    init(_ name: String, _ aliases: String...) {
        self.name = name
        self.aliases = aliases
    }

    static let directory: [ReaderBrand] = [
        ReaderBrand("亲邻", "QINLIN", "亲邻开门"),
        ReaderBrand("海康威视", "HIKVISION", "海康互联"),
        ReaderBrand("大华", "DAHUA", "大华股份"),
        ReaderBrand("狄耐克", "DNAKE"),
        ReaderBrand("立林", "LEELEN"),
        ReaderBrand("安居宝", "ANJUBAO"),
        ReaderBrand("冠林", "冠林电子"),
        ReaderBrand("慧锐通", "WRT智能"),
        ReaderBrand("中控智慧", "ZKTECO"),
        ReaderBrand("捷顺", "JIESHUN"),
        ReaderBrand("宇视", "UNIVIEW"),
        ReaderBrand("熵基", "熵基科技"),
        ReaderBrand("达实", "DAS INTELLITECH"),
        ReaderBrand("HID", "HID GLOBAL", "HID MOBILE ACCESS"),
        ReaderBrand("SALTO", "SALTO SYSTEMS"),
        ReaderBrand("dormakaba", "多玛凯拔"),
        ReaderBrand("通力电梯", "KONE"),
        ReaderBrand("奥的斯", "OTIS"),
        ReaderBrand("日立电梯", "HITACHI ELEVATOR"),
        ReaderBrand("三菱电梯", "MITSUBISHI ELEVATOR"),
        ReaderBrand("迅达电梯", "SCHINDLER"),
        ReaderBrand("蒂升电梯", "TK ELEVATOR", "蒂森克虏伯电梯")
    ]

    static func identify(_ lines: [String]) -> [ReaderBrand] {
        let normalized = lines.prefix(64).map { line in
            String(line.prefix(120)).folding(options: [.widthInsensitive, .caseInsensitive],
                                            locale: Locale(identifier: "en_US_POSIX")).uppercased()
        }
        return directory.filter { brand in
            ([brand.name] + brand.aliases).contains { key in
                let name = key.uppercased()
                if name.unicodeScalars.contains(where: { !$0.isASCII }) {
                    return normalized.contains { $0.filter { !$0.isWhitespace }.contains(name) }
                }
                let words = name.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
                let pattern = "(?<![A-Z0-9])" + words.joined(separator: "[ -]*") + "(?![A-Z0-9])"
                return normalized.contains { $0.range(of: pattern, options: .regularExpression) != nil }
            }
        }
    }

    var storeURL: URL? {
        if name == "亲邻" { return URL(string: "https://apps.apple.com/cn/app/id1499803862") }
        var search = URLComponents(string: "https://apps.apple.com/cn/iphone/search")
        search?.queryItems = [URLQueryItem(name: "term", value: name)]
        return search?.url
    }
}

/// Whether it is safe to treat a tag as empty. An ambiguous read must never enable a write.
enum BlankTagState: Equatable {
    case unknown, empty, occupied
    static func inspect(messageReceived: Bool, readFailed: Bool, zeroLengthError: Bool,
                        recordCount: Int, singleEmptyRecord: Bool) -> Self {
        if readFailed {
            return zeroLengthError && !messageReceived && recordCount == 0 ? .empty : .unknown
        }
        guard messageReceived else { return .unknown }
        return recordCount == 0 || (recordCount == 1 && singleEmptyRecord) ? .empty : .occupied
    }
}
