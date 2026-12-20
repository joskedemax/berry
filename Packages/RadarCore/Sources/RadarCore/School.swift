import Foundation

// School: the holidays every school in Flanders has, and the dates of one school's own calendar.
// The holidays follow fixed rules, so the app can work them out without asking anybody.
// The school's own calendar comes as text (from a PDF) and is read for its dates.

// MARK: The school holidays of Flanders, by rule

public enum SchoolYear {
    private static func day(_ year: Int, _ month: Int, _ day: Int, _ calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    private static func add(_ days: Int, _ date: Date, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    /// The Monday of the week a day is in. Weeks run from Monday to Sunday.
    private static func monday(_ date: Date, _ calendar: Calendar) -> Date {
        add(-((calendar.component(.weekday, from: date) + 5) % 7), date, calendar)
    }

    /// Easter Sunday.
    public static func easter(_ year: Int, calendar: Calendar) -> Date {
        let a = year % 19, b = year / 100, c = year % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31, dayOfMonth = (h + l - 7 * m + 114) % 31 + 1
        return day(year, month, dayOfMonth, calendar)
    }

    /// The five holidays of the school year that starts in September of this year.
    public static func flanders(startingIn year: Int, calendar: Calendar = .current) -> [SchoolBreak] {
        var out: [SchoolBreak] = []
        func put(_ name: String, _ start: Date, _ days: Int) { out.append(SchoolBreak(name: name, start: start, end: add(days - 1, start, calendar))) }

        // Autumn: the week with 1 November in it. When that is a Sunday, the week after.
        let saints = day(year, 11, 1, calendar)
        put("Herfstvakantie", calendar.component(.weekday, from: saints) == 1 ? add(1, saints, calendar) : monday(saints, calendar), 7)

        // Christmas: two weeks from the Monday of the week with 25 December. On a weekend, the Monday after.
        let christmas = day(year, 12, 25, calendar), weekday = calendar.component(.weekday, from: christmas)
        put("Kerstvakantie", weekday == 7 ? add(2, christmas, calendar) : weekday == 1 ? add(1, christmas, calendar) : monday(christmas, calendar), 14)

        // Carnival: the seventh Monday before Easter.
        let easter = easter(year + 1, calendar: calendar)
        put("Krokusvakantie", add(-48, easter, calendar), 7)

        // Easter: two weeks from the first Monday of April. With Easter in March, from Easter Monday.
        // With Easter after 15 April, from the second Monday before it until Easter Monday.
        if calendar.component(.month, from: easter) == 3 {
            put("Paasvakantie", add(1, easter, calendar), 14)
        } else if calendar.component(.day, from: easter) > 15 {
            put("Paasvakantie", add(-13, easter, calendar), 15)
        } else {
            let first = day(year + 1, 4, 1, calendar)
            put("Paasvakantie", add((9 - calendar.component(.weekday, from: first)) % 7, first, calendar), 14)
        }

        put("Zomervakantie", day(year + 1, 7, 1, calendar), 62)
        return out
    }

    // MARK: The school holidays of anywhere else, as a public list of holidays answers them

    /// A name in every language the list has it in.
    private struct Name: Decodable {
        var language: String?
        var text: String
    }

    /// The name in the first of the languages it has, else in English, else as it comes.
    private static func pick(_ names: [Name], _ languages: [String]) -> String {
        for wanted in languages + ["EN"] {
            if let hit = names.first(where: { $0.language?.uppercased() == wanted.uppercased() && !$0.text.isEmpty }) { return hit.text }
        }
        return names.first { !$0.text.isEmpty }?.text ?? ""
    }

    private struct Found: Decodable {
        struct Part: Decodable { var code: String }
        var startDate: String
        var endDate: String
        var name: [Name]
        var nationwide: Bool?
        var subdivisions: [Part]?
        var groups: [Part]?

        var regions: [String] { (subdivisions ?? []).map(\.code) }
        var kinds: [String] { (groups ?? []).map(\.code) }

        /// Whether it counts for a place: "region|kind", either of them empty. No place at all: everything counts.
        func counts(for place: String) -> Bool {
            let parts = place.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            let region = parts.first ?? "", kind = parts.count > 1 ? parts[1] : ""
            if nationwide == true || (region.isEmpty && kind.isEmpty) { return true }
            // A kind of school of the whole country: the French community, the north.
            if region.isEmpty { return kinds.contains(kind) }
            // What holds for a region holds for every part of it.
            guard regions.contains(where: { $0 == region || region.hasPrefix($0 + "-") }) else { return false }
            return kinds.isEmpty || kind.isEmpty || kinds.contains(kind)
        }
    }

    /// What a public list of holidays answered, as the school holidays of one place. Nothing, when it does not
    /// look like a list of them or has none for that place.
    public static func found(in data: Data, for place: String = "", languages: [String] = [], calendar: Calendar = .current) -> [SchoolBreak]? {
        guard let list = try? JSONDecoder().decode([Found].self, from: data) else { return nil }
        func day(_ text: String) -> Date? {
            let parts = text.prefix(10).split(separator: "-").compactMap { Int($0) }
            return parts.count == 3 ? calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) : nil
        }
        var breaks: [SchoolBreak] = []
        for one in list where one.counts(for: place) {
            let name = pick(one.name, languages)
            // A summer holiday is over three months long in some countries. Longer than four is a mistake in the list.
            guard let start = day(one.startDate), let end = day(one.endDate), !name.isEmpty, end >= start, end.timeIntervalSince(start) < 125 * 86400 else { continue }
            // The same holiday with other days, for older or younger children: the days they all have off count.
            // A school run that is shown and does not happen does less harm than one that is left out.
            if let k = breaks.firstIndex(where: { $0.name == name && $0.start <= end && start <= $0.end }) {
                breaks[k] = SchoolBreak(name: name, start: max(breaks[k].start, start), end: min(breaks[k].end, end))
            } else {
                breaks.append(SchoolBreak(name: name, start: start, end: end))
            }
        }
        return breaks.isEmpty ? nil : breaks.sorted { $0.start < $1.start }
    }

    /// The countries the list has school holidays to come for, as it stood in December 2026. Others have none there yet.
    public static let countries = ["AD", "AT", "BE", "CH", "CZ", "DE", "EE", "FR", "LI", "LT", "LU", "NL", "PL", "PT", "SK", "ZA"]

    /// The places of a country that have school holidays of their own: its regions, or the kinds of school it
    /// has, read from what the list answers for its holidays, its regions and its kinds of school.
    /// None: one calendar for the whole country. Nothing: it does not look like an answer.
    public static func places(holidays: Data, regions: Data, kinds: Data, languages: [String] = []) -> [SchoolPlace]? {
        struct Region: Decodable {
            var code: String
            var name: [Name]
            var children: [Region]?
        }
        struct Kind: Decodable {
            var code: String
            var name: [Name]
        }
        let decoder = JSONDecoder()
        guard let list = try? decoder.decode([Found].self, from: holidays) else { return nil }
        var names: [String: String] = [:], parent: [String: String] = [:]
        func walk(_ region: Region, _ above: String?) {
            names[region.code] = pick(region.name, languages)
            parent[region.code] = above
            for child in region.children ?? [] { walk(child, region.code) }
        }
        for region in (try? decoder.decode([Region].self, from: regions)) ?? [] { walk(region, nil) }
        var kindNames: [String: String] = [:]
        for kind in (try? decoder.decode([Kind].self, from: kinds)) ?? [] { kindNames[kind.code] = pick(kind.name, languages) }

        // Kinds of school that are of no region split the whole country: the communities of Belgium, the Dutch regions.
        var whole: [String] = []
        for kind in list.flatMap(\.kinds) where !whole.contains(kind) && !names.keys.contains(where: { kind.hasPrefix($0 + "-") }) { whole.append(kind) }
        if !whole.isEmpty {
            return whole.map { SchoolPlace(code: "|" + $0, name: kindNames[$0] ?? $0) }.sorted { $0.name < $1.name }
        }
        // Otherwise every region the holidays name, with the kinds of school that have their own there.
        var units: [String: Set<String>] = [:]
        for one in list where one.nationwide != true {
            for region in one.regions { units[region, default: []].formUnion(one.kinds.isEmpty ? [""] : one.kinds) }
        }
        var out: [SchoolPlace] = []
        for (region, kinds) in units {
            // A region with parts that are named apart is picked by its parts.
            if units.keys.contains(where: { $0.hasPrefix(region + "-") }) { continue }
            let name = names[region] ?? region, above = parent[region].flatMap { names[$0] } ?? ""
            let own = kinds.subtracting([""])
            if own.isEmpty {
                out.append(SchoolPlace(code: region + "|", name: name, note: above))
            } else {
                for kind in own { out.append(SchoolPlace(code: region + "|" + kind, name: name, note: kindNames[kind] ?? above)) }
            }
        }
        return out.sorted { ($0.name, $0.note) < ($1.name, $1.note) }
    }

    /// What the app can work out by itself for a place, without asking anybody: Flanders, and nowhere else.
    public static func ruled(country: String, place: String, around now: Date, calendar: Calendar = .current) -> [SchoolBreak] {
        country == Settings.flanders.country && place == Settings.flanders.region ? flanders(around: now, calendar: calendar) : []
    }

    /// The year in which the school year of a day started.
    public static func start(of date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.year, from: date) - (calendar.component(.month, from: date) >= 9 ? 0 : 1)
    }

