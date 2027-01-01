import XCTest

final class TapNoteUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        try super.setUpWithError()
        #if !targetEnvironment(simulator)
        throw XCTSkip("These UI tests run on a disposable iPhone simulator only.")
        #else
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-TapNoteTab", "scan"]
        app.launch()
        #endif
    }

    override func tearDownWithError() throws {
        if let run = testRun, run.failureCount > 0 || run.unexpectedExceptionCount > 0 {
            print("App at failure: " + app.debugDescription)
        }
        app.terminate()
        try super.tearDownWithError()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ target: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(target.waitForExistence(timeout: 8), "Expected control to appear", file: file, line: line)
        if !target.isHittable { app.swipeUp() }
        target.tap()
    }

    private func textContains(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func checkEmptyForm(_ field: XCUIElement, save: XCUIElement,
                                file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(save.waitForExistence(timeout: 8), file: file, line: line)
        XCTAssertTrue(field.waitForExistence(timeout: 5), file: file, line: line)
        // Some iOS versions expose an enabled toolbar container around a disabled action.
        // If it accepts a tap, verify that the empty form is still open and editable.
        if save.isEnabled && save.isHittable {
            save.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 3) && field.isHittable, file: file, line: line)
            XCTAssertFalse(app.alerts.firstMatch.exists, file: file, line: line)
        } else {
            XCTAssertFalse(save.isEnabled, file: file, line: line)
        }
    }

    private var saveButton: XCUIElement {
        app.navigationBars.buttons.matching(NSPredicate(format: "label == '保存'")).firstMatch
    }

    func testAboutAndReturnToHome() {
        tap(element("showProject"))
        XCTAssertTrue(textContains("KAY奶茶").waitForExistence(timeout: 8))
        XCTAssertTrue(textContains("github.com/weiweicai261-ai/TapNote-NFC").waitForExistence(timeout: 5))
        tap(app.buttons["完成"])
        XCTAssertTrue(element("showProject").waitForExistence(timeout: 5))
    }

    func testCardPersistsAfterRelaunch() {
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS '手动记卡'")).firstMatch)
        let field = element("cardTitle")
        let save = saveButton
        checkEmptyForm(field, save: save)
        tap(field)
        field.typeText("TestGate")
        XCTAssertTrue(save.isEnabled)
        tap(save)
        XCTAssertFalse(field.waitForExistence(timeout: 1))
        XCTAssertTrue(textContains("TestGate").waitForExistence(timeout: 7))
        app.terminate()
        app.launch()
        XCTAssertTrue(textContains("TestGate").waitForExistence(timeout: 8))
        tap(app.tabBars.buttons["卡包"])
        XCTAssertTrue(textContains("TestGate").waitForExistence(timeout: 5))
    }

    func testFindReaderWithoutSharingAnyPhoto() {
        tap(app.tabBars.buttons["通行"])
        tap(element("identifyReader"))
        let field = element("brandName")
        tap(field)
        field.typeText("HIKVISION")
        tap(element("findBrand"))
        XCTAssertTrue(element("brand-海康威视").waitForExistence(timeout: 6))
    }

    func testEntryIsValidatedAndCanBeCancelled() {
        tap(app.tabBars.buttons["通行"])
        tap(element("addLift"))
        let save = saveButton
        let field = element("entryValue")
        checkEmptyForm(field, save: save)
        tap(field)
        field.typeText("TestLift")
        XCTAssertTrue(save.isEnabled)
        tap(app.buttons["取消"])
        XCTAssertTrue(element("addLift").waitForExistence(timeout: 6))
    }

    func testOfflineQRPreview() {
        tap(app.tabBars.buttons["写标签"])
        let field = element("tagText")
        tap(field)
        field.typeText("TapNote")
        let done = app.toolbars.buttons["完成"].firstMatch
        if done.waitForExistence(timeout: 2) && done.isHittable { done.tap() }
        tap(element("makeQR"))
        XCTAssertTrue(element("qrImage").waitForExistence(timeout: 8))
        XCTAssertTrue(textContains("TapNote").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["分享二维码"].exists)
        tap(app.buttons["关闭"])
    }
}
