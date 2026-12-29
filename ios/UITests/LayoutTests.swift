import MatTestSupport
import XCTest

/// Every page of the app, on the phone and on the iPad, at its top and with its rows scrolled under the bar: no two controls lie over one another, none is cut off
/// at the edge, nothing of a row shows between the buttons of the bar (user 26.12.2026, first in MatDo: "teilweise sind die buttons in der ios app übereinander
/// oder an der falschen stelle"). What is wrong is said by `LayoutCheck`; all of it at the end, not only the first.
final class LayoutTests: XCTestCase {
    private var environment: [String: String] { ProcessInfo.processInfo.environment }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var wrong: [String] = []
    private var prefix = ""

    override func setUp() {
        continueAfterFailure = true
        wrong = []
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(wrong.isEmpty, "\n" + wrong.joined(separator: "\n"))
    }

    // each a start of its own: together they would take longer than a test may on a busy Mac
    func test01Today() { today("a", Self.usual) }
    func test02Event() { event("a", Self.usual) }
    func test03Calendar() { calendar("a", Self.usual) }
    func test04Lists() { lists("a", Self.usual) }
    func test05Task() { task("a", Self.usual) }
    func test06Meals() { meals("a", Self.usual) }
    func test07Recipe() { recipe("a", Self.usual) }
    func test08Board() { board("a", Self.usual) }
    func test09Family() { family("a", Self.usual) }
    func test10Settings() { settings("a", Self.usual) }
    func test11SignIn() { signIn("a", Self.usual) }
    func test12Troubles() { troubles("a", Self.usual) }
    func test13Turned() { turned("a", Self.usual) }
    func test21TodayLargeLetters() { today("b", Self.large) }
    func test22EventLargeLetters() { event("b", Self.large) }
    func test23CalendarLargeLetters() { calendar("b", Self.large) }
    func test24ListsLargeLetters() { lists("b", Self.large) }
    func test25TaskLargeLetters() { task("b", Self.large) }
    func test26MealsLargeLetters() { meals("b", Self.large) }
    func test27RecipeLargeLetters() { recipe("b", Self.large) }
    func test28BoardLargeLetters() { board("b", Self.large) }
    func test29FamilyLargeLetters() { family("b", Self.large) }
    func test30SettingsLargeLetters() { settings("b", Self.large) }
    func test31SignInLargeLetters() { signIn("b", Self.large) }
    func test32TroublesLargeLetters() { troubles("b", Self.large) }
    func test33TurnedLargeLetters() { turned("b", Self.large) }

    private static let usual = "UICTContentSizeCategoryL", large = "UICTContentSizeCategoryAccessibilityM"

    private func launch(_ size: String, _ demo: String = "1", more: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-UIPreferredContentSizeCategoryName", size]
        for (name, value) in ["MATFAMILY_DEMO": demo, "MATFAMILY_NO_BROWSER": "1", "MATFAMILY_APPEARANCE": environment["MATFAMILY_APPEARANCE"] ?? "light"] {
            app.launchEnvironment[name] = value
        }
        for (name, value) in more { app.launchEnvironment[name] = value }
        app.launch(for: self)
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        return app
    }

    // MARK: the pages