    /// What is left of this school year, and all of the next.
    public static func flanders(around now: Date, calendar: Calendar = .current) -> [SchoolBreak] {
        let year = start(of: now, calendar: calendar), today = calendar.startOfDay(for: now)
        return (flanders(startingIn: year, calendar: calendar) + flanders(startingIn: year + 1, calendar: calendar)).filter { $0.end >= today }
    }
}

// MARK: What the engine makes of it

extension RadarEngine {
    /// The school holidays the app knows by itself, when that is switched on.
    public var breaks: [SchoolBreak] { store.settings.schoolHolidays ? store.schoolBreaks : [] }

    /// School holidays that are not in your own list of holidays.
    public var looseBreaks: [SchoolBreak] {
        breaks.filter { rest in !store.holidays.contains { calendar.startOfDay(for: $0.start) <= endOfDay(rest.end) && rest.start <= endOfDay($0.end) } }
    }

    /// The school holidays of the coming year you could start planning, soonest first.
    public var schoolSuggestions: [SchoolBreak] {
        let far = calendar.date(byAdding: .day, value: 400, to: now) ?? now
        return looseBreaks.filter { endOfDay($0.end) >= now && $0.start < far }.sorted { $0.start < $1.start }
    }

    /// The dates of the school's own calendar, as events. A holiday the app already knows is left out.
    public var schoolEvents: [CalEvent] {
        let known = breaks
        return store.schoolDates.filter(\.on).compactMap { date in
            let days = (calendar.dateComponents([.day], from: date.start, to: date.end).day ?? 0) + 1
            if days >= 4, known.contains(where: { $0.start <= endOfDay(date.end) && date.start <= endOfDay($0.end) }) { return nil }
            let after = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date.end)) ?? date.end
            return CalEvent(id: "school|\(date.id)", title: date.title, start: date.start, end: after, isAllDay: true, calendarID: CalEvent.school)
        }
    }

    /// Everything that counts as family: the family calendars and the school's own dates.
    public var family: [CalEvent] {
        events.filter { store.settings.familyCalendarIDs.contains($0.calendarID) } + schoolEvents
    }
}

