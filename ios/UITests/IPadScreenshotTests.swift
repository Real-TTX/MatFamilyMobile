import MatTestSupport
import XCTest

/// The iPad's layout against the family in memory (`SCREENSHOT_CLASS=IPadScreenshotTests`, on an iPad simulator): the sidebar, every page, held across and
/// upright, light and dark, and a narrow window with the tabs of the phone (`MATFAMILY_NARROW=1`).
final class IPadScreenshotTests: IPadScreenshotCase {
    override var prefix: String { "MATFAMILY_" }

    // MatTestSupport starts the app
    override class func setUp() {
        super.setUp()
        _ = XCUIApplication.noWaitForCrashReports
    }

    func test1Light() { tour("light") }
    func test2Dark() { tour("dark") }

    func test3Narrow() {
        let app = launch("light", narrow: true, extra: ["MATFAMILY_DEMO": "1"])
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(item(app, "event").waitForExistence(timeout: 20))
        XCTAssertFalse(item(app, "sidebar.today").exists)
        sleep(1)
        shot(app, "ipad-30-narrow")
    }

    private func tour(_ look: String) {
        let app = launch(look, extra: ["MATFAMILY_DEMO": "two"])
        XCUIDevice.shared.orientation = .landscapeLeft
        expect(item(app, "event"), in: app, "ipad-01-today-\(look)", timeout: 20)
        XCTAssertTrue(item(app, "sidebar.today").waitForExistence(timeout: 5), "held across, the sidebar is shown")
        sleep(2)
        shot(app, "ipad-01-today-\(look)")
        for (index, page) in [("calendar", "month"), ("lists", "list.shopping"), ("meals", "week"), ("recipes", "recipe"), ("board", "post"), ("family", "member"), ("settings", "connection")].enumerated() {
            item(app, "sidebar.\(page.0)").tap()
            expect(item(app, page.1), in: app, "ipad-0\(index + 2)-\(page.0)-\(look)")
            sleep(1)
            // the bar of a page before must not cover the beginning of this one
            let bottom = app.navigationBars.allElementsBoundByIndex.map(\.frame.maxY).max() ?? 0
            XCTAssertGreaterThanOrEqual(item(app, page.1).frame.minY, bottom - 1, "\(page.0) begins under its bar")
            shot(app, "ipad-0\(index + 2)-\(page.0)-\(look)")
        }
        item(app, "sidebar.lists").tap()
        item(app, "list.shopping").tap()
        expect(item(app, "newItem"), in: app, "ipad-10-shopping-\(look)")
        shot(app, "ipad-10-shopping-\(look)")
        item(app, "sidebar.recipes").tap()
        item(app, "recipe").tap()
        expect(item(app, "recipeName"), in: app, "ipad-11-recipe-\(look)")
        expectReadable(app, "recipe")
        shot(app, "ipad-11-recipe-\(look)")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        for page in ["calendar", "today"] {
            if !item(app, "sidebar.\(page)").isHittable { app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1) }
            item(app, "sidebar.\(page)").tap()
            sleep(2)
            // the sidebar lies over the page upright: it goes with a tap beside it
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.97)).tap()
            sleep(1)
            shot(app, "ipad-12-\(page)-upright-\(look)")
        }
    }
}
