import Foundation

/// A plain copy of a calendar event, so the logic does not depend on EventKit.
public struct CalEvent: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var calendarID: String

    /// The calendar of what was read from the school's own calendar. It always counts as family.
    public static let school = "radar.school"

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool = false, calendarID: String) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendarID = calendarID
    }
}

public enum Owner: String, Codable, CaseIterable, Sendable {
    case me, partner, other
}

/// A weekly recurring item in the kids' schedule.
public struct KidItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var child: String
    public var title: String
    /// 1 = Sunday ... 7 = Saturday, as in `Calendar`.
    public var weekday: Int
    public var hour: Int
    public var minute: Int
    public var owner: Owner
    /// School runs stop during school holidays; a sports club may not.
    public var pausedDuringHolidays: Bool
    /// When it ends, if that is known. Without an hour there is no end time.
    public var endHour: Int?
    public var endMinute: Int?
    /// Who picks up afterwards. Nobody named: the one who does it.
    public var pickup: Owner?

    public init(id: UUID = UUID(), child: String, title: String, weekday: Int, hour: Int, minute: Int,
                owner: Owner = .me, pausedDuringHolidays: Bool = true, endHour: Int? = nil, endMinute: Int? = nil, pickup: Owner? = nil) {
        self.id = id
        self.child = child
        self.title = title
        self.weekday = weekday
        self.hour = hour
        self.minute = minute
        self.owner = owner
        self.pausedDuringHolidays = pausedDuringHolidays
        self.endHour = endHour
        self.endMinute = endMinute
        self.pickup = pickup
    }

    public var label: String { child.isEmpty ? title : title.isEmpty ? child : "\(child): \(title)" }

    /// The children it is for: "Sam & Noor" is for both, no name is for all of them.
    public var names: [String] { KidItem.names(in: child) }
    public func isFor(_ name: String) -> Bool { names.isEmpty || names.contains { KidItem.same($0, name) } }

    public static func same(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(b.trimmingCharacters(in: .whitespaces)) == .orderedSame
    }
    /// The names in what was written, each once, in the order they stand.
    public static func names(in text: String) -> [String] {
        let plain = text.replacingOccurrences(of: " and ", with: "&", options: .caseInsensitive).replacingOccurrences(of: " en ", with: "&", options: .caseInsensitive)
        return only(plain.split(whereSeparator: { "&+,".contains($0) }).map(String.init))
    }
    public static func only(_ names: [String]) -> [String] {
        var all: [String] = []
        for name in names.map({ $0.trimmingCharacters(in: .whitespaces) }) where !name.isEmpty && !all.contains(where: { same($0, name) }) { all.append(name) }
        return all
    }
    public static func join(_ names: [String]) -> String { only(names).joined(separator: " & ") }

    /// Minutes after midnight.
    public var starts: Int { hour * 60 + minute }
    /// Minutes after midnight, when an end is set and it lies after the start.
    public var ends: Int? {
        guard let endHour else { return nil }
        let at = endHour * 60 + (endMinute ?? 0)
        return at > starts ? at : nil
    }
    /// Who picks up: the one named, else the one who does it.
    public var fetcher: Owner { pickup ?? owner }

    public static func clock(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }
    /// "16:45", or "16:45 to 18:00" with an end.
    public var times: String { ends.map { tr("{1} to {2}", KidItem.clock(starts), KidItem.clock($0)) } ?? KidItem.clock(starts) }
}

public enum HolidayStatus: String, Codable, CaseIterable, Sendable {
    case open, decided, booked, stayingHome

    public var isSettled: Bool { self == .booked || self == .stayingHome }
}

/// A school holiday or other period that needs planning ahead.
public struct Holiday: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var start: Date
    public var end: Date
    public var status: HolidayStatus
    public var notes: String
    /// How many weeks before the start planning should begin.
    public var leadWeeks: Int

    public init(id: UUID = UUID(), name: String, start: Date, end: Date, status: HolidayStatus = .open,
                notes: String = "", leadWeeks: Int = 16) {
        self.id = id
        self.name = name
        self.start = start
        self.end = end
        self.status = status
        self.notes = notes
        self.leadWeeks = leadWeeks
    }
}

/// A school holiday the app knows by itself: it counts as a holiday without being in your list.
public struct SchoolBreak: Codable, Hashable, Identifiable, Sendable {
    public var name: String
    /// The first and the last day, each at the start of the day.
    public var start: Date
    public var end: Date
    public var id: String { "school|\(Int(start.timeIntervalSince1970))" }

    public init(name: String, start: Date, end: Date) {
        self.name = name
        self.start = start
        self.end = end
    }
}

