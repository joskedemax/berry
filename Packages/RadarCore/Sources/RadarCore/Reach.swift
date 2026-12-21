import Foundation

// What leaves the app, and only when you send it yourself: a few words for your partner, ready in
// WhatsApp, and a question for Claude with what MindBerries knows around it. Nothing here sends anything.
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

    /// One thing on the radar, and what MindBerries knows around it.
    public struct Matter: Sendable {
        public var what: String
        public var about: String
        /// A rule of `Think`, or "plan", "book" or "cover".
        public var kind: String
        public var today: Date
        public var partner: String
        /// The country you live in, by its English name. Rules and papers differ from one to the next.
        public var country: String
        public var kids: [String]
        /// What is planned in the days ahead, one line each.
        public var planned: [String]
        /// What else still needs you, one line each.
        public var open: [String]

        public init(what: String, about: String, kind: String, today: Date, partner: String = "", country: String = "",
                    kids: [String] = [], planned: [String] = [], open: [String] = []) {
            self.what = what
            self.about = about
            self.kind = kind
            self.today = today
            self.partner = partner
            self.country = country
            self.kids = kids
            self.planned = planned
            self.open = open
        }
    }

    /// What you want from Claude, by the kind of thing it is.
    static let asks: [String: String] = [
        "plan": tr("Help me plan it: where we could go, roughly what it costs, and what to book first."),
        "book": tr("Help me book it: what to book first, and what to compare."),
        "cover": tr("Help me find a way to cover it: the options, and a message I can send to ask someone."),
        "present": tr("Help me pick a present. Ask who it is for and what they like, then give me a few ideas I can still get in time."),
        "birthday": tr("Help me plan it: invitations, a treat for school, and what to arrange by when."),
        "sitter": tr("Help me arrange a babysitter, and write a short message I can send to ask one."),
        "daycare": tr("Help me work out who can be home that day, or where the kids can go."),
        "pack": tr("Make me a packing list for it."),
        "outfit": tr("Help me check what has to be ready: the outfit, the bag, and what to bring."),
        "school": tr("Write a short note to school about it."),
        "guests": tr("Help me plan what to cook, and make a shopping list."),
        "camp": tr("Help me find and compare summer camps, and tell me when sign-up opens."),
        "ids": tr("Tell me how to check and renew our ID cards and passports, the kids' too, and how long it takes."),
        "seasons": tr("Make me a short list of what to check and buy."),
        "feasts": tr("Help me plan it: presents, food, and what to arrange by when."),
        "partner": tr("Give me a few ideas that are more than flowers, and help me arrange one."),
        "schoolyear": tr("Make me a checklist for it."),
        "signup": tr("Help me list what to sign up for, and when sign-up opens."),
    ]

    /// The question, written so Claude can start without MindBerries: the thing, what you want, and what is around it.
    public static func question(_ matter: Matter, calendar: Calendar = .current) -> String {
        let today = matter.today.formatted(Date.FormatStyle(locale: (Lang.dutch ? Tongue.dutch : Tongue.english).locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide).year())
        var lines = [tr("This is from MindBerries, the planner I keep for our family. Help me with one thing on it."), ""]
        lines.append(tr("The thing: {1} ({2}).", matter.what, matter.about))
        lines.append(tr("What I want: ") + (asks[matter.kind] ?? tr("Help me get this done: break it into steps, and do what you can now.")))
        lines.append("")
        var home = tr("Today is {1}.", today)
        if !matter.country.isEmpty { home += tr(" We live in {1}.", matter.country) }
        if !matter.partner.isEmpty { home += tr(" My partner is {1}.", matter.partner) }
        if matter.kids.count == 1 { home += tr(" Our kid is {1}.", matter.kids[0]) }
        if matter.kids.count > 1 { home += tr(" Our kids are {1} and {2}.", matter.kids.dropLast().joined(separator: ", "), matter.kids[matter.kids.count - 1]) }
        lines.append(home)
        func some(_ title: String, _ all: [String], _ most: Int) {
            guard !all.isEmpty else { return }
            lines.append("")
            lines.append(title)
            lines += all.prefix(most).map { "- " + $0 }
            if all.count > most { lines.append(tr("- and {1} more", all.count - most)) }
        }
        some(tr("Planned in the days ahead:"), matter.planned, 10)
        some(tr("Also still open in MindBerries:"), matter.open, 12)
        lines.append("")
        lines.append(tr("Ask me first what you need to know, then help me get it done."))
        return lines.joined(separator: "\n")
    }

    // MARK: The links that carry them

    /// A link that ends in the words, written so nothing in them is taken for part of the link.
    private static func carry(_ front: String, _ value: String) -> URL? {
        var safe = CharacterSet.alphanumerics
        safe.insert(charactersIn: "-._~")
        guard let words = value.addingPercentEncoding(withAllowedCharacters: safe) else { return nil }
        return URL(string: front + words)
    }

    /// Opens Claude on a new chat with the question in the box. It is not sent.
    public static func claude(_ question: String) -> URL? { carry("https://claude.ai/new?q=", question) }

    /// An assistant a question can go to.
    public struct Assistant: Identifiable, Hashable, Sendable {
        public var id: String
        public var name: String
        /// Where it opens. Nowhere: the phone asks which app gets the question.
        var base: String?
        /// The start of a link that puts the question in the box without sending it.
        var filled: String?

        /// It opens by itself.
        public var opens: Bool { base != nil }
        /// The question stands in the box when it opens. Otherwise it is copied, and you paste it.
        public var carries: Bool { filled != nil }
        /// What the dial calls it, and what pulling the cord does.
        public var ask: String { opens ? tr("Ask {1}", name) : tr("Ask an assistant") }
        public var note: String {
            carries ? tr("The question is ready, you send it") : opens ? tr("The question is copied, you paste it") : tr("Your phone asks which app")
        }
        /// What to open for a question. Nothing: there is no app to open.
        public func link(_ question: String) -> URL? {
            if let filled { return Reach.carry(filled, question) }
            return base.flatMap { URL(string: $0) }
        }
    }

    /// The assistants most people use. Only a link that is known to put the question in the box and leave
    /// the sending to you carries it. The others open on a new chat, with the question copied: some of
    /// their links send a question at once, and MindBerries sends nothing by itself.
    public static let assistants: [Assistant] = [
        Assistant(id: "claude", name: "Claude", base: "https://claude.ai/new", filled: "https://claude.ai/new?q="),
        Assistant(id: "chatgpt", name: "ChatGPT", base: "https://chatgpt.com/"),
        Assistant(id: "gemini", name: "Gemini", base: "https://gemini.google.com/app"),
        Assistant(id: "copilot", name: "Copilot", base: "https://copilot.microsoft.com/"),
        Assistant(id: "perplexity", name: "Perplexity", base: "https://www.perplexity.ai/"),
        Assistant(id: "grok", name: "Grok", base: "https://grok.com/"),
        Assistant(id: "lechat", name: "Le Chat", base: "https://chat.mistral.ai/chat"),
        Assistant(id: "other", name: tr("Another one")),
    ]

    public static func assistant(_ id: String) -> Assistant { assistants.first { $0.id == id } ?? assistants[0] }

    /// The number countries start with on the phone, for a number written without one.
    static let dial: [String: String] = [
        "AD": "376", "AT": "43", "AU": "61", "BE": "32", "BG": "359", "BR": "55", "CA": "1", "CH": "41", "CZ": "420", "DE": "49",
        "DK": "45", "EE": "372", "ES": "34", "FI": "358", "FR": "33", "GB": "44", "GR": "30", "HR": "385", "HU": "36", "IE": "353",
        "IN": "91", "IT": "39", "LI": "423", "LT": "370", "LU": "352", "LV": "371", "MC": "377", "MT": "356", "MX": "52", "NL": "31",
        "NO": "47", "NZ": "64", "PL": "48", "PT": "351", "RO": "40", "RS": "381", "SE": "46", "SI": "386", "SK": "421", "TR": "90",
        "US": "1", "ZA": "27",
    ]

    /// What a number of that country starts with, or nothing when MindBerries does not know the country.
    public static func home(_ country: String) -> String { dial[country.uppercased()] ?? "" }

    /// A number the way WhatsApp wants it: digits only, with the country in front. One that starts
    /// with a single 0 is taken to be from `home`. Nothing usable gives an empty string.
    public static func number(_ written: String, home: String = "") -> String {
        var digits = written.filter { $0.isASCII && $0.isNumber }
        if digits.hasPrefix("00") {
            digits.removeFirst(2)
        } else if digits.hasPrefix("0") {
            guard !home.isEmpty else { return "" }
            digits = home + digits.dropFirst()
        }
        return digits.count >= 8 ? digits : ""
    }

    /// Opens WhatsApp with the words ready: in the chat with that number, or with no number on the list of chats to pick one.
    public static func whatsapp(_ text: String, to written: String = "", home: String = "") -> URL? {
        carry("https://wa.me/" + number(written, home: home) + "?text=", text)
    }

    /// Opens Messages with the words ready, to that number when there is one. Messages takes a number as it is written at home.
    public static func messages(_ text: String, to written: String = "") -> URL? {
        let digits = written.filter { $0.isASCII && $0.isNumber }
        let number = digits.count >= 6 ? (written.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" : "") + digits : ""
        return carry("sms:\(number)&body=", text)
    }

    /// Opens Telegram with the words ready, on the list of chats to pick one.
    public static func telegram(_ text: String) -> URL? { carry("tg://msg?text=", text) }

    /// An app a few words for your partner can open in.
    public struct Messenger: Identifiable, Hashable, Sendable {
        public var id: String
        public var name: String
        /// What pulling the cord does.
        public var note: String

        /// What to open for the words. Nothing: the phone asks which app gets them.
        public func link(_ text: String, to written: String = "", home: String = "") -> URL? {
            switch id {
            case "whatsapp": return Reach.whatsapp(text, to: written, home: home)
            case "messages": return Reach.messages(text, to: written)
            case "telegram": return Reach.telegram(text)
            default: return nil
            }
        }
    }

    public static let messengers: [Messenger] = [
        Messenger(id: "whatsapp", name: "WhatsApp", note: tr("A draft in WhatsApp, you send it")),
        Messenger(id: "messages", name: tr("Messages"), note: tr("A draft in Messages, you send it")),
        Messenger(id: "telegram", name: "Telegram", note: tr("A draft in Telegram, you pick the chat")),
        Messenger(id: "other", name: tr("Another one"), note: tr("Your phone asks which app")),
    ]

    public static func messenger(_ id: String) -> Messenger { messengers.first { $0.id == id } ?? messengers[0] }
}
