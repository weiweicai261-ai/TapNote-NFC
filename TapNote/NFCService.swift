import Foundation
import Combine
import CoreNFC

struct TagReading: Identifiable {
    let id = UUID()
    let technology: String
    let ndefStatus: String
    let capacity: Int?
    let records: [String]
}

enum TagContent {
    case text(String)
    case url(URL)
}

/// Core NFC owns permission checks. All published state and session transitions run on main.
final class NFCService: NSObject, ObservableObject, NFCTagReaderSessionDelegate {
    @Published var reading: TagReading?
    @Published var issue: String?
    @Published var writeNotice: String?
    @Published private(set) var busy = false

    private enum Outcome {
        case read(TagReading)
        case written
        case failure(String)
    }

    private struct Target {
        let tag: any NFCNDEFTag
        let technology: String
        let allowsBlankWrite: Bool

        init?(_ detected: NFCTag) {
            switch detected {
            case .miFare(let card):
                tag = card
                allowsBlankWrite = card.mifareFamily == .ultralight
                switch card.mifareFamily {
                case .ultralight: technology = "MIFARE Ultralight / NTAG"
                case .desfire: technology = "MIFARE DESFire"
                case .plus: technology = "MIFARE Plus"
                default: technology = "MIFARE"
                }
            case .iso15693(let card):
                tag = card
                technology = "ISO 15693"
                allowsBlankWrite = false
            case .iso7816(let card):
                tag = card
                technology = "ISO 7816"
                allowsBlankWrite = false
            default:
                return nil
            }
        }
    }

    private var current: NFCTagReaderSession?
    private var proposed: NFCNDEFMessage?
    private var processing = false
    private var writing = false
    private var outcome: Outcome?

