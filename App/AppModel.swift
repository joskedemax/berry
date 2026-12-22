import BackgroundTasks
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
        // A country to start from: the one the phone is set to.
        if store.settings.country.isEmpty { store.settings.country = Locale.current.region?.identifier ?? "" }
        Self.live = self
    }

    var engine: RadarEngine { RadarEngine(store: store, events: events) }

    /// You are looking around with the example family: picked in the first questions or under Set up.
    @Published private(set) var example = false

    /// In and out of the example family. Nothing of it is saved, no calendar is read, no reminder is set,
    /// and what is yours is back as it was when you leave.
    func lookAround(_ on: Bool) {
        guard on != example else { return }
        Demo.isOn = on
        example = on
        store = on ? Demo.family : Storage.loadStore()
        if store.settings.country.isEmpty { store.settings.country = Locale.current.region?.identifier ?? "" }
        if on { calendars = Demo.calendars }
        reloadEvents()
    }

    /// The phone asks about the calendar and about reminders when you say so, in the first run or in Set up:
    /// never out of nothing at the start.
    func start() async {
        if Demo.isOn { reloadEvents(); return }
        hasCalendarAccess = service.hasAccess
        if store.settings.started, store.settings.notificationsEnabled {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
        watch()
        reloadEvents()
    }

    private func watch() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reloadEvents() }
        }
    }

    /// The phone was never asked about the calendar: it can still be asked here. After a no, only Settings can.
    var calendarUnasked: Bool { !Demo.isOn && service.unasked }

    /// The phone asks, once, whether MindBerries may read the calendar.
    func allowCalendars() async {
        if Demo.isOn { hasCalendarAccess = true; calendars = Demo.calendars; return }
        if !service.hasAccess { _ = await service.requestAccess() }
        reloadEvents()
    }

    /// The phone asks, once, whether MindBerries may remind you.
    func allowReminders() async {
        store.settings.notificationsEnabled = true
        if Demo.isOn { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// The first run is over. What was not asked about reminders stays off until you turn it on.
    func begin() {
        store.settings.started = true
        guard !Demo.isOn, !store.settings.answered.contains("remind") else { return }
        Task {
            // Only where the phone was never asked: reminders that were allowed before stay as they are.
            if await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined {
                store.settings.notificationsEnabled = false
            }
        }
    }

    /// The questions of the first run, once more. What was picked stays until it is picked again.
    func startAgain() {
        store.settings.answered = []
        store.settings.started = false
    }

    func reloadEvents(thinking: Bool = true) {
        // The widget may have taken care of something while the app was away.
        if !Demo.isOn, let saved = Storage.savedStore(), saved != store { store = saved }
        refreshSchool()
        if Demo.isOn { hasCalendarAccess = true; events = Demo.events; think(); demoWidget(); return }
        hasCalendarAccess = service.hasAccess
        calendars = service.calendars()
        let wanted = store.settings.workCalendarIDs.union(store.settings.familyCalendarIDs)
        events = service.events(in: wanted)
        publish()
        if thinking { think() }
    }

    // MARK: While the app is away

    /// The name the phone knows the reread by. It also stands in Info.plist.
    static let wakeID = "com.joskedemax.mindberries.refresh"
    /// The model the screen works with, when there is one.
    private static weak var live: AppModel?

    /// Asks the phone to wake the app now and then while it is away. The phone picks the moments:
    /// never within the hour, more often for an app that is opened often, not at all when
    /// Background App Refresh is off. Says what the phone answered.
    @discardableResult
    static func askToWake() -> String {
        guard !Demo.isOn else { return "example" }
        let request = BGAppRefreshTaskRequest(identifier: wakeID)
        request.earliestBeginDate = Date().addingTimeInterval(3600)
        do { try BGTaskScheduler.shared.submit(request); return "asked" } catch { return "\(error)" }
    }

    /// The phone woke the app while it was away: the calendar is read again, and the widget and the reminders
    /// follow. Says how many events it read, or nothing when it left everything as it was: in the example,
    /// before the first questions are answered, without the calendar, and when what is saved cannot be read
    /// just now. An empty answer is never written over what the widget shows.
    @discardableResult
    static func wake() -> Int? {
        askToWake()
        guard !Demo.isOn, Storage.savedStore() != nil else { return nil }
        let model = live ?? AppModel()
        guard model.store.settings.started, model.service.hasAccess else { return nil }
        model.reloadEvents(thinking: false)
        return model.events.count
    }

    // MARK: School

    /// Keeps the school holidays the app knows up to date, and lets go of school dates that are over.
    func refreshSchool() {
        let today = Calendar.current.startOfDay(for: Date())
        if store.schoolDates.contains(where: { $0.end < today }) { store.schoolDates.removeAll { $0.end < today } }
        guard store.settings.schoolHolidays else { return }
        // What can be worked out without asking anybody stands until the web answers. That is Flanders only.
        let ruled = SchoolYear.ruled(country: store.settings.country, place: store.settings.schoolRegion, around: Date())
        if store.schoolSource != "web" || !store.schoolBreaks.contains(where: { $0.end >= today }) {
            if store.schoolBreaks != ruled || store.schoolSource != "rules" {
                store.schoolBreaks = ruled
                store.schoolSource = "rules"
            }
        }
        searchSchool()
    }

    /// The school holidays count for another place from now on. What was known of the old one is let go.
    func pickSchool(country: String, region: String, name: String) {
        store.settings.country = country
        store.settings.schoolRegion = region
        store.settings.schoolPlace = name
        store.settings.schoolHolidays = true
        store.schoolBreaks = []
        store.schoolSource = ""
        store.schoolChecked = nil
        schoolAsked = false
        lastSearch = nil
        refreshSchool()
    }

    /// Looks the school holidays up on the web: once a month, and again within the hour when nobody answered.
    /// Until it answers, and whenever it does not, the rules stand. Without a place picked there is nothing to ask.
    private var searching = false
    private var lastSearch: Date?
    @Published private(set) var schoolAsked = false
    private func searchSchool() {
        let country = store.settings.country, place = store.settings.schoolRegion
        guard !searching, store.settings.schoolHolidays, !store.settings.schoolPlace.isEmpty, !country.isEmpty else { return }
        if store.schoolSource == "web", let checked = store.schoolChecked, Date().timeIntervalSince(checked) < 30 * 86400 { return }
        if let lastSearch, Date().timeIntervalSince(lastSearch) < 3600 { return }
        searching = true
        lastSearch = Date()
        Task {
            let found = await SchoolSearch.breaks(country: country, place: place)
            searching = false
            // Another place was picked while it looked: that one is asked now.
            guard store.settings.country == country, store.settings.schoolRegion == place else { lastSearch = nil; return searchSchool() }
            schoolAsked = true
            guard let found else { return }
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
        guard let text = await SchoolReader.text(of: url) else { schoolNote = tr("Cannot open it"); return }
        let today = Calendar.current.startOfDay(for: Date())
        let all = SchoolPaper.dates(in: text), found = all.filter { $0.end >= today }
        guard !found.isEmpty else { schoolNote = all.isEmpty ? tr("No dates found") : tr("Only past dates"); return }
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
        let kids = store.kids.sorted()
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
        Reach.word(about: trip, clashes: engine.conflicts(for: trip), in: Outward.tongue)
    }
}
