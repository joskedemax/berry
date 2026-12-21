import XCTest

/// Every flow of the app, gone through from start to end the way somebody would: tap, write, change, take away.
/// Nothing here knows where things stand on the screen. Each thing is found by what it says and touched where
/// it says it is, so the same tests run on a phone held tall and on the open Duo: `tools/test.sh` runs them on both.
/// What is written is written with the keyboard on the screen, because that is where the page has to hold.
/// A picture after each step is saved in /tmp/radar-flows/<tall or open>. The plan is in docs/testing.md.
final class FlowTests: XCTestCase {
    private let app = XCUIApplication()
    private var screen = CGSize(width: 402, height: 874)
    private var folder: URL { URL(fileURLWithPath: "/tmp/radar-flows/\(wide ? "open" : "tall")") }

    /// The open Duo, or anything else with a left and a right page. The same rule the app has.
    private var wide: Bool { screen.width >= 600 && screen.height >= 500 }

    // MARK: What the tests are made of

    private func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
    }

    private func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    private func start(_ arguments: [String]) {
        continueAfterFailure = false
        app.launchArguments = ["-demo", "-AppleLanguages", "(en)"] + arguments
        app.launch()
        wait(2)
        screen = app.windows.firstMatch.frame.size
    }

    /// A place on the screen, counted from its top left corner.
    private func point(_ x: Double, _ y: Double) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    private func button(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch }
    private func button(starting words: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", words)).firstMatch }
    private func button(holding words: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch }
    private func text(holding words: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch }
    /// A part of a drawing, inside the drawing with this name.
    private func part(_ group: String, starting words: String) -> XCUIElement {
        app.otherElements[group].buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", words)).firstMatch
    }

    private var keyboard: XCUIElement { app.keyboards.firstMatch }

    /// Where the page ends for a finger: at the keyboard, or at the bottom of the screen.
    private var ground: Double { keyboard.exists ? Double(keyboard.frame.minY) : Double(screen.height) }

    /// Moves the page it is on until the thing is in sight, the way a finger would.
    private func bring(_ element: XCUIElement) {
        for _ in 0..<8 {
            let frame = element.frame, low = ground - 16
            // The finger goes down at the edge of the page the thing is on, where nothing else takes it.
            let x = wide && frame.midX > screen.width / 2 ? screen.width / 2 + 14 : 10.0
            if frame.maxY > low {
                let far = min(260, Double(frame.maxY) - low + 60), from = min(low - 30, screen.height * 0.6)
                point(x, from).press(forDuration: 0.05, thenDragTo: point(x, from - far))
            } else if frame.minY < 70 {
                let far = min(260, 70 - Double(frame.minY) + 60), from = min(low - 30 - far, screen.height * 0.3)
                point(x, from).press(forDuration: 0.05, thenDragTo: point(x, from + far))
            } else { return }
            wait(0.7)
        }
    }

    /// A finger on the middle of it.
    private func press(_ element: XCUIElement, _ what: String = "", file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(what.isEmpty ? "what is to be tapped" : what) is not there", file: file, line: line)
        bring(element)
        let frame = element.frame
        XCTAssertTrue(frame.midY < ground && frame.midY > 0 && frame.midX > 0 && frame.midX < screen.width,
                      "\(what.isEmpty ? element.label : what) is out of reach, at \(frame)", file: file, line: line)
        point(frame.midX, frame.midY).tap()
        wait(0.9)
    }

    private func press(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        press(button(label), label, file: file, line: line)
    }

    /// Writes in a line with the keyboard on the screen. The line has to stay where it is when the keyboard comes.
    /// The picture of that moment is saved as keys-<what>: once typing starts, the simulator may put its keyboard away.
    private func write(_ field: XCUIElement, _ words: String, taking away: Int = 0, before: Bool = false, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(field.waitForExistence(timeout: 5), "\(what) is not there", file: file, line: line)
        if (field.value(forKey: "hasKeyboardFocus") as? Bool) != true {
            bring(field)
            // At its end, so what is written comes after what stands there. Or at its start, for a line longer than its room.
            point(before ? field.frame.minX + 3 : field.frame.maxX - 8, field.frame.midY).tap()
            wait(1.2)
        }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4), "the keyboard comes up for \(what)", file: file, line: line)
        wait(0.8)
        shot("keys-" + what.replacingOccurrences(of: " ", with: "-"))
        XCTAssertTrue(field.exists, "\(what) is still there with the keyboard up", file: file, line: line)
        XCTAssertTrue(field.frame.minY >= 0 && field.frame.maxY <= keyboard.frame.minY + 1, "\(what) stands above the keyboard, not under it: \(field.frame)", file: file, line: line)
        if away > 0 { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: away)) }
        field.typeText(words)
        wait(0.7)
    }

    private func nothingGone(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(app.staticTexts["Gone"].exists, "nothing says Gone", file: file, line: line)
    }

    /// How many days from today a date of the year is, the next time it comes.
    private func days(to month: Int, _ day: Int) -> Int {
        let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        let next = calendar.nextDate(after: today, matching: DateComponents(month: month, day: day), matchingPolicy: .nextTime) ?? today
        return calendar.dateComponents([.day], from: today, to: next).day ?? 0
    }

    /// The first of these dates that is far enough from today to be clear of the example holidays.
    private func clear(_ dates: [(Int, Int)]) -> Int {
        dates.map { days(to: $0.0, $0.1) }.first { $0 > 80 && $0 < 330 } ?? 150
    }

    /// Turns the dial of what is opened until it stands on this, and says whether it got there.
    @discardableResult
    private func turn(to choice: String) -> Bool {
        let dial = button("Turn the dial")
        guard dial.waitForExistence(timeout: 5) else { return false }
        for _ in 0..<10 {
            if dial.value as? String == choice { return true }
            press(dial, "the dial")
        }
        return dial.value as? String == choice
    }

    // MARK: The menu

    /// Out by the sun at the side, in by a stop on the string: every place, and back to the first.
    func testMenuGoesEverywhere() throws {
        start([])
        for name in ["Trips", "Kids", "Holidays", "Set up", "Radar"] {
            press(button("Menu"), "the sun of the menu")
            wait(0.6)
            shot("menu-open-\(name)")
            press(app.otherElements["Places"].buttons[name], "the stop of \(name)")
            wait(2.6)
            shot("menu-\(name)")
            XCTAssertEqual(button("Menu").value as? String, name, "the menu stands on \(name)")
            if name == "Radar" { XCTAssertTrue(button("Next thing").exists, "the string of the day is there") }
            else { XCTAssertTrue(app.staticTexts[name].exists, "the page says \(name)") }
        }
        press("Light or dark")
        wait(1)
        shot("menu-dark")
        press("Light or dark")
    }

    // MARK: The radar

    /// A berry is done with a tap, and a tap on the ring it leaves takes that back.
    func testRadarBerryDoneAndBack() throws {
        start([])
        let open = NSPredicate(format: "value == %@", "To do"), done = NSPredicate(format: "value == %@", "Done")
        let berries = app.otherElements["What needs you"].buttons
        XCTAssertTrue(berries.matching(open).firstMatch.waitForExistence(timeout: 5), "something hangs under the sun")
        let before = berries.matching(open).count
        XCTAssertEqual(berries.matching(done).count, 0)
        shot("radar-1-hanging")
        press(berries.matching(open).firstMatch, "the first berry")
        wait(1.2)
        shot("radar-2-done")
        XCTAssertEqual(berries.matching(open).count, before - 1, "one less to do")
        XCTAssertEqual(berries.matching(done).count, 1, "and it stays there as done")
        press(berries.matching(done).firstMatch, "the ring it left")
        wait(1.2)
        XCTAssertEqual(berries.matching(open).count, before, "taken back")
    }

    /// The words of a berry open it: a dial and a cord. The dial turns to Done, the cord does it.
    /// Another one is opened and put away again without anything changing.
    func testRadarOpenBerry() throws {
        start([])
        let berries = app.otherElements["What needs you"].buttons
        let words = berries.matching(NSPredicate(format: "label BEGINSWITH %@", "Open ")).firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 5), "a berry has words that open it")
        let before = berries.matching(NSPredicate(format: "value == %@", "To do")).count
        press(words, "the words of the first berry")
        wait(1.4)
        shot("berry-1-open")
        XCTAssertTrue(button("Pull the cord").exists, "the cord hangs under the dial")
        XCTAssertFalse(button("Next thing").exists, "the string made room")
        XCTAssertTrue(turn(to: "Done"), "the dial turns to Done")
        shot("berry-2-done")
        press("Pull the cord")
        wait(2.6)
        shot("berry-3-back")
        XCTAssertTrue(button("Next thing").waitForExistence(timeout: 4), "back on the string")
        XCTAssertEqual(berries.matching(NSPredicate(format: "value == %@", "To do")).count, before - 1, "and that one is done")
        // Another one: opened, and put away by a tap beside the dial.
        press(berries.matching(NSPredicate(format: "label BEGINSWITH %@", "Open ")).firstMatch, "the words of the next berry")
        wait(1.4)
        XCTAssertTrue(turn(to: "Not needed"), "the dial has Not needed too")
        press("Back to the string")
        wait(1.4)
        XCTAssertTrue(button("Next thing").waitForExistence(timeout: 4), "put away")
        XCTAssertEqual(berries.matching(NSPredicate(format: "value == %@", "To do")).count, before - 1, "nothing changed")
    }

    /// The cord is pulled on what takes you to another app. `-dry` keeps the other app shut: the sun still
    /// leaves, and the string is back under it.
    func testRadarLaunchOut() throws {
        start(["-dry", "YES"])
        press(app.otherElements["What needs you"].buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Open ")).firstMatch, "the words of the first berry")
        wait(1.4)
        let dial = button("Turn the dial")
        XCTAssertTrue(dial.waitForExistence(timeout: 4))
        let first = dial.value as? String ?? ""
        XCTAssertTrue(first.hasPrefix("Ask") || first.hasPrefix("Write"), "it starts on what goes out, on: \(first)")
        press("Pull the cord")
        wait(4)
        shot("berry-out")
        XCTAssertTrue(button("Next thing").waitForExistence(timeout: 4), "under the sun the string is back")
        XCTAssertFalse(dial.exists)
    }

    /// The sun goes a day on and back, and the ring looks further.
    func testRadarMoves() throws {
        start([])
        XCTAssertTrue(app.staticTexts["Today"].exists)
        XCTAssertFalse(button("One nearer").exists, "today is the first stop")
        press("One further")
        wait(1.4)
        shot("radar-further")
        XCTAssertFalse(app.staticTexts["Today"].exists, "the day above the string follows the sun")
        press("One nearer")
        wait(1.4)
        XCTAssertTrue(app.staticTexts["Today"].exists)
        let ring = button(starting: "How far you look")
        let was = ring.label
        press(ring, "the ring")
        wait(1.6)
        shot("radar-weeks")
        XCTAssertNotEqual(button(starting: "How far you look").label, was, "the ring looks further")
    }

    /// What is planned on the day opens where it lives: a hobby in the week of the kids. Done brings you back.
    func testRadarOpensWhatIsPlanned() throws {
        start([])
        // The example hobby of today stops in school holidays: on such a day there is nothing to open.
        if !button(starting: "Sam, basketball").waitForExistence(timeout: 3) { throw XCTSkip("no hobby today: it is a school holiday") }
        press(button(starting: "Sam, basketball"), "the hobby of today")
        wait(1.8)
        shot("radar-planned")
        let name = app.textFields["What it is"]
        XCTAssertTrue(name.waitForExistence(timeout: 4), "the hobby is open")
        XCTAssertEqual(name.value as? String, "basketball")
        XCTAssertFalse(keyboard.exists, "one that was there opens without the keyboard")
        press("Done")
        wait(1.6)
        XCTAssertTrue(app.staticTexts["Today"].waitForExistence(timeout: 4), "back where you came from")
    }

    /// More planned than fits: the rest is a number that opens the whole day, and a word goes back.
    func testRadarFullDay() throws {
        start(["-busy", "6"])
        let more = button(starting: "And ")
        if !more.waitForExistence(timeout: 3) { throw XCTSkip("everything fits on this screen") }
        shot("full-1")
        press(more, "the number of what does not fit")
        wait(1.2)
        shot("full-2-all")
        XCTAssertTrue(button(starting: "Football on television").exists, "the last one of the day is there")
        press("Back to the string")
        wait(1.2)
        XCTAssertTrue(button("Next thing").exists)
    }

    // MARK: Trips

    /// A trip is opened, told, a clash is ticked, word is sent, and then it is not a trip after all.
    func testTripToldAndSorted() throws {
        start(["-tab", "1"])
        let berlin = part("Trips", starting: "Client visit Berlin")
        XCTAssertTrue(berlin.waitForExistence(timeout: 5))
        XCTAssertTrue(berlin.isSelected, "the sun is on the first trip")
        XCTAssertTrue(berlin.label.contains("not told"))
        shot("trip-1-list")
        // The sun is on it: a tap opens it.
        press(berlin, "the first trip")
        wait(1.5)
        shot("trip-2-open")
        let knows = app.switches["Alex"]
        XCTAssertTrue(knows.waitForExistence(timeout: 4), "the trip is open")
        XCTAssertEqual(knows.value as? String, "0")
        press(knows, "the cord that says she knows")
        wait(1.2)
        XCTAssertEqual(app.switches["Alex"].value as? String, "1", "told")
        let show = part("Clashes", starting: "School show")
        XCTAssertEqual(show.value as? String, "Not ticked")
        press(show, "the clash")
        XCTAssertEqual(part("Clashes", starting: "School show").value as? String, "Ticked")
        shot("trip-3-told")
        if wide { XCTAssertFalse(part("Trips", starting: "Client visit Berlin").label.contains("not told"), "the list on the left page follows") }
        // Word goes out by the sheet of the phone.
        press("Send word")
        wait(2.5)
        shot("trip-4-sheet")
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 6) || app.navigationBars["UIActivityContentView"].exists, "the sheet to send it with comes up")
        let close = app.buttons["Close"].firstMatch
        if close.exists { close.tap() } else { point(screen.width / 2, 40).tap() }
        wait(1.5)
        press("Not a trip")
        wait(2.2)
        shot("trip-5-not")
        XCTAssertFalse(part("Trips", starting: "Client visit Berlin").exists, "it left the trips")
        XCTAssertFalse(app.switches["Alex"].exists, "and nothing stays open on it")
        nothingGone()
        // It is under the things that could be a trip, and a tick makes it one again.
        let again = part("Also a trip", starting: "Client visit Berlin")
        XCTAssertTrue(again.waitForExistence(timeout: 3))
        press(again, "its tick")
        wait(1.2)
        XCTAssertTrue(part("Trips", starting: "Client visit Berlin").exists, "a trip again")
    }

    /// A tap brings the sun to another trip, a second tap opens it.
    func testTripSecondTapOpens() throws {
        start(["-tab", "1"])
        let lisbon = part("Trips", starting: "Conference Lisbon")
        press(lisbon, "the second trip")
        XCTAssertTrue(part("Trips", starting: "Conference Lisbon").isSelected, "the sun is on it")
        XCTAssertFalse(app.switches["Alex"].exists, "one tap does not open it")
        press(part("Trips", starting: "Conference Lisbon"), "the second trip again")
        wait(1.5)
        shot("trip-second")
        XCTAssertTrue(app.switches["Alex"].waitForExistence(timeout: 4), "the second tap does")
        XCTAssertTrue(text(holding: "Conference Lisbon").exists)
        if !wide {
            press("Back to Trips")
            wait(1.5)
            XCTAssertTrue(part("Trips", starting: "Client visit Berlin").waitForExistence(timeout: 3), "the cord goes back to the list")
        }
    }

    // MARK: Kids

    /// A free day, a tap, a name, done: the hobby hangs in the week.
    func testKidsAddOnADay() throws {
        start(["-tab", "2"])
        shot("kids-1-week")
        let free = button(holding: "nothing. Add a hobby")
        XCTAssertTrue(free.waitForExistence(timeout: 5), "a free day")
        let day = free.label.components(separatedBy: ",")[0]
        press(free, "a free day")
        wait(1.2)
        shot("kids-2-new")
        nothingGone()
        // A new one is ready to write in: the keyboard is there by itself.
        write(app.textFields["What it is"], "Chess", "the line for its name")
        shot("kids-3-written")
        nothingGone()
        XCTAssertEqual(app.textFields["What it is"].value as? String, "Chess", "what is typed stands there")
        app.textFields["What it is"].typeText("\n")
        wait(1)
        press("Done")
        wait(1.2)
        shot("kids-4-done")
        XCTAssertTrue(button(starting: "Chess, \(day.prefix(3))").exists, "the hobby hangs in the week, on \(day)")
        XCTAssertFalse(app.textFields["What it is"].exists, "and is closed")
        nothingGone()
    }

    /// Added and left without a name: it was never there, and nothing says so.
    func testKidsUnnamedIsNotKept() throws {
        start(["-tab", "2"])
        let hobbies = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", " bring"))
        let before = hobbies.count
        XCTAssertGreaterThan(before, 0)
        press("Add a hobby")
        wait(1.6)
        XCTAssertTrue(app.textFields["What it is"].waitForExistence(timeout: 4), "the new one is open")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4), "ready to write in")
        wait(1)
        shot("kids-unnamed-1")
        XCTAssertTrue(app.textFields["What it is"].exists, "it stays open with the keyboard up")
        nothingGone()
        press("Done")
        wait(1.5)
        shot("kids-unnamed-2")
        XCTAssertFalse(app.textFields["What it is"].exists)
        XCTAssertEqual(hobbies.count, before, "nothing was kept")
        nothingGone()
    }

    /// One that is there: another day, someone else brings, its end an hour later, then no end at all.
    func testKidsChangeAHobby() throws {
        start(["-tab", "2"])
        press(button(starting: "basketball"), "the hobby")
        wait(1.5)
        XCTAssertEqual(app.textFields["What it is"].value as? String, "basketball")
        XCTAssertFalse(keyboard.exists, "one that was there opens without the keyboard")
        shot("kid-1-open")
        press("Tuesday")
        press(app.buttons.matching(NSPredicate(format: "label == %@", "Alex")).element(boundBy: 0), "Alex, under Brings")
        press("Goes on")
        XCTAssertTrue(button("Goes on").isSelected)
        // The stretch of the day: its end, an hour on. From 16:45 to 18:00 the two ends are 75 minutes apart.
        let starts = app.otherElements["Starts"], ends = app.otherElements["Ends"]
        XCTAssertTrue(ends.waitForExistence(timeout: 3), "the stretch of the day")
        XCTAssertEqual(starts.value as? String, "16:45")
        XCTAssertEqual(ends.value as? String, "18:00")
        bring(ends)
        let a = starts.frame, b = ends.frame, hour = Double(b.midX - a.midX) / 75 * 60
        XCTAssertGreaterThan(hour, 20, "the ends stand apart")
        point(b.midX, b.midY).press(forDuration: 0.3, thenDragTo: point(b.midX + hour, b.midY))
        wait(1.4)
        shot("kid-2-longer")
        XCTAssertEqual(app.otherElements["Ends"].value as? String, "19:00", "an hour longer")
        XCTAssertEqual(app.otherElements["Starts"].value as? String, "16:45")
        press("No end time")
        XCTAssertEqual(app.otherElements["Ends"].value as? String, "No end time")
        XCTAssertFalse(button("No end time").exists, "the word goes when there is no end")
        shot("kid-3-no-end")
        press("Done")
        wait(1.2)
        shot("kid-4-done")
        XCTAssertTrue(button(starting: "basketball, Tue 16:45, Alex brings").exists, "the week says what was set")
        nothingGone()
    }

    /// Taken away: gone from the week, and nothing stays open on it.
    func testKidsTakeAHobbyAway() throws {
        start(["-tab", "2"])
        press(button(starting: "gymnastics"), "the hobby")
        wait(1.5)
        XCTAssertEqual(app.textFields["What it is"].value as? String, "gymnastics")
        press("Take away")
        wait(1.5)
        shot("kid-taken")
        XCTAssertFalse(button(starting: "gymnastics").exists)
        XCTAssertFalse(app.textFields["What it is"].exists)
        nothingGone()
    }

    /// The children on their string: the other one, a new one with a name, another name for them, and away again.
    func testChildren() throws {
        start(["-tab", "2"])
        func child(_ name: String) -> XCUIElement { app.otherElements["Children"].buttons[name] }
        XCTAssertTrue(child("Sam").waitForExistence(timeout: 5))
        XCTAssertTrue(child("Sam").isSelected)
        XCTAssertTrue(button(starting: "basketball").exists)
        press(child("Noor"), "the other child")
        wait(1)
        shot("children-1-other")
        XCTAssertTrue(child("Noor").isSelected, "the sun is on Noor")
        XCTAssertTrue(button(starting: "drawing class").exists, "the week is hers now")
        XCTAssertFalse(button(starting: "basketball").exists)
        press(child("Add a child"), "the ring that adds one")
        wait(1.4)
        write(app.textFields["Name"], "Mila", "the line for the name")
        shot("children-2-naming")
        app.textFields["Name"].typeText("\n")
        wait(1.5)
        shot("children-3-new")
        XCTAssertTrue(child("Mila").isSelected, "the new child stands on the string, with the sun on it")
        XCTAssertTrue(button("Monday, nothing. Add a hobby").exists, "with an empty week under it")
        XCTAssertFalse(app.textFields["Name"].exists)
        // A second tap on the one the sun is on opens their name.
        press(child("Mila"), "the new child")
        wait(1.4)
        write(app.textFields["Name"], "Milou", taking: 4, "the line for the name")
        shot("children-4-renaming")
        press("Done")
        wait(1.2)
        XCTAssertTrue(child("Milou").exists, "another name")
        XCTAssertFalse(child("Mila").exists)
        press(child("Milou"), "the child")
        wait(1.4)
        press("Take Milou away")
        wait(1.4)
        shot("children-5-away")
        XCTAssertFalse(child("Milou").exists, "away again")
        XCTAssertTrue(child("Sam").exists)
        XCTAssertTrue(child("Noor").exists)
    }

    // MARK: Holidays

    /// An empty stretch of the year: a holiday is added there, gets a name, and is taken away again.
    func testHolidayAddNameRemove() throws {
        start(["-tab", "3", "-year", String(clear([(6, 12), (9, 25), (1, 20)]))])
        shot("holiday-1-empty")
        press("Add one here")
        wait(1.6)
        shot("holiday-2-added")
        let name = app.textFields["Name of the holiday"]
        XCTAssertTrue(name.waitForExistence(timeout: 4), "the new holiday is under the sun")
        XCTAssertEqual(name.value as? String, "Holiday")
        // The way to take it away is in sight without moving the page.
        XCTAssertTrue(button("Take away").exists)
        XCTAssertTrue(Double(button("Take away").frame.maxY) <= Double(screen.height), "Take away is in sight, at \(button("Take away").frame)")
        if wide {
            // Two pages: the ring has the left one, the words the right one.
            let ring = app.otherElements["The coming year"].frame
            XCTAssertTrue(Double(ring.maxX) <= Double(screen.width) / 2 + 1, "the ring stays on the left page, it is at \(ring)")
            XCTAssertTrue(Double(ring.maxY) <= Double(screen.height), "and all of it is in sight")
            XCTAssertTrue(Double(name.frame.minX) >= Double(screen.width) / 2, "the name stands on the right page, at \(name.frame)")
            XCTAssertTrue(Double(button("Take away").frame.minX) >= Double(screen.width) / 2)
        }
        write(name, " in June", "the name of the new holiday")
        shot("holiday-3-written")
        XCTAssertEqual(app.textFields["Name of the holiday"].value as? String, "Holiday in June", "what is typed stands there")
        XCTAssertTrue(part("The coming year", starting: "Holiday in June").exists, "and the berry on the ring has the name")
        app.textFields["Name of the holiday"].typeText("\n")
        wait(1.2)
        XCTAssertFalse(keyboard.exists)
        press("Take away")
        wait(1.2)
        shot("holiday-4-gone")
        XCTAssertTrue(button("Add one here").exists, "taken away, the stretch is empty again")
        XCTAssertFalse(part("The coming year", starting: "Holiday in June").exists)
        nothingGone()
    }

    /// The words under the name settle a holiday and open it again.
    func testHolidaySettle() throws {
        start(["-tab", "3"])
        XCTAssertEqual(app.textFields["Name of the holiday"].value as? String, "Spring break", "it starts on the first one that is open")
        XCTAssertTrue(text(holding: "Time to plan it").exists)
        XCTAssertEqual(part("The coming year", starting: "Spring break").value as? String, "Open")
        press("Booked")
        shot("holiday-booked")
        XCTAssertTrue(text(holding: "Taken care of").exists)
        XCTAssertEqual(part("The coming year", starting: "Spring break").value as? String, "Settled")
        press("Home")
        XCTAssertTrue(text(holding: "Taken care of").exists)
        press("Open")
        wait(1.5)
        shot("holiday-open-again")
        XCTAssertTrue(text(holding: "Time to plan it").exists)
        let all = app.otherElements["The coming year"].buttons.allElementsBoundByIndex.map { "\($0.label): \($0.value ?? "")" }
        XCTAssertEqual(part("The coming year", starting: "Spring break").value as? String, "Open", "the ring says \(all)")
    }

    /// A tap on a school holiday on the ring turns the ring to it. It becomes yours, and is given back.
    func testHolidayPlanASchoolHoliday() throws {
        start(["-tab", "3"])
        // The first school holiday with nothing in it. What it is called depends on where its dates came from.
        let school = app.otherElements["The coming year"].buttons.matching(NSPredicate(format: "value == %@", "Nothing planned")).firstMatch
        XCTAssertTrue(school.waitForExistence(timeout: 5), "a school holiday with nothing planned hangs on the ring")
        let label = school.label, name = label.components(separatedBy: ",")[0]
        press(school, "the school holiday on the ring")
        wait(2.2)
        shot("holiday-school")
        XCTAssertTrue(part("The coming year", starting: label).isSelected, "the ring turned to \(name)")
        XCTAssertTrue(text(holding: "Nothing planned").exists)
        press("Plan this one")
        wait(1.6)
        shot("holiday-school-yours")
        XCTAssertEqual(app.textFields["Name of the holiday"].value as? String, name, "it is yours, with the name of the school holiday")
        XCTAssertFalse(keyboard.exists, "the keyboard does not come by itself")
        XCTAssertTrue(app.otherElements["The coming year"].buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND value == %@", name, "Open")).firstMatch.exists)
        XCTAssertTrue(part("The coming year", starting: label).isSelected, "the ring stays on it")
        press("No plan here")
        wait(1.2)
        XCTAssertTrue(button("Plan this one").waitForExistence(timeout: 3), "given back")
        XCTAssertFalse(app.textFields["Name of the holiday"].exists)
    }

    /// Dates and notes: a day longer, a note written, done. And then removed.
    func testHolidayDatesAndNotes() throws {
        start(["-tab", "3"])
        press("Dates and notes")
        wait(1.6)
        shot("holiday-open-1")
        XCTAssertTrue(button("Remove").waitForExistence(timeout: 4), "the holiday is open")
        press(part("Spring break", starting: "7 days"), "how long it is")
        wait(1.2)
        let long = app.sliders["Days long"]
        XCTAssertTrue(long.waitForExistence(timeout: 3), "the dial for its length")
        bring(long)
        // A tap on the right half is one more.
        point(long.frame.midX + 34, long.frame.midY).tap()
        wait(1)
        shot("holiday-open-2-longer")
        XCTAssertTrue(part("Spring break", starting: "8 days").exists, "a day longer")
        // Another month: the ring of the year goes with it, and stays on this holiday.
        let starts = app.otherElements["Spring break"].buttons.matching(NSPredicate(format: "label ENDSWITH %@", ", starts")).firstMatch
        let was = starts.label
        press(starts, "the row of the day it starts")
        wait(1.2)
        let month = app.sliders["Month"]
        XCTAssertTrue(month.waitForExistence(timeout: 3), "the dial for its month")
        bring(month)
        point(month.frame.midX + (was.contains("Dec") ? -34 : 34), month.frame.midY).tap()
        wait(1.2)
        shot("holiday-open-2-month")
        let now = app.otherElements["Spring break"].buttons.matching(NSPredicate(format: "label ENDSWITH %@", ", starts")).firstMatch.label
        XCTAssertNotEqual(now, was, "it starts in another month")
        if wide { XCTAssertTrue(part("The coming year", starting: "Spring break").isSelected, "the ring on the left page went with it") }
        press(part("Spring break", starting: "Notes"), "the row for notes")
        wait(1)
        write(app.textFields["Notes"], "Ask about the ferry", "the line for notes")
        shot("holiday-open-3-notes")
        XCTAssertEqual(app.textFields["Notes"].value as? String, "Ask about the ferry")
        app.textFields["Notes"].typeText("\n")
        wait(1.2)
        XCTAssertTrue(part("Spring break", starting: "Ask about the ferry").exists, "the row says what was written")
        press("Done")
        wait(1.6)
        XCTAssertFalse(button("Remove").exists, "closed")
        XCTAssertTrue(button("Dates and notes").waitForExistence(timeout: 3))
        XCTAssertEqual(app.textFields["Name of the holiday"].value as? String, "Spring break", "the ring is still on it, in its new month")
        XCTAssertTrue(part("The coming year", starting: "Spring break").isSelected)
        nothingGone()
        // Open again, and removed.
        press("Dates and notes")
        wait(1.6)
        press("Remove")
        wait(2.2)
        shot("holiday-open-4-removed")
        XCTAssertFalse(part("The coming year", starting: "Spring break").exists, "it left the ring")
        XCTAssertFalse(button("Remove").exists, "and nothing stays open on it")
        nothingGone()
    }

    /// Open on the right page, and the ring on the left turned to another holiday: the right page lets go
    /// of the first one and says what the sun is on now.
    func testHolidayTurnedAwayWhileOpen() throws {
        start(["-tab", "3"])
        if !wide { throw XCTSkip("a phone held tall has one page: there the open holiday covers the ring") }
        press("Dates and notes")
        wait(1.6)
        XCTAssertTrue(button("Remove").waitForExistence(timeout: 4))
        XCTAssertTrue(part("The coming year", starting: "Spring break").isSelected, "the ring is on what is open")
        XCTAssertFalse(app.textFields["Name of the holiday"].exists, "what is open has the right page to itself")
        press(part("The coming year", starting: "Winter break"), "Winter break on the ring")
        wait(2.2)
        shot("holiday-two-pages")
        XCTAssertFalse(button("Remove").exists, "Spring break is not open any more")
        XCTAssertEqual(app.textFields["Name of the holiday"].value as? String, "Winter break", "the right page says what the sun is on")
        XCTAssertTrue(part("The coming year", starting: "Winter break").isSelected)
        nothingGone()
    }

    // MARK: Set up

    /// The rows you write in: another name for your partner, another trip word, a number.
    func testSetupWrite() throws {
        start(["-tab", "4"])
        write(app.textFields["Partner"], "Alex", taking: 6, "the line for your partner")
        shot("setup-1-partner")
        XCTAssertEqual(app.textFields["Partner"].value as? String, "Alex")
        app.textFields["Partner"].typeText("\n")
        wait(1.4)
        XCTAssertTrue(part("Set up", starting: "Alex, partner").exists, "the row says the new name")
        press(part("Set up", starting: "9 trip words"), "the row of trip words")
        wait(1.2)
        // Nine words are longer than the line has room for: the new one goes in front.
        write(app.textFields["Words"], "kickoff, ", before: true, "the line of trip words")
        shot("setup-2-words")
        XCTAssertTrue((app.textFields["Words"].value as? String ?? "").hasPrefix("kickoff, trip"), "it reads \(app.textFields["Words"].value ?? "")")
        app.textFields["Words"].typeText("\n")
        wait(1.2)
        XCTAssertTrue(part("Set up", starting: "10 trip words").exists, "one more word")
        press(part("Set up", starting: "Their number"), "the row for their number")
        wait(1.2)
        write(app.textFields["Their number"], "+32470123456", "the line for their number")
        shot("setup-3-number")
        XCTAssertEqual(app.textFields["Their number"].value as? String, "+32470123456")
    }

    /// The rows you pick in: another messaging app, another assistant, no reminders, a rule less, no school holidays, a trip urgent later.
    func testSetupPicks() throws {
        start(["-tab", "4"])
        press(part("Set up", starting: "WhatsApp, writes to them"), "the row of the messaging app")
        wait(1.2)
        press(part("Messaging app", starting: "Telegram"), "Telegram")
        shot("setup-4-messenger")
        XCTAssertTrue(part("Set up", starting: "Telegram, writes to them").exists)
        press(part("Set up", starting: "Claude, gets your questions"), "the row of the assistant")
        wait(1.2)
        press(part("Assistant", starting: "ChatGPT"), "ChatGPT")
        shot("setup-5-assistant")
        XCTAssertTrue(part("Set up", starting: "ChatGPT, gets your questions").exists)
        press(part("Set up", starting: "Reminds you"), "the row of reminders")
        wait(1.2)
        press(app.switches["Reminders"], "the switch of reminders")
        XCTAssertTrue(part("Set up", starting: "Stays quiet").exists)
        press(part("Set up", starting: "21 days"), "the row of how urgent a trip is")
        wait(1.2)
        let days = app.sliders["Days before a trip is urgent to share"]
        XCTAssertTrue(days.waitForExistence(timeout: 3))
        bring(days)
        point(days.frame.midX + 34, days.frame.midY).tap()
        wait(1)
        XCTAssertTrue(part("Set up", starting: "22 days").exists, "a day more")
        press(part("Set up", starting: "15 rules"), "the row of rules")
        wait(1.2)
        let rule = app.otherElements["Rules"].buttons.firstMatch
        XCTAssertEqual(rule.value as? String, "Ticked")
        press(rule, "the first rule")
        shot("setup-6-rules")
        XCTAssertTrue(part("Set up", starting: "14 rules").exists, "a rule less")
        press(part("Set up", starting: "Flanders"), "the row of school holidays")
        wait(1.2)
        press(app.switches["School holidays"], "the switch of school holidays")
        wait(0.6)
        shot("setup-7-school")
        XCTAssertTrue(part("Set up", starting: "No school holidays").exists)
    }

    /// The first questions can be asked again, and left for later.
    func testSetupAsksAgain() throws {
        start(["-tab", "4"])
        press("Ask the first questions again")
        wait(1.6)
        shot("setup-again")
        XCTAssertTrue(button("Later").waitForExistence(timeout: 4), "the string holds the questions again")
        XCTAssertTrue(button(starting: "Who you plan with").exists)
        press("Later")
        wait(1.8)
        XCTAssertTrue(button("Next thing").waitForExistence(timeout: 4), "and the day is back")
    }

    // MARK: The first run

    /// Every question answered, each with its dial and its cord, and the name of a partner written.
    func testFirstRunAnswered() throws {
        start(["-first", "YES"])
        shot("first-1")
        XCTAssertFalse(button("Next thing").exists, "the string holds questions first")
        func ask(_ question: String, _ choice: String?) -> String {
            press(button(starting: question), question)
            wait(1.4)
            if let choice { XCTAssertTrue(turn(to: choice), "\(question): the dial has \(choice)") }
            else { press(button("Turn the dial"), "the dial") }
            let on = button("Turn the dial").value as? String ?? ""
            press("Pull the cord")
            wait(1.8)
            return on
        }
        // The calendars: read, and then which ones.
        _ = ask("Your calendars", "Let MindBerries read")
        shot("first-2-calendars")
        let work = app.otherElements["Work calendars"].buttons["Work, Example"], family = app.otherElements["Family calendars"].buttons["Family, Example"]
        XCTAssertTrue(work.waitForExistence(timeout: 4), "it asks which calendars")
        press(work, "the work calendar")
        XCTAssertEqual(app.otherElements["Work calendars"].buttons["Work, Example"].value as? String, "Ticked")
        press(family, "the family calendar")
        XCTAssertEqual(app.otherElements["Family calendars"].buttons["Family, Example"].value as? String, "Ticked")
        press("Done")
        wait(1.2)
        XCTAssertFalse(button("Your calendars, MindBerries reads them, it never writes").exists, "the row says what was answered")
        // A partner, and their name.
        _ = ask("Who you plan with", "A partner")
        write(app.textFields["Their name"], "Robin", "the line for their name")
        shot("first-3-name")
        app.textFields["Their name"].typeText("\n")
        wait(1.4)
        XCTAssertTrue(button(starting: "Who you plan with, ").label.contains("Robin"), "the row has the name")
        // The messaging app and the assistant: one click on from where they stand.
        let writes = ask("How you write to them", nil)
        XCTAssertTrue(button(starting: "How you write to them, ").label.contains(writes), "the row says \(writes)")
        let asks = ask("Where questions go", nil)
        XCTAssertTrue(button(starting: "Where questions go, ").label.contains(asks), "the row says \(asks)")
        _ = ask("School holidays", "No school")
        XCTAssertTrue(button("School holidays, No school holidays").exists)
        shot("first-4-one-left")
        _ = ask("Reminders", "Stay quiet")
        // That was the last one: the string is yours.
        wait(2.8)
        shot("first-5-day")
        XCTAssertTrue(button("Next thing").waitForExistence(timeout: 5), "after the last question the day hangs there")
        XCTAssertFalse(button("Later").exists)
    }

    /// Nothing has to be answered.
    func testFirstRunLater() throws {
        start(["-first", "YES"])
        XCTAssertFalse(button("Next thing").exists)
        press("Later")
        wait(1.8)
        XCTAssertTrue(button("Next thing").waitForExistence(timeout: 4))
    }

    /// A look around with a family that is not yours, from the first questions, and back out under Set up.
    func testExampleFamily() throws {
        start(["-first", "YES"])
        XCTAssertFalse(button("Next thing").exists, "the first questions stand there")
        press("Example family")
        wait(2.2)
        shot("example-1-radar")
        XCTAssertTrue(button("Next thing").waitForExistence(timeout: 4), "the day of the example family hangs there")
        let berries = app.otherElements["What needs you"].buttons.matching(NSPredicate(format: "value == %@", "To do"))
        XCTAssertTrue(berries.firstMatch.waitForExistence(timeout: 5), "with berries on it")
        press(button("Menu"), "the sun of the menu")
        wait(0.6)
        press(app.otherElements["Places"].buttons["Set up"], "the stop of Set up")
        wait(2.6)
        shot("example-2-setup")
        XCTAssertTrue(text(holding: "Example family").exists, "the page says whose it is")
        press("Leave the example")
        wait(2.6)
        shot("example-3-left")
        XCTAssertFalse(text(holding: "Example family").exists, "what is yours is back")
        XCTAssertFalse(button("Leave the example").exists)
    }

    /// The gift at the end of Set up. A demo launch has no such line; `-thanks YES` puts three example gifts there.
    func testThanks() throws {
        start(["-tab", "4"])
        wait(1.5)
        XCTAssertFalse(text(holding: "Thank the maker").exists, "no line unless asked for")
        XCTAssertFalse(button(holding: "A berry").exists)
        start(["-tab", "4", "-thanks", "YES"])
        let gift = button(holding: "A handful")
        XCTAssertTrue(gift.waitForExistence(timeout: 5), "the gifts stand at the end of Set up")
        bring(gift)
        XCTAssertTrue(text(holding: "Thank the maker").exists, "under their name")
        shot("thanks-1-gifts")
        press(gift, "the second gift")
        wait(0.8)
        shot("thanks-2-given")
        XCTAssertTrue(text(holding: "Thank you").exists, "the line says thank you")
        XCTAssertTrue(button(holding: "A handful").isSelected, "and the gift that was given is marked")
        XCTAssertFalse(button(holding: "A berry").isSelected)
    }

    // MARK: A tool, not a test

    /// Writes down what every screen says it holds, and where: /tmp/radar-flows/<tall or open>/tree-<screen>.txt.
    /// `tools/test.sh` leaves it out. Run it by name when a flow test cannot find something.
    func testTree() throws {
        let screens: [(String, [String])] = [
            ("radar", []), ("berry", ["-take", "1"]), ("trips", ["-tab", "1"]), ("trip", ["-tab", "1", "-open", "trip"]),
            ("kids", ["-tab", "2"]), ("kid", ["-tab", "2", "-open", "kid"]), ("holidays", ["-tab", "3"]),
            ("holiday", ["-tab", "3", "-open", "holiday"]), ("setup", ["-tab", "4"]), ("first", ["-first", "YES"]),
            ("first-asks", ["-first", "YES", "-step", "asks"]), ("first-calendar", ["-first", "YES", "-more", "calendar"]),
            ("menu", ["-menu", "YES"]),
        ]
        for (name, arguments) in screens {
            start(arguments)
            wait(1.5)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? app.debugDescription.write(to: folder.appendingPathComponent("tree-\(name).txt"), atomically: true, encoding: .utf8)
            shot("tree-\(name)")
            app.terminate()
        }
    }
}
