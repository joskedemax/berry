import Foundation
import RadarCore

/// Example data for a look at the app without a calendar: start it with the launch argument `-demo`,
/// or pick the example family in the first questions or under Set up. Nothing of it is saved.
enum Demo {
    static var isOn = ProcessInfo.processInfo.arguments.contains("-demo")

    private static func day(_ offset: Int, _ hour: Int = 0) -> Date {
        let start = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .hour, value: offset * 24 + hour, to: start) ?? start
    }

    /// `-first YES` shows the first run: nothing is set up, and the string holds the questions.
    static let first = UserDefaults.standard.bool(forKey: "first")

    /// The calendars a phone might have, for the first run.
    static let calendars = [
        CalendarInfo(id: "work", title: tr("Work"), source: tr("Example")),
        CalendarInfo(id: "family", title: tr("Family"), source: tr("Example")),
        CalendarInfo(id: "birthdays", title: tr("Birthdays"), source: tr("Example")),
    ]

    static var store: Store {
        var store = Store()
        if first {
            // `-answered 3` starts with the first three questions answered.
            store.settings.answered = Array(["calendar", "partner", "writes", "asks", "school", "remind"].prefix(UserDefaults.standard.integer(forKey: "answered")))
            if store.settings.answered.contains("partner") { store.settings.partnerName = "Alex" }
            return store
        }
        return family
    }

    /// The example family: what you see when you look around.
    static var family: Store {
        var store = Store()
        store.settings.started = true
        store.settings.partnerName = "Alex"
        (store.settings.country, store.settings.schoolRegion, store.settings.schoolPlace) = Settings.flanders
        // `-asks chatgpt -writes messages` for a look at another assistant and another messaging app.
        store.settings.assistant = UserDefaults.standard.string(forKey: "asks") ?? "claude"
        store.settings.messenger = UserDefaults.standard.string(forKey: "writes") ?? "whatsapp"
        store.settings.workCalendarIDs = ["work"]
        store.settings.familyCalendarIDs = ["family"]
        let weekday = Calendar.current.component(.weekday, from: Date())
        store.kidItems = [
            KidItem(child: "Sam", title: tr("basketball"), weekday: weekday, hour: 16, minute: 45, owner: .me, pausedDuringHolidays: true, endHour: 18, endMinute: 0),
            KidItem(child: "Noor", title: tr("drawing class"), weekday: weekday % 7 + 1, hour: 15, minute: 20, owner: .partner, endHour: 17, endMinute: 0, pickup: .me),
            KidItem(child: "Sam", title: tr("gymnastics"), weekday: (weekday + 3) % 7 + 1, hour: 12, minute: 0, owner: .me),
        ]
        store.holidays = [
            Holiday(name: tr("Winter break"), start: day(6), end: day(19), status: .booked, leadWeeks: 16),
            Holiday(name: tr("Spring break"), start: day(55), end: day(61), status: .open, leadWeeks: 8),
        ]
        return store
    }

    static var events: [CalEvent] {
        [
            CalEvent(id: "d1", title: tr("Birthday party"), start: day(4, 12), end: day(4, 17), calendarID: "family"),
            CalEvent(id: "d2", title: tr("Concert"), start: day(6, 19), end: day(6, 23), calendarID: "family"),
            CalEvent(id: "d3", title: tr("Client visit Berlin"), start: day(10), end: day(13), isAllDay: true, calendarID: "work"),
            CalEvent(id: "d4", title: tr("School show"), start: day(11, 18), end: day(11, 20), calendarID: "family"),
            CalEvent(id: "d6", title: tr("School photographer"), start: day(8, 9), end: day(8, 10), calendarID: "family"),
            CalEvent(id: "d5", title: tr("Conference Lisbon"), start: day(37), end: day(40), isAllDay: true, calendarID: "work"),
        ] + busy.prefix(UserDefaults.standard.integer(forKey: "busy"))
    }

    /// `-busy 6` puts up to six more things on today, to see what happens when not everything fits.
    private static var busy: [CalEvent] {
        [(tr("Birthday party at the neighbours"), 12), (tr("Swimming"), 9), (tr("Groceries"), 10), (tr("Coffee with the grandparents"), 15),
         (tr("Dinner with friends"), 19), (tr("Football on television"), 21)].enumerated().map { k, it in
            CalEvent(id: "busy\(k)", title: it.0, start: day(0, it.1), end: day(0, it.1 + 1), calendarID: "family")
        }
    }
}
