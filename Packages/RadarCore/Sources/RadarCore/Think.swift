import Foundation

// Thinking ahead: what somebody still has to arrange before something in the calendar happens.
// A birthday party means a present, an evening out means a babysitter, a day without school
// means somebody has to be home. Each thought hangs on the day to do it, not on the day itself.
// Titles are matched in English and Dutch.

/// One thing to arrange.
public struct Thought: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    /// The rule it came from, or `Think.model` when the phone's own model thought of it.
    public var rule: String
    public var what: String
    public var about: String
    /// What is true once it is done, and once it turns out not to be needed.
    public var done: String
    public var skip: String
    /// The day to do it.
    public var due: Date
    /// The day it is about.
    public var date: Date
}

/// Something the phone's own model came up with for one event.
public struct Idea: Codable, Hashable, Sendable {
    public var what: String
    public var daysAhead: Int
    public var done: String
    public var skip: String

    public init(what: String, daysAhead: Int, done: String, skip: String) {
        self.what = what
        self.daysAhead = daysAhead
        self.done = done
        self.skip = skip
    }
}

/// What the app remembers about its thoughts.
public struct Thinking: Codable, Hashable, Sendable {
    public var done: Set<String> = []
    public var skipped: Set<String> = []
    /// Rules that are switched off.
    public var off: Set<String> = []
    /// How often in a row a rule's thoughts were thrown aside. Three times and it goes quiet.
    public var skips: [String: Int] = [:]
    /// What the model thought of, by event. An empty list means it was asked and found nothing.
    public var ideas: [String: [Idea]] = [:]
    /// Whether the phone's own model may think along.
    public var guesses = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        done = try c.decodeIfPresent(Set<String>.self, forKey: .done) ?? []
        skipped = try c.decodeIfPresent(Set<String>.self, forKey: .skipped) ?? []
        off = try c.decodeIfPresent(Set<String>.self, forKey: .off) ?? []
        skips = try c.decodeIfPresent([String: Int].self, forKey: .skips) ?? [:]
        ideas = try c.decodeIfPresent([String: [Idea]].self, forKey: .ideas) ?? [:]
        guesses = try c.decodeIfPresent(Bool.self, forKey: .guesses) ?? true
    }

    /// A thought was pulled off (done), thrown aside (skip), or hung back (neither).
    public mutating func mark(_ thought: String, rule: String, done isDone: Bool, skip: Bool) {
        let wasSkipped = skipped.contains(thought)
        done.remove(thought)
        skipped.remove(thought)
        if isDone && skip {
            skipped.insert(thought)
            skips[rule, default: 0] += 1
            if skips[rule, default: 0] >= Think.patience, rule != Think.model { off.insert(rule) }
        } else if isDone {
            done.insert(thought)
            skips[rule] = nil
        } else if wasSkipped {
            skips[rule] = max(0, skips[rule, default: 0] - 1)
        }
    }
}

public struct ThinkRule: Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var note: String
}

public enum Think {
    public static let model = "model"
    /// Thrown aside this often in a row, a rule goes quiet.
    public static let patience = 3
    /// How far ahead the radar looks, in days.
    public static let horizon = 160

    public static let rules: [ThinkRule] = [
        ThinkRule(id: "present", name: tr("Presents"), note: tr("parties, birthdays")),
        ThinkRule(id: "birthday", name: tr("Kids' birthdays"), note: tr("invitations, treat")),
        ThinkRule(id: "sitter", name: tr("Babysitter"), note: tr("evenings out")),
        ThinkRule(id: "daycare", name: tr("Days without school"), note: tr("who is home")),
        ThinkRule(id: "pack", name: tr("Bags"), note: tr("outings, camps")),
        ThinkRule(id: "outfit", name: tr("Shows and matches"), note: tr("outfit, sports bag")),
        ThinkRule(id: "school", name: tr("Tell school"), note: tr("appointments")),
        ThinkRule(id: "guests", name: tr("Guests"), note: tr("groceries")),
        ThinkRule(id: "camp", name: tr("Summer camp"), note: tr("sign up")),
        ThinkRule(id: "ids", name: tr("ID cards"), note: tr("before a holiday")),
        ThinkRule(id: "seasons", name: tr("Shoes and coats"), note: tr("spring, autumn")),
        ThinkRule(id: "feasts", name: tr("Feast days"), note: tr("presents in time")),
        ThinkRule(id: "partner", name: tr("Your partner"), note: tr("Valentine, Mother's Day")),
        ThinkRule(id: "schoolyear", name: tr("School year"), note: tr("supplies, teachers")),
        ThinkRule(id: "signup", name: tr("Hobbies"), note: tr("sign up in June")),
    ]