    private var unavailableReason: String? {
        #if targetEnvironment(simulator)
        return "模拟器无法使用 NFC，请在支持 NFC 的 iPhone 上运行。"
        #else
        guard let description = Bundle.main.object(forInfoDictionaryKey: "NFCReaderUsageDescription") as? String,
              !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return "当前安装包缺少 NFC 使用说明，无法启动扫描。"
        }
        guard NFCTagReaderSession.readingAvailable else {
            return "此设备当前无法使用 NFC 读卡功能。"
        }
        return nil
        #endif
    }

    /// Device availability does not guarantee that this copy was signed with NFC Tag Reading.
    var available: Bool { unavailableReason == nil }

    static func messageSize(_ form: TagContent) -> Int? {
        message(form).map { Int($0.length) }
    }

    private static func message(_ form: TagContent) -> NFCNDEFMessage? {
        let record: NFCNDEFPayload?
        switch form {
        case .text(let text):
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  text.utf8.count <= 4096 else { return nil }
            record = NFCNDEFPayload.wellKnownTypeTextPayload(string: text, locale: Locale(identifier: "zh"))
        case .url(let url):
            guard url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
                  url.user == nil, url.password == nil,
                  url.absoluteString.utf8.count <= 4096 else { return nil }
            record = NFCNDEFPayload.wellKnownTypeURIPayload(url: url)
        }
        guard let record else { return nil }
        return NFCNDEFMessage(records: [record])
    }

    func scan() {
        start(nil)
    }

    func writeBlank(_ form: TagContent) {
        guard !busy else { return }
        guard let proposed = Self.message(form) else {
            issue = "请填写有效的文本或不含登录信息的 HTTPS 网址，最多 4096 字节。"
            return
        }
        start(proposed)
    }

    private func start(_ message: NFCNDEFMessage?) {
        guard !busy else { return }
        issue = nil
        reading = nil
        writeNotice = nil
        if let unavailableReason {
            issue = unavailableReason
            return
        }
        let reader: NFCTagReaderSession? = NFCTagReaderSession(
            pollingOption: message == nil ? [.iso14443, .iso15693] : [.iso14443],
            delegate: self, queue: .main
        )
        guard let reader else {
            issue = "无法创建读卡会话，请确认签名包含 NFC Tag Reading 权限。"
            return
        }
        current = reader
        proposed = message
        processing = false
        writing = false
        outcome = nil
        busy = true
        reader.alertMessage = message == nil
            ? "将 iPhone 顶部靠近一张卡片或标签，保持不动。"
            : "请仅靠近一张自己的空白 NTAG 标签，验证完成前请勿移开。"
        reader.begin()
    }

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard session === current, outcome == nil, !processing else { return }
        guard tags.count == 1, let tag = tags.first else {
            finish(.failure("请移开其他卡片，每次只靠近一张标签。"), session)
            return
        }
        guard let target = Target(tag) else {
            finish(.failure("暂不支持这种标签。"), session)
            return
        }
        if proposed != nil && !target.allowsBlankWrite {
            finish(.failure("仅支持写入个人空白的 NTAG 等 Type 2 标签。此卡未写入。"), session)
            return
        }
        processing = true
        session.connect(to: tag) { [weak self] error in
            self?.resume(session) { service in
                guard error == nil else {
                    service.finish(.failure("连接标签失败，请将 iPhone 顶部贴近标签重试。"), session)
                    return
                }
                service.inspect(target, session)
            }
        }
    }

    // Never allow an old tag callback to act on a newer reader session.
    private func resume(_ session: NFCTagReaderSession, _ action: @escaping (NFCService) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.current === session, self.outcome == nil else { return }
            action(self)
        }
    }

    private func inspect(_ target: Target, _ session: NFCTagReaderSession) {
        target.tag.queryNDEFStatus { [weak self] status, capacity, error in
            self?.resume(session) { service in
                guard error == nil, status == .readOnly || status == .readWrite else {
                    if service.proposed != nil {
                        service.finish(.failure("无法确认 NDEF 格式，未写入。"), session)
                    } else {
                        let state = error == nil ? "不支持 NDEF" : "无法读取 NDEF 状态"
                        service.finish(.read(TagReading(technology: target.technology,
                            ndefStatus: state, capacity: nil, records: [])), session)
                    }
                    return
                }
                if let message = service.proposed {
                    guard status == .readWrite else {
                        service.finish(.failure("标签为只读，未写入。"), session)
                        return
                    }
                    guard capacity >= Int(message.length) else {
                        service.finish(.failure("标签容量不足，需要 \(message.length) 字节，可用 \(capacity) 字节。"), session)
                        return
                    }
                }
                service.read(target, status, capacity, session)
            }
        }
    }

    private func read(_ target: Target, _ status: NFCNDEFStatus, _ capacity: Int,
                      _ session: NFCTagReaderSession) {
        target.tag.readNDEF { [weak self] message, error in
            self?.resume(session) { service in
                let zeroLength = (error as? NFCReaderError)?.code == .ndefReaderSessionErrorZeroLengthMessage
                let records = message?.records ?? []
                let singleEmpty = records.count == 1 && records[0].typeNameFormat == .empty
                    && records[0].identifier.isEmpty && records[0].type.isEmpty && records[0].payload.isEmpty
                let state = BlankTagState.inspect(messageReceived: message != nil, readFailed: error != nil,
                                                zeroLengthError: zeroLength, recordCount: records.count,
                                                singleEmptyRecord: singleEmpty)
                let known = state != .unknown
                let empty = state == .empty
                if let pending = service.proposed {
                    guard state == .empty else {
                        let reason = known ? "标签已有内容，已阻止覆盖。" : "无法确认标签为空，未写入。"
                        service.finish(.failure(reason), session)
                        return
                    }
                    service.write(pending, to: target.tag, session)
                    return
                }
                let access = status == .readOnly ? "只读" : "可读写"
                let detail = !known ? "内容读取失败" : (empty ? "空白" : "\(records.count) 条记录")
                let publicNotes = known && !empty ? records.prefix(12).compactMap(Self.summary) : []
                let reading = TagReading(technology: target.technology, ndefStatus: "NDEF \(access) · \(detail)",
                                         capacity: capacity, records: publicNotes)
                service.finish(.read(reading), session)
            }
        }
    }

    // Only present plain text and web links, never launch content or retain raw payloads.
    private static func summary(_ record: NFCNDEFPayload) -> String? {
        guard record.typeNameFormat == .nfcWellKnown,
              record.payload.count <= 8192, !record.payload.isEmpty else { return nil }
        if record.type == Data([0x54]), let text = record.wellKnownTypeTextPayload().0 {
            let oneLine = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            guard !oneLine.isEmpty else { return nil }
            return "文本 · " + String(oneLine.prefix(240)) + (oneLine.count > 240 ? "…" : "")
        }
        if record.type == Data([0x55]), let url = record.wellKnownTypeURIPayload(),
           let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
           let host = url.host, !host.isEmpty {
            return "网址 · " + scheme + "://" + String(host.prefix(200))
        }
        return nil
    }

    private func write(_ message: NFCNDEFMessage, to tag: any NFCNDEFTag, _ session: NFCTagReaderSession) {
        writing = true
        session.alertMessage = "正在写入，请保持标签位置不变。"
        tag.writeNDEF(message) { [weak self] error in
            self?.resume(session) { service in
                guard error == nil else {
                    service.finish(.failure("写入未完成，请先重新扫描，确认标签状态。"), session)
                    return
                }
                session.alertMessage = "正在读回验证，请勿移开。"
                tag.readNDEF { [weak service] saved, readError in
                    service?.resume(session) { owner in
                        guard readError == nil, let saved, saved.records.count == 1,
                              let actual = saved.records.first, let original = message.records.first,
                              actual.typeNameFormat == original.typeNameFormat,
                              actual.type == original.type, actual.identifier == original.identifier,
                              actual.payload == original.payload else {
                            owner.finish(.failure("未能验证结果，标签可能已写入。请重新扫描确认。"), session)
                            return
                        }
                        owner.finish(.written, session)
                    }
                }
            }
        }
    }

    private func finish(_ result: Outcome, _ session: NFCTagReaderSession) {
        guard current === session, outcome == nil else { return }
        outcome = result
        switch result {
        case .failure(let note):
            session.invalidate(errorMessage: note)
        case .read:
            session.alertMessage = "已识别标签"
            session.invalidate()
        case .written:
            session.alertMessage = "已写入并验证"
            session.invalidate()
        }
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        guard current === session else { return }
        let final = outcome
        let writeInterrupted = writing
        current = nil
        proposed = nil
        outcome = nil
        processing = false
        writing = false
        busy = false
        switch final {
        case .read(let result):
            reading = result
        case .written:
            writeNotice = "已将内容写入标签，并读回验证一致。"
        case .failure(let note):
            issue = note
        case nil:
            let code = (error as? NFCReaderError)?.code
            guard code != .readerSessionInvalidationErrorUserCanceled else { return }
            if writeInterrupted {
                issue = "写入或验证中断，请先重新扫描，确认标签状态。"
            } else if code == .readerSessionInvalidationErrorSessionTimeout {
                issue = "扫描超时。请将手机顶部贴近单张兼容标签。部分门禁卡无法被 iPhone 识别。"
            } else if code == .readerSessionInvalidationErrorSystemIsBusy {
                issue = "系统 NFC 正忙，请稍后再试。"
            } else {
                issue = "NFC 会话中断（\((error as NSError).code)）。请确认签名包含 NFC Tag Reading 的 TAG 权限。"
            }
        }
    }
}