// MARK: Reading a school calendar

public enum SchoolPaper {
    private static let monthNumbers: [String: Int] = [
        "januari": 1, "january": 1, "jan": 1, "februari": 2, "february": 2, "feb": 2, "maart": 3, "march": 3, "mrt": 3, "mar": 3,
        "april": 4, "apr": 4, "mei": 5, "may": 5, "juni": 6, "june": 6, "jun": 6, "juli": 7, "july": 7, "jul": 7,
        "augustus": 8, "august": 8, "aug": 8, "september": 9, "sept": 9, "sep": 9, "oktober": 10, "october": 10, "okt": 10, "oct": 10,
        "november": 11, "nov": 11, "december": 12, "dec": 12,
    ]
    private static let letter = "[a-zà-ÿ]"
    private static let month = "(?<!\(letter))(" + monthNumbers.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")\\.?(?!\(letter))"
    private static let dayNumber = "(?<![\\d/.,:])(\\d{1,2})(?:ste|de|st|nd|rd|th|e)?(?![\\d/.:])"
    private static let link = "\\s*(-|tot en met|t\\.e\\.m\\.|t/m|tem|tot|until|through|to|en|and|&|\\+)\\s*"
    private static let numeric = "(?<![\\d/.,:])(\\d{1,2})/(\\d{1,2})(?:/(\\d{4}|\\d{2}))?(?![\\d/])"
    private static let dotted = "(?<![\\d/.,:-])(\\d{1,2})[.-](\\d{1,2})[.-](20\\d\\d)(?!\\d)"
    private static let weekdays = "maandag|dinsdag|woensdag|donderdag|vrijdag|zaterdag|zondag|monday|tuesday|wednesday|thursday|friday|saturday|sunday"
        + "|mon|tue|wed|thu|fri|sat|sun|ma|di|wo|do|vr|za|zo"
    private static let free = "vrij|verlof|vakantie|geen school|no school|studiedag|holiday|feestdag|wapenstilstand|hemelvaart|pinkster|paasmaandag|allerheiligen|dag van de arbeid"

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // The patterns are fixed, so they always compile.
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    private static let rangeWords = regex(dayNumber + "(?:\\s+" + month + ")?(?:\\s+(20\\d\\d))?" + link + dayNumber + "\\s+" + month + "(?:\\s+(20\\d\\d))?")
    private static let rangeNumbers = regex(numeric + link + numeric)
    private static let rangeShort = regex("(?<![\\d/.,:-])(\\d{1,2})\\s*-\\s*(\\d{1,2})/(\\d{1,2})(?:/(\\d{4}|\\d{2}))?(?![\\d/])")
    private static let oneWords = regex(dayNumber + "\\s+" + month + "(?:\\s+(20\\d\\d))?")
    private static let oneNumbers = regex(numeric + "(?!\\s*(?:u|uur|h)\\b)")
    private static let oneDotted = regex(dotted)
    private static let weekdayBefore = regex("(?<!\(letter))(?:\(weekdays))\\.?,?\\s+(?=\\d)")
    private static let weekdayAfter = regex("(?<=\\d)\\s+(?:ma|di|wo|do|vr|za|zo)\\.?(?=\\s|$)")
    private static let heading = regex("^[^\\p{L}\\d]*" + month + "(?:\\s+(20\\d\\d))?[^\\p{L}\\d]*$")
    private static let gridLine = regex("^[^\\p{L}\\d]*(\\d{1,2})(?![\\d/.:])[\\s.:)\\-]*(\\p{L}.*)$")
    private static let schoolYear = regex("(20\\d\\d)\\s*[-/]\\s*(?:20)?(\\d\\d)(?!\\d)")
    private static let before = regex("(?:\\b(?:van|vanaf|op|from|on|tot)\\s*)?\u{1}")
    private static let freeWords = regex(free)

