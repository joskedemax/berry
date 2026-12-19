import XCTest

/// Touches the things on the screen the way a finger would, on an iPhone 17 (402 by 874),
/// and saves a picture after each step in /tmp/radar-shots.
final class TouchTests: XCTestCase {
    private let app = XCUIApplication()
    private let folder = URL(fileURLWithPath: "/tmp/radar-shots")

    private func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
    }

    private func at(_ x: Double, _ y: Double) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    private func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    private func start(_ arguments: [String]) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        app.launchArguments = ["-demo"] + arguments
        app.launch()
        wait(2)
    }

    /// A school calendar is read from a PDF, and one of its dates is left out.
    /// Make the example first: swift tools/schoolpdf.swift /tmp/radar-school
    func testSchool() throws {
        start(["-tab", "4", "-field", "5", "-school", "/tmp/radar-school/school-scan.pdf"])
        wait(4)
        shot("40-school")
        at(200, 760).press(forDuration: 0.1, thenDragTo: at(200, 160))
        wait(1)
        shot("41-more")
        // Leave one out: its tick goes, and the count above follows.
        at(120, 300).tap()
        wait(1)
        shot("42-unticked")
        at(200, 760).press(forDuration: 0.1, thenDragTo: at(200, 160))
        wait(1)
        shot("43-end")
    }

    /// A new thing of the kids: the first row is ready to write in, names used before are one tap away,
    /// every instrument opens under its own row, and Done takes you back to the list.
    func testKid() throws {
        start(["-tab", "2"])
        app.buttons["Add one"].firstMatch.tap()
        wait(1.6)
        shot("70-new")
        app.buttons["Sam"].firstMatch.tap()
        wait(1)
        shot("71-what")
        app.typeText("Swimming")
        wait(0.5)
        shot("72-typed")
        app.typeText("\n")
        wait(1.2)
        shot("73-day")
        // The rows are 44 apart from 248 down; under the day its wheel has opened, so the time stands lower.
        at(150, 524).tap()
        wait(1.2)
        shot("74-time")
        app.buttons["Done"].firstMatch.tap()
        wait(1.6)
        shot("75-done")
        // One that is there already opens without the keyboard; a tap on a name brings it.
        at(150, 187).tap()
        wait(1.5)
        shot("76-open")
        at(150, 292).tap()
        wait(1.5)
        shot("77-write")
        at(150, 424).tap()
        wait(1.5)
        shot("78-ends")
    }

    /// A quick tap on a berry brings the sky for a second: the berries and the sun must turn with it, or they are orange on orange.
    /// A picture is too slow for this, so film it:
    /// xcrun simctl io <device> recordVideo /tmp/radar-shots/tap.mov, then look at the frames.
    func testQuickTap() throws {
        start(["-jos-theme", ProcessInfo.processInfo.environment["RADAR_THEME"] ?? "light"])
        at(46, 638).tap()
        wait(0.6)
        shot("60-sky")
        wait(2.4)
        shot("61-quiet")
    }

    /// Moving along the string is quiet: no sky for moving the list, for a tap on the string or for sliding the sun.
    func testQuietString() throws {
        start([])
        at(200, 780).press(forDuration: 0.1, thenDragTo: at(200, 700))
        wait(0.4)
        shot("62-list")
        at(253, 482).tap()
        wait(0.5)
        shot("63-string")
        at(253, 482).press(forDuration: 0.1, thenDragTo: at(120, 482))
        wait(0.3)
        shot("64-slide")
    }

    /// The knobs: a tap on a side is one step, a turn goes step by step, and what you see when you let go stays.
    /// A tap on the row that is open closes it, and a tap brings it back.
    func testDials() throws {
        start(["-open", "kid", "-field", "3"])
        shot("80-time")
        // The hour knob has its middle at 120, 480; the minutes at 276, 480. The signs stand 50 aside, 65 down.
        at(170, 545).tap()
        wait(0.5)
        at(70, 545).tap()
        wait(0.3)
        at(70, 545).tap()
        wait(0.8)
        shot("81-steps")
        // A quarter turn from the top of the ring to its right side.
        at(120, 422).press(forDuration: 0.1, thenDragTo: at(178, 480))
        wait(1)
        shot("82-turned")
        at(326, 545).tap()
        wait(0.8)
        shot("83-minutes")
        at(150, 381).tap()
        wait(1.2)
        shot("84-shut")
        at(150, 381).tap()
        wait(1.2)
        shot("85-open")
    }

    /// What is taken care of stays in sight: a ring where the berry hung, also after the sun was somewhere else.
    func testDoneStays() throws {
        start([])
        // Today is a list. A tap on the first row and it is done.
        at(150, 553).tap()
        wait(2.6)
        shot("70-done")
        // Away, four days on, and back to today.
        at(46, 482).press(forDuration: 0.1, thenDragTo: at(253, 482))
        wait(1.8)
        shot("71-away")
        at(253, 482).press(forDuration: 0.1, thenDragTo: at(46, 482))
        wait(1.8)
        shot("72-back")
        // What is done hangs last now. Tap the ring and it needs you again.
        at(150, 785).tap()
        wait(2.6)
        shot("73-undone")
    }

    /// The radar: the string, the list under the sun and the ring.
    func testRadar() throws {
        start([])
        shot("01-radar")

        // Today has more than fit next to each other: they hang under each other, each with its name.
        // A tap on the first row: it is done, and a ring stays.
        at(46, 553).tap()
        wait(0.9)
        shot("02-done")
        wait(2.2)
        shot("03-quiet")
        // Throw the third one aside: not needed.
        at(46, 696).press(forDuration: 0.1, thenDragTo: at(200, 700))
        wait(0.9)
        shot("04-thrown")
        wait(2.2)
        // Longer than the room: move it up and the last one comes in sight.
        at(200, 780).press(forDuration: 0.1, thenDragTo: at(200, 690))
        wait(0.8)
        shot("05-rolled")

        // Slide the sun four days on.
        at(46, 482).press(forDuration: 0.1, thenDragTo: at(253, 482))
        shot("06-slid")
        wait(1.8)
        shot("07-day")
        // Tap further along the string.
        at(356, 484).tap()
        wait(1.8)
        shot("08-tapped")

        // The ring: one tap looks a step further, a turn does too.
        at(305, 135).tap()
        wait(1.8)
        shot("09-weeks")
        at(305, 111).press(forDuration: 0.1, thenDragTo: at(335, 146))
        wait(1.8)
        shot("10-months")
    }

    /// The menu from the website: tap the sun, pull the sun, tap a card.
    func testMenu() throws {
        start([])
        at(385, 385).tap()
        wait(1.5)
        shot("20-out")
        at(150, 690).tap()
        wait(2)
        shot("21-trips")

        // The sun is on the first trip: touching it opens it. The cord tells Alex.
        at(150, 190).tap()
        wait(1.5)
        shot("22-trip")
        at(33, 372).tap()
        wait(1.5)
        shot("23-told")
        // The cord on top goes back.
        at(33, 134).tap()
        wait(1.5)
        shot("24-back")

        // Pull the sun down the string: the cards fly past, and you step in where you let go.
        at(385, 385).press(forDuration: 0.2, thenDragTo: at(360, 640), withVelocity: 300, thenHoldForDuration: 0.6)
        shot("25-pulled")
        wait(2.5)
        shot("26-landed")
    }

    func testLight() throws {
        start(["-tab", "1"])
        // A tap on the cord, then a pull: dark, and light again.
        at(378, 116).tap()
        wait(1.5)
        shot("30-tap")
        at(378, 116).press(forDuration: 0.1, thenDragTo: at(378, 170))
        wait(1.5)
        shot("31-pull")
    }
}
