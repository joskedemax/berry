import XCTest
@testable import RadarCore

final class SchoolTests: XCTestCase {
    override class func setUp() { Lang.pin("en") }

    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Brussels")!
        return c
    }()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func stamp(_ date: Date) -> String {
        let p = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }

    /// Wednesday 16 December 2026, 09:00.
    var now: Date { date(2026, 12, 16, 9) }

    func engine(_ store: Store, _ events: [CalEvent] = []) -> RadarEngine {
        RadarEngine(store: store, events: events, now: now, calendar: cal)
    }

    // MARK: The school holidays of Flanders

    func testTheSchoolHolidaysOfFlandersFollowTheOfficialDates() {
        func year(_ y: Int) -> [String] { SchoolYear.flanders(startingIn: y, calendar: cal).map { "\($0.name) \(stamp($0.start)) \(stamp($0.end))" } }
        XCTAssertEqual(year(2025), [
            "Herfstvakantie 2025-10-27 2025-11-02", "Kerstvakantie 2025-12-22 2026-01-04", "Krokusvakantie 2026-02-16 2026-02-22",
            "Paasvakantie 2026-04-06 2026-04-19", "Zomervakantie 2026-07-01 2026-08-31",
        ])
        // 1 November 2026 is a Sunday, and Easter 2027 falls in March.
        XCTAssertEqual(year(2026), [
            "Herfstvakantie 2026-11-02 2026-11-08", "Kerstvakantie 2026-12-21 2027-01-03", "Krokusvakantie 2027-02-08 2027-02-14",
            "Paasvakantie 2027-03-29 2027-04-11", "Zomervakantie 2027-07-01 2027-08-31",
        ])
        // Christmas 2027 is a Saturday, and Easter 2028 comes after 15 April.
        XCTAssertEqual(year(2027), [
            "Herfstvakantie 2027-11-01 2027-11-07", "Kerstvakantie 2027-12-27 2028-01-09", "Krokusvakantie 2028-02-28 2028-03-05",
            "Paasvakantie 2028-04-03 2028-04-17", "Zomervakantie 2028-07-01 2028-08-31",
        ])
        // What is still to come from the middle of a school year: this one's rest and all of the next.
        XCTAssertEqual(SchoolYear.flanders(around: now, calendar: cal).map(\.name).prefix(5),
                       ["Kerstvakantie", "Krokusvakantie", "Paasvakantie", "Zomervakantie", "Herfstvakantie"])
    }

    func testWhatTheWebAnswersSaysTheSameAsTheRules() {
        // As OpenHolidays answered for the Flemish Community on 16 December 2026.
        let answer = #"""
        [{"id":"4f04cd58","startDate":"2026-12-21","endDate":"2027-01-03","type":"School","name":[{"language":"NL","text":"Kerstvakantie"}],"regionalScope":"Regional","temporalScope":"FullDay","nationwide":false,"groups":[{"code":"BE-NL","shortName":"NL"}]},
         {"id":"a","startDate":"2027-02-08","endDate":"2027-02-14","type":"School","name":[{"language":"NL","text":"Krokusvakantie"}],"nationwide":false},
         {"id":"b","startDate":"2027-03-29","endDate":"2027-04-11","type":"School","name":[{"language":"NL","text":"Paasvakantie"}],"nationwide":false},
         {"id":"c","startDate":"2027-07-01","endDate":"2027-08-31","type":"School","name":[{"language":"NL","text":"Zomervakantie"}],"nationwide":false},
         {"id":"d","startDate":"2027-11-01","endDate":"2027-11-07","type":"School","name":[{"language":"NL","text":"Herfstvakantie"}],"nationwide":false},
         {"id":"e","startDate":"2027-12-27","endDate":"2028-01-09","type":"School","name":[{"language":"NL","text":"Kerstvakantie"}],"nationwide":false},
         {"id":"f","startDate":"2028-02-28","endDate":"2028-03-05","type":"School","name":[{"language":"NL","text":"Krokusvakantie"}],"nationwide":false},
         {"id":"g","startDate":"2028-04-03","endDate":"2028-04-17","type":"School","name":[{"language":"NL","text":"Paasvakantie"}],"nationwide":false},
         {"id":"h","startDate":"2028-07-01","endDate":"2028-08-31","type":"School","name":[{"language":"NL","text":"Zomervakantie"}],"nationwide":false}]
        """#
        let found = SchoolYear.found(in: Data(answer.utf8), calendar: cal)
        XCTAssertEqual(found, SchoolYear.flanders(around: now, calendar: cal))
        // Something else than a list of holidays is no answer.
        XCTAssertNil(SchoolYear.found(in: Data(#"{"error":"busy"}"#.utf8), calendar: cal))
        XCTAssertNil(SchoolYear.found(in: Data("[]".utf8), calendar: cal))
    }

    func testAnywhereElseIsPickedByRegionOrKindOfSchool() throws {
        // Cut from what OpenHolidays answered for Switzerland on 20 December 2026.
        let holidays = Data(#"""
        [{"startDate":"2026-12-19","endDate":"2027-01-03","name":[{"language":"DE","text":"Weihnachtsferien"},{"language":"EN","text":"Christmas"}],"nationwide":false,"subdivisions":[{"code":"CH-AI"}]},
         {"startDate":"2027-01-30","endDate":"2027-02-07","name":[{"language":"EN","text":"Sports holidays"}],"nationwide":false,"subdivisions":[{"code":"CH-AI-OB"}]},
         {"startDate":"2027-02-05","endDate":"2027-02-14","name":[{"language":"EN","text":"Sports holidays"}],"nationwide":false,"subdivisions":[{"code":"CH-AI-AP"}]},
         {"startDate":"2027-04-10","endDate":"2027-04-25","name":[{"language":"EN","text":"Spring holidays"}],"nationwide":false,"subdivisions":[{"code":"CH-BE"}],"groups":[{"code":"CH-BE-VS"}]},
         {"startDate":"2027-03-26","endDate":"2027-04-09","name":[{"language":"EN","text":"Spring holidays"}],"nationwide":false,"subdivisions":[{"code":"CH-BE"}],"groups":[{"code":"CH-BE-EO"}]},
         {"startDate":"2027-07-19","endDate":"2027-08-21","name":[{"language":"EN","text":"Summer holidays"}],"nationwide":false,"subdivisions":[{"code":"CH-ZH"}]},
         {"startDate":"2027-07-19","endDate":"2027-08-21","name":[{"language":"EN","text":"Summer holidays"}],"nationwide":false,"subdivisions":[{"code":"CH-ZH"}]},
         {"startDate":"2027-08-01","endDate":"2027-08-01","name":[{"language":"EN","text":"National day"}],"nationwide":true}]
        """#.utf8)
        let regions = Data(#"""
        [{"code":"CH-AI","name":[{"language":"EN","text":"Appenzell Innerrhoden"}],"children":[{"code":"CH-AI-OB","name":[{"language":"EN","text":"Oberegg"}]},{"code":"CH-AI-AP","name":[{"language":"EN","text":"Appenzell"}]}]},
         {"code":"CH-BE","name":[{"language":"DE","text":"Bern"},{"language":"FR","text":"Berne"}]},{"code":"CH-ZH","name":[{"language":"DE","text":"Zürich"},{"language":"EN","text":"Zurich"}]}]
        """#.utf8)
        let kinds = Data(#"[{"code":"CH-BE-VS","name":[{"language":"EN","text":"Primary schools"}]},{"code":"CH-BE-EO","name":[{"language":"EN","text":"Compulsory schools"}]}]"#.utf8)

        // A region with parts named apart is picked by its parts, one with kinds of school by those.
        let places = try XCTUnwrap(SchoolYear.places(holidays: holidays, regions: regions, kinds: kinds))
        XCTAssertEqual(places.map { "\($0.code) \($0.name) (\($0.note))" }, [
            "CH-AI-AP| Appenzell (Appenzell Innerrhoden)", "CH-BE|CH-BE-EO Bern (Compulsory schools)", "CH-BE|CH-BE-VS Bern (Primary schools)",
            "CH-AI-OB| Oberegg (Appenzell Innerrhoden)", "CH-ZH| Zurich ()",
        ])
        // Names come in your language when the list has it.
        XCTAssertEqual(SchoolYear.places(holidays: holidays, regions: regions, kinds: kinds, languages: ["FR", "DE"])?.map(\.name),
                       ["Appenzell", "Berne", "Berne", "Oberegg", "Zürich"])

        func names(_ place: String, _ languages: [String] = []) -> [String] {
            (SchoolYear.found(in: holidays, for: place, languages: languages, calendar: cal) ?? []).map { "\($0.name) \(stamp($0.start))" }
        }
        // What holds for the canton holds for the village, what holds for the country for everybody.
        XCTAssertEqual(names("CH-AI-OB|", ["DE"]), ["Weihnachtsferien 2026-12-19", "Sports holidays 2027-01-30", "National day 2027-08-01"])
        XCTAssertEqual(names("CH-BE|CH-BE-VS"), ["Spring holidays 2027-04-10", "National day 2027-08-01"])
        XCTAssertEqual(names("CH-BE|CH-BE-EO"), ["Spring holidays 2027-03-26", "National day 2027-08-01"])
        // Said twice is one holiday.
        XCTAssertEqual(names("CH-ZH|"), ["Summer holidays 2027-07-19", "National day 2027-08-01"])

        // Belgium has no regions in the list, only kinds of school: its three communities.
        let belgium = Data(#"""
        [{"startDate":"2027-02-08","endDate":"2027-02-14","name":[{"language":"NL","text":"Krokusvakantie"}],"nationwide":false,"groups":[{"code":"BE-NL"}]},
         {"startDate":"2027-02-22","endDate":"2027-03-07","name":[{"language":"FR","text":"Congé de détente"}],"nationwide":false,"groups":[{"code":"BE-FR"}]}]
        """#.utf8)
        let communities = Data(#"[{"code":"BE-NL","name":[{"language":"EN","text":"Flemish community"}]},{"code":"BE-FR","name":[{"language":"EN","text":"French community"}]}]"#.utf8)
        XCTAssertEqual(SchoolYear.places(holidays: belgium, regions: Data("[]".utf8), kinds: communities)?.map { "\($0.code) \($0.name)" },
                       ["|BE-NL Flemish community", "|BE-FR French community"])
        XCTAssertEqual(SchoolYear.found(in: belgium, for: "|BE-FR", calendar: cal)?.map(\.name), ["Congé de détente"])
        XCTAssertNil(SchoolYear.found(in: belgium, for: "|BE-DE", calendar: cal))

        // One calendar for the whole country: no place to pick.
        let whole = Data(#"[{"startDate":"2027-02-08","endDate":"2027-02-10","name":[{"language":"EN","text":"Carnival holidays"}],"nationwide":true}]"#.utf8)
        XCTAssertEqual(SchoolYear.places(holidays: whole, regions: Data("[]".utf8), kinds: Data("[]".utf8)), [])
        XCTAssertEqual(SchoolYear.found(in: whole, calendar: cal)?.count, 1)
        // One holiday that starts on another day for every age: the days all of them have off.
        let ages = Data(#"""
        [{"startDate":"2027-06-05","endDate":"2027-09-12","name":[{"language":"EN","text":"Summer holidays"}],"nationwide":true},
         {"startDate":"2027-07-01","endDate":"2027-09-12","name":[{"language":"EN","text":"Summer holidays"}],"nationwide":true},
         {"startDate":"2027-06-12","endDate":"2027-09-10","name":[{"language":"EN","text":"Summer holidays"}],"nationwide":true},
         {"startDate":"2027-06-10","endDate":"2027-06-10","name":[{"language":"EN","text":"A day off"}],"nationwide":true}]
        """#.utf8)
        XCTAssertEqual(SchoolYear.found(in: ages, calendar: cal)?.map { "\($0.name) \(stamp($0.start)) \(stamp($0.end))" },
                       ["A day off 2027-06-10 2027-06-10", "Summer holidays 2027-07-01 2027-09-10"])
        XCTAssertNil(SchoolYear.places(holidays: Data(#"{"error":"busy"}"#.utf8), regions: regions, kinds: kinds))

        // Only Flanders is worked out by rule.
        XCTAssertEqual(SchoolYear.ruled(country: "BE", place: "|BE-NL", around: now, calendar: cal), SchoolYear.flanders(around: now, calendar: cal))
        XCTAssertEqual(SchoolYear.ruled(country: "BE", place: "|BE-FR", around: now, calendar: cal), [])
        XCTAssertEqual(SchoolYear.ruled(country: "NL", place: "|NL-NO", around: now, calendar: cal), [])
    }

    func testASchoolHolidayCountsWithoutBeingInYourList() {
        var store = Store()
        store.settings.workCalendarIDs = ["work"]
        store.schoolBreaks = SchoolYear.flanders(around: now, calendar: cal)
        let run = KidItem(child: "Sam", title: "basketball", weekday: 3, hour: 16, minute: 45, owner: .me)
        store.kidItems = [run]
        let trip = CalEvent(id: "t", title: "Berlin", start: date(2026, 12, 28, 8), end: date(2026, 12, 30, 18), calendarID: "work")
        var e = engine(store, [trip])
        // Tuesday 29 December is in the Christmas holiday: basketball stops, and the trip falls in it.
        XCTAssertTrue(e.isDuringHoliday(date(2026, 12, 29, 12)))
        XCTAssertEqual(e.conflicts(for: e.trips[0]).map(\.title), ["During Kerstvakantie"])
        XCTAssertEqual(e.schoolSuggestions.first?.name, "Kerstvakantie")
        // The long summer asks about camp by itself.
        XCTAssertTrue(e.thoughts.contains { $0.what == "Sign up for summer camp" })

        // Once it is in your own list it is yours, and it is not offered twice.
        store.holidays = [Holiday(name: "Kerst thuis", start: date(2026, 12, 21), end: date(2027, 1, 3), status: .stayingHome)]
        e = engine(store, [trip])
        XCTAssertEqual(e.conflicts(for: e.trips[0]).map(\.title), ["During Kerst thuis"])
        XCTAssertEqual(e.schoolSuggestions.first?.name, "Krokusvakantie")

        // Switched off, nothing of it is left.
        store.holidays = []
        store.settings.schoolHolidays = false
        e = engine(store, [trip])
        XCTAssertFalse(e.isDuringHoliday(date(2026, 12, 29, 12)))
        XCTAssertTrue(e.schoolSuggestions.isEmpty)
    }

    func testTheYearHasSchoolHolidaysAndYourPlansInIt() {
        var store = Store()
        store.settings.familyCalendarIDs = ["family"]
        store.schoolBreaks = SchoolYear.flanders(around: now, calendar: cal)
        // A plan that is all of the spring break, one that is two weeks of the summer, and days of your own.
        let spring = store.schoolBreaks.first { $0.name == "Krokusvakantie" }!
        store.holidays = [Holiday(name: "Skiing", start: spring.start, end: spring.end, status: .open, leadWeeks: 8),
                          Holiday(name: "Italy", start: date(2027, 7, 10), end: date(2027, 7, 24), status: .booked),
                          Holiday(name: "Long weekend", start: date(2027, 5, 5), end: date(2027, 5, 9), status: .decided, leadWeeks: 4)]
        let camp = CalEvent(id: "c", title: "Scout camp", start: date(2027, 9, 18), end: date(2027, 9, 25), isAllDay: true, calendarID: "family")
        let year = engine(store, [camp]).year
        let today = cal.startOfDay(for: now)
        func day(_ d: Date) -> Int { cal.dateComponents([.day], from: today, to: d).day! }

        // Every school holiday of the coming year is a stretch, and the calendar's own long thing too.
        XCTAssertEqual(year.spans.filter { $0.kind == .school }.map(\.name).prefix(4), ["Kerstvakantie", "Krokusvakantie", "Paasvakantie", "Zomervakantie"])
        XCTAssertEqual(year.spans.first { $0.kind == .found }?.name, "Scout camp")
        XCTAssertEqual(year.spans.first { $0.kind == .found }?.days, 7)
        // A plan knows what it lies in, and whether it is all of it.
        let skiing = year.spans.first { $0.name == "Skiing" }!, italy = year.spans.first { $0.name == "Italy" }!, weekend = year.spans.first { $0.name == "Long weekend" }!
        XCTAssertEqual(skiing.within, "Krokusvakantie")
        XCTAssertTrue(skiing.fills)
        XCTAssertEqual(italy.within, "Zomervakantie")
        XCTAssertFalse(italy.fills)
        XCTAssertNil(weekend.within)
        // What is open says from when to plan; what is settled does not.
        XCTAssertEqual(skiing.planFrom, day(spring.start) - 56)
        XCTAssertNil(italy.planFrom)
        // The sun rests on plans and on stretches with nothing planned, not on a stretch that has a plan in it.
        XCTAssertEqual(year.stops.map(\.name).prefix(5), ["Kerstvakantie", "Skiing", "Paasvakantie", "Long weekend", "Italy"])
        XCTAssertFalse(year.stops.contains { $0.name == "Zomervakantie" })
        // On a day of the plan it is the plan, elsewhere in the summer the summer, and on an empty day nothing.
        XCTAssertEqual(year.on(Double(day(date(2027, 7, 12))))?.name, "Italy")
        XCTAssertEqual(year.on(Double(day(date(2027, 8, 12))))?.name, "Zomervakantie")
        XCTAssertNil(year.on(Double(day(date(2027, 6, 1)))))
        XCTAssertEqual(year.nearest(Double(day(date(2027, 5, 14))), reach: 7)?.name, "Long weekend")
        XCTAssertNil(year.nearest(Double(day(date(2027, 6, 1))), reach: 7))
    }

    // MARK: End times

    func testAnEndTimeMakesPickingUpAMomentOfItsOwn() {
        var store = Store()
        store.settings.workCalendarIDs = ["work"]
        // Wednesdays: Alex brings, you pick up at 18:00.
        let item = KidItem(child: "Sam", title: "basketball", weekday: 4, hour: 16, minute: 45, owner: .partner, endHour: 18, endMinute: 0, pickup: .me)
        store.kidItems = [item]
        XCTAssertEqual(item.times, "16:45 to 18:00")
        XCTAssertEqual(KidItem(child: "", title: "x", weekday: 2, hour: 9, minute: 5).times, "9:05")
        // An end before the start is no end.
        XCTAssertNil(KidItem(child: "", title: "x", weekday: 2, hour: 9, minute: 0, endHour: 8, endMinute: 0).ends)

        let e = engine(store, [CalEvent(id: "t", title: "Berlin", start: date(2026, 12, 23, 6), end: date(2026, 12, 23, 23), calendarID: "work")])
        let today = e.snapshot().schedule.filter { cal.isDate($0.date, inSameDayAs: now) }
        XCTAssertEqual(today.map(\.title), ["Sam: basketball", "Pick up Sam"])
        XCTAssertEqual(today.map(\.mine), [false, true])

        let reminders = e.notifications().filter { cal.isDate($0.fireDate, inSameDayAs: now) && $0.id.hasPrefix("pick|") }
        XCTAssertEqual(reminders.map(\.title), ["Pick up Sam"])
        XCTAssertEqual(reminders.first?.fireDate, date(2026, 12, 16, 17, 30))
        XCTAssertEqual(reminders.first?.body, "Basketball ends at 18:00. This one is yours.")
        // No reminder to bring: that one is not yours.
        XCTAssertFalse(e.notifications().contains { $0.id.hasPrefix("kid|") })

        // Away next Wednesday: somebody else has to pick up.
        var store2 = store
        store2.settings.tripKeywords = ["berlin"]
        let e2 = engine(store2, e.events)
        XCTAssertEqual(e2.conflicts(for: e2.trips[0]).map(\.kind), [.kidDuty])

        // While it is going on, the reminder to pick up is still there.
        let during = RadarEngine(store: store, events: [], now: date(2026, 12, 16, 17, 0), calendar: cal)
        XCTAssertTrue(during.notifications().contains { $0.id.hasPrefix("pick|") && $0.fireDate == date(2026, 12, 16, 17, 30) })
    }

    // MARK: Reading a school calendar

    func testEveryDateInASchoolCalendarIsFound() {
        let text = """
        Basisschool Het Voorbeeld - Schoolkalender 2026-2027

        Vrije dagen en vakanties
        ma 05/10/2026 Lokale verlofdag
        Herfstvakantie: van maandag 2 november tot en met zondag 8 november 2026
        woensdag 11 november: Wapenstilstand
        vr 20/11 Pedagogische studiedag (vrijaf)
        Kerstvakantie 21/12 - 03/01
        Krokusvakantie: 8-14 februari
        Hemelvaart: donderdag 6 en vrijdag 7 mei 2027

        Activiteiten
        Schoolfotograaf op dinsdag 15 september
        Oudercontact: 26/11 en 03/12
        do 28 januari 2027 Schoolreis lagere school
        Schoolfeest - zaterdag 29 mei om 14u30
        De lessen starten om 8.30 uur en eindigen om 15.30 uur.
        Bosklassen 5de leerjaar: 19 t.e.m. 23 april

        JUNI
        1 di Sportdag
        2 wo
        24 do Proclamatie zesde leerjaar

        30/06/2027
        Laatste schooldag
        """
        let found = SchoolPaper.dates(in: text, today: now, calendar: cal)
        let lines = found.map { "\(stamp($0.start))\($0.start == $0.end ? "" : " to " + stamp($0.end)) \($0.title)\($0.free ? " *" : "")" }
        XCTAssertEqual(lines, [
            "2026-09-15 Schoolfotograaf",
            "2026-10-05 Lokale verlofdag *",
            "2026-11-02 to 2026-11-08 Herfstvakantie *",
            "2026-11-11 Wapenstilstand *",
            "2026-11-20 Pedagogische studiedag (vrijaf) *",
            "2026-11-26 Oudercontact",
            "2026-12-03 Oudercontact",
            "2026-12-21 to 2027-01-03 Kerstvakantie *",
            "2027-01-28 Schoolreis lagere school",
            "2027-02-08 to 2027-02-14 Krokusvakantie *",
            "2027-04-19 to 2027-04-23 Bosklassen 5de leerjaar",
            "2027-05-06 to 2027-05-07 Hemelvaart *",
            "2027-05-29 Schoolfeest - om 14u30",
            "2027-06-01 Sportdag",
            "2027-06-24 Proclamatie zesde leerjaar",
            "2027-06-30 Laatste schooldag",
        ])
    }

    func testDatesInColumnsFindTheirWords() {
        // A table often comes out of a PDF as all the dates first and then all the words.
        let text = """
        Schooljaar 2026-2027
        12/02/2027
        19/03/2027
        Carnaval op school
        Pedagogische studiedag
        """
        let found = SchoolPaper.dates(in: text, today: now, calendar: cal)
        XCTAssertEqual(found.map { "\(stamp($0.start)) \($0.title)" }, ["2027-02-12 Carnaval op school", "2027-03-19 Pedagogische studiedag"])
    }

    func testSchoolDatesCountAsFamily() {
        var store = Store()
        store.settings.workCalendarIDs = ["work"]
        store.kidItems = [KidItem(child: "Sam", title: "basketball", weekday: 3, hour: 16, minute: 45)]
        store.schoolBreaks = SchoolYear.flanders(around: now, calendar: cal)
        store.schoolDates = [
            SchoolDate(title: "Pedagogische studiedag", start: date(2027, 1, 22), end: date(2027, 1, 22), free: true),
            SchoolDate(title: "Schoolreis", start: date(2027, 1, 28), end: date(2027, 1, 28)),
            SchoolDate(title: "Krokusvakantie", start: date(2027, 2, 8), end: date(2027, 2, 14), free: true),
            SchoolDate(title: "Schoolfeest", start: date(2027, 5, 29), end: date(2027, 5, 29), on: false),
        ]
        let trip = CalEvent(id: "t", title: "Berlin", start: date(2027, 1, 27, 8), end: date(2027, 1, 29, 18), calendarID: "work")
        let e = engine(store, [trip])
        // The holiday the app already knows is not there twice, and an unticked date counts for nothing.
        XCTAssertEqual(e.schoolEvents.map(\.title), ["Pedagogische studiedag", "Schoolreis"])
        XCTAssertTrue(e.holidaySuggestions.isEmpty)
        // The rules read them like any family event.
        let thoughts = e.thoughts.map(\.what)
        XCTAssertTrue(thoughts.contains("Who minds the kids?"))
        XCTAssertTrue(thoughts.contains("Pack the bag"))
        // And a trip clashes with them.
        XCTAssertTrue(e.conflicts(for: e.trips[0]).contains { $0.title == "Schoolreis" && $0.kind == .familyEvent })
    }

    func testASaveFromBeforeSchoolStillOpens() throws {
        let old = #"{"settings":{"partnerName":"An","workCalendarIDs":["w"],"familyCalendarIDs":[],"tripKeywords":["reis"],"tellLeadDays":30,"notificationsEnabled":false},"kidItems":[{"id":"8D1C1B4A-0000-4000-8000-000000000001","child":"Sam","title":"basketball","weekday":3,"hour":16,"minute":45,"owner":"me","pausedDuringHolidays":true}],"holidays":[],"tripStates":{}}"#
        let store = try JSONDecoder().decode(Store.self, from: Data(old.utf8))
        XCTAssertEqual(store.settings.partnerName, "An")
        XCTAssertEqual(store.settings.tellLeadDays, 30)
        XCTAssertFalse(store.settings.notificationsEnabled)
        XCTAssertTrue(store.settings.schoolHolidays)
        XCTAssertEqual(store.kidItems.first?.times, "16:45")
        XCTAssertNil(store.kidItems.first?.pickup)
        XCTAssertTrue(store.schoolDates.isEmpty)
        // And what is saved now comes back the same.
        var new = store
        new.kidItems[0].endHour = 18
        new.kidItems[0].endMinute = 15
        new.kidItems[0].pickup = .partner
        new.schoolDates = [SchoolDate(title: "Schoolreis", start: date(2027, 1, 28), end: date(2027, 1, 28))]
        XCTAssertEqual(try JSONDecoder().decode(Store.self, from: JSONEncoder().encode(new)), new)
    }
}
