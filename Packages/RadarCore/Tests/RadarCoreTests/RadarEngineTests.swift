import XCTest
@testable import RadarCore

final class RadarEngineTests: XCTestCase {
    override class func setUp() { Lang.pin("en") }

    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return c
    }()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    /// Monday 4 January 2027, 09:00.
    var now: Date { date(2027, 1, 4, 9) }

    func baseStore() -> Store {
        var s = Store()
        s.settings.partnerName = "Alex"
        s.settings.country = "BE"
        s.settings.workCalendarIDs = ["work"]
        s.settings.familyCalendarIDs = ["family"]
        return s
    }

    func engine(_ store: Store, _ events: [CalEvent]) -> RadarEngine {
        RadarEngine(store: store, events: events, now: now, calendar: cal)
    }

    func testTripDetection() {
        let events = [
            CalEvent(id: "a", title: "Client visit Berlin", start: date(2027, 1, 12, 8), end: date(2027, 1, 14, 18), calendarID: "work"),
            CalEvent(id: "b", title: "Team standup", start: date(2027, 1, 12, 9), end: date(2027, 1, 12, 10), calendarID: "work"),
            CalEvent(id: "c", title: "Flight to London", start: date(2027, 1, 20, 7), end: date(2027, 1, 20, 9), calendarID: "work"),
            CalEvent(id: "d", title: "Weekend away", start: date(2027, 1, 23), end: date(2027, 1, 24, 23, 59), isAllDay: true, calendarID: "family"),
            CalEvent(id: "e", title: "Company day", start: date(2027, 1, 26), end: date(2027, 1, 27), isAllDay: true, calendarID: "work"),
            CalEvent(id: "old", title: "Past trip", start: date(2026, 12, 1), end: date(2026, 12, 3), calendarID: "work"),
        ]
        var store = baseStore()
        XCTAssertEqual(engine(store, events).trips.map(\.id), ["a", "c"])
        XCTAssertEqual(engine(store, events).tripCandidates.map(\.id), ["e"])
        store.tripStates["e", default: TripState()].isTrip = true
        store.tripStates["c", default: TripState()].isTrip = false
        XCTAssertEqual(engine(store, events).trips.map(\.id), ["a", "e"])
    }

    func testConflicts() {
        var store = baseStore()
        let pickup = KidItem(child: "Sam", title: "school pickup", weekday: 3, hour: 15, minute: 15, owner: .me)
        let hers = KidItem(child: "Sam", title: "hockey", weekday: 4, hour: 17, minute: 0, owner: .partner)
        store.kidItems = [pickup, hers]
        let events = [
            CalEvent(id: "trip", title: "Berlin", start: date(2027, 1, 12, 8), end: date(2027, 1, 14, 18), calendarID: "work"),
            CalEvent(id: "f1", title: "Parents evening", start: date(2027, 1, 13, 19), end: date(2027, 1, 13, 21), calendarID: "family"),
            CalEvent(id: "f2", title: "Dentist", start: date(2027, 1, 15, 9), end: date(2027, 1, 15, 10), calendarID: "family"),
        ]
        var e = engine(store, events)
        let trip = e.trips[0]
        let found = e.conflicts(for: trip)
        // Tuesday 12 Jan pickup is mine and falls in the trip; her hockey and the later dentist do not count.
        XCTAssertEqual(found.map(\.kind), [.kidDuty, .familyEvent])
        XCTAssertEqual(found[0].date, date(2027, 1, 12, 15, 15))

        // The parents evening also needs a babysitter: that is a thought. School hears about the dentist later.
        XCTAssertEqual(e.attention.filter { $0.kind == .think }.map(\.title), ["A babysitter"])
        XCTAssertTrue(e.thoughts.contains { $0.what == "Tell school" && $0.due == date(2027, 1, 13) })
        let needs = e.attention.filter { $0.kind != .think }
        XCTAssertEqual(needs.map(\.kind), [.tellPartner, .conflict, .conflict])
        XCTAssertTrue(needs.allSatisfy { $0.severity == .urgent })

        store.tripStates["trip", default: TripState()].told = true
        store.tripStates["trip"]!.handled = Set(found.map(\.id))
        e = engine(store, events)
        XCTAssertTrue(e.attention.filter { $0.kind != .think }.isEmpty)
    }

    func testSchoolRunPausesInHolidaysAndTripInHolidayIsFlagged() {
        var store = baseStore()
        store.kidItems = [
            KidItem(child: "Sam", title: "school pickup", weekday: 3, hour: 15, minute: 15, owner: .me),
            KidItem(child: "Sam", title: "swimming", weekday: 3, hour: 17, minute: 0, owner: .me, pausedDuringHolidays: false),
        ]
        store.holidays = [Holiday(name: "spring break", start: date(2027, 2, 20), end: date(2027, 2, 28), status: .booked)]
        let events = [CalEvent(id: "trip", title: "Offsite", start: date(2027, 2, 22, 8), end: date(2027, 2, 24, 18), calendarID: "work")]
        let e = engine(store, events)
        let found = e.conflicts(for: e.trips[0])
        XCTAssertEqual(found.map(\.kind), [.schoolHoliday, .kidDuty])
        XCTAssertEqual(found[1].title, "Sam: swimming")
    }

    func testHolidayLookAhead() {
        var store = baseStore()
        // 16 weeks lead: planning for a holiday on 1 May starts 9 January, so not yet on 4 January.
        let may = Holiday(name: "May holiday", start: date(2027, 5, 1), end: date(2027, 5, 9))
        // Starts in 6 weeks with nothing decided: urgent.
        let feb = Holiday(name: "spring break", start: date(2027, 2, 15), end: date(2027, 2, 21))
        // Decided but not booked.
        let easter = Holiday(name: "Easter", start: date(2027, 3, 26), end: date(2027, 3, 29), status: .decided)
        let done = Holiday(name: "Carnival", start: date(2027, 2, 6), end: date(2027, 2, 9), status: .stayingHome)
        store.holidays = [may, feb, easter, done]
        let e = engine(store, [])
        XCTAssertEqual(e.attention.map(\.title), ["Plan spring break", "Book Easter"])
        XCTAssertEqual(e.attention.map(\.severity), [.urgent, .soon])
        XCTAssertEqual(e.attention[0].detail, "Starts in 6 weeks, nothing decided")

        let planned = e.notifications()
        XCTAssertTrue(planned.contains { $0.id == "holiday|\(may.id.uuidString)" && $0.fireDate == date(2027, 1, 9, 19, 30) })
        XCTAssertTrue(planned.contains { $0.id == "radar|urgent" && $0.fireDate == date(2027, 1, 4, 19, 30) })
    }

    func testSnapshotAndKidReminders() {
        var store = baseStore()
        store.kidItems = [
            KidItem(child: "Sam", title: "school pickup", weekday: 2, hour: 15, minute: 15, owner: .me),
            KidItem(child: "Noor", title: "gym", weekday: 5, hour: 16, minute: 0, owner: .partner),
        ]
        let e = engine(store, [])
        let snap = e.snapshot()
        // Two weeks from Monday 4 Jan: Mondays 4 and 11, Thursdays 7 and 14.
        XCTAssertEqual(snap.schedule.count, 4)
        XCTAssertEqual(snap.schedule[0].date, date(2027, 1, 4, 15, 15))
        XCTAssertEqual(snap.schedule[0].title, "Sam: school pickup")
        XCTAssertTrue(snap.schedule[0].mine)
        XCTAssertFalse(snap.schedule[1].mine)

        let reminders = e.notifications().filter { $0.id.hasPrefix("kid|") }
        XCTAssertEqual(reminders.count, 2)
        XCTAssertEqual(reminders[0].fireDate, date(2027, 1, 4, 14, 30))

        var off = store
        off.settings.notificationsEnabled = false
        XCTAssertTrue(engine(off, []).notifications().isEmpty)
    }

    func testAllDayTripEndingAtMidnightDoesNotSpillIntoNextDay() {
        var store = baseStore()
        store.kidItems = [KidItem(child: "Sam", title: "pickup", weekday: 5, hour: 8, minute: 0, owner: .me)]
        // All-day Tue 12 to Wed 13 Jan; the Thursday 14 Jan 08:00 pickup is not affected.
        let events = [CalEvent(id: "t", title: "Fair", start: date(2027, 1, 12), end: date(2027, 1, 14), isAllDay: true, calendarID: "work")]
        let e = engine(store, events)
        XCTAssertEqual(e.trips.count, 1)
        XCTAssertTrue(e.conflicts(for: e.trips[0]).isEmpty)
    }

    func testStoreRoundTrip() throws {
        var store = baseStore()
        store.kidItems = [KidItem(child: "Sam", title: "pickup", weekday: 2, hour: 15, minute: 15)]
        store.tripStates["x"] = TripState()
        let data = try JSONEncoder().encode(store)
        XCTAssertEqual(try JSONDecoder().decode(Store.self, from: data), store)
    }

    // MARK: Thinking ahead

    func family(_ id: String, _ title: String, _ start: Date, hours: Double = 2, allDay: Bool = false) -> CalEvent {
        CalEvent(id: id, title: title, start: start, end: start.addingTimeInterval(hours * 3600), isAllDay: allDay, calendarID: "family")
    }

    func kidsStore() -> Store {
        var s = baseStore()
        s.kidItems = [KidItem(child: "Sam", title: "basket", weekday: 3, hour: 16, minute: 45),
                      KidItem(child: "Noor", title: "turnen", weekday: 7, hour: 13, minute: 30)]
        return s
    }

    func whats(_ title: String, _ start: Date, allDay: Bool = false) -> [String] {
        engine(kidsStore(), [family("x", title, start, allDay: allDay)]).ruled(family("x", title, start, allDay: allDay)).map(\.what)
    }

    func testRulesKnowWhatAnEventNeeds() {
        let sat = date(2027, 1, 16, 14), eve = date(2027, 1, 16, 19, 30), school = date(2027, 1, 14, 10)
        XCTAssertEqual(whats("Birthday party", sat), ["A present for the party"])
        XCTAssertEqual(whats("Verjaardagsfeestje Lars", sat), ["A present for the party"])
        XCTAssertEqual(whats("Feestje bij Lars (Sam)", sat), ["A present for the party"])
        XCTAssertEqual(whats("Verjaardagsfeest Sam", sat), ["Invitations for Sam", "A present for Sam", "A treat for Sam's class"])
        XCTAssertEqual(whats("Noor wordt 8", sat, allDay: true), ["Invitations for Noor", "A present for Noor", "A treat for Noor's class"])
        XCTAssertEqual(whats("Verjaardag Alex", sat, allDay: true), ["A present for Alex"])
        XCTAssertEqual(whats("Oma jarig", sat, allDay: true), ["A present for the birthday"])
        XCTAssertEqual(whats("Trouw Sofie en Tom", sat), ["A present to bring"])
        XCTAssertEqual(whats("Concert", eve), ["A babysitter"])
        XCTAssertEqual(whats("Etentje met vrienden", eve), ["A babysitter"])
        XCTAssertEqual(whats("Oudercontact school", eve), [])
        XCTAssertEqual(whats("Sam training", eve), [])
        XCTAssertEqual(whats("Vrienden komen eten", eve), ["Groceries for the guests"])
        XCTAssertEqual(whats("Pedagogische studiedag", sat, allDay: true), ["Who minds the kids?"])
        XCTAssertEqual(whats("Schoolreis Noor", school), ["Pack the bag"])
        XCTAssertEqual(whats("Scoutskamp", sat, allDay: true), ["Pack the bag"])
        XCTAssertEqual(whats("Turnfeest", sat), ["An outfit for the show"])
        XCTAssertEqual(whats("Basketwedstrijd", sat), [])
        XCTAssertEqual(whats("Wedstrijd basket Sam", sat), ["Pack the sports bag"])
        XCTAssertEqual(whats("Tandarts Sam", school), ["Tell school"])
        XCTAssertEqual(whats("Tandarts Sam", date(2027, 1, 13, 14)), [])      // Wednesday afternoon: no school
        XCTAssertEqual(whats("Tandarts Sam", date(2027, 1, 14, 16, 30)), [])  // after school
        XCTAssertEqual(whats("Lunch with Ann", date(2027, 1, 14, 12)), [])
    }

    func testThoughtsHangOnTheDayToDoThem() {
        let party = family("p", "Birthday party", date(2027, 1, 16, 14)), concert = family("c", "Concert", date(2027, 1, 10, 20))
        var store = kidsStore()
        let all = engine(store, [party, concert]).thoughts
        let present = all.first { $0.what == "A present for the party" }
        XCTAssertEqual(present?.due, date(2027, 1, 14))
        XCTAssertEqual(present?.about, "Birthday party, in 12 days")
        // The babysitter should have been asked two weeks ago: that becomes today.
        XCTAssertEqual(all.first { $0.rule == "sitter" }?.due, date(2027, 1, 4))
        // The year itself: Valentine is close enough, Sinterklaas is eleven months off.
        XCTAssertTrue(all.contains { $0.what == "Something for Alex" })
        XCTAssertTrue(all.contains { $0.what == "Do the summer shoes fit?" && $0.due == date(2027, 3, 18) })
        XCTAssertFalse(all.contains { $0.what == "Presents for Sinterklaas" })
        // Mother's Day 2027 is 9 May.
        XCTAssertEqual(all.first { $0.what == "Something for Mother's Day" }?.date, date(2027, 5, 9))

        // Done and thrown aside are gone, and come back when hung back.
        let id = present!.id
        store.thinking.mark(id, rule: "present", done: true, skip: false)
        XCTAssertFalse(engine(store, [party]).thoughts.contains { $0.id == id })
        store.thinking.mark(id, rule: "present", done: false, skip: false)
        XCTAssertTrue(engine(store, [party]).thoughts.contains { $0.id == id })
        // Only what is to be done this week is on the short list for the widget.
        let short = engine(store, [party, concert]).attention.filter { $0.kind == .think }.map(\.title)
        XCTAssertEqual(short, ["A babysitter"])
    }

    func testARuleThrownAsideThreeTimesGoesQuiet() {
        var store = kidsStore()
        let events = (1...4).map { family("c\($0)", "Concert", date(2027, 1, 8 + $0, 20)) }
        for n in 0..<3 {
            XCTAssertFalse(store.thinking.off.contains("sitter"))
            let thought = engine(store, events).thoughts.filter { $0.rule == "sitter" }[0]
            XCTAssertEqual(engine(store, events).thoughts.filter { $0.rule == "sitter" }.count, 4 - n)
            store.thinking.mark(thought.id, rule: "sitter", done: true, skip: true)
        }
        XCTAssertTrue(store.thinking.off.contains("sitter"))
        XCTAssertTrue(engine(store, events).thoughts.filter { $0.rule == "sitter" }.isEmpty)
    }

    func testTheModelIsOnlyAskedAboutWhatNoRuleKnows() {
        var store = kidsStore()
        let photo = family("f", "Schoolfotograaf", date(2027, 1, 12, 9)), party = family("p", "Birthday party", date(2027, 1, 16, 14))
        XCTAssertEqual(engine(store, [photo, party]).unthought.map(\.id), ["f"])
        store.thinking.ideas[engine(store, []).ideaKey(photo)] = [Idea(what: "Neat clothes", daysAhead: 1, done: "Clothes are ready", skip: "No need")]
        XCTAssertTrue(engine(store, [photo, party]).unthought.isEmpty)
        let thought = engine(store, [photo, party]).thoughts.first { $0.rule == Think.model }
        XCTAssertEqual(thought?.what, "Neat clothes")
        XCTAssertEqual(thought?.due, date(2027, 1, 11))
        store.thinking.guesses = false
        XCTAssertNil(engine(store, [photo, party]).thoughts.first { $0.rule == Think.model })
    }

    func testWhatIsTakenCareOfStaysKnown() throws {
        let party = family("p", "Birthday party", date(2027, 1, 16, 14))
        var store = kidsStore()
        let present = engine(store, [party]).thoughts.first { $0.what == "A present for the party" }!
        XCTAssertTrue(engine(store, [party]).settledThoughts.isEmpty)
        // Done: it is off the list of what needs you, and on the list of what is taken care of, with its day.
        store.settle(present.id, .think(present.id, rule: present.rule), done: true, skip: false, on: now)
        XCTAssertFalse(engine(store, [party]).thoughts.contains { $0.id == present.id })
        XCTAssertEqual(engine(store, [party]).settledThoughts.map(\.id), [present.id])
        XCTAssertEqual(store.settled[present.id], Settled(on: now, skipped: false))
        // Once the party is over nothing of it is left.
        XCTAssertTrue(RadarEngine(store: store, events: [party], now: date(2027, 1, 17, 9), calendar: cal).settledThoughts.isEmpty)
        // Hung back: as if nothing happened.
        store.settle(present.id, .think(present.id, rule: present.rule), done: false, skip: false, on: now)
        XCTAssertTrue(engine(store, [party]).thoughts.contains { $0.id == present.id })
        XCTAssertNil(store.settled[present.id])

        // A trip told, a clash thrown aside, a holiday that turns out to be at home.
        store.settle("tell|a|tellPartner", .tell("a"), done: true, skip: false, on: now)
        XCTAssertEqual(store.tripStates["a"]?.told, true)
        store.settle("x", .clash(trip: "a", id: "k"), done: true, skip: true, on: now)
        XCTAssertEqual(store.tripStates["a"]?.handled, ["k"])
        XCTAssertEqual(store.settled["x"]?.skipped, true)
        let spring = Holiday(name: "Spring break", start: date(2027, 4, 3), end: date(2027, 4, 18))
        store.holidays = [spring]
        store.settle("h", .holiday(spring.id, to: .decided, was: .open), done: true, skip: true, on: now)
        XCTAssertEqual(store.holidays[0].status, .stayingHome)
        store.settle("h", .holiday(spring.id, to: .decided, was: .open), done: false, skip: false, on: now)
        XCTAssertEqual(store.holidays[0].status, .open)

        // It survives a save, and what the widget reads from before still opens.
        let saved = try JSONDecoder().decode(Store.self, from: JSONEncoder().encode(store))
        XCTAssertEqual(saved, store)
        let before = #"{"generated":0,"schedule":[],"attention":[]}"#
        XCTAssertTrue(try JSONDecoder().decode(Snapshot.self, from: Data(before.utf8)).rows.isEmpty)
        let row = Snapshot.Row(id: "tell|a|tellPartner", kind: .need, day: now, date: now, last: now, what: "Tell", done: "Told", isDone: true, settledOn: now, act: .tell("a"))
        let snapshot = Snapshot(generated: now, schedule: [], attention: [], rows: [row])
        XCTAssertEqual(try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot)), snapshot)
    }

    func testChildrenAreAListOfTheirOwn() throws {
        var store = baseStore()
        store.kidItems = [KidItem(child: "Sam", title: "basket", weekday: 3, hour: 16, minute: 45),
                          KidItem(child: "Noor en sam", title: "scouts", weekday: 1, hour: 9, minute: 0),
                          KidItem(child: "", title: "school", weekday: 2, hour: 8, minute: 30)]
        // Anyone a weekly thing names is a child, each once.
        XCTAssertEqual(store.kids, ["Sam", "Noor"])
        // A child can be there before anything of theirs is, and shows after a save.
        store.addChild("Mila")
        store.addChild("mila ")
        XCTAssertEqual(store.kids, ["Sam", "Noor", "Mila"])
        XCTAssertEqual(try JSONDecoder().decode(Store.self, from: JSONEncoder().encode(store)).kids, ["Sam", "Noor", "Mila"])
        // A week is Monday first: what names the child, what they share, and what names nobody.
        XCTAssertEqual(store.week(of: "Sam").map(\.title), ["school", "basket", "scouts"])
        XCTAssertEqual(store.week(of: "Noor").map(\.title), ["school", "scouts"])
        XCTAssertEqual(store.week(of: "Mila").map(\.title), ["school"])
        // A new name goes everywhere.
        store.renameChild("Sam", to: "Samuel")
        XCTAssertEqual(store.kids, ["Samuel", "Noor", "Mila"])
        XCTAssertEqual(store.kidItems.map(\.child), ["Samuel", "Noor & Samuel", ""])
        // Taking a child away takes what was theirs alone; what they shared stays with the others.
        store.removeChild("Samuel")
        XCTAssertEqual(store.kids, ["Noor", "Mila"])
        XCTAssertEqual(store.kidItems.map(\.label), ["Noor: scouts", "school"])
    }

    func testAnOlderSaveStillOpens() throws {
        let old = #"{"settings":{"partnerName":"Alex","workCalendarIDs":[],"familyCalendarIDs":[],"tripKeywords":[],"tellLeadDays":21,"notificationsEnabled":true},"kidItems":[],"holidays":[],"tripStates":{}}"#
        let store = try JSONDecoder().decode(Store.self, from: Data(old.utf8))
        XCTAssertEqual(store.settings.partnerName, "Alex")
        XCTAssertTrue(store.thinking.guesses)
        // It was in use before there was a first run: nobody is asked to start again.
        XCTAssertTrue(store.settings.started)
        // A phone that has nothing saved starts with the first run, and keeps what was answered.
        var new = Store()
        XCTAssertFalse(new.settings.started)
        new.settings.answered = ["calendar"]
        let again = try JSONDecoder().decode(Store.self, from: JSONEncoder().encode(new))
        XCTAssertFalse(again.settings.started)
        XCTAssertEqual(again.settings.answered, ["calendar"])
    }

    func testPlanningAloneThereIsNobodyToTell() {
        let trip = CalEvent(id: "a", title: "Client visit Berlin", start: date(2027, 1, 12, 8), end: date(2027, 1, 14, 18), calendarID: "work")
        var store = baseStore()
        XCTAssertTrue(engine(store, [trip]).attention.contains { $0.kind == .tellPartner })
        store.settings.partnerName = ""
        store.settings.alone = true
        XCTAssertFalse(engine(store, [trip]).attention.contains { $0.kind == .tellPartner })
        // A name written later is someone to tell again.
        store.settings.partnerName = "Alex"
        XCTAssertTrue(engine(store, [trip]).attention.contains { $0.kind == .tellPartner })
    }
}