/// A place with school holidays of its own: a region, or a kind of school there.
public struct SchoolPlace: Hashable, Identifiable, Sendable {
    /// "region|kind" as OpenHolidays names them, either of them empty.
    public var code: String
    public var name: String
    /// What it is part of, or the kind of school.
    public var note: String
    public var id: String { code }

    public init(code: String, name: String, note: String = "") {
        self.code = code
        self.name = name
        self.note = note
    }
}

/// One date from the school's own calendar: a day off, a school trip, a show.
public struct SchoolDate: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    /// The first and the last day, each at the start of the day.
    public var start: Date
    public var end: Date
    /// No school that day.
    public var free: Bool
    /// Unticked ones are kept but count for nothing.
    public var on: Bool

    public init(title: String, start: Date, end: Date, free: Bool = false, on: Bool = true) {
        self.id = "\(Int(start.timeIntervalSince1970))|\(title.lowercased())"
        self.title = title
        self.start = start
        self.end = end
        self.free = free
        self.on = on
    }
}

public struct TripState: Codable, Hashable, Sendable {
    public var told: Bool = false
    /// Keys of conflicts that have been sorted out.
    public var handled: Set<String> = []
    /// Manual override of the automatic trip detection.
    public var isTrip: Bool? = nil

    public init() {}
}

/// What taking care of something on the radar changes.
public enum BerryAct: Codable, Hashable, Sendable {
    case tell(String)
    case clash(trip: String, id: String)
    case holiday(UUID, to: HolidayStatus, was: HolidayStatus)
    /// Something thought of ahead: its id and the rule it came from.
    case think(String, rule: String)
}

/// The day something was taken care of, and whether it turned out not to be needed.
public struct Settled: Codable, Hashable, Sendable {
    public var on: Date
    public var skipped: Bool

    public init(on: Date, skipped: Bool) {
        self.on = on
        self.skipped = skipped
    }
}

public struct Settings: Codable, Hashable, Sendable {
    public var partnerName: String = ""
    /// Their number, so a draft opens in the chat with them. Empty: the other app asks which chat.
    public var partnerPhone: String = ""
    /// The assistant a question goes to, and the app a few words for your partner open in: ids of `Reach`.
    public var assistant: String = "claude"
    public var messenger: String = "whatsapp"
    /// Where you live, as a country code ("BE").
    public var country: String = ""
    /// Whose school holidays count there: a region and a kind of school of OpenHolidays, as "region|kind",
    /// and the name that goes by. No name: not picked yet.
    public var schoolRegion: String = ""
    public var schoolPlace: String = ""
    public var workCalendarIDs: Set<String> = []
    public var familyCalendarIDs: Set<String> = []
    public var tripKeywords: [String] = ["trip", "travel", "flight", "hotel", "offsite", "conference", "reis", "vlucht", "beurs"]
    /// A trip closer than this that the partner has not heard about is urgent.
    public var tellLeadDays: Int = 21
    public var notificationsEnabled: Bool = true
    /// Whether the app knows the school holidays of where you live by itself.
    public var schoolHolidays: Bool = true
    /// The first run is over: the string is yours. Until then it holds a few questions, and these were answered.
    public var started: Bool = false
    public var answered: [String] = []
    /// You plan alone: nobody to tell, nobody to write to.
    public var alone: Bool = false

    public init() {}

    /// Alone, and no name was written since.
    public var solo: Bool { alone && partnerName.trimmingCharacters(in: .whitespaces).isEmpty }

    /// The school holidays of Flanders: all the app knew before it asked where you live.
    public static let flanders = (country: "BE", region: "|BE-NL", place: tr("Flanders"))

    /// What was saved before a setting existed still opens: the setting starts at its usual value.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), usual = Settings()
        partnerName = try c.decodeIfPresent(String.self, forKey: .partnerName) ?? usual.partnerName
        partnerPhone = try c.decodeIfPresent(String.self, forKey: .partnerPhone) ?? ""
        workCalendarIDs = try c.decodeIfPresent(Set<String>.self, forKey: .workCalendarIDs) ?? []
        familyCalendarIDs = try c.decodeIfPresent(Set<String>.self, forKey: .familyCalendarIDs) ?? []
        tripKeywords = try c.decodeIfPresent([String].self, forKey: .tripKeywords) ?? usual.tripKeywords
        tellLeadDays = try c.decodeIfPresent(Int.self, forKey: .tellLeadDays) ?? usual.tellLeadDays
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        schoolHolidays = try c.decodeIfPresent(Bool.self, forKey: .schoolHolidays) ?? true
        assistant = try c.decodeIfPresent(String.self, forKey: .assistant) ?? usual.assistant
        messenger = try c.decodeIfPresent(String.self, forKey: .messenger) ?? usual.messenger
        // Saved before the app asked where you live: then it was Flanders.
        let before = !c.contains(.country)
        country = try c.decodeIfPresent(String.self, forKey: .country) ?? Settings.flanders.country
        schoolRegion = try c.decodeIfPresent(String.self, forKey: .schoolRegion) ?? (before ? Settings.flanders.region : "")
        schoolPlace = try c.decodeIfPresent(String.self, forKey: .schoolPlace) ?? (before ? Settings.flanders.place : "")
        // Saved before there was a first run: then it was long over.
        started = try c.decodeIfPresent(Bool.self, forKey: .started) ?? true
        answered = try c.decodeIfPresent([String].self, forKey: .answered) ?? []
        alone = try c.decodeIfPresent(Bool.self, forKey: .alone) ?? false
    }
}

