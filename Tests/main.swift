import Foundation
import AppKit
import Vision

func mustReject(_ block: () throws -> Void) {
    do { try block(); fatalError("Unexpectedly accepted invalid input") }
    catch { }
}

let gate = LocalCard(title: "北门", group: .gate, note: "出入口", favorite: true)
let lift = LocalCard(title: "一号楼", group: .lift, capacity: 144)
let backup = try CardFile([gate, lift]).encoded()
let contents = try CardFile.read(backup)
precondition(contents.cards.map(\.id) == [gate.id, lift.id])
precondition(contents.additions(to: [gate]).map(\.id) == [lift.id])
precondition(contents.additions(to: contents.cards).isEmpty)
precondition(gate.matches(" 北门 ") && gate.matches("出入") && lift.matches("电梯"))
precondition(!gate.matches("电梯"))
mustReject { _ = try CardFile([gate, gate]).encoded() }
mustReject { _ = try CardFile([LocalCard(title: "   ")]).encoded() }
mustReject { _ = try CardFile([LocalCard(title: "X", capacity: -1)]).encoded() }
mustReject { _ = try CardFile.read(Data("{}".utf8)) }
mustReject { _ = try CardFile.read(Data(count: CardFile.maxBytes + 1)) }
mustReject { _ = try CardFile.read(Data(#"{"format":"TapNote","version":42,"cards":[]}"#.utf8)) }
precondition(DraftCheck.https("https://www.apple.com/cn/") != nil)
precondition(DraftCheck.https(" https://example.org/a?name=one ") != nil)
for invalid in ["", "http://example.org", "https://", "file:///tmp/test",
                "shortcuts://run-shortcut", "https://someone@example.org", "https://a b.c"] {
    precondition(DraftCheck.https(invalid) == nil)
}
print("TapNote model checks passed")

// Isolate the actual persistence checks from the user's library.
let testDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
let first = CardStore(directory: testDir)
precondition(first.problem == nil && first.cards.isEmpty)
try first.save(gate)
try first.save(lift)
let reopened = CardStore(directory: testDir)
precondition(reopened.problem == nil && reopened.cards.count == 2)
precondition(reopened.cards.first?.title == "一号楼")
var edited = gate
edited.title = "北门 · 已修改"
edited.favorite = false
try reopened.save(edited)
try reopened.merge(contents)
let merged = CardStore(directory: testDir)
precondition(merged.cards.count == 2)
precondition(merged.cards.contains { $0.id == gate.id && $0.title == edited.title && !$0.favorite })
try merged.remove(lift.id)
let afterDelete = CardStore(directory: testDir)
precondition(afterDelete.cards.count == 1 && afterDelete.cards.first?.id == gate.id)
mustReject { try afterDelete.save(LocalCard(title: "")) }
precondition(CardStore(directory: testDir).cards.count == 1)
try afterDelete.clear()
precondition(CardStore(directory: testDir).cards.isEmpty)
print("TapNote persistence checks passed: create, reopen, edit, merge, delete, reject invalid data, clear")

// Reject ambiguous tag states even if the OS did not supply any records.
func state(_ received: Bool, _ failed: Bool, _ zero: Bool, _ count: Int, _ blank: Bool) -> BlankTagState {
    BlankTagState.inspect(messageReceived: received, readFailed: failed, zeroLengthError: zero,
                          recordCount: count, singleEmptyRecord: blank)
}
precondition(state(true, false, false, 0, false) == .empty)
precondition(state(true, false, false, 1, true) == .empty)
precondition(state(true, false, false, 1, false) == .occupied)
precondition(state(true, false, false, 2, true) == .occupied)
precondition(state(false, true, true, 0, false) == .empty)
precondition(state(false, false, false, 0, false) == .unknown)
precondition(state(false, true, false, 0, false) == .unknown)
precondition(state(true, true, true, 0, false) == .unknown)
precondition(state(true, true, false, 1, true) == .unknown)
print("TapNote NDEF blank-tag decisions passed")

let shortcut = EntryLink(place: .lift, mode: .shortcut, value: "门口 & 电梯")
let delivered = URLComponents(url: shortcut.destination!, resolvingAgainstBaseURL: false)
precondition(delivered?.scheme == "shortcuts" && delivered?.host == "run-shortcut")
precondition(delivered?.queryItems == [URLQueryItem(name: "name", value: shortcut.value)])
let webpage = EntryLink(place: .door, mode: .website, value: "https://example.org/door")
precondition(webpage.destination?.absoluteString == webpage.value)
let decodedEntry = try JSONDecoder().decode(EntryLink.self, from: JSONEncoder().encode(webpage))
precondition(decodedEntry == webpage)
for bad in ["http://example.org", "https://me@example.org", "https://example.org/?code=1",
            "https://example.org/door#pass", "https://example.org/token/abc", "https://example.org/123456789",
            "https://example.org:99999/x", "https://example..org/door", "shortcuts://run-shortcut"] {
    precondition(EntryLink(mode: .website, value: bad).destination == nil)
}
for bad in ["", "  ", "https://example.org", "12345678", "token=abc", "A\nB"] {
    precondition(EntryLink(mode: .shortcut, value: bad).destination == nil)
}
print("TapNote entry validation passed")

precondition(ReaderBrand.identify(["海 康 威 视", "Hikvision"]).map(\.name) == ["海康威视"])
precondition(ReaderBrand.identify(["ＨＩＤ", "亲邻开门"]).map(\.name) == ["亲邻", "HID"])
precondition(ReaderBrand.identify(["HIDDEN POWER", "NOTICE", "access card 123456"]).isEmpty)
precondition(ReaderBrand.identify(["KONE", "LEELEN"]).count == 2)
for brand in ReaderBrand.directory {
    precondition(ReaderBrand.identify([brand.name]).contains(brand))
    precondition(brand.storeURL?.host == "apps.apple.com")
    precondition(brand.storeURL?.scheme == "https")
    if brand.name == "亲邻" {
        precondition(brand.storeURL?.path == "/cn/app/id1499803862")
    } else {
        precondition(brand.storeURL?.path == "/cn/iphone/search")
        let query = URLComponents(url: brand.storeURL!, resolvingAgainstBaseURL: false)?.queryItems
        precondition(query == [URLQueryItem(name: "term", value: brand.name)])
    }
}
mustReject { _ = try ReaderPhoto.identify(Data("not a photo".utf8)) }
print("All \(ReaderBrand.directory.count) entries in the local reader directory passed")

// Exercise the same ImageIO and Vision code as the app on a synthetic sign.
func sampleSign() throws -> Data {
    let image = NSImage(size: NSSize(width: 1080, height: 340))
    image.lockFocus()
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 1080, height: 340).fill()
    ("HIKVISION" as NSString).draw(at: NSPoint(x: 95, y: 90), withAttributes: [
        .font: NSFont.systemFont(ofSize: 148, weight: .medium), .foregroundColor: NSColor.black
    ])
    image.unlockFocus()
    guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]) else { throw ReaderPhoto.PhotoError.invalid }
    return png
}
let fromImage = try ReaderPhoto.identify(sampleSign())
precondition(fromImage.map(\.name) == ["海康威视"])
print("TapNote Vision OCR recognized a synthetic HIKVISION sign")

precondition(QRGenerator.render("") == nil)
precondition(QRGenerator.render(String(repeating: "a", count: 2049)) == nil)
for value in ["TapNote", "触记 NFC", "https://example.org/door"] {
    guard let image = QRGenerator.render(value) else { fatalError("QR rendering failed") }
    let scan = VNDetectBarcodesRequest()
    scan.symbologies = [.qr]
    try VNImageRequestHandler(cgImage: image, options: [:]).perform([scan])
    precondition(scan.results?.first?.payloadStringValue == value)
}
print("Generated and decoded three QR codes: Latin, Chinese, and HTTPS")

