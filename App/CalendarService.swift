import EventKit
import RadarCore

struct CalendarInfo: Identifiable, Hashable {
    var id: String
    var title: String
    var source: String
}

/// Reads the calendars that are already on the phone. It never writes to them.
final class CalendarService {
    private let eventStore = EKEventStore()

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    /// Nobody was asked yet.
    var unasked: Bool { EKEventStore.authorizationStatus(for: .event) == .notDetermined }

    func requestAccess() async -> Bool {
        (try? await eventStore.requestFullAccessToEvents()) ?? false
    }

    func calendars() -> [CalendarInfo] {
        guard hasAccess else { return [] }
        return eventStore.calendars(for: .event)
            .map { CalendarInfo(id: $0.calendarIdentifier, title: $0.title, source: $0.source.title) }
            .sorted { ($0.source, $0.title) < ($1.source, $1.title) }
    }

    /// Events in the chosen calendars from today until `months` ahead.
    func events(in calendarIDs: Set<String>, months: Int = 9) -> [CalEvent] {
        guard hasAccess else { return [] }
        let chosen = eventStore.calendars(for: .event).filter { calendarIDs.contains($0.calendarIdentifier) }
        guard !chosen.isEmpty else { return [] }
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .month, value: months, to: start) ?? start
        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: chosen)
        return eventStore.events(matching: predicate).compactMap { event in
            guard let start = event.startDate, let end = event.endDate, event.status != .canceled else { return nil }
            // Repeating events share one identifier, so the start time is part of the id.
            let id = "\(event.calendarItemIdentifier)|\(Int(start.timeIntervalSince1970))"
            return CalEvent(id: id, title: event.title ?? tr("Untitled"), start: start, end: end,
                            isAllDay: event.isAllDay, calendarID: event.calendar.calendarIdentifier)
        }
    }
}
