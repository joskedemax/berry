import Foundation

// What leaves the app, and only when you send it yourself: a few words for your partner, ready in
// WhatsApp, and a question for Claude with what Berry knows around it. Nothing here sends anything.
// It writes the words, and the link that carries them into the other app, where you read them first.

public enum Reach {
    /// The language of what you send to your partner.
    public enum Tongue: String, Sendable {
        case english, dutch

        /// Dutch when the phone knows Dutch at all, English otherwise.
        public static func of(_ preferred: [String]) -> Tongue {
            preferred.contains { $0.lowercased().hasPrefix("nl") } ? .dutch : .english
        }

        var locale: Locale { Locale(identifier: self == .dutch ? "nl_BE" : "en_GB") }
    }

    static func day(_ date: Date, _ tongue: Tongue, _ calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(locale: tongue.locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide))
    }

    private static func name(_ clash: Conflict) -> String {
        let title = clash.title.replacingOccurrences(of: ": ", with: ", ")
        return clash.kind == .schoolHoliday && title.hasPrefix("During ") ? String(title.dropFirst(7)) : title
    }

    private static func away(_ trip: Trip, _ tongue: Tongue, _ calendar: Calendar) -> String {
        let first = day(trip.start, tongue, calendar), last = day(trip.end.addingTimeInterval(-1), tongue, calendar)
        switch tongue {
        case .english: return first == last ? "on \(first)" : "\(first) to \(last)"
        case .dutch: return first == last ? "op \(first)" : "van \(first) tot en met \(last)"
        }
    }

    // MARK: Words for your partner

    /// A trip, told: when you are away and what it runs into.
    public static func word(about trip: Trip, clashes: [Conflict], in tongue: Tongue, calendar: Calendar = .current) -> String {
        let open = clashes.filter { !$0.handled && $0.kind != .schoolHoliday }
        let breaks = clashes.filter { $0.kind == .schoolHoliday }.map(name)
        let when = away(trip, tongue, calendar)
        func list() -> String { open.map { "- \(name($0)) (\(day($0.date, tongue, calendar)))" }.joined(separator: "\n") }
        switch tongue {
        case .english:
            var text = "I'm away for \(trip.title), \(when)."
            if !breaks.isEmpty { text += " That is during \(breaks.joined(separator: " and "))." }
            if open.isEmpty { return text + " Does that work for you?" }
            if open.count == 1 {
                return text + " It clashes with \(name(open[0])) on \(day(open[0].date, tongue, calendar)). Can you take that, or shall we find something else?"
            }
            return text + " It clashes with:\n\(list())\nCan you take those, or shall we find something else?"
        case .dutch:
            var text = "Ik ben weg voor \(trip.title), \(when)."
            if !breaks.isEmpty { text += " Dat is tijdens \(breaks.joined(separator: " en "))." }
            if open.isEmpty { return text + " Past dat voor jou?" }
            if open.count == 1 {
                return text + " Dat valt samen met \(name(open[0])) op \(day(open[0].date, tongue, calendar)). Kan jij dat opvangen, of zoeken we iets anders?"
            }
            return text + " Dat valt samen met:\n\(list())\nKan jij die opvangen, of zoeken we iets anders?"
        }
    }

    /// One thing a trip runs into: who does it, or is it fine without you.
    public static func word(about clash: Conflict, during trip: Trip, in tongue: Tongue, calendar: Calendar = .current) -> String {
        let what = name(clash), on = day(clash.date, tongue, calendar), when = away(trip, tongue, calendar)
        switch (clash.kind, tongue) {
        case (.kidDuty, .english): return "I'm away on \(on) (\(trip.title)). Can you do \(what) that day, or shall we ask someone?"
        case (.kidDuty, .dutch): return "Ik ben weg op \(on) (\(trip.title)). Kan jij \(what) dan doen, of vragen we iemand?"
        case (.familyEvent, .english): return "\(what) on \(on) is while I'm away (\(trip.title)). Are you fine going without me, or shall we move it?"
        case (.familyEvent, .dutch): return "\(what) op \(on) valt terwijl ik weg ben (\(trip.title)). Is het oké dat je zonder mij gaat, of verzetten we het?"
        case (.schoolHoliday, .english): return "I'm away during \(what) (\(trip.title), \(when)). Shall we look at how to cover those days?"
        case (.schoolHoliday, .dutch): return "Ik ben weg tijdens \(what) (\(trip.title), \(when)). Bekijken we samen hoe we die dagen opvangen?"
        }
    }

    // MARK: A question for Claude

    /// One thing on the radar, and what Berry knows around it.
    public struct Matter: Sendable {
        public var what: String
        public var about: String
        /// A rule of `Think`, or "plan", "book" or "cover".
        public var kind: String
        public var today: Date
        public var partner: String
        public var kids: [String]
        /// What is planned in the days ahead, one line each.
        public var planned: [String]
        /// What else still needs you, one line each.
        public var open: [String]

        public init(what: String, about: String, kind: String, today: Date, partner: String = "", kids: [String] = [], planned: [String] = [], open: [String] = []) {
            self.what = what
            self.about = about
            self.kind = kind
            self.today = today
            self.partner = partner
            self.kids = kids
            self.planned = planned
            self.open = open
        }
    }

    /// What you want from Claude, by the kind of thing it is.
    static let asks: [String: String] = [
        "plan": "Help me plan it: where we could go, roughly what it costs, and what to book first.",
        "book": "Help me book it: what to book first, and what to compare.",
        "cover": "Help me find a way to cover it: the options, and a message I can send to ask someone.",
        "present": "Help me pick a present. Ask who it is for and what they like, then give me a few ideas I can still get in time.",
        "birthday": "Help me plan it: invitations, a treat for school, and what to arrange by when.",
        "sitter": "Help me arrange a babysitter, and write a short message I can send to ask one.",
        "daycare": "Help me work out who can be home that day, or where the kids can go.",
        "pack": "Make me a packing list for it.",
        "outfit": "Help me check what has to be ready: the outfit, the bag, and what to bring.",
        "school": "Write a short note to school about it.",
        "guests": "Help me plan what to cook, and make a shopping list.",
        "camp": "Help me find and compare summer camps, and tell me when sign-up opens.",
        "ids": "Tell me how to check and renew ID cards and Kids-IDs in Belgium, and how long it takes.",
        "seasons": "Make me a short list of what to check and buy.",
        "feasts": "Help me plan it: presents, food, and what to arrange by when.",
        "partner": "Give me a few ideas that are more than flowers, and help me arrange one.",
        "schoolyear": "Make me a checklist for it.",
        "signup": "Help me list what to sign up for, and when sign-up opens.",
    ]

    /// The question, written so Claude can start without Berry: the thing, what you want, and what is around it.
    public static func question(_ matter: Matter, calendar: Calendar = .current) -> String {
        let today = matter.today.formatted(Date.FormatStyle(locale: Tongue.english.locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide).year())
        var lines = ["This is from Berry, the planner I keep for our family. Help me with one thing on it.", ""]
        lines.append("The thing: \(matter.what) (\(matter.about)).")
        lines.append("What I want: " + (asks[matter.kind] ?? "Help me get this done: break it into steps, and do what you can now."))
        lines.append("")
        var home = "Today is \(today)."
        if !matter.partner.isEmpty { home += " My partner is \(matter.partner)." }
        if matter.kids.count == 1 { home += " Our kid is \(matter.kids[0])." }
        if matter.kids.count > 1 { home += " Our kids are \(matter.kids.dropLast().joined(separator: ", ")) and \(matter.kids[matter.kids.count - 1])." }
        lines.append(home)
        func some(_ title: String, _ all: [String], _ most: Int) {
            guard !all.isEmpty else { return }
            lines.append("")
            lines.append(title)
            lines += all.prefix(most).map { "- " + $0 }
            if all.count > most { lines.append("- and \(all.count - most) more") }
        }
        some("Planned in the days ahead:", matter.planned, 10)
        some("Also still open in Berry:", matter.open, 12)
        lines.append("")
        lines.append("Ask me first what you need to know, then help me get it done.")
        return lines.joined(separator: "\n")
    }

    // MARK: The links that carry them

    private static func link(_ base: String, _ key: String, _ value: String) -> URL? {
        var safe = CharacterSet.alphanumerics
        safe.insert(charactersIn: "-._~")
        guard let words = value.addingPercentEncoding(withAllowedCharacters: safe) else { return nil }
        return URL(string: "\(base)?\(key)=\(words)")
    }

    /// Opens Claude on a new chat with the question in the box. It is not sent.
    public static func claude(_ question: String) -> URL? { link("https://claude.ai/new", "q", question) }

    /// A number the way WhatsApp wants it: digits only, with the country in front. One that starts
    /// with a single 0 is taken to be from `home`. Nothing usable gives an empty string.
    public static func number(_ written: String, home: String = "32") -> String {
        var digits = written.filter { $0.isASCII && $0.isNumber }
        if digits.hasPrefix("00") { digits.removeFirst(2) } else if digits.hasPrefix("0") { digits = home + digits.dropFirst() }
        return digits.count >= 8 ? digits : ""
    }

    /// Opens WhatsApp with the words ready: in the chat with that number, or with no number on the list of chats to pick one.
    public static func whatsapp(_ text: String, to written: String = "", home: String = "32") -> URL? {
        link("https://wa.me/" + number(written, home: home), "text", text)
    }
}
