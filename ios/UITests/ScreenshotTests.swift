import MatTestSupport
import XCTest

/// Walks through MatFamily on the phone against the family in memory (`MATFAMILY_DEMO`, Shared/Debug/Demo.swift) and keeps a picture of every screen in
/// `SCREENSHOT_DIR`. No real server is asked.
final class ScreenshotTests: XCTestCase {
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    override func setUp() { continueAfterFailure = false }

    private func launch(_ demo: String, look: String = "light", more: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(environment["SCREENSHOT_LANGUAGE"] ?? "de"))", "-AppleLocale", environment["SCREENSHOT_LOCALE"] ?? "de_DE"]
        app.launchEnvironment = ["MATFAMILY_DEMO": demo, "MATFAMILY_APPEARANCE": look, "MATFAMILY_NO_BROWSER": "1"].merging(more) { $1 }
        app.launch(for: self)
        return app
    }

    private func item(_ app: XCUIApplication, _ identifier: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: identifier).firstMatch }
    private func tab(_ app: XCUIApplication, _ index: Int) { app.tabBars.buttons.element(boundBy: index).tap() }

    private func open(_ app: XCUIApplication, _ identifier: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(item(app, identifier).waitForExistence(timeout: 10), identifier, file: file, line: line)
        item(app, identifier).tap()
        XCTAssertTrue(item(app, expected).waitForExistence(timeout: 10), "\(identifier) → \(expected)", file: file, line: line)
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        sleep(1)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        guard let folder = environment["SCREENSHOT_DIR"], !folder.isEmpty else { return }
        sleep(1)
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
        LayoutCheck.write(app, name, to: folder)
    }

    func test1Connect() {
        let app = launch("none")
        XCTAssertTrue(app.buttons["connectServer"].waitForExistence(timeout: 15))
        shot(app, "01-welcome")
        app.buttons["connectCloud"].tap()
        XCTAssertTrue(app.textFields["server"].waitForExistence(timeout: 5))
        shot(app, "01-cloud")
        app.buttons["Abbrechen"].firstMatch.tap()
        XCTAssertTrue(app.textFields["server"].waitForNonExistence(timeout: 5))
        app.buttons["connectServer"].tap()
        let field = app.textFields["server"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("waits.matfamily.test\n")
        XCTAssertTrue(item(app, "userCode").waitForExistence(timeout: 10))
        shot(app, "02-code")
        item(app, "changeAddress").tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "family.matfamily.test\n")
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 20), "allowed in the browser, the app goes on by itself")
    }

    func test2Light() { tour("light") }
    func test3Dark() { tour("dark") }

    private func tour(_ look: String) {
        let app = launch("two", look: look)
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 15))
        sleep(2)
        shot(app, "10-today-\(look)")
        app.swipeUp()
        shot(app, "11-today-below-\(look)")
        app.swipeDown()
        open(app, "event", "eventTitle")
        shot(app, "12-event-\(look)")
        open(app, "edit", "title")
        shot(app, "13-event-form-\(look)")
        app.buttons["Abbrechen"].firstMatch.tap()
        tab(app, 1)
        XCTAssertTrue(item(app, "month").waitForExistence(timeout: 10))
        shot(app, "20-calendar-\(look)")
        tab(app, 2)
        XCTAssertTrue(item(app, "list.shopping").waitForExistence(timeout: 10))
        shot(app, "30-lists-\(look)")
        open(app, "list.shopping", "newItem")
        item(app, "newItem").tap()
        item(app, "newItem").typeText("3 Zitronen\n")
        sleep(1)
        shot(app, "31-shopping-typing-\(look)")
        app.swipeDown()
        // it has no section of its own: at the end of the list, which makes its rows only when they are reached
        let lemons = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "3 Zitronen")).firstMatch
        for _ in 0..<4 where !lemons.exists { app.swipeUp() }
        XCTAssertTrue(lemons.waitForExistence(timeout: 5))
        for _ in 0..<4 where !item(app, "newItem").isHittable { app.swipeDown() }
        item(app, "check").tap()
        shot(app, "32-shopping-\(look)")
        back(app)
        open(app, "list.tasks", "item")
        shot(app, "33-tasks-\(look)")
        open(app, "item", "text")
        shot(app, "34-task-form-\(look)")
        app.buttons["Abbrechen"].firstMatch.tap()
        tab(app, 3)
        XCTAssertTrue(item(app, "meal").waitForExistence(timeout: 10))
        shot(app, "40-meals-\(look)")
        open(app, "shopWeek", "save")
        shot(app, "41-shop-\(look)")
        app.buttons["Abbrechen"].firstMatch.tap()
        open(app, "openRecipes", "recipe")
        shot(app, "42-recipes-\(look)")
        item(app, "recipe").tap()
        XCTAssertTrue(item(app, "recipeName").waitForExistence(timeout: 10))
        shot(app, "43-recipe-\(look)")
        tab(app, 4)
        XCTAssertTrue(item(app, "post").waitForExistence(timeout: 10))
        sleep(1)
        shot(app, "50-board-\(look)")
        item(app, "post").tap()
        XCTAssertTrue(item(app, "comment").waitForExistence(timeout: 10))
        shot(app, "51-post-\(look)")
        tab(app, 0)
        if !item(app, "openFamily").exists { back(app) }
        open(app, "openFamily", "member")
        shot(app, "60-family-\(look)")
        item(app, "member").tap()
        XCTAssertTrue(item(app, "name").waitForExistence(timeout: 5))
        shot(app, "61-member-\(look)")
        app.buttons["Abbrechen"].firstMatch.tap()
        back(app)
        open(app, "openSettings", "connection")
        shot(app, "62-settings-\(look)")
    }

    /// A guest looks: nothing to add, nothing to change.
    func test4Guest() {
        let app = launch("guest")
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 15))
        XCTAssertFalse(item(app, "add").exists)
        open(app, "event", "eventTitle")
        XCTAssertFalse(item(app, "edit").exists)
        tab(app, 2)
        open(app, "list.shopping", "item")
        XCTAssertFalse(item(app, "newItem").exists)
        shot(app, "70-guest-list")
    }

    func test5NoCircle() {
        let app = launch("nocircle")
        XCTAssertTrue(item(app, "newCircle").waitForExistence(timeout: 15))
        shot(app, "71-no-circle")
        open(app, "newCircle", "name")
        item(app, "name").tap()
        item(app, "name").typeText("Familie Berg")
        item(app, "save").tap()
        XCTAssertTrue(app.navigationBars["Familie Berg"].waitForExistence(timeout: 10))
    }

    /// What the family makes: an event, a post, an invitation.
    func test6Making() {
        let app = launch("1")
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 15))
        tab(app, 1)
        open(app, "add", "title")
        item(app, "title").typeText("Schwimmkurs")
        shot(app, "80-new-event")
        item(app, "save").tap()
        XCTAssertTrue(app.staticTexts["Schwimmkurs"].waitForExistence(timeout: 10), "the new event stands on the day")
        tab(app, 4)
        open(app, "add", "text")
        item(app, "text").typeText("Hallo zusammen")
        shot(app, "81-new-post")
        app.buttons["Abbrechen"].firstMatch.tap()
        tab(app, 0)
        open(app, "openFamily", "member")
        for _ in 0..<3 where !item(app, "invite").isHittable { app.swipeUp() }
        open(app, "invite", "createInvite")
        shot(app, "82-invite")
        open(app, "createInvite", "shareInvite")
        shot(app, "83-invitation")
    }

    func test7Widgets() {
        for look in ["light", "dark"] {
            let app = launch("1", look: look, more: ["MATFAMILY_WIDGET_GALLERY": "1"])
            XCTAssertTrue(item(app, "widgetGallery").waitForExistence(timeout: 15))
            shot(app, "90-widgets-\(look)")
            app.swipeUp(velocity: .fast)
            shot(app, "91-widgets-below-\(look)")
        }
    }
}
