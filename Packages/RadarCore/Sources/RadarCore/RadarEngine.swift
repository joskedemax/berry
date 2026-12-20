import Foundation

/// All the thinking: which work events are trips, what they clash with,
/// which holidays need planning, and what the widget and notifications show.
public struct RadarEngine: Sendable {
    public var store: Store
    public var events: [CalEvent]
    public var now: Date
    public var calendar: Calendar

    public init(store: Store, events: [CalEvent], now: Date = Date(), calendar: Calendar = .current) {
        self.store = store
        self.events = events
        self.now = now
        self.calendar = calendar
    }

    var today: Date { calendar.startOfDay(for: now) }

    // MARK: Trips

    /// The last moment that still belongs to the event. All-day events end at 23:59:59.
    private func lastInstant(_ start: Date, _ end: Date) -> Date {
        max(start, end.addingTimeInterval(-1))
    }

    public func looksLikeTrip(_ event: CalEvent) -> Bool {
        let spansNight = calendar.startOfDay(for: event.start) != calendar.startOfDay(for: lastInstant(event.start, event.end))
        if spansNight { return true }
        let title = event.title.lowercased()
        return store.settings.tripKeywords.contains { !$0.isEmpty && title.contains($0.lowercased()) }
    }

    public func isTrip(_ event: CalEvent) -> Bool {
        guard store.settings.workCalendarIDs.contains(event.calendarID) else { return false }
        return store.tripStates[event.id]?.isTrip ?? looksLikeTrip(event)
    }

    /// Upcoming and ongoing trips, soonest first.
    public var trips: [Trip] {
        events.filter { $0.end > now && isTrip($0) }
            .sorted { $0.start < $1.start }
            .map { Trip(id: $0.id, title: $0.title, start: $0.start, end: $0.end, isAllDay: $0.isAllDay,
                        told: store.tripStates[$0.id]?.told ?? false) }
    }

    /// Long work events that were not picked up as trips, so they can be marked by hand.
    public var tripCandidates: [CalEvent] {
        events.filter {
            $0.end > now && store.settings.workCalendarIDs.contains($0.calendarID) && !isTrip($0)
                && ($0.isAllDay || $0.end.timeIntervalSince($0.start) >= 4 * 3600)
        }.sorted { $0.start < $1.start }
    }

    // MARK: Kids schedule

    public func isDuringHoliday(_ date: Date) -> Bool {
        store.holidays.contains { calendar.startOfDay(for: $0.start) <= date && date <= endOfDay($0.end) }
            || breaks.contains { $0.start <= date && date <= endOfDay($0.end) }
    }