    static let party = #"\b(party|feest|feestje|fuif|\w+feest|\w+feestje)\b"#
    static let turns = #"(turns \d+|birthday|verjaardag|jarig|wordt \d+)"#
    static let elsewhere = #"(\bbij\b|\bat\b|@)"#
    static let celebration = #"\b(wedding|bruiloft|trouw\w*|huwelijk|communie|lentefeest|babyborrel|doop\w*|housewarming|jubileum)\b"#
    static let freeDay = #"(studiedag|pedagogische|facultatieve|verlofdag|vrije dag|vrijaf|no school|geen school|school closed|school dicht|inset day)"#
    static let nights = #"\b(bosklas\w*|zeeklas\w*|sneeuwklas\w*|boerderijklas\w*|kamp|\w+kamp|camp|sleepover|logeren|logeerpartij\w*|slaapfeest\w*)\b"#
    static let outing = #"\b(schoolreis|schooluitstap|uitstap|excursie|school trip|field trip|sportdag|sports day)\b"#
    static let show = #"\b(show|optreden|voorstelling|toonmoment|recital|schoolfeest|turnfeest)\b"#
    static let match = #"\b(wedstrijd|match|toernooi|tornooi|tournament|competitie)\b"#
    static let doctor = #"\b(tandarts|dentist|dokter|doctor|huisarts|orthodontist|ortho|kinderarts|oogarts|logopedi\w*|kinesist|kine|ziekenhuis|hospital|vaccin\w*)\b"#
    static let guests = #"(komen eten|op bezoek|bezoek van|bij ons|at ours|at our place|bbq|barbecue|dinner party|feest thuis)"#
    static let withKids = #"\b(school\w*|klas\w*|kids|kinderen|kinder\w*|family|familie|gezin\w*|oudercontact)\b"#