/// Everything the app saves.
public struct Store: Codable, Hashable, Sendable {
    public var settings = Settings()
    public var kidItems: [KidItem] = []
    /// The children you added yourself, in that order. A child can be there before anything of theirs is.
    public var children: [String] = []
    public var holidays: [Holiday] = []
    public var tripStates: [String: TripState] = [:]
    public var thinking = Thinking()
    /// The school holidays the app knows, where they came from ("rules" or "web"), and when it last looked.
    public var schoolBreaks: [SchoolBreak] = []
    public var schoolSource = ""
    public var schoolChecked: Date?
    /// What was read from the school's own calendar, and the name of that file.
    public var schoolDates: [SchoolDate] = []
    public var schoolFile = ""
    /// What was taken care of on the radar, by the id it hangs under, so it can stay in sight as done.
    public var settled: [String: Settled] = [:]

    public init() {}

    /// Every child: the ones you added, then anyone a weekly thing names.
    public var kids: [String] { KidItem.only(children + kidItems.flatMap(\.names)) }

    /// The week of one child, Monday first: what names them, and what names nobody.
    public func week(of child: String) -> [KidItem] {
        kidItems.filter { $0.isFor(child) }.sorted { (($0.weekday + 5) % 7, $0.starts) < (($1.weekday + 5) % 7, $1.starts) }
    }

    public mutating func addChild(_ name: String) { children = KidItem.only(kids + [name]) }

    /// A new name for a child, in the list and in everything that is theirs.
    public mutating func renameChild(_ old: String, to new: String) {
        guard !new.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        children = KidItem.only(kids.map { KidItem.same($0, old) ? new : $0 })
        for k in kidItems.indices where kidItems[k].names.contains(where: { KidItem.same($0, old) }) {
            kidItems[k].child = KidItem.join(kidItems[k].names.map { KidItem.same($0, old) ? new : $0 })
        }
    }

    /// Takes a child away, with what was theirs alone. What they shared stays with the others.
    public mutating func removeChild(_ name: String) {
        children = kids.filter { !KidItem.same($0, name) }
        kidItems.removeAll { $0.names.count == 1 && KidItem.same($0.names[0], name) }
        for k in kidItems.indices where kidItems[k].names.contains(where: { KidItem.same($0, name) }) {
            kidItems[k].child = KidItem.join(kidItems[k].names.filter { !KidItem.same($0, name) })
        }
    }

    /// Takes care of something on the radar (done), finds it not needed (skip), or hangs it back (neither).
    public mutating func settle(_ id: String, _ act: BerryAct, done: Bool, skip: Bool, on day: Date = Date()) {
        switch act {
        case .tell(let trip): tripStates[trip, default: TripState()].told = done
        case .clash(let trip, let clash):
            if done { tripStates[trip, default: TripState()].handled.insert(clash) }
            else { tripStates[trip, default: TripState()].handled.remove(clash) }
        case .holiday(let holiday, let to, let was):
            if let k = holidays.firstIndex(where: { $0.id == holiday }) { holidays[k].status = done ? (skip ? .stayingHome : to) : was }
        case .think(let thought, let rule): thinking.mark(thought, rule: rule, done: done, skip: skip)
        }
        settled[id] = done ? Settled(on: day, skipped: skip) : nil
    }