    func endOfDay(_ date: Date) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!.addingTimeInterval(-1)
    }

    /// Every kids-schedule moment between two dates.
    public func occurrences(from: Date, to: Date) -> [KidOccurrence] {
        var result: [KidOccurrence] = []
        var day = calendar.startOfDay(for: from)
        while day <= to {
            let weekday = calendar.component(.weekday, from: day)
            for item in store.kidItems where item.weekday == weekday {
                guard let date = calendar.date(bySettingHour: item.hour, minute: item.minute, second: 0, of: day),
                      date >= from, date <= to else { continue }
                if item.pausedDuringHolidays && isDuringHoliday(date) { continue }
                result.append(KidOccurrence(item: item, date: date))
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result.sorted { $0.date < $1.date }
    }

    // MARK: Conflicts

    public func conflicts(for trip: Trip) -> [Conflict] {
        let handled = store.tripStates[trip.id]?.handled ?? []
        var result: [Conflict] = []
        func add(_ kind: Conflict.Kind, _ source: String, _ title: String, _ date: Date) {
            let key = "\(kind.rawValue)|\(source)|\(Int(date.timeIntervalSince1970))"
            result.append(Conflict(id: key, kind: kind, title: title, date: date, handled: handled.contains(key)))
        }
        for event in family where event.id != trip.id {
            if event.start < trip.end && trip.start < event.end {
                add(.familyEvent, event.id, event.title, max(event.start, trip.start))
            }
        }
        for occurrence in occurrences(from: trip.start, to: lastInstant(trip.start, trip.end))
            where occurrence.item.owner == .me || occurrence.item.fetcher == .me {
            add(.kidDuty, occurrence.item.id.uuidString, occurrence.item.label, occurrence.date)
        }
        for holiday in store.holidays where holiday.start < trip.end && trip.start <= endOfDay(holiday.end) {
            add(.schoolHoliday, holiday.id.uuidString, tr("During {1}", holiday.name), max(holiday.start, trip.start))
        }
        for rest in looseBreaks where rest.start < trip.end && trip.start <= endOfDay(rest.end) {
            add(.schoolHoliday, rest.id, tr("During {1}", rest.name), max(rest.start, trip.start))
        }
        return result.sorted { $0.date < $1.date }
    }

    // MARK: Radar

    public func daysUntil(_ date: Date) -> Int {
        calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0
    }

    public func relative(_ date: Date) -> String {
        let days = daysUntil(date)
        switch days {
        case ..<0: return tr("now")
        case 0: return tr("today")
        case 1: return tr("tomorrow")
        case 2..<21: return tr("in {1} days", days)
        default: return tr("in {1} weeks", days / 7)
        }
    }

    public func planningStart(for holiday: Holiday) -> Date {
        calendar.date(byAdding: .day, value: -7 * holiday.leadWeeks, to: calendar.startOfDay(for: holiday.start)) ?? holiday.start
    }

    /// Everything that needs a decision or a conversation, most pressing first.
    public var attention: [AttentionItem] {
        let partner = store.settings.partnerName.isEmpty ? tr("your partner") : store.settings.partnerName
        var items: [AttentionItem] = []
        for trip in trips {
            let days = daysUntil(trip.start)
            // Planning alone there is nobody to tell.
            if !trip.told, !store.settings.solo {
                items.append(AttentionItem(
                    id: "tell|\(trip.id)", kind: .tellPartner,
                    title: tr("Tell {1}: {2}", partner, trip.title),
                    detail: tr("Trip starts {1}", relative(trip.start)),
                    date: trip.start,
                    severity: days <= store.settings.tellLeadDays ? .urgent : .soon))
            }
            for conflict in conflicts(for: trip) where !conflict.handled {
                let what: String
                switch conflict.kind {
                case .familyEvent: what = tr("Clash: {1}", conflict.title)
                case .kidDuty: what = tr("Needs cover: {1}", conflict.title)
                case .schoolHoliday: what = tr("Away {1}", conflict.title.prefix(1).lowercased() + conflict.title.dropFirst())
                }
                items.append(AttentionItem(
                    id: "conflict|\(trip.id)|\(conflict.id)", kind: .conflict,
                    title: what,
                    detail: "\(trip.title), \(relative(conflict.date))",
                    date: conflict.date,
                    severity: daysUntil(conflict.date) <= 14 ? .urgent : .soon))
            }
        }
        for holiday in store.holidays where !holiday.status.isSettled && endOfDay(holiday.end) >= now {
            guard planningStart(for: holiday) <= now else { continue }
            let weeks = max(0, daysUntil(holiday.start) / 7)
            let late = weeks * 2 <= holiday.leadWeeks
            let open = holiday.status == .open
            items.append(AttentionItem(
                id: "holiday|\(holiday.id.uuidString)", kind: open ? .planHoliday : .bookHoliday,
                title: open ? tr("Plan {1}", holiday.name) : tr("Book {1}", holiday.name),
                detail: open ? tr("Starts {1}, nothing decided", relative(holiday.start)) : tr("Starts {1}, not booked yet", relative(holiday.start)),
                date: holiday.start,
                severity: late ? .urgent : .soon))
        }
        // What is to be arranged this week. Pressing when its day is here and the event is close.
        let week = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        for thought in thoughts where thought.due < week {
            items.append(AttentionItem(
                id: thought.id, kind: .think, title: thought.what, detail: thought.about, date: thought.date,
                severity: thought.due <= today && daysUntil(thought.date) <= 3 ? .urgent : .soon))
        }
        return items.sorted { ($0.severity, $0.date, $0.id) < ($1.severity, $1.date, $1.id) }
    }

    // MARK: Widget and notifications

    public func snapshot(days: Int = 14) -> Snapshot {
        let end = calendar.date(byAdding: .day, value: days, to: today) ?? today
        var schedule: [Snapshot.Entry] = []
        for occurrence in occurrences(from: today, to: end) {
            let item = occurrence.item
            schedule.append(Snapshot.Entry(date: occurrence.date, title: item.label, mine: item.owner == .me))
            // Picking up is a moment of its own.
            if let end = occurrence.end {
                schedule.append(Snapshot.Entry(date: end, title: tr("Pick up {1}", item.child.isEmpty ? item.title : item.child), mine: item.fetcher == .me))
            }
        }
        schedule.sort { $0.date < $1.date }
        return Snapshot(generated: now, schedule: schedule, attention: attention)
    }

    private func evening(of date: Date) -> Date {
        calendar.date(bySettingHour: 19, minute: 30, second: 0, of: date) ?? date
    }

    /// Reminders to hand to the system. They are rebuilt each time the app refreshes.
    public func notifications(days: Int = 14, limit: Int = 60) -> [PlannedNotification] {
        guard store.settings.notificationsEnabled else { return [] }
        var result: [PlannedNotification] = []
        let end = calendar.date(byAdding: .day, value: days, to: today) ?? today
        for occurrence in occurrences(from: now, to: end) where occurrence.item.owner == .me {
            let fire = occurrence.date.addingTimeInterval(-45 * 60)
            guard fire > now else { continue }
            let time = String(format: "%02d:%02d", occurrence.item.hour, occurrence.item.minute)
            result.append(PlannedNotification(id: "kid|\(occurrence.id)", fireDate: fire,
                                              title: occurrence.item.label, body: tr("At {1}. This one is yours.", time)))
        }
        // Half an hour before it ends, when picking up is yours. One that is going on now still counts.
        for occurrence in occurrences(from: today, to: end) where occurrence.item.fetcher == .me {
            guard let ends = occurrence.end, let at = occurrence.item.ends else { continue }
            let fire = ends.addingTimeInterval(-30 * 60)
            guard fire > now else { continue }
            let item = occurrence.item
            result.append(PlannedNotification(id: "pick|\(occurrence.id)", fireDate: fire,
                                              title: tr("Pick up {1}", item.child.isEmpty ? item.title : item.child),
                                              body: tr("{1} ends at {2}. This one is yours.", item.title.prefix(1).uppercased() + item.title.dropFirst(), KidItem.clock(at))))
        }
        // One nudge tonight (or tomorrow) for whatever is urgent on the radar.
        let urgent = attention.filter { $0.severity == .urgent }
        if let first = urgent.first {
            var fire = evening(of: now)
            if fire <= now { fire = evening(of: calendar.date(byAdding: .day, value: 1, to: now) ?? now) }
            let more = urgent.count > 1 ? tr(" (+{1} more)", urgent.count - 1) : ""
            result.append(PlannedNotification(id: "radar|urgent", fireDate: fire,
                                              title: first.title + more, body: first.detail))
        }
        // A nudge on the day planning for a holiday should start.
        for holiday in store.holidays where !holiday.status.isSettled {
            let fire = evening(of: planningStart(for: holiday))
            guard fire > now else { continue }
            result.append(PlannedNotification(id: "holiday|\(holiday.id.uuidString)", fireDate: fire,
                                              title: tr("Time to plan {1}", holiday.name),
                                              body: tr("It starts in {1} weeks and nothing is decided.", holiday.leadWeeks)))
        }
        return Array(result.sorted { $0.fireDate < $1.fireDate }.prefix(limit))
    }

    // MARK: Holiday suggestions

    /// Long all-day events in the family calendars that are not yet in the holiday list.
    public var holidaySuggestions: [CalEvent] {
        let known = breaks
        return family.filter { event in
            event.isAllDay && event.end > now
                && event.end.timeIntervalSince(event.start) >= 4 * 86400
                && !store.holidays.contains { calendar.isDate($0.start, inSameDayAs: event.start) }
                // A school holiday the app knows is offered as such, not twice.
                && !known.contains { $0.start <= event.end.addingTimeInterval(-1) && event.start <= endOfDay($0.end) }
        }.sorted { $0.start < $1.start }
    }
}
