import XCTest

/// Puts the large widget on the simulator's Home Screen (testLook) and touches it there (testTouch).
/// Not part of the everyday run, and it needs a build that is signed to run locally, so the app and the widget share a folder:
/// TEST_RUNNER_RADAR_HOME=1 xcodebuild … -derivedDataPath build/simsigned CODE_SIGN_IDENTITY=- -only-testing:FamilyRadarUITests/HomeScreenTests/testLook test
final class HomeScreenTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["RADAR_HOME"] == "1", "only when asked for")
    }

    private let folder = URL(fileURLWithPath: "/tmp/radar-shots")
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
    }

    private func tree(_ name: String) {
        try? board.debugDescription.write(to: folder.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
    }

    /// With the large widget at the top of the Home Screen (testLook put it there): turn its ring, pull a berry.
    func testTouch() throws {
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
        let no = board.buttons["Don\u{2019}t Allow"]
        if no.waitForExistence(timeout: 2) { no.tap() }
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        // The widget is on the second page.
        at(330, 600).press(forDuration: 0.05, thenDragTo: at(60, 600))
        Thread.sleep(forTimeInterval: 1.5)
        shot("86-page")
        tree("86-page")
        at(324, 138).tap()
        Thread.sleep(forTimeInterval: 2.5)
        shot("87-turned")
        Thread.sleep(forTimeInterval: 9)
        shot("88-quiet")
        at(62, 240).tap()
        Thread.sleep(forTimeInterval: 2.5)
        shot("89-pulled")
        Thread.sleep(forTimeInterval: 9)
        at(324, 138).tap()
        Thread.sleep(forTimeInterval: 1)
        at(324, 138).tap()
        Thread.sleep(forTimeInterval: 2.5)
        shot("90-days")
    }

    /// The face for the stand on the Home Screen: the small one, and the wide one.
    func testStand() throws { try place(3, "91-stand") }
    func testStandWide() throws { try place(4, "92-stand-wide") }

    /// Adds the widget on the given page of MindBerries' widgets: the three sizes of the radar come first, then the stand's two.
    private func place(_ page: Int, _ name: String) throws {
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        Thread.sleep(forTimeInterval: 3)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78)).press(forDuration: 2.2)
        Thread.sleep(forTimeInterval: 1.5)
        board.buttons["Edit"].tap()
        Thread.sleep(forTimeInterval: 1)
        let add = board.buttons["Add Widget"]
        if add.waitForExistence(timeout: 2) { add.tap() }
        Thread.sleep(forTimeInterval: 2)
        let search = board.searchFields["Search Widgets"]
        search.tap()
        search.typeText("MindBerries")
        Thread.sleep(forTimeInterval: 2)
        board.cells["MindBerries"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2.5)
        for _ in 0..<page {
            at(330, 420).press(forDuration: 0.05, thenDragTo: at(40, 420))
            Thread.sleep(forTimeInterval: 1)
        }
        shot(name + "-pick")
        tree(name + "-pick")
        board.buttons[" Add Widget"].tap()
        Thread.sleep(forTimeInterval: 2)
        board.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        shot(name)
    }

    func testLook() throws {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        Thread.sleep(forTimeInterval: 3)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        board.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78)).press(forDuration: 2.2)
        Thread.sleep(forTimeInterval: 1.5)
        shot("80-jiggle")
        board.buttons["Edit"].tap()
        Thread.sleep(forTimeInterval: 1)
        shot("81-menu")
        tree("81-menu")
        let add = board.buttons["Add Widget"]
        if add.waitForExistence(timeout: 2) { add.tap() }
        Thread.sleep(forTimeInterval: 2)
        shot("82-gallery")
        let search = board.searchFields["Search Widgets"]
        search.tap()
        search.typeText("MindBerries")
        Thread.sleep(forTimeInterval: 2)
        shot("83-search")
        board.cells["MindBerries"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 2.5)
        shot("84-pick")
        // The third page is the large one.
        board.buttons["MindBerries, MindBerries"].firstMatch.swipeLeft()
        Thread.sleep(forTimeInterval: 1)
        board.buttons["MindBerries, MindBerries"].firstMatch.swipeLeft()
        Thread.sleep(forTimeInterval: 1)
        shot("85-large")
        board.buttons[" Add Widget"].tap()
        Thread.sleep(forTimeInterval: 2)
        board.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 3)
        shot("86-home")
        tree("86-home")
    }
}
