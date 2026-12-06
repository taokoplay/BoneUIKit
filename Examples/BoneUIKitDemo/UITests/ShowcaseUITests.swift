import XCTest

final class ShowcaseUITests: XCTestCase {
    private func attach(_ name: String) {
        let file = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        file.name = name
        file.lifetime = .keepAlways
        add(file)
    }

    @MainActor
    func testShelfMenuSettingsAndClippedCover() throws {
        let app = XCUIApplication()
        app.launch()
        let settings = app.cells["shelf.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        attach("01-shelf")
        let menu = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", "action.shelf.menu", "书架操作")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        menu.tap()
        let reverse = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ OR label == %@", "shelf.reverse", "倒序排列")).firstMatch
        XCTAssertTrue(reverse.waitForExistence(timeout: 4))
        attach("02-menu")
        reverse.tap()
        XCTAssertTrue(app.cells["book.12"].waitForExistence(timeout: 4))
        settings.tap()
        let done = app.buttons["settings.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        let capsule = app.buttons["胶囊"]
        XCTAssertTrue(capsule.waitForExistence(timeout: 4))
        capsule.tap()
        attach("03-settings")
        done.tap()
        let book = app.cells["book.12"]
        XCTAssertTrue(book.waitForExistence(timeout: 4))
        book.tap()
        let open = app.buttons["cover.open"]
        XCTAssertTrue(open.waitForExistence(timeout: 4))
        open.tap()
        let close = app.buttons["关闭图片预览"]
        XCTAssertTrue(close.waitForExistence(timeout: 4))
        attach("04-preview")
        close.tap()
        let returned = NSPredicate { _, _ in open.exists && open.isHittable }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: returned, object: nil)], timeout: 6), .completed)
    }
}
