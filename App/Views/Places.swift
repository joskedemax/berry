import RadarCore
import SwiftUI

private let dayStyle = Date.FormatStyle().day().month(.abbreviated)

/// From the first day to the last, or the one day it is.
private func span(_ first: Date, _ last: Date) -> String {
    Calendar.current.isDate(first, inSameDayAs: last) ? first.formatted(dayStyle) : tr("{1} to {2}", first.formatted(dayStyle), last.formatted(dayStyle))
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
                JosEmpty(text: tr("No trips"))
            } else {
                JosList(name: tr("Trips"), items: trips.map { trip in
                    let open = engine.conflicts(for: trip).filter { !$0.handled }.count
                    let fact = !trip.told ? tr("not told") : open > 0 ? tr("{1} to sort", open) : tr("sorted")
                    return JosItem(id: trip.id, text: trip.title, note: "\(span(trip.start, trip.end.addingTimeInterval(-1))), \(fact)", hollow: trip.told && open == 0)
                }, at: $at, row: 56, told: true, opens: tr("Open")) { k in nav.open(.trip(trips[k].id)) }
            }
            if !others.isEmpty {
                VStack(alignment: .leading, spacing: Jos.s1) {
                    Fact(tr("Also a trip"))
                    JosTicks(name: tr("Also a trip"), items: others.map { JosTick(id: $0.id, text: $0.title, note: $0.start.formatted(dayStyle)) }) { tick, done in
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

// MARK: Holidays

extension HolidayStatus {
    var word: String {
        switch self {
        case .open: return tr("Open")
        case .decided: return tr("Decided")
        case .booked: return tr("Booked")
        case .stayingHome: return tr("Home")
        }
    }
}

/// The year on a dial, and under it the words of what the sun is on: a plan of yours you can name and
/// settle, a school holiday you can make yours, or an empty day you can start one on.
struct HolidaysPlace: View {
    /// On an open folding phone the ring has the left page and the words the right one.
    enum Part { case all, dial, words }
    var part = Part.all
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var sky: Sky
    @EnvironmentObject private var keys: Keyboard
    @Environment(\.josScroll) private var scroll
    @FocusState private var writing: Bool
    /// The day you look at, counted from today. Until you turn the dial: the first thing that is still open.
    /// It is kept with the places, so it is still there when you come back from the dates of a holiday.
    private var looked: Double? {
        get { nav.year }
        nonmutating set { nav.year = newValue }
    }

    var body: some View {
        let year = model.engine.year
        let asked = UserDefaults.standard.object(forKey: "year") == nil ? nil : UserDefaults.standard.double(forKey: "year")
        let day = looked ?? asked ?? (year.stops.first { $0.isOpen } ?? year.stops.first)?.mid ?? 0
        VStack(alignment: .leading, spacing: 0) {
            if part != .words {
                YearDial(year: year, most: part == .dial ? 176 : 140, at: Binding(get: { day }, set: { day in
                    looked = day
                    // Two pages: what is open on the other one is what the sun is on. Turn away from it and it closes.
                    if case .holiday(let id) = nav.opened, year.on(day)?.holiday?.id != id {
                        nav.opened = nil
                        nav.from = nil
                    }
                }))
                .padding(.horizontal, -Jos.s4)
            }
            if part != .dial {
                VStack(alignment: .leading, spacing: Jos.s1) { words(year.on(day), day) }
                    .frame(maxWidth: .infinity, minHeight: part == .all ? 240 : 0, alignment: .topLeading)
                    // On a page of their own the name stands level with the sun on the other page.
                    .padding(.top, part == .words ? 24 : 0)
                    .id("holiday-words")
            }
        }
        .onChange(of: keys.height) { _, tall in
            guard tall > 0, writing else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { withAnimation(.easeOut(duration: 0.25)) { scroll?.scrollTo("holiday-words", anchor: .top) } }
        }
    }

    private func away(_ days: Int) -> String {
        days <= 0 ? tr("now") : days < 14 ? tr("in {1} {2}", days, days == 1 ? tr("day") : tr("days")) : tr("in {1} weeks", Int((Double(days) / 7).rounded()))
    }

    private func date(_ day: Double) -> Date {
        Calendar.current.date(byAdding: .day, value: Int(day.rounded()), to: Calendar.current.startOfDay(for: Date())) ?? Date()
    }

    @ViewBuilder
    private func words(_ it: YearSpan?, _ day: Double) -> some View {
        let pal = Pal(sky)
        if let it, let holiday = it.holiday, let index = model.store.holidays.firstIndex(where: { $0.id == holiday.id }) {
            let name = Binding(get: { index < model.store.holidays.count ? model.store.holidays[index].name : "" },
                               set: { if index < model.store.holidays.count { model.store.holidays[index].name = $0 } })
            TextField("", text: name, prompt: Text(tr("Name")).foregroundColor(pal.ink.opacity(0.45)))
                .font(Jos.font(Letter.say.size)).tracking(Letter.say.tracking)
                .foregroundStyle(pal.ink).tint(sky.lit ? Jos.nightInk : Jos.dot)
                .focused($writing).submitLabel(.done).autocorrectionDisabled()
                .accessibilityLabel(tr("Name of the holiday"))
                .frame(height: 44)
            Fact("\(span(holiday.start, holiday.end)), \(away(it.away))")
            if let within = it.within {
                Fact(!it.fills ? tr("In {1}", within) : tr("{1}, {2} days", it.withinKind == .school ? tr("School holiday") : tr("In your calendar"), it.days))
            }
            JosWords(name: "", options: HolidayStatus.allCases.map(\.word), on: [HolidayStatus.allCases.firstIndex(of: holiday.status) ?? 0]) { k in
                // The ring stays where it is: settled, this one is no longer the first that is open.
                looked = day
                if index < model.store.holidays.count { model.store.holidays[index].status = HolidayStatus.allCases[k] }
            }
            Fact(holiday.status.isSettled ? tr("Taken care of") : (it.planFrom ?? 0) <= 0 ? tr("Time to plan it") : tr("Plan from {1}", date(Double(it.planFrom ?? 0)).formatted(dayStyle)))
            HStack(spacing: Jos.s4) {
                JosWord(tr("Dates and notes")) {
                    looked = day
                    nav.open(.holiday(holiday.id))
                }
                JosWord(it.within == nil ? tr("Take away") : tr("No plan here")) {
                    looked = day
                    model.store.holidays.removeAll { $0.id == holiday.id }
                }
            }
        } else if let it {
            Words(it.name, .say).lineLimit(1).frame(height: 44)
            Fact("\(span(it.first, it.last)), \(away(it.away))")
            Fact(tr("{1}, {2} days", it.kind == .school ? tr("School holiday") : tr("In your calendar"), it.days))
            Fact(tr("Nothing planned"))
            JosButton(text: tr("Plan this one"), done: tr("Yours"), wait: 0.45) {
                looked = day
                model.store.holidays.append(Holiday(name: it.name, start: it.first, end: it.last))
            }
        } else {
            Words(tr("Nothing here"), .say, quiet: true).frame(height: 44)
            Fact("\(date(day).formatted(dayStyle)), \(away(Int(day.rounded())))")
            JosButton(text: tr("Add one here"), done: tr("Added"), wait: 0.45) {
                let first = date(day)
                model.store.holidays.append(Holiday(name: tr("Holiday"), start: first, end: Calendar.current.date(byAdding: .day, value: 6, to: first) ?? first))
                looked = day.rounded() + 3
            }
        }
    }
}
