import RadarCore
import SwiftUI

private let dayStyle = Date.FormatStyle().day().month(.abbreviated)

/// From the first day to the last, or the one day it is.
private func span(_ first: Date, _ last: Date) -> String {
    Calendar.current.isDate(first, inSameDayAs: last) ? first.formatted(dayStyle) : "\(first.formatted(dayStyle)) to \(last.formatted(dayStyle))"
}

// MARK: Trips

struct TripsPlace: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @State private var at = 0

    var body: some View {
        let engine = model.engine, trips = Array(engine.trips.prefix(12)), others = Array(engine.tripCandidates.prefix(6))
        VStack(alignment: .leading, spacing: Jos.s5) {
            if trips.isEmpty {
                JosEmpty(text: "No trips")
            } else {
                JosList(name: "Trips", items: trips.map { trip in
                    let open = engine.conflicts(for: trip).filter { !$0.handled }.count
                    let fact = !trip.told ? "not told" : open > 0 ? "\(open) to sort" : "sorted"
                    return JosItem(id: trip.id, text: trip.title, note: "\(span(trip.start, trip.end.addingTimeInterval(-1))), \(fact)", hollow: trip.told && open == 0)
                }, at: $at, row: 56, told: true, opens: "Open") { k in nav.open(.trip(trips[k].id)) }
            }
            if !others.isEmpty {
                VStack(alignment: .leading, spacing: Jos.s1) {
                    Fact("Also a trip")
                    JosTicks(name: "Also a trip", items: others.map { JosTick(id: $0.id, text: $0.title, note: $0.start.formatted(dayStyle)) }) { tick, done in
                        model.setIsTrip(done, event: tick.id)
                    }
                }
            }
        }
    }
}

// MARK: Kids

/// Monday first.
let weekdayOrder = [2, 3, 4, 5, 6, 7, 1]

struct KidsPlace: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @State private var at = 0

    var body: some View {
        let items = model.store.kidItems.sorted {
            (weekdayOrder.firstIndex(of: $0.weekday) ?? 0, $0.hour, $0.minute) < (weekdayOrder.firstIndex(of: $1.weekday) ?? 0, $1.hour, $1.minute)
        }
        VStack(alignment: .leading, spacing: Jos.s3) {
            if items.isEmpty {
                JosEmpty(text: "Nothing", note: "Add one", onAdd: add)
            } else {
                JosList(name: "Kids' week", items: items.map { item in
                    let partner = model.store.settings.partnerName
                    let who = item.owner == .me ? "yours" : item.owner == .partner ? partner : "other"
                    let fetch = item.ends == nil || item.fetcher == item.owner ? "" : item.fetcher == .me ? ", you pick up" : item.fetcher == .partner ? ", \(partner) picks up" : ""
                    let day = Calendar.current.shortWeekdaySymbols[item.weekday - 1]
                    return JosItem(id: item.id.uuidString, text: item.label.isEmpty ? "New" : item.label, note: "\(day) \(item.times.replacingOccurrences(of: " to ", with: "–")), \(who)\(fetch)",
                                   hollow: item.owner != .me && item.fetcher != .me)
                }, at: $at, row: 56, told: true, opens: "Edit") { k in nav.open(.kid(items[k].id)) }
                JosButton(text: "Add one", done: "Added", wait: 0.6, action: add)
            }
        }
    }

    private func add() {
        let item = KidItem(child: "", title: "", weekday: 2, hour: 15, minute: 0)
        model.store.kidItems.append(item)
        nav.open(.kid(item.id))
    }
}

// MARK: Holidays

extension HolidayStatus {
    var word: String {
        switch self {
        case .open: return "Open"
        case .decided: return "Decided"
        case .booked: return "Booked"
        case .stayingHome: return "Home"
        }
    }
}

struct HolidaysPlace: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @State private var at = 0

    var body: some View {
        let engine = model.engine, holidays = Array(model.store.holidays.sorted { $0.start < $1.start }.prefix(12))
        let found = Array(engine.holidaySuggestions.prefix(6)), school = Array(engine.schoolSuggestions.prefix(6))
        VStack(alignment: .leading, spacing: Jos.s3) {
            if holidays.isEmpty {
                JosEmpty(text: school.isEmpty ? "Nothing" : "None of your own", note: "Add one", onAdd: add)
            } else {
                JosList(name: "Holidays", items: holidays.map { holiday in
                    let plan = !holiday.status.isSettled && engine.planningStart(for: holiday) <= Date()
                    return JosItem(id: holiday.id.uuidString, text: holiday.name,
                                   note: "\(span(holiday.start, holiday.end)), \(plan && holiday.status == .open ? "plan now" : holiday.status.word)",
                                   hollow: holiday.status.isSettled)
                }, at: $at, row: 56, told: true, opens: "Edit") { k in nav.open(.holiday(holidays[k].id)) }
            }
            if !found.isEmpty {
                VStack(alignment: .leading, spacing: Jos.s1) {
                    Fact("In the calendar")
                    JosTicks(name: "In the calendar", items: found.map { JosTick(id: $0.id, text: $0.title, note: $0.start.formatted(dayStyle)) }) { tick, _ in
                        if let event = found.first(where: { $0.id == tick.id }) {
                            model.store.holidays.append(Holiday(name: event.title, start: event.start, end: event.end.addingTimeInterval(-1)))
                        }
                    }
                }
                .padding(.top, Jos.s4)
            }
            if !school.isEmpty {
                VStack(alignment: .leading, spacing: Jos.s1) {
                    Fact("School holidays")
                    JosTicks(name: "School holidays", items: school.map {
                        JosTick(id: $0.id, text: $0.name, note: "\($0.start.formatted(dayStyle)) to \($0.end.formatted(dayStyle))")
                    }) { tick, _ in
                        if let rest = school.first(where: { $0.id == tick.id }) {
                            model.store.holidays.append(Holiday(name: rest.name, start: rest.start, end: rest.end))
                        }
                    }
                }
                .padding(.top, Jos.s4)
            }
            if !holidays.isEmpty { JosButton(text: "Add one", done: "Added", wait: 0.6, action: add) }
        }
    }

    private func add() {
        let start = Calendar.current.date(byAdding: .day, value: 60, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let holiday = Holiday(name: "", start: start, end: Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start)
        model.store.holidays.append(holiday)
        nav.open(.holiday(holiday.id))
    }
}
