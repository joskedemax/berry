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

    /// The dial of an opened berry. What it stands on is its value.
    private var dial: XCUIElement { app.buttons["Turn the dial"] }

    private func start(_ arguments: [String]) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        app.launchArguments = ["-demo", "-AppleLanguages", "(en)"] + arguments
        app.launch()
        wait(2)
    }

    /// A school calendar is read from a PDF, and one of its dates is left out.
    /// Make the example first: swift tools/schoolpdf.swift /tmp/radar-school
    func testSchool() throws {
        start(["-tab", "4", "-field", "5", "-school", "/tmp/radar-school/school-scan.pdf"])
        wait(4)
        shot("40-school")
        // The calendar is a scan: the dates in it were read from a picture. Without this the test once passed
        // on a screen that said the file could not be opened.
        let says = { (words: String) in self.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch.exists }
        XCTAssertFalse(says("Cannot open it"), "the example calendar opens")
        XCTAssertTrue(says("Carnaval"), "a date from the calendar stands in the list")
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

    /// The school holidays of somewhere else: a country, then the place in it. The list is asked on the web,
    /// so without the web there is nothing to see here.
    func testSchoolPlace() throws {
        start(["-tab", "4", "-field", "4"])
        wait(3)
        shot("90-flanders")
        app.buttons["Somewhere else"].firstMatch.tap()
        wait(1.5)
        shot("91-countries")
        // The countries stand 44 apart from 521 down, the one you are in first. Germany is the seventh:
        // a tap brings the sun, a second one picks it.
        at(150, 785).tap()
        wait(0.8)
        at(150, 785).tap()
        wait(6)
        shot("92-places")
        // Its states, 52 apart. The second is Bavaria.
        at(150, 577).tap()
        wait(0.8)
        at(150, 577).tap()
        wait(6)
        shot("93-picked")
    }

    /// The kids: every child has a week of their own. A tap on an empty day puts a hobby there, ready to write
    /// in. Its times are a stretch on the string of the day: drag an end and it is longer. Who brings is a word.
    /// The children stand on a string at 184 down: Sam at 44, Noor at 120, and the ring that adds one at 195.
    func testKid() throws {
        start(["-tab", "2"])
        shot("70-week")
        app.buttons["Monday, nothing. Add a hobby"].firstMatch.tap()
        wait(1.6)
        shot("71-new")
        app.typeText("Swimming")
        wait(0.5)
        app.typeText("\n")
        wait(1.2)
        shot("72-typed")
        // It starts as 16:00 to 17:00, in the middle of what is in sight. Its two ends say where they are:
        // as far again as they are apart is an hour later.
        let from = app.otherElements["Starts"].frame, to = app.otherElements["Ends"].frame
        at(to.midX, to.midY).press(forDuration: 0.2, thenDragTo: at(to.midX + (to.midX - from.midX), to.midY))
        wait(1.2)
        shot("73-longer")
        app.buttons["Alex"].firstMatch.tap()
        wait(0.6)
        shot("74-brings")
        app.buttons["Done"].firstMatch.tap()
        wait(1.4)
        shot("75-done")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "16:00–18:00, Alex brings")).firstMatch.exists, "an hour longer, and Alex brings")
        // One that is there opens without the keyboard, under its own row.
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "gymnastics")).firstMatch.tap()
        wait(1.4)
        shot("76-open")
        app.buttons["Done"].firstMatch.tap()
        wait(1)
        // The other child, and then a new one: their name, then their week.
        at(120, 184).tap()
        wait(1.2)
        shot("77-noor")
        at(195, 184).tap()
        wait(1.4)
        app.typeText("Mila")
        wait(0.4)
        shot("78-naming")
        app.typeText("\n")
        wait(1.4)
        shot("79-mila")
        XCTAssertTrue(app.buttons["Mila"].exists, "the new child stands on the string")
        XCTAssertTrue(app.buttons["Monday, nothing. Add a hobby"].exists, "with an empty week under it")
    }

    /// A tap on a berry's words opens it as a dial with a cord under it. The dial stands at 141, 433 and
    /// is 225 wide from its middle; the sun hangs on its cord at 141, 730. A trip to tell about can be
    /// written to your partner, something to arrange can be asked of Claude, and done is there too.
    /// A tap beside the dial puts it away. A tap on the berry itself is still done.
    func testOpenBerry() throws {
        start([])
        // The first row of today's list: Tell Alex about Client visit Berlin.
        at(200, 553).tap()
        wait(1.4)
        shot("50-tell")
        XCTAssertEqual(dial.value as? String, "Write to Alex", "a trip to tell about can be written: there is nothing to work out about telling")
        XCTAssertTrue(app.buttons["Pull the cord"].exists)
        // A tap beside the dial: back on the string.
        at(350, 250).tap()
        wait(1.2)
        shot("50-away")
        XCTAssertFalse(dial.exists, "a tap beside the dial puts it away")
        // The second row: Plan Spring break. That one is for Claude.
        at(200, 638).tap()
        wait(1.4)
        shot("51-plan")
        XCTAssertEqual(dial.value as? String, "Ask Claude", "something to plan can be asked")
        // A tap on the dial is one click on: from Ask Claude to Done.
        at(141, 433).tap()
        wait(1)
        shot("51-turned")
        XCTAssertEqual(dial.value as? String, "Done", "a tap on the dial is one click on, and does not put it away")
        // A pull on the cord does it: back on the string, and the berry is a ring.
        at(141, 730).press(forDuration: 0.1, thenDragTo: at(141, 800))
        wait(2.6)
        shot("52-done")
        XCTAssertFalse(dial.exists)
        XCTAssertTrue(app.buttons["Spring break is planned"].exists, "done by the cord, the berry is a ring")
        // A tap on a berry itself does not open it.
        at(46, 553).tap()
        wait(1)
        shot("53-ball")
        XCTAssertFalse(app.buttons["Back to the string"].exists)
    }

    /// The dial turns under a finger, from anywhere on the screen. The names go 1.8 times as far as the
    /// finger, so a fifth of the way round is the next choice. A pull on the cord with Not needed over it
    /// throws the berry aside.
    func testTurnDial() throws {
        start([])
        at(200, 638).tap()
        wait(1.4)
        // A slide under the dial, from right to left: from Ask Claude to Done. It does not put it away.
        at(390, 815).press(forDuration: 0.1, thenDragTo: at(150, 815))
        wait(1)
        shot("56-turned")
        XCTAssertEqual(dial.value as? String, "Done", "a slide beside the dial turns it, and does not put it away")
        // On the dial itself, from three o'clock to past five: Not needed.
        at(281, 433).press(forDuration: 0.1, thenDragTo: at(196, 562))
        wait(1)
        shot("57-turned-again")
        at(141, 730).press(forDuration: 0.1, thenDragTo: at(141, 800))
        wait(2.6)
        shot("58-thrown")
        XCTAssertTrue(app.buttons["Staying home"].exists, "not needed by the cord")
    }

    /// Out to another app: the sun goes up the cord, grows in the middle of the dial, shoots to the right
    /// edge and pulls across, over the whole screen. Here nothing opens (`-dry`), so after a moment it
    /// draws back in, to the sun on the string.
    func testLaunchOut() throws {
        start(["-dry", "YES"])
        at(200, 638).tap()
        // A few pictures right after each other, of how the dial arrives and how the sun leaves.
        for i in 0..<5 { shot("59-a\(i)") }
        wait(1.4)
        at(141, 730).press(forDuration: 0.1, thenDragTo: at(141, 800))
        for i in 0..<12 { shot("59-b\(i)"); wait(0.07) }
        wait(0.4)
        shot("59-flood")
        XCTAssertTrue(app.buttons["Next thing"].exists, "under the sun the string is back")
        wait(3)
        shot("59-home")
        XCTAssertFalse(dial.exists)
    }

    /// The app leaves the screen in the middle of the sun's pull, as it does when the other app comes in.
    /// Coming back, nothing of that pull is left to see: a full sun that draws in to the sun on the string.
    func testComeBack() throws {
        start(["-dry", "YES"])
        at(200, 638).tap()
        wait(1.4)
        at(141, 730).press(forDuration: 0.1, thenDragTo: at(141, 800))
        wait(0.55)
        shot("60-leaving")
        XCUIDevice.shared.press(.home)
        wait(2)
        app.activate()
        for i in 0..<8 { shot("60-back\(i)"); wait(0.07) }
        wait(1.5)
        shot("60-home")
        XCTAssertTrue(app.buttons["Next thing"].exists, "back on the string")
        XCTAssertFalse(dial.exists)
    }

    /// One berry hangs low with its words under it. The words open it, the berry itself is done with a tap.
    func testOpenLowBerry() throws {
        start(["-stop", "2"])
        // The berry hangs at 149, 632. Its words, A present for the party, stand under it.
        at(230, 669).tap()
        wait(1.4)
        shot("54-low")
        XCTAssertEqual(dial.value as? String, "Ask Claude", "the words under a low berry open it")
        at(350, 250).tap()
        wait(1.2)
        at(149, 632).tap()
        wait(1.2)
        shot("55-low-done")
        XCTAssertFalse(app.buttons["Back to the string"].exists, "the berry itself is done with a tap, not opened")
    }

    /// A full day: what does not fit above the string is a word you can tap. It opens everything planned
    /// as a list in place of the string, and a word on top takes you back.
    func testFullDay() throws {
        start(["-busy", "6"])
        shot("65-full")
        // How many more depends on the day of the week: the kids' week puts more on some days than on others.
        let more = app.buttons.matching(NSPredicate(format: "label MATCHES 'And [0-9]+ more'")).firstMatch
        XCTAssertTrue(more.exists, "the rest of the day is a word you can tap")
        XCTAssertFalse(app.staticTexts["Football on television"].exists)
        more.tap()
        wait(1)
        shot("66-all")
        XCTAssertTrue(app.staticTexts["Football on television"].exists, "the last thing of the day can be read")
        XCTAssertTrue(app.staticTexts["Swimming"].exists)
        app.buttons["Back to the string"].firstMatch.tap()
        wait(1)
        shot("67-back")
        XCTAssertTrue(more.exists)
        // One of them opens, like before.
        more.tap()
        wait(1)
        // Sam's basketball stands fifth, at 632 down. In a school holiday it rests, and nothing else on this list opens.
        guard app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'basketball'")).firstMatch.exists else { return }
        at(150, 632).tap()
        wait(1.5)
        shot("68-opened")
        XCTAssertFalse(app.buttons["Back to the string"].exists, "a thing from the list opens in its own place")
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
        start(["-open", "holiday", "-field", "1"])
        shot("80-time")
        // The day knob has its middle at 120, 392; the month at 276, 392. The signs stand 50 aside, 65 down.
        at(170, 457).tap()
        wait(0.5)
        at(70, 457).tap()
        wait(0.3)
        at(70, 457).tap()
        wait(0.8)
        shot("81-steps")
        // A quarter turn from the top of the ring to its right side.
        at(120, 334).press(forDuration: 0.1, thenDragTo: at(178, 392))
        wait(1)
        shot("82-turned")
        at(326, 457).tap()
        wait(0.8)
        shot("83-minutes")
        at(150, 293).tap()
        wait(1.2)
        shot("84-shut")
        at(150, 293).tap()
        wait(1.2)
        shot("85-open")
    }

    /// The holidays: the year is a ring with its middle at 201, 369, 140 wide from there. What is under the
    /// sun is settled with a word, a turn brings another time of the year, and a school holiday with nothing
    /// in it can be made yours.
    func testYear() throws {
        start(["-tab", "3"])
        shot("95-year")
        XCTAssertTrue(app.textFields["Name of the holiday"].exists, "it starts on the first plan that is open")
        app.buttons["Booked"].firstMatch.tap()
        wait(0.9)
        shot("96-booked")
        app.buttons["Open"].firstMatch.tap()
        // A quarter turn with the clock: back to today, where the winter break is.
        // The finger rests before it lets go, so the ring does not roll on.
        at(341, 369).press(forDuration: 0.1, thenDragTo: at(201, 509), withVelocity: .default, thenHoldForDuration: 0.4)
        wait(1.6)
        shot("97-back")
        // And a quarter turn against it: on into spring, where a school holiday has nothing in it yet.
        at(201, 509).press(forDuration: 0.1, thenDragTo: at(341, 369), withVelocity: .default, thenHoldForDuration: 0.4)
        wait(1.6)
        shot("98-on")
        XCTAssertTrue(app.buttons["Plan this one"].exists, "a school holiday with nothing in it can be made yours")
        app.buttons["Plan this one"].firstMatch.tap()
        wait(1.6)
        shot("99-yours")
        XCTAssertTrue(app.textFields["Name of the holiday"].exists, "and then it is a plan of your own")
    }

    /// The first run: the string holds a few questions. Each opens in the dial of a berry, with its middle
    /// at 141, 432 and the sun on its cord at 141, 730. A pull answers it, and after the last one the day is there.
    func testFirstRun() throws {
        start(["-first", "YES"])
        shot("100-start")
        func open(_ label: String) {
            let row = app.buttons[label]
            XCTAssertTrue(row.waitForExistence(timeout: 3), label)
            row.tap()
            wait(1.4)
        }
        func pull() {
            at(141, 730).press(forDuration: 0.1, thenDragTo: at(141, 800))
            wait(1.6)
        }
        // The calendars: read, and then it asks which ones.
        open("Your calendars, MindBerries reads them, it never writes")
        shot("101-dial")
        pull()
        shot("102-which")
        app.buttons["Done"].firstMatch.tap()
        wait(0.8)
        // Nobody to plan with: one click on the dial, and a pull.
        open("Who you plan with, Trips get told, pickups get shared")
        at(141, 380).tap()
        wait(0.6)
        pull()
        shot("103-alone")
        XCTAssertTrue(app.buttons["Who you plan with, Just you"].exists)
        XCTAssertFalse(app.buttons["How you write to them, A draft opens there, you send it"].exists, "alone there is nobody to write to")
        // Another assistant.
        open("Where questions go, An assistant gets what MindBerries knows")
        at(141, 380).tap()
        wait(0.6)
        shot("104-assistant")
        pull()
        XCTAssertTrue(app.buttons["Where questions go, Questions go to ChatGPT"].exists)
        open("School holidays, So MindBerries knows when school is out")
        at(141, 380).tap()
        wait(0.6)
        pull()
        XCTAssertTrue(app.buttons["School holidays, No school holidays"].exists)
        shot("105-one-left")
        open("Reminders, A word when something needs you")
        pull()
        shot("106-all")
        // That was the last one: the string is yours.
        wait(2.6)
        shot("107-day")
        XCTAssertTrue(app.buttons["Next thing"].exists, "after the last question the day hangs there")
        XCTAssertFalse(app.buttons["Later"].exists)
    }

    /// Under Set up the questions of the start can be asked again.
    func testStartAgain() throws {
        start(["-tab", "4"])
        app.swipeUp()
        wait(0.8)
        let word = app.buttons["Ask the first questions again"]
        XCTAssertTrue(word.waitForExistence(timeout: 3))
        shot("109-word")
        word.tap()
        wait(1.5)
        shot("110-again")
        XCTAssertTrue(app.buttons["Later"].exists, "the string holds the questions again")
        XCTAssertTrue(app.buttons["Who you plan with, Trips get told, pickups get shared"].exists)
    }

    /// Nothing has to be answered.
    func testLater() throws {
        start(["-first", "YES"])
        XCTAssertFalse(app.buttons["Next thing"].exists)
        app.buttons["Later"].firstMatch.tap()
        wait(1.5)
        shot("108-later")
        XCTAssertTrue(app.buttons["Next thing"].exists)
    }

    /// What is taken care of stays in sight: a ring where the berry hung, also after the sun was somewhere else.
    func testDoneStays() throws {
        start([])
        // Today is a list. A tap on the first berry and it is done.
        at(46, 553).tap()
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
