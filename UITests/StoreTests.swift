import XCTest
import StoreKitTest

/// The gift at the end of Set up, with the simulator playing the App Store: the three gifts of UITests/Thanks.storekit.
/// Not part of the everyday run, because it needs the simulator's own store. The simulator keeps those gifts
/// afterwards; a launch with `-demo` does not ask for them unless told to, so nothing else sees them.
/// xcodebuild … -only-testing:FamilyRadarUITests/StoreTests test
final class StoreTests: XCTestCase {
    private let app = XCUIApplication()
    private let folder = URL(fileURLWithPath: "/tmp/radar-shots")

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
    }

    private func button(holding words: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch }
    private func text(holding words: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch }

    func testGift() throws {
        continueAfterFailure = false
        let store = try SKTestSession(configurationFileNamed: "Thanks")
        store.disableDialogs = true
        store.clearTransactions()
        app.launchArguments = ["-demo", "-AppleLanguages", "(en)", "-tab", "4", "-thanks", "STORE"]
        app.launch()
        Thread.sleep(forTimeInterval: 3)
        let gift = button(holding: "A berry")
        XCTAssertTrue(gift.waitForExistence(timeout: 8), "the gifts of the store stand at the end of Set up")
        XCTAssertTrue(text(holding: "Thank the maker").exists)
        XCTAssertTrue(button(holding: "A handful").exists && button(holding: "A basket").exists, "all three")
        for _ in 0..<6 where gift.frame.maxY > app.windows.firstMatch.frame.height - 40 {
            app.swipeUp()
            Thread.sleep(forTimeInterval: 0.8)
        }
        shot("110-gifts")
        gift.tap()
        XCTAssertTrue(text(holding: "Thank you").waitForExistence(timeout: 10), "after the store said yes, the line says thank you")
        shot("111-given")
        XCTAssertEqual(store.allTransactions().count, 1, "one gift went through the store")
    }
}
