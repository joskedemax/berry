import EventKit
import RadarCore
import SwiftUI
import UserNotifications
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published var store: Store { didSet { if store != oldValue { storeChanged() } } }
    @Published private(set) var events: [CalEvent] = []
    @Published private(set) var calendars: [CalendarInfo] = []
    @Published private(set) var hasCalendarAccess = false
    /// A school calendar is being read, and what went wrong the last time, if anything.
    @Published private(set) var reading = false
    @Published private(set) var schoolNote = ""

    private let service = CalendarService()
    private var observer: NSObjectProtocol?

    init() {
        store = Demo.isOn ? Demo.store : Storage.loadStore()
    }

    var engine: RadarEngine { RadarEngine(store: store, events: events) }

    func start() async {
        if Demo.isOn { reloadEvents(); return }
        hasCalendarAccess = service.hasAccess
        if !hasCalendarAccess { hasCalendarAccess = await service.requestAccess() }
        if store.settings.notificationsEnabled {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.reloadEvents() }
            }
        }
        reloadEvents()
    }

    func reloadEvents() {
        // The widget may have taken care of something while the app was away.
        if !Demo.isOn, let saved = Storage.savedStore(), saved != store { store = saved }
        refreshSchool()
        if Demo.isOn { hasCalendarAccess = true; events = Demo.events; think(); demoWidget(); return }
        hasCalendarAccess = service.hasAccess
        calendars = service.calendars()
        let wanted = store.settings.workCalendarIDs.union(store.settings.familyCalendarIDs)
        events = service.events(in: wanted)
        publish()
        think()
    }

    // MARK: School

    /// Keeps the school holidays the app knows up to date, and lets go of school dates that are over.
    func refreshSchool() {
        let today = Calendar.current.startOfDay(for: Date())
        if store.schoolDates.contains(where: { $0.end < today }) { store.schoolDates.removeAll { $0.end < today } }
        guard store.settings.schoolHolidays else { return }
        let ruled = SchoolYear.flanders(around: Date())
        if store.schoolSource != "web" || !store.schoolBreaks.contains(where: { $0.end >= today }) {
            if store.schoolBreaks != ruled || store.schoolSource != "rules" {
                store.schoolBreaks = ruled
                store.schoolSource = "rules"
            }
        }
        searchSchool()
    }

    /// Looks the school holidays up on the web: once a month, and again within the hour when nobody answered.
    /// Until it answers, and whenever it does not, the rules stand.
    private var searching = false
    private var lastSearch: Date?
    private func searchSchool() {
        guard !searching, store.settings.schoolHolidays else { return }
        if store.schoolSource == "web", let checked = store.schoolChecked, Date().timeIntervalSince(checked) < 30 * 86400 { return }
        if let lastSearch, Date().timeIntervalSince(lastSearch) < 3600 { return }
        searching = true
        lastSearch = Date()
        Task {
            defer { searching = false }
            guard let found = await SchoolSearch.flanders() else { return }
            store.schoolBreaks = found
            store.schoolSource = "web"
            store.schoolChecked = Date()
        }
    }

    /// Reads a school calendar and keeps every date in it that is still to come, beside what was there.
    func readSchool(_ url: URL) async {
        reading = true
        schoolNote = ""
        defer { reading = false }
        guard let text = await SchoolReader.text(of: url) else { schoolNote = "Cannot open it"; return }
        let today = Calendar.current.startOfDay(for: Date())
        let all = SchoolPaper.dates(in: text), found = all.filter { $0.end >= today }
        guard !found.isEmpty else { schoolNote = all.isEmpty ? "No dates found" : "Only past dates"; return }
        let known = Set(store.schoolDates.map(\.id))
        store.schoolDates = (store.schoolDates + found.filter { !known.contains($0.id) }).sorted { ($0.start, $0.title) < ($1.start, $1.title) }
        store.schoolFile = url.lastPathComponent
    }

    /// Asks the phone's own model about events no rule knows, a few at a time, each one only once.
    private var thinking = false
    func think() {
        guard !thinking, store.thinking.guesses, Thinker.state == .ready else { return }
        let engine = engine, asked = Array(engine.unthought.prefix(6))
        guard !asked.isEmpty else { return }
        let kids = Array(Set(store.kidItems.map(\.child).filter { !$0.isEmpty })).sorted()
        thinking = true
        Task {
            for event in asked {
                guard let ideas = await Thinker.ideas(for: event, kids: kids) else { break }
                store.thinking.ideas[engine.ideaKey(event)] = ideas
            }
            thinking = false
        }
    }

    /// In the simulator the widget gets the example too, for a look at it on a Home Screen.
    private func demoWidget() {
        #if targetEnvironment(simulator)
        var snapshot = engine.snapshot()
        snapshot.rows = RadarBook(self).rows
        Storage.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    private func storeChanged() {
        if Demo.isOn { demoWidget(); return }
        Storage.save(store)
        let wanted = store.settings.workCalendarIDs.union(store.settings.familyCalendarIDs)
        if Set(events.map(\.calendarID)) != wanted { events = service.events(in: wanted) }
        publish()
    }

    /// Hands the current state to the widget and the notification centre.
    private func publish() {
        let engine = engine
        var snapshot = engine.snapshot()
        snapshot.rows = RadarBook(self).rows
        Storage.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()

        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        for planned in engine.notifications() {
            let content = UNMutableNotificationContent()
            content.title = planned.title
            content.body = planned.body
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: planned.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: planned.id, content: content, trigger: trigger))
        }
    }

    // MARK: Trip actions

    func setTold(_ told: Bool, trip id: String) {
        store.tripStates[id, default: TripState()].told = told
    }

    func setHandled(_ handled: Bool, conflict: Conflict, trip id: String) {
        if handled {
            store.tripStates[id, default: TripState()].handled.insert(conflict.id)
        } else {
            store.tripStates[id, default: TripState()].handled.remove(conflict.id)
        }
    }

    func setIsTrip(_ isTrip: Bool, event id: String) {
        store.tripStates[id, default: TripState()].isTrip = isTrip
    }

    /// A ready-made message about a trip, including what it clashes with.
    func message(for trip: Trip) -> String {
        let format = Date.FormatStyle().weekday(.wide).day().month(.wide)
        var text = "Heads-up: I'm away for work (\(trip.title)) from \(trip.start.formatted(format)) to \(trip.end.addingTimeInterval(-1).formatted(format))."
        let open = engine.conflicts(for: trip).filter { !$0.handled && $0.kind != .schoolHoliday }
        if !open.isEmpty {
            text += " It overlaps with:\n" + open.map { "- \($0.title) (\($0.date.formatted(format)))" }.joined(separator: "\n")
            text += "\nI'll sort out cover. Anything I'm missing?"
        }
        return text
    }
}