    /// Every date in the text, with what stands beside it. Soonest first.
    public static func dates(in text: String, today: Date = Date(), calendar: Calendar = .current) -> [SchoolDate] {
        let clean = text.replacingOccurrences(of: "[–—‐−]", with: "-", options: .regularExpression)
            .replacingOccurrences(of: "[\\t\u{00A0}]", with: " ", options: .regularExpression)
        // Which school year it is about: the one it names, else the one that runs now.
        var first = SchoolYear.start(of: today, calendar: calendar)
        let whole = NSRange(clean.startIndex..., in: clean)
        for match in schoolYear.matches(in: clean, range: whole) {
            let a = Int((clean as NSString).substring(with: match.range(at: 1))) ?? 0, b = Int((clean as NSString).substring(with: match.range(at: 2))) ?? -1
            if (a + 1) % 100 == b { first = a; break }
        }

        func date(_ day: Int, _ month: Int, _ year: Int) -> Date? {
            guard (1...12).contains(month), (1...31).contains(day), let made = calendar.date(from: DateComponents(year: year, month: month, day: day)),
                  calendar.component(.day, from: made) == day else { return nil }
            return made
        }
        func usual(_ month: Int) -> Int { month >= 8 ? first : first + 1 }
        func full(_ year: Int?) -> Int? { year.map { $0 < 100 ? 2000 + $0 : $0 } }

        var found: [SchoolDate] = [], seen = Set<String>()
        /// Dates that stood alone on their line and wait for the words that follow.
        var waiting: [(Date, Date)] = []
        var context: (month: Int, year: Int)?

        func keep(_ title: String, _ start: Date, _ end: Date) {
            var words = title.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: " :-,;|.•*·=>"))
            if words.hasPrefix("("), words.hasSuffix(")"), words.count > 2 { words = String(words.dropFirst().dropLast()) }
            if words.count > 64 { words = String(words.prefix(64)).replacingOccurrences(of: "\\s+\\S*$", with: "", options: .regularExpression) }
            guard words.range(of: "\\p{L}{2}", options: .regularExpression) != nil else { return }
            let isFree = freeWords.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)) != nil
            let one = SchoolDate(title: words, start: start, end: end, free: isFree)
            if seen.insert(one.id).inserted { found.append(one) }
        }

        for raw in clean.components(separatedBy: .newlines) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            line = weekdayBefore.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "")
            line = weekdayAfter.stringByReplacingMatches(in: line, range: NSRange(line.startIndex..., in: line), withTemplate: "")
            let ns = line as NSString, all = NSRange(location: 0, length: ns.length)

            // A line with only a month on it: the days below belong to it.
            if let match = heading.firstMatch(in: line, range: all), let number = monthNumbers[ns.substring(with: match.range(at: 1)).lowercased()] {
                let year = match.range(at: 2).location == NSNotFound ? nil : Int(ns.substring(with: match.range(at: 2)))
                context = (number, year ?? usual(number))
                continue
            }

            var spans: [(range: NSRange, start: Date, end: Date)] = []
            func taken(_ range: NSRange) -> Bool { spans.contains { NSIntersectionRange($0.range, range).length > 0 } }
            func text(_ match: NSTextCheckingResult, _ n: Int) -> String? {
                match.range(at: n).location == NSNotFound ? nil : ns.substring(with: match.range(at: n))
            }
            func number(_ match: NSTextCheckingResult, _ n: Int) -> Int? { text(match, n).flatMap { Int($0) } }
            func monthOf(_ match: NSTextCheckingResult, _ n: Int) -> Int? { text(match, n).flatMap { monthNumbers[$0.lowercased()] } }

            /// Two days that belong together: a stretch, or with "and" between them two days of their own.
            func pair(_ range: NSRange, _ d1: Int, _ m1: Int, _ y1: Int?, _ link: String, _ d2: Int, _ m2: Int, _ y2: Int?) {
                var year1 = y1 ?? usual(m1), year2 = y2 ?? usual(m2)
                if y1 == nil, let y2 { year1 = m1 > m2 ? y2 - 1 : y2 }
                if y2 == nil, let y1 { year2 = m2 < m1 ? y1 + 1 : y1 }
                guard let start = date(d1, m1, year1), var end = date(d2, m2, year2) else { return }
                if end < start, let later = date(d2, m2, year2 + 1) { end = later }
                let days = calendar.dateComponents([.day], from: start, to: end).day ?? -1
                guard days >= 0 else { return }
                let loose = ["en", "and", "&", "+"].contains(link.lowercased())
                if loose && days != 1 {
                    spans.append((range, start, start))
                    spans.append((NSRange(location: range.location + range.length, length: 0), end, end))
                } else if days <= 75 {
                    spans.append((range, start, end))       // longer than that is a school year, not a date
                }
            }

            for match in rangeWords.matches(in: line, range: all) where !taken(match.range) {
                guard let d1 = number(match, 1), let d2 = number(match, 5), let m2 = monthOf(match, 6) else { continue }
                pair(match.range, d1, monthOf(match, 2) ?? m2, number(match, 3), text(match, 4) ?? "-", d2, m2, number(match, 7))
            }
            for match in rangeNumbers.matches(in: line, range: all) where !taken(match.range) {
                guard let d1 = number(match, 1), let m1 = number(match, 2), let d2 = number(match, 5), let m2 = number(match, 6) else { continue }
                pair(match.range, d1, m1, full(number(match, 3)), text(match, 4) ?? "-", d2, m2, full(number(match, 7)))
            }
            for match in rangeShort.matches(in: line, range: all) where !taken(match.range) {
                guard let d1 = number(match, 1), let d2 = number(match, 2), let m = number(match, 3) else { continue }
                pair(match.range, d1, m, full(number(match, 4)), "-", d2, m, full(number(match, 4)))
            }
            for match in oneWords.matches(in: line, range: all) where !taken(match.range) {
                guard let d = number(match, 1), let m = monthOf(match, 2), let made = date(d, m, number(match, 3) ?? usual(m)) else { continue }
                spans.append((match.range, made, made))
            }
            for match in oneDotted.matches(in: line, range: all) where !taken(match.range) {
                guard let d = number(match, 1), let m = number(match, 2), let y = number(match, 3), let made = date(d, m, y) else { continue }
                spans.append((match.range, made, made))
            }
            for match in oneNumbers.matches(in: line, range: all) where !taken(match.range) {
                guard let d = number(match, 1), let m = number(match, 2), let made = date(d, m, full(number(match, 3)) ?? usual(m)) else { continue }
                spans.append((match.range, made, made))
            }

            if spans.isEmpty {
                // A day number under a month, as in a calendar that goes month by month.
                if let context, let match = gridLine.firstMatch(in: line, range: all), let d = number(match, 1),
                   let made = date(d, context.month, context.year), let words = text(match, 2) {
                    keep(words, made, made)
                    waiting = []
                } else if !waiting.isEmpty, line.count <= 80 {
                    let (start, end) = waiting.removeFirst()
                    keep(line, start, end)
                }
                continue
            }

            // Two columns on one line: each date has its own words behind it.
            let real = spans.filter { $0.range.length > 0 }.sorted { $0.range.location < $1.range.location }
            if real.count >= 2, real.count == spans.count,
               ns.substring(to: real[0].range.location).range(of: "\\p{L}{2}", options: .regularExpression) == nil {
                let parts = real.enumerated().map { n, span -> String in
                    let from = span.range.location + span.range.length, to = n + 1 < real.count ? real[n + 1].range.location : ns.length
                    return ns.substring(with: NSRange(location: from, length: max(0, to - from)))
                }
                if parts.allSatisfy({ $0.range(of: "\\p{L}{2}", options: .regularExpression) != nil }) {
                    waiting = []
                    for (span, words) in zip(real, parts) { keep(words, span.start, span.end) }
                    continue
                }
            }

            // What is left of the line once the dates are out of it.
            let marked = NSMutableString(string: line)
            for span in spans.sorted(by: { $0.range.location > $1.range.location }) where span.range.length > 0 {
                marked.replaceCharacters(in: span.range, with: "\u{1}")
            }
            var words = before.stringByReplacingMatches(in: marked as String, range: NSRange(location: 0, length: marked.length), withTemplate: " ")
            words = words.replacingOccurrences(of: "\\s+(?:van|vanaf|op|tot|en)\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
            let hasWords = words.range(of: "\\p{L}{2}", options: .regularExpression) != nil
            if hasWords {
                waiting = []
                for span in spans { keep(words, span.start, span.end) }
            } else {
                waiting += spans.map { ($0.start, $0.end) }
            }
        }
        return Array(found.sorted { ($0.start, $0.title) < ($1.start, $1.title) }.prefix(300))
    }
}