    private func start(_ prefix: String, _ size: String, _ demo: String = "1") -> XCUIApplication {
        self.prefix = prefix
        let app = launch(size, demo)
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 30))
        return app
    }

    private func tap(_ app: XCUIApplication, _ identifier: String, _ expected: String) {
        reach(app, item(app, identifier))
        item(app, identifier).tap()
        XCTAssertTrue(item(app, expected).waitForExistence(timeout: 10), "\(identifier) → \(expected)")
    }

    private func cancel(_ app: XCUIApplication) {
        app.buttons["Abbrechen"].firstMatch.tap()
        sleep(1)
    }

    private func today(_ prefix: String, _ size: String) {
        let app = start(prefix, size, "two")
        look(app, "10-today")
        toTop(app)
        app.buttons["add"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Neuer Beitrag"].firstMatch.waitForExistence(timeout: 5))
        look(app, "11-add", steps: 1)
        app.buttons["Neuer Beitrag"].firstMatch.tap()
        XCTAssertTrue(item(app, "text").waitForExistence(timeout: 5))
        look(app, "12-new-post", steps: 1)
    }

    private func event(_ prefix: String, _ size: String) {
        let app = start(prefix, size)
        go(app, "Kalender", "calendar")
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 10))
        tap(app, "event", "eventTitle")
        look(app, "15-event")
        toTop(app)
        tap(app, "edit", "title")
        look(app, "16-event-form")
        toTop(app)
        cancel(app)
        reach(app, item(app, "delete"))
        item(app, "delete").tap()
        ask(app, "17-delete")
    }

    private func calendar(_ prefix: String, _ size: String) {
        let app = start(prefix, size, "two")
        go(app, "Kalender", "calendar")
        XCTAssertTrue(item(app, "month").waitForExistence(timeout: 10))
        look(app, "20-calendar")
        toTop(app)
        item(app, "nextMonth").tap()
        look(app, "21-next-month", steps: 1)
        item(app, "add").tap()
        XCTAssertTrue(item(app, "title").waitForExistence(timeout: 5))
        look(app, "22-new-event")
        reach(app, item(app, "repeat"))
    }

    private func lists(_ prefix: String, _ size: String) {
        let app = start(prefix, size)
        go(app, "Listen", "lists")
        XCTAssertTrue(item(app, "list.shopping").waitForExistence(timeout: 10))
        look(app, "30-lists", steps: 1)
        tap(app, "list.shopping", "newItem")
        look(app, "31-shopping")
        toTop(app)
        item(app, "newItem").tap()
        item(app, "newItem").typeText("3 kg Kartoffeln für den Salat von Oma Inge")
        look(app, "32-typing", steps: 1)
        back(app)
        item(app, "add").tap()
        XCTAssertTrue(item(app, "name").waitForExistence(timeout: 5))
        look(app, "33-new-list", steps: 2)
    }

    private func task(_ prefix: String, _ size: String) {
        let app = start(prefix, size)
        go(app, "Listen", "lists")
        tap(app, "list.tasks", "item")
        look(app, "35-tasks")
        toTop(app)
        tap(app, "item", "text")
        look(app, "36-task-form")
    }

    private func meals(_ prefix: String, _ size: String) {
        let app = start(prefix, size)
        go(app, "Essensplan", "meals")
        XCTAssertTrue(item(app, "week").waitForExistence(timeout: 10))
        look(app, "40-meals")
        toTop(app)
        tap(app, "shopWeek", "save")
        look(app, "41-shop")
        cancel(app)
        toTop(app)
        tap(app, "plan.\(Self.dayInWeek)", "recipe")
        look(app, "42-plan", steps: 2)
    }

    /// Today is always in the week shown.
    private static var dayInWeek: String {
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd"
        format.locale = Locale(identifier: "en_US_POSIX")
        return format.string(from: Date())
    }

    private func recipe(_ prefix: String, _ size: String) {
        let app = start(prefix, size)
        if isPad { go(app, "", "recipes") } else {
            go(app, "Essensplan", "meals")
            item(app, "openRecipes").tap()
        }
        XCTAssertTrue(item(app, "recipe").waitForExistence(timeout: 10))
        look(app, "45-recipes")
        toTop(app)
        item(app, "add").tap()
        XCTAssertTrue(item(app, "ingredients").waitForExistence(timeout: 5))
        look(app, "46-new-recipe")
        toTop(app)
        cancel(app)
        item(app, "recipe").tap()
        XCTAssertTrue(item(app, "recipeName").waitForExistence(timeout: 10))
        look(app, "47-recipe")
    }

    private func board(_ prefix: String, _ size: String) {
        let app = start(prefix, size)
        go(app, "Pinnwand", "board")
        XCTAssertTrue(item(app, "post").waitForExistence(timeout: 10))
        look(app, "50-board")
        toTop(app)
        item(app, "post").tap()
        XCTAssertTrue(item(app, "like").waitForExistence(timeout: 10))
        look(app, "51-post")
        item(app, "delete").tap()
        ask(app, "52-delete")
    }

    private func family(_ prefix: String, _ size: String) {
        let app = start(prefix, size)
        if isPad { go(app, "", "family") } else { item(app, "openFamily").tap() }
        XCTAssertTrue(item(app, "member").waitForExistence(timeout: 10))
        look(app, "55-family")
        toTop(app)
        tap(app, "member", "name")
        look(app, "56-member")
        toTop(app)
        cancel(app)
        tap(app, "invite", "createInvite")
        look(app, "57-invite", steps: 2)
    }

    private func settings(_ prefix: String, _ size: String) {
        self.prefix = prefix
        let app = launch(size, more: ["MATFAMILY_DEMO_NAME": "family.verwaltung.example.com"])
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 30))
        if isPad { go(app, "", "settings") } else { item(app, "openSettings").tap() }
        look(app, "50-settings")
        toTop(app)
        reach(app, item(app, "about"))
        item(app, "about").tap()
        XCTAssertTrue(item(app, "privacyPolicy").waitForExistence(timeout: 5))
        look(app, "51-about", steps: 2)
        back(app)
        toTop(app)
        item(app, "connection").tap()
        XCTAssertTrue(item(app, "connectionState").waitForExistence(timeout: 5))
        look(app, "52-connection")
        reach(app, item(app, "disconnect"))
        item(app, "disconnect").tap()
        ask(app, "53-disconnect")
        XCTAssertTrue(item(app, "disconnect").exists, "still connected")
    }

    private func signIn(_ prefix: String, _ size: String) {
        self.prefix = prefix
        let app = launch(size, "none")
        XCTAssertTrue(app.buttons["connectServer"].waitForExistence(timeout: 30))
        look(app, "60-welcome", steps: 2)
        app.buttons["connectServer"].firstMatch.tap()
        let field = app.textFields["server"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("das ist keine adresse")
        look(app, "61-server", steps: 1)
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "nirgends.invalid")
        app.buttons["connect"].firstMatch.tap()
        XCTAssertTrue(item(app, "signInError").waitForExistence(timeout: 30))
        look(app, "62-no-server", steps: 2)
        app.buttons["Abbrechen"].firstMatch.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        sleep(1)
        app.buttons["connectServer"].firstMatch.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("waits.matfamily.test\n")
        XCTAssertTrue(item(app, "changeAddress").waitForExistence(timeout: 10))
        look(app, "63-code", steps: 2)
    }

    private func troubles(_ prefix: String, _ size: String) {
        self.prefix = prefix
        var app = launch(size, "offline")
        XCTAssertTrue(app.buttons["tryAgain"].waitForExistence(timeout: 30))
        look(app, "70-offline", steps: 1)
        app = launch(size, "signedout")
        XCTAssertTrue(app.buttons["connectAgain"].waitForExistence(timeout: 30))
        look(app, "71-signed-out", steps: 1)
        app.buttons["connectAgain"].firstMatch.tap()
        XCTAssertTrue(app.textFields["server"].waitForExistence(timeout: 5))
        look(app, "72-connect-again", steps: 1)
        app = launch(size, "empty")
        XCTAssertTrue(app.staticTexts["Heute steht nichts an."].waitForExistence(timeout: 30))
        look(app, "73-empty", steps: 1)
    }

    /// The phone held across, the iPad upright.
    private func turned(_ prefix: String, _ size: String) {
        let app = start(prefix, size, "two")
        XCUIDevice.shared.orientation = isPad ? .portrait : .landscapeLeft
        sleep(2)
        look(app, "80-today", steps: 2)
        toTop(app)
        if !isPad {
            go(app, "Kalender", "calendar")
            look(app, "81-calendar", steps: 2)
        }
    }

    // MARK: helpers

    private func item(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func go(_ app: XCUIApplication, _ title: String, _ page: String) {
        if isPad { item(app, "sidebar.\(page)").tap() } else { app.tabBars.buttons[title].firstMatch.tap() }
        sleep(1)
    }

    /// A question stands in the middle and has its own way back.
    private func ask(_ app: XCUIApplication, _ name: String) {
        let no = app.alerts.buttons["Abbrechen"].firstMatch
        XCTAssertTrue(no.waitForExistence(timeout: 5), "\(name): a question with a way back")
        look(app, name, steps: 1)
        if no.exists { no.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap() }
        sleep(1)
    }

    private func back(_ app: XCUIApplication) {
        // beside the sidebar the page's bar is the last one
        let bar = app.navigationBars.element(boundBy: max(app.navigationBars.count - 1, 0))
        bar.buttons.element(boundBy: 0).tap()
        sleep(1)
    }

    private func toTop(_ app: XCUIApplication) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: isPad ? 0.6 : 0.5, dy: 0.45))
        // the same rows are twice as long with large letters
        for _ in 0..<(prefix == "b" ? 7 : 3) { from.press(forDuration: 0.02, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 400)), withVelocity: .fast, thenHoldForDuration: 0) }
        sleep(1)
    }

    /// Draws the page up until the element stands clear of the bars.
    private func reach(_ app: XCUIApplication, _ element: XCUIElement) {
        let window = app.windows.firstMatch.frame
        _ = element.waitForExistence(timeout: 2)
        for _ in 0..<8 where !(element.exists && element.isHittable && element.frame.maxY < window.height * 0.86) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: isPad ? 0.6 : 0.5, dy: 0.6))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -window.height * 0.3)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }

    /// The page as it opens, a little scrolled (the rows under the bar) and at its end.
    private func look(_ app: XCUIApplication, _ name: String, steps: Int = 3) {
        sleep(1)
        check(app, name)
        guard steps > 1 else { return }
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: isPad ? 0.6 : 0.5, dy: 0.62))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -150)), withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        check(app, name + "-scrolled")
        guard steps > 2 else { return }
        for _ in 0..<4 { from.press(forDuration: 0.02, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -420)), withVelocity: .fast, thenHoldForDuration: 0) }
        sleep(1)
        check(app, name + "-end")
    }

    private func check(_ app: XCUIApplication, _ name: String) {
        let name = "\(isPad ? "ipad-" : "")\(environment["MATFAMILY_APPEARANCE"] == "dark" ? "dark-" : "")\(prefix)\(name)"
        let picture = XCUIScreen.main.screenshot()
        if let folder = environment["SCREENSHOT_DIR"], !folder.isEmpty {
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try? IPadScreenshotCase.upright(picture).write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
            LayoutCheck.write(app, name, to: folder)
        }
        guard let findings = try? LayoutCheck.findings(in: app) else { return XCTFail("\(name): no snapshot") }
        wrong += findings.filter(\.isWrong).map { "\(name) – \($0)" }
    }
}