    static func has(_ title: String, _ pattern: String) -> Bool {
        title.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

extension RadarEngine {
    private var day0: Date { calendar.startOfDay(for: now) }

    /// What the model is asked and answers by: the same event keeps its answer, a renamed one is asked again.
    public func ideaKey(_ event: CalEvent) -> String { "\(event.id)|\(event.title)" }

    private var kidNames: [String] {
        store.kids
    }

    private func names(_ title: String, _ names: [String]) -> String? {
        names.first { Think.has(title, #"\b"# + NSRegularExpression.escapedPattern(for: $0) + #"\b"#) }
    }

    private func make(_ rule: String, _ key: String, _ date: Date, _ lead: Int, _ what: String, _ about: String, _ done: String, _ skip: String) -> Thought {
        let start = calendar.startOfDay(for: date)
        let due = max(day0, calendar.date(byAdding: .day, value: -lead, to: start) ?? start)
        return Thought(id: "think|\(rule)|\(key)", rule: rule, what: what, about: about, done: done, skip: skip, due: due, date: date)
    }

    private func upcoming(_ events: [CalEvent]) -> [CalEvent] {
        let far = calendar.date(byAdding: .day, value: Think.horizon, to: day0) ?? day0
        return events.filter { $0.end > now && $0.start < far }
            .sorted { $0.start < $1.start }
    }

    /// What the fixed rules make of one event in the family calendar.
    func ruled(_ event: CalEvent) -> [Thought] {
        let title = event.title, kids = kidNames, kid = names(title, kids)
        let partner = store.settings.partnerName.trimmingCharacters(in: .whitespaces)
        let about = "\(title), \(relative(event.start))"
        func one(_ rule: String, _ lead: Int, _ what: String, _ done: String, _ skip: String, _ part: String = "") -> [Thought] {
            [make(rule, event.id + part, event.start, lead, what, about, done, skip)]
        }
        func own(_ kid: String) -> [Thought] {
            one("birthday", 21, tr("Invitations for {1}", kid), tr("Invitations are out"), tr("No party this time"), "|invite")
                + one("birthday", 14, tr("A present for {1}", kid), tr("The present is ready"), tr("No present needed"), "|present")
                + one("birthday", 2, tr("A treat for {1}'s class", kid), tr("The treat is ready"), tr("No treat needed"), "|treat")
        }

        if Think.has(title, Think.freeDay) {
            return one("daycare", 14, tr("Who minds the kids?"), tr("The kids are covered"), tr("Somebody is home"))
        }
        if Think.has(title, Think.guests) {
            return one("guests", 2, tr("Groceries for the guests"), tr("The shopping is done"), tr("Nothing to buy"))
        }
        if Think.has(title, Think.celebration) {
            return one("present", 10, tr("A present to bring"), tr("The present is ready"), tr("No present needed"))
        }
        if Think.has(title, Think.show) {
            return one("outfit", 3, tr("An outfit for the show"), tr("The outfit is ready"), tr("No outfit needed"))
        }
        if Think.has(title, Think.match) {
            return one("outfit", 1, tr("Pack the sports bag"), tr("The bag is packed"), tr("Nothing to pack"))
        }
        if Think.has(title, Think.party) {
            if let kid, Think.has(title, Think.turns), !Think.has(title, Think.elsewhere) { return own(kid) }
            return one("present", 2, tr("A present for the party"), tr("The present is ready"), tr("No present needed"))
        }
        if Think.has(title, Think.turns) {
            if let kid { return own(kid) }
            if !partner.isEmpty, names(title, [partner]) != nil {
                return one("present", 14, tr("A present for {1}", partner), tr("The present is ready"), tr("No present needed"))
            }
            return one("present", 7, tr("A present for the birthday"), tr("The present is ready"), tr("No present needed"))
        }
        if Think.has(title, Think.nights) {
            return one("pack", 3, tr("Pack the bag"), tr("The bag is packed"), tr("Nothing to pack"))
        }
        if Think.has(title, Think.outing) {
            return one("pack", 1, tr("Pack the bag"), tr("The bag is packed"), tr("Nothing to pack"))
        }
        if Think.has(title, Think.doctor) {
            guard !event.isAllDay, !isDuringHoliday(event.start) else { return [] }
            let weekday = calendar.component(.weekday, from: event.start)
            let minutes = calendar.component(.hour, from: event.start) * 60 + calendar.component(.minute, from: event.start)
            // School runs from half past eight to half past three, and on Wednesday until noon.
            let inSchool = (2...6).contains(weekday) && minutes >= 8 * 60 + 30 && minutes < (weekday == 4 ? 12 * 60 : 15 * 60 + 30)
            return inSchool ? one("school", 2, tr("Tell school"), tr("School knows"), tr("No need to tell")) : []
        }
        // An evening out for the two of you.
        let hour = calendar.component(.hour, from: event.start)
        if !event.isAllDay, hour >= 18, kid == nil, !kids.isEmpty, !Think.has(title, Think.withKids) {
            return one("sitter", 14, tr("A babysitter"), tr("The babysitter is asked"), tr("No babysitter needed"))
        }
        return []
    }

    /// Whether one of the fixed rules knows what to make of the event, switched off or not.
    private func isRuled(_ event: CalEvent) -> Bool {
        !ruled(event).isEmpty || Think.has(event.title, Think.doctor)
    }

    /// Events no rule knows, that the model has not been asked about yet. Soonest first.
    public var unthought: [CalEvent] {
        guard store.thinking.guesses else { return [] }
        let far = calendar.date(byAdding: .day, value: 60, to: day0) ?? day0
        return upcoming(family).filter { $0.start < far && !isRuled($0) && store.thinking.ideas[ideaKey($0)] == nil }
    }

    private func next(_ month: Int, _ day: Int) -> Date {
        let year = calendar.component(.year, from: day0)
        let this = calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? day0
        return this >= day0 ? this : calendar.date(from: DateComponents(year: year + 1, month: month, day: day)) ?? this
    }

    /// The second Sunday of May.
    private var mothersDay: Date {
        func of(_ year: Int) -> Date {
            let first = calendar.date(from: DateComponents(year: year, month: 5, day: 1)) ?? day0
            let toSunday = (8 - calendar.component(.weekday, from: first)) % 7
            return calendar.date(byAdding: .day, value: toSunday + 7, to: first) ?? first
        }
        let year = calendar.component(.year, from: day0), this = of(year)
        return this >= day0 ? this : of(year + 1)
    }

    /// Some things are in no calendar at all: children grow, and the year turns.
    private var yearly: [Thought] {
        let partner = store.settings.partnerName.trimmingCharacters(in: .whitespaces), kids = !store.kidItems.isEmpty
        var out: [Thought] = []
        func add(_ rule: String, _ key: String, _ date: Date, _ lead: Int, _ what: String, _ name: String, _ done: String, _ skip: String) {
            let stamp = "\(key)|\(calendar.component(.year, from: date))"
            out.append(make(rule, stamp, date, lead, what, "\(name), \(relative(date))", done, skip))
        }
        add("feasts", "christmas", next(12, 25), 21, tr("Christmas presents"), tr("Christmas"), tr("The presents are ready"), tr("No presents this year"))
        if !partner.isEmpty {
            add("partner", "valentine", next(2, 14), 5, tr("Something for {1}", partner), tr("Valentine"), tr("It is ready"), tr("Not this year"))
        }
        guard kids else { return out }
        // Sinterklaas comes where he is known.
        if ["BE", "NL", "LU"].contains(store.settings.country) {
            add("feasts", "sint", next(12, 6), 21, tr("Presents for Sinterklaas"), tr("Sinterklaas"), tr("The presents are ready"), tr("No presents this year"))
        }
        if !partner.isEmpty {
            add("partner", "mothers", mothersDay, 7, tr("Something for Mother's Day"), tr("Mother's Day"), tr("It is ready"), tr("Not this year"))
        }
        add("seasons", "spring", next(4, 1), 14, tr("Do the summer shoes fit?"), tr("Warmer days"), tr("Shoes are sorted"), tr("They still fit"))
        add("seasons", "autumn", next(10, 15), 14, tr("Do the winter coats fit?"), tr("Colder days"), tr("Coats are sorted"), tr("They still fit"))
        add("schoolyear", "start", next(9, 1), 14, tr("School supplies"), tr("School starts"), tr("The bags are ready"), tr("Nothing needed"))
        add("schoolyear", "end", next(6, 30), 10, tr("A present for the teachers"), tr("Last day of school"), tr("The presents are ready"), tr("No presents this year"))
        add("signup", "hobbies", next(6, 15), 14, tr("Sign up for next year's hobbies"), tr("Clubs fill up"), tr("Everybody is signed up"), tr("Nothing to sign up for"))
        return out
    }

    private var holidayThoughts: [Thought] {
        var out: [Thought] = []
        for holiday in store.holidays where holiday.start > now {
            let name = holiday.name.isEmpty ? tr("The holiday") : holiday.name, about = "\(name), \(relative(holiday.start))"
            let days = (calendar.dateComponents([.day], from: holiday.start, to: holiday.end).day ?? 0) + 1
            if days > 28, !store.kidItems.isEmpty {
                out.append(make("camp", "\(calendar.component(.year, from: holiday.start))", holiday.start, 112, tr("Sign up for summer camp"), about, tr("Summer camp is settled"), tr("No camp this summer")))
            }
            if holiday.status == .decided || holiday.status == .booked {
                out.append(make("ids", holiday.id.uuidString, holiday.start, 42, tr("Are the ID cards still valid?"), about, tr("The cards are fine"), tr("No cards needed")))
            }
        }
        // The summer holiday the app knows by itself asks the same, once a summer.
        for rest in looseBreaks where rest.start > now && !store.kidItems.isEmpty {
            let days = (calendar.dateComponents([.day], from: rest.start, to: rest.end).day ?? 0) + 1
            guard days > 28 else { continue }
            out.append(make("camp", "\(calendar.component(.year, from: rest.start))", rest.start, 112, tr("Sign up for summer camp"),
                            "\(rest.name), \(relative(rest.start))", tr("Summer camp is settled"), tr("No camp this summer")))
        }
        return out
    }

    /// Everything still to arrange, the soonest to do first. Done and thrown aside are left out.
    public var thoughts: [Thought] {
        let thinking = store.thinking
        return everyThought.filter { !thinking.done.contains($0.id) && !thinking.skipped.contains($0.id) }
    }

    /// What was arranged or thrown aside, for as long as the day it is about is still ahead.
    public var settledThoughts: [Thought] {
        let thinking = store.thinking
        return everyThought.filter { thinking.done.contains($0.id) || thinking.skipped.contains($0.id) }
    }

    private var everyThought: [Thought] {
        let thinking = store.thinking, far = calendar.date(byAdding: .day, value: Think.horizon, to: day0) ?? day0
        var all: [Thought] = []
        for event in upcoming(family) {
            let fixed = ruled(event)
            all += fixed
            guard fixed.isEmpty, thinking.guesses, let ideas = thinking.ideas[ideaKey(event)] else { continue }
            for (n, idea) in ideas.prefix(2).enumerated() {
                all.append(make(Think.model, "\(event.id)|\(n)", event.start, min(30, max(0, idea.daysAhead)), idea.what,
                                "\(event.title), \(relative(event.start))", idea.done, idea.skip))
            }
        }
        all += yearly + holidayThoughts
        return all.filter { !thinking.off.contains($0.rule) && $0.due < far }
            .sorted { ($0.due, $0.date, $0.id) < ($1.due, $1.date, $1.id) }
    }
}
