import Foundation

/// One stretch of the coming year: a school holiday, something long in the calendar, or a plan of your own.
public struct YearSpan: Hashable, Identifiable, Sendable {
    public enum Kind: String, Sendable { case school, found, plan }

    public var id: String
    public var name: String
    public var kind: Kind
    /// Its first and its last day.
    public var first: Date
    public var last: Date
    /// Days from today to those. What is over counts as today, what is too far as the end of the year in sight.
    public var start: Int
    public var end: Int
    /// Days from today to its first day, also when that is over.
    public var away: Int
    /// A plan: the holiday it is.
    public var holiday: Holiday?
    /// A plan that is not settled: days from today to the day planning starts.
    public var planFrom: Int?
    /// A plan: the school holiday or calendar entry it lies in, and whether it is all of that.
    public var within: String?
    public var withinKind: Kind?
    public var fills = false
    /// A school holiday or calendar entry: something of yours is planned in it.
    public var planned = false
    /// Found in the calendar: as what.
    public var event: CalEvent?

    public var isPlan: Bool { kind == .plan }
    public var isOpen: Bool { holiday.map { !$0.status.isSettled } ?? false }
    public var days: Int { end - start + 1 }
    /// Where the sun rests on it.
    public var mid: Double { Double(start + end) / 2 }
}

/// The coming year as it lies on the dial.
public struct Year: Hashable, Sendable {
    /// How many days ahead are in sight.
    public static let far = 365

    public var spans: [YearSpan] = []

    /// What the sun rests on: every plan, and every stretch nothing is planned in yet.
    public var stops: [YearSpan] { spans.filter { $0.isPlan || !$0.planned }.sorted { $0.mid < $1.mid } }

    /// What is there on a day, counted from today: a plan before the stretch it lies in.
    public func on(_ day: Double) -> YearSpan? {
        func has(_ span: YearSpan) -> Bool { day >= Double(span.start) - 1.5 && day <= Double(span.end) + 1.5 }
        return spans.first { $0.isPlan && has($0) } ?? spans.first { !$0.isPlan && has($0) }
    }

    /// The stop a day is nearest to, when it is within reach of its edge.
    public func nearest(_ day: Double, reach: Double) -> YearSpan? {
        stops.filter { abs($0.mid - day) <= reach + Double($0.days) / 2 }.min { abs($0.mid - day) < abs($1.mid - day) }
    }
}

extension RadarEngine {
    /// Everything that stands in the coming year: school holidays, long things in the calendar, and your own plans.
    public var year: Year {
        func day(_ date: Date) -> Int { calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0 }
        func span(_ id: String, _ name: String, _ kind: YearSpan.Kind, _ first: Date, _ last: Date) -> YearSpan? {
            let a = day(first), b = day(last)
            guard b >= 0, a <= Year.far, b >= a else { return nil }
            return YearSpan(id: id, name: name, kind: kind, first: first, last: last, start: max(0, a), end: min(Year.far, b), away: a)
        }
        var given: [YearSpan] = breaks.compactMap { span($0.id, $0.name, .school, $0.start, $0.end) }
        for event in holidaySuggestions {
            guard var found = span("found|\(event.id)", event.title, .found, event.start, event.end.addingTimeInterval(-1)) else { continue }
            found.event = event
            given.append(found)
        }
        var plans: [YearSpan] = []
        for holiday in store.holidays {
            guard var plan = span("plan|\(holiday.id.uuidString)", holiday.name, .plan, holiday.start, holiday.end) else { continue }
            plan.holiday = holiday
            if !holiday.status.isSettled { plan.planFrom = day(planningStart(for: holiday)) }
            if let k = given.firstIndex(where: { $0.start <= plan.end && plan.start <= $0.end }) {
                given[k].planned = true
                plan.within = given[k].name
                plan.withinKind = given[k].kind
                plan.fills = day(given[k].first) == plan.away && day(given[k].last) == day(holiday.end)
            }
            plans.append(plan)
        }
        return Year(spans: (given + plans).sorted { ($0.start, $0.end) < ($1.start, $1.end) })
    }
}