    /// What was saved before a field existed still opens: the field starts empty.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        kidItems = try c.decodeIfPresent([KidItem].self, forKey: .kidItems) ?? []
        children = try c.decodeIfPresent([String].self, forKey: .children) ?? []
        holidays = try c.decodeIfPresent([Holiday].self, forKey: .holidays) ?? []
        tripStates = try c.decodeIfPresent([String: TripState].self, forKey: .tripStates) ?? [:]
        thinking = try c.decodeIfPresent(Thinking.self, forKey: .thinking) ?? Thinking()
        schoolBreaks = try c.decodeIfPresent([SchoolBreak].self, forKey: .schoolBreaks) ?? []
        schoolSource = try c.decodeIfPresent(String.self, forKey: .schoolSource) ?? ""
        schoolChecked = try c.decodeIfPresent(Date.self, forKey: .schoolChecked)
        schoolDates = try c.decodeIfPresent([SchoolDate].self, forKey: .schoolDates) ?? []
        schoolFile = try c.decodeIfPresent(String.self, forKey: .schoolFile) ?? ""
        settled = try c.decodeIfPresent([String: Settled].self, forKey: .settled) ?? [:]
    }
}

public struct Trip: Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var told: Bool
}

public struct Conflict: Hashable, Identifiable, Sendable {
    public enum Kind: String, Sendable { case familyEvent, kidDuty, schoolHoliday }
    public var id: String
    public var kind: Kind
    public var title: String
    public var date: Date
    public var handled: Bool
}

public struct KidOccurrence: Hashable, Identifiable, Sendable {
    public var item: KidItem
    public var date: Date
    public var id: String { "\(item.id.uuidString)|\(Int(date.timeIntervalSince1970))" }
    /// When it ends that day, with an end time set.
    public var end: Date? { item.ends.map { date.addingTimeInterval(Double($0 - item.starts) * 60) } }
}

public enum Severity: Int, Codable, Comparable, Sendable {
    case urgent = 0, soon = 1, later = 2
    public static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }
}

/// One line on the radar: something that needs a decision or a conversation.
public struct AttentionItem: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case tellPartner, conflict, planHoliday, bookHoliday, think }
    public var id: String
    public var kind: Kind
    public var title: String
    public var detail: String
    /// The date the item is about (trip start, clash date, holiday start).
    public var date: Date
    public var severity: Severity
}

public struct PlannedNotification: Hashable, Identifiable, Sendable {
    public var id: String
    public var fireDate: Date
    public var title: String
    public var body: String
}

/// What the widget reads. It holds two weeks so the widget stays right without the app running.
public struct Snapshot: Codable, Hashable, Sendable {
    public struct Entry: Codable, Hashable, Sendable {
        public var date: Date
        public var title: String
        public var mine: Bool
    }
    /// One mark on the widget's wire: a berry that needs you (it has something to do), or a bead that is planned.
    public struct Row: Codable, Hashable, Identifiable, Sendable {
        /// A school holiday the app knows is no bead of its own: the widget only names the next one.
        public enum Kind: String, Codable, Sendable { case need, trip, holiday, school, event, kid }
        public var id: String
        public var kind: Kind
        /// The day it hangs on, the day it is about, and the last day it still counts.
        public var day: Date
        public var date: Date
        public var last: Date
        public var what: String
        /// From when to when, for something planned at a time of day.
        public var time: String
        /// What is true once it is done, and once it turned out not to be needed.
        public var done: String
        public var skip: String
        public var isDone: Bool
        public var skipped: Bool
        /// The day it was taken care of, when that is known.
        public var settledOn: Date?
        public var act: BerryAct?
        /// For a kids' thing: who brings ("yours") and, when that is somebody else, who picks up ("you pick up").
        public var who: String?
        public var fetch: String?

        public init(id: String, kind: Kind, day: Date, date: Date, last: Date, what: String, time: String = "", done: String = "", skip: String = "",
                    isDone: Bool = false, skipped: Bool = false, settledOn: Date? = nil, act: BerryAct? = nil, who: String? = nil, fetch: String? = nil) {
            self.who = who
            self.fetch = fetch
            self.id = id
            self.kind = kind
            self.day = day
            self.date = date
            self.last = last
            self.what = what
            self.time = time
            self.done = done
            self.skip = skip
            self.isDone = isDone
            self.skipped = skipped
            self.settledOn = settledOn
            self.act = act
        }
    }

    public var generated: Date
    public var schedule: [Entry]
    public var attention: [AttentionItem]
    public var rows: [Row] = []

    public init(generated: Date, schedule: [Entry], attention: [AttentionItem], rows: [Row] = []) {
        self.generated = generated
        self.schedule = schedule
        self.attention = attention
        self.rows = rows
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generated = try c.decode(Date.self, forKey: .generated)
        schedule = try c.decodeIfPresent([Entry].self, forKey: .schedule) ?? []
        attention = try c.decodeIfPresent([AttentionItem].self, forKey: .attention) ?? []
        rows = try c.decodeIfPresent([Row].self, forKey: .rows) ?? []
    }
}
