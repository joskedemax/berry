import RadarCore
import SwiftUI
import UIKit

// The radar: the time ahead is a string. A bead on it is something planned, a speck is an empty
// moment, and what still needs you hangs under it as a berry until you pull it off. A ring around
// a moon sets how far you look: days, weeks or months. Built after the Family Radar try-out
// (radar.js) of the design system, with the same numbers.

// MARK: What is on the string

/// Something planned: it only happens.
struct RadarThing: Identifiable, Equatable {
    var id: String
    var what: String
    var about: String
    var opens: Opened?
}

/// Something that needs you. It hangs on the day to do it, not on the day itself.
/// Taken care of, it stays in sight as a ring, so you know it is done.
struct Berry: Identifiable, Equatable {
    var id: String
    var h: Int
    var i: Int
    var what: String
    var about: String
    var done: String
    var skip: String
    var act: BerryAct
    var isDone = false
    var isSkipped = false
}

struct RadarStop {
    var loud: String
    var when: String
    var planned: [RadarThing] = []
    var berries: [Berry] = []
}

struct Horizon {
    var name: String
    var sky: (Double, Double)
    var stops: [RadarStop]
}

/// Works out the three horizons from the calendar. Every horizon starts where the one before it ends,
/// so nothing is ever in two places.
@MainActor
struct RadarBook {
    var horizons: [Horizon]
    /// The same, by the day, for the widget.
    var rows: [Snapshot.Row] = []
    var open: Int { horizons.reduce(0) { $0 + $1.stops.reduce(0) { $0 + $1.berries.filter { !$0.isDone }.count } } }

    init(_ model: AppModel) {
        let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        let engine = model.engine, partner = model.store.settings.partnerName.isEmpty ? tr("your partner") : model.store.settings.partnerName
        func date(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }
        func until(_ d: Date) -> Int { max(0, calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: d)).day ?? 0) }
        func months(_ d: Date, _ from: Date) -> Int { calendar.dateComponents([.month], from: calendar.dateInterval(of: .month, for: from)?.start ?? from, to: calendar.dateInterval(of: .month, for: d)?.start ?? d).month ?? 0 }
        let month0 = calendar.dateInterval(of: .month, for: date(35))?.start ?? date(35)
        func month(_ n: Int) -> Date { calendar.date(byAdding: .month, value: n, to: month0) ?? month0 }
        let full = Date.FormatStyle().day().month(.wide)
        func say(_ n: Int) -> String { n < 7 ? tr("on ") + date(n).formatted(.dateTime.weekday(.wide)) : tr("on ") + date(n).formatted(full) }
        func span(_ a: Date, _ b: Date) -> String {
            let first = calendar.component(.month, from: a) == calendar.component(.month, from: b) ? "\(calendar.component(.day, from: a))" : a.formatted(full)
            return tr("{1} to {2}", first, b.formatted(full))
        }
        func place(_ at: Int) -> (Int, Int)? {
            if at < 7 { return (0, at) }
            if at < 35 { return (1, (at - 7) / 7) }
            let m = months(date(at), month0)
            return m < 5 ? (2, max(0, m)) : nil
        }

        var all: [Horizon] = [
            Horizon(name: tr("Days"), sky: (0, 1.2), stops: (0..<7).map { i in
                RadarStop(loud: i == 0 ? tr("Today") : i == 1 ? tr("Tomorrow") : date(i).formatted(.dateTime.weekday(.abbreviated).day()),
                          when: i < 2 ? date(i).formatted(.dateTime.weekday(.wide).day().month(.wide)) : tr("In {1} days", i))
            }),
            Horizon(name: tr("Weeks"), sky: (1.4, 2.6), stops: (0..<4).map { i in
                RadarStop(loud: i == 0 ? tr("In a week") : tr("In {1} weeks", i + 1), when: span(date(7 * i + 7), date(7 * i + 13)))
            }),
            Horizon(name: tr("Months"), sky: (2.8, 4), stops: (0..<5).map { i in
                let n = months(month(i), today)
                return RadarStop(loud: month(i).formatted(.dateTime.month(.wide)), when: n <= 1 ? tr("Next month") : tr("In {1} months", n))
            }),
        ]

        // What is planned.
        var planned: [(Date, Int, RadarThing)] = []
        var rows: [Snapshot.Row] = []
        let time: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
        func bead(_ id: String, _ kind: Snapshot.Row.Kind, _ what: String, _ from: Date, _ to: Date, _ time: String = "", who: String? = nil, fetch: String? = nil) {
            rows.append(Snapshot.Row(id: id, kind: kind, day: calendar.startOfDay(for: from), date: from, last: to, what: what, time: time, who: who, fetch: fetch))
        }
        for trip in engine.trips where trip.end > today {
            let days = max(1, calendar.dateComponents([.day], from: trip.start, to: trip.end.addingTimeInterval(-1)).day.map { $0 + 1 } ?? 1)
            planned.append((trip.start, until(trip.start), RadarThing(id: "trip" + trip.id, what: trip.title,
                about: "\(days == 1 ? tr("1 day") : tr("{1} days", days)), \(trip.told ? tr("{1} knows", partner) : tr("not told"))", opens: .trip(trip.id))))
            bead("trip" + trip.id, .trip, trip.title, trip.start, trip.end.addingTimeInterval(-1))
        }
        for holiday in model.store.holidays where holiday.end >= today {
            let days = (calendar.dateComponents([.day], from: calendar.startOfDay(for: holiday.start), to: calendar.startOfDay(for: holiday.end)).day ?? 0) + 1
            let long = days % 7 == 0 ? (days == 7 ? tr("One week") : tr("{1} weeks", days / 7)) : tr("{1} days", days)
            planned.append((holiday.start, until(holiday.start), RadarThing(id: "hol" + holiday.id.uuidString, what: holiday.name,
                about: "\(long), \(holiday.status.word.lowercased())", opens: .holiday(holiday.id))))
            bead("hol" + holiday.id.uuidString, .holiday, holiday.name, holiday.start, holiday.end)
        }
        // The school holidays the app knows are no bead of their own, but the widget names the next one.
        for rest in engine.looseBreaks where rest.end >= today { bead("school" + rest.id, .school, rest.name, rest.start, rest.end) }
        for event in engine.family where event.end > today {
            planned.append((event.start, until(event.start), RadarThing(id: "fam" + event.id, what: event.title,
                about: event.isAllDay ? tr("All day") : time(event.start))))
            bead("fam" + event.id, .event, event.title, event.start, event.end.addingTimeInterval(-1), event.isAllDay ? "" : time(event.start))
        }
        // What comes back every week only counts in the days: further out it is always there.
        // The widget gets a week more, so its days stay right when the app is not opened for a while.
        for occurrence in engine.occurrences(from: today, to: date(14).addingTimeInterval(-1)) {
            let item = occurrence.item, what = item.label.replacingOccurrences(of: ": ", with: ", ")
            let who = item.owner == .me ? tr(", yours") : item.owner == .partner ? tr(", {1} goes", partner) : ""
            let fetch = item.ends == nil || item.fetcher == item.owner ? "" : item.fetcher == .me ? tr(", you pick up") : item.fetcher == .partner ? tr(", {1} picks up", partner) : ""
            bead(occurrence.id, .kid, what, occurrence.date, occurrence.end ?? occurrence.date, time(occurrence.date) + (occurrence.end.map { "–" + time($0) } ?? ""),
                 who: who.isEmpty ? nil : String(who.dropFirst(2)), fetch: fetch.isEmpty ? nil : String(fetch.dropFirst(2)))
            guard until(occurrence.date) < 7 else { continue }
            planned.append((occurrence.date, until(occurrence.date), RadarThing(id: occurrence.id, what: what,
                about: item.times + who + fetch, opens: .kid(item.id))))
        }
        for (_, at, thing) in planned.sorted(by: { $0.0 < $1.0 }) {
            if let (h, i) = place(at) { all[h].stops[i].planned.append(thing) }
        }

        // What needs you hangs on the day to do it. Taken care of, it stays there as a ring for that day;
        // from the next day on the ring hangs on the day it was for, until that day has passed.
        let settled = model.store.settled
        func hang(_ at: Int, _ on: Date, _ last: Date, _ id: String, _ what: String, _ about: String, _ done: String, _ skip: String, _ act: BerryAct,
                  isDone: Bool = false, aside: Bool = false) {
            let mark = settled[id], fresh = mark.map { calendar.isDate($0.on, inSameDayAs: today) } ?? false
            let day = isDone && !fresh ? until(on) : at, skipped = isDone && (aside || mark?.skipped == true)
            rows.append(Snapshot.Row(id: id, kind: .need, day: date(day), date: on, last: last, what: what, done: done, skip: skip, isDone: isDone, skipped: skipped,
                                     settledOn: isDone ? mark?.on : nil, act: act))
            guard let (h, i) = place(day) else { return }
            all[h].stops[i].berries.append(Berry(id: id, h: h, i: i, what: what, about: about, done: done, skip: skip, act: act, isDone: isDone, isSkipped: skipped))
        }
        func tell(_ trip: Trip) {
            hang(max(0, until(trip.start) - 10), trip.start, trip.end.addingTimeInterval(-1), "tell|\(trip.id)|tellPartner", tr("Tell {1} about {2}", partner, trip.title),
                 trip.start <= today ? tr("You are away") : tr("You leave {1}", say(until(trip.start))),
                 tr("{1} knows about {2}", partner, trip.title), tr("Nothing to tell"), .tell(trip.id), isDone: trip.told)
        }
        func cover(_ trip: Trip, _ clash: Conflict) {
            let at = max(0, until(clash.date) - 7), day = say(until(clash.date)).dropFirst(3), act = BerryAct.clash(trip: trip.id, id: clash.id)
            let id = "conflict|\(trip.id)|\(clash.id)|conflict", name = clash.title.replacingOccurrences(of: ": ", with: ", ")
            func one(_ what: String, _ about: String, _ done: String, _ skip: String) {
                hang(at, clash.date, clash.date, id, what, about, done, skip, act, isDone: clash.handled)
            }
            switch clash.kind {
            case .kidDuty: one(tr("Who does {1}?", name), tr("{1}, you are away", day), tr("{1} is covered", name), tr("No cover needed"))
            case .familyEvent: one(tr("{1} without you", name), tr("{1}, you are away", day), tr("{1} is sorted", name), tr("No clash"))
            case .schoolHoliday:
                let holiday = Reach.holiday(in: name)
                one(tr("Away during {1}", holiday), "\(trip.title), \(day)", tr("{1} is sorted", holiday), tr("Not a problem"))
            }
        }
        func settle(_ holiday: Holiday, plan: Bool, was: HolidayStatus, isDone: Bool = false) {
            let name = holiday.name.isEmpty ? tr("the holiday") : holiday.name
            hang(until(engine.planningStart(for: holiday)), holiday.start, holiday.end, "holiday|\(holiday.id.uuidString)|\(plan ? "planHoliday" : "bookHoliday")",
                 plan ? tr("Plan {1}", name) : tr("Book {1}", name), holiday.start <= today ? tr("It is now") : tr("It starts {1}", say(until(holiday.start))),
                 plan ? tr("{1} is planned", name) : tr("{1} is booked", name), tr("Staying home"),
                 .holiday(holiday.id, to: plan ? .decided : .booked, was: was), isDone: isDone, aside: holiday.status == .stayingHome)
        }
        let trips = engine.trips
        for item in engine.attention {
            let id = item.id + "|" + item.kind.rawValue
            switch item.kind {
            case .think: continue                        // those hang on the day to do them, below
            case .tellPartner:
                guard let trip = trips.first(where: { item.id == "tell|\($0.id)" }) else { continue }
                tell(trip)
            case .conflict:
                guard let trip = trips.first(where: { item.id.hasPrefix("conflict|\($0.id)|") }),
                      let clash = engine.conflicts(for: trip).first(where: { item.id == "conflict|\(trip.id)|\($0.id)" }) else { continue }
                cover(trip, clash)
            case .planHoliday, .bookHoliday:
                guard let holiday = model.store.holidays.first(where: { item.id == "holiday|\($0.id.uuidString)" }) else { continue }
                settle(holiday, plan: item.kind == .planHoliday, was: holiday.status)
            }
        }
        // What somebody has to think of before something happens: a present, a babysitter, a bag to pack.
        for thought in engine.thoughts {
            hang(until(thought.due), thought.date, thought.date, thought.id, thought.what, thought.about, thought.done, thought.skip, .think(thought.id, rule: thought.rule))
        }
        // What is taken care of stays in sight, as a ring, until the day it was for has passed.
        for trip in trips {
            if trip.told { tell(trip) }
            for clash in engine.conflicts(for: trip) where clash.handled { cover(trip, clash) }
        }
        for holiday in model.store.holidays where holiday.end >= today && holiday.status != .open {
            // Staying home was said on the berry that hung there then: the one to plan it, or the one to book it.
            let booked = holiday.status == .booked || (holiday.status == .stayingHome && settled["holiday|\(holiday.id.uuidString)|bookHoliday"] != nil)
            settle(holiday, plan: !booked, was: booked ? .decided : .open, isDone: true)
        }
        for thought in engine.settledThoughts {
            hang(until(thought.due), thought.date, thought.date, thought.id, thought.what, thought.about, thought.done, thought.skip, .think(thought.id, rule: thought.rule),
                 isDone: true, aside: model.store.thinking.skipped.contains(thought.id))
        }
        horizons = all
        self.rows = rows
    }
}

// MARK: How it moves

private let R = 26.0, MID = 62.0, ZOOM = 6.0

private func mod(_ a: Double, _ n: Double) -> Double { a - n * (a / n).rounded(.down) }

@MainActor
final class RadarSim: ObservableObject {
    final class Cord {
        var berry: Berry
        var open = true, gone = false, touched = false
        var n = 0, of = 1, off = 0.0, x = 0.0, y = 0.0, show = 0.0, order = 0
        /// In a list: from where to where its row runs, in the picture.
        var row: (top: Double, bottom: Double)?
        /// Hanging low: where its words stand, in the picture.
        var text: CGRect?
        var listed = false
        var fly: (x: Double, y: Double, vx: Double, vy: Double)?
        var g: (far: Double, dx: Double, dy: Double, rx: Double, ry: Double, vx: Double)?
        let down = Spring(260, 9, 50), side = Spring(120, 4), load = Spring(90, 9, 1), size = Spring(200, 18, 6)

        init(_ berry: Berry) {
            self.berry = berry
            guard berry.isDone else { return }
            open = false
            gone = berry.isSkipped
            load.x = 0
            load.target = 0
        }

        var aside: Bool { g.map { open && abs($0.rx) > 52 && abs($0.rx) > abs($0.ry) * 1.2 } ?? false }
        var words: (String, String) {
            let pulled = (g?.far ?? 0) > 18
            let now = aside ? berry.skip : open != pulled ? berry.what : gone ? berry.skip : berry.done
            // Just pulled, the ring says how to take it back. Later it says what it was about.
            return (now, open || pulled || !touched ? berry.about : tr("Undo"))
        }
    }

    /// The horizon and the stop the sun is on, for the words above the string.
    @Published private(set) var h = 0
    @Published private(set) var at = 0
    private(set) var cords: [Cord] = []
    private(set) var counts = [7, 4, 5]
    var act: (Berry, _ done: Bool, _ skip: Bool) -> Void = { _, _, _ in }
    /// A tap on a berry's words opens it: what you can do with it, more than done.
    var opens: (Berry) -> Void = { _ in }
    /// The finger came down on the words of a berry, not on the berry.
    private(set) var reading = false
    /// Where the sun is, in the picture of the string.
    var sun = CGPoint.zero

    let pos = Spring(300, 26), dip = Spring(260, 9), hum = Spring(1500, 9), zoom = Spring(120, 20), spin = Spring(110, 9)
    /// How far the list under the sun is moved up, and how far it can go.
    let roll = Spring(300, 26)
    var over = 0.0
    private(set) var k = 0, now = 0, raw = 0.0
    var w = 390.0, edge = 46.0, reach = 118.0
    private var held: (x: Double, y: Double, raw: Double, low: Bool, moved: Bool)?
    private var pulled: Cord?
    /// A finger moves the list: where the list stood, how far the finger is, how fast, and when that was.
    private var rolling: (from: Double, far: Double, v: Double, at: Double)?
    private var began: CGPoint?
    private var turn = 0
    /// A finger is on it.
    var busy: Bool { held != nil || pulled != nil || turning != nil || rolling != nil }
    /// A finger has a berry.
    var pulling: Bool { pulled != nil }
    var turning: (last: Double, raw: Double, far: Double)?
    private let click = UISelectionFeedbackGenerator()

    var last: Double { Double(counts[k] - 1) }
    func travel(_ k: Int) -> Double { (w - 2 * edge) / Double(counts[k] - 1) }
    func left(_ k: Int? = nil) -> [Cord] { cords.filter { $0.open && (k == nil || $0.berry.h == k) } }

    /// Takes what the calendar says now: what needs you is a berry, what is taken care of a ring.
    func sync(_ horizons: [Horizon]) {
        counts = horizons.map { $0.stops.count }
        let berries = horizons.flatMap { $0.stops.flatMap(\.berries) }
        for berry in berries {
            if let cord = cords.first(where: { $0.berry.id == berry.id }) {
                var next = berry
                // Just pulled: it stays where it hangs for as long as the sun is there.
                if cord.touched { next.h = cord.berry.h; next.i = cord.berry.i }
                cord.berry = next
                if cord.open == berry.isDone {
                    cord.open = !berry.isDone
                    cord.load.target = cord.open ? 1 : 0
                }
                if !cord.open { cord.gone = berry.isSkipped }
            } else {
                cords.append(Cord(berry))
            }
        }
        // No longer on the radar at all: it is simply gone. One that was just pulled stays as a ring until the sun moves on.
        cords.removeAll { cord in !cord.touched && !berries.contains { $0.id == cord.berry.id } }
        for cord in cords where cord.open && !berries.contains(where: { $0.id == cord.berry.id }) {
            cord.open = false
            cord.load.target = 0
        }
        // The most pressing hangs first, whenever it arrived. What was just pulled keeps its place.
        let order = Dictionary(berries.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        for cord in cords where !cord.touched { cord.order = order[cord.berry.id] ?? cord.order }
        cords = cords.enumerated().sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }.map(\.element)
        for cord in cords {
            let same = cords.filter { $0.berry.h == cord.berry.h && $0.berry.i == cord.berry.i }
            cord.of = same.count
            cord.n = same.firstIndex { $0 === cord } ?? 0
            cord.off = Double(cord.n) - Double(same.count - 1) / 2
        }
    }

    private func set(_ v: Double) { raw = josClamp(v, 0, last); pos.target = josMagnet(raw) }
    private func settle() {
        set(raw.rounded())
        pos.target = raw
        if abs(pos.target - pos.x) > 0.8 { pos.k = 120; pos.d = 13 } else { pos.k = 120; pos.d = 4 }
    }

    /// Look further or closer: the string draws in or opens up, and the sun starts at the near end.
    func look(_ to: Int) {
        guard to != k else { return }
        let was = travel(k)
        k = to
        pos.x *= was / travel(k)
        pos.v *= was / travel(k)
        raw = 0
        now = 0
        settle()
        zoom.target = Double(k)
        hum.v += 130
        tell()
    }

    func go(_ to: Int, _ i: Int) {
        look(to)
        raw = Double(i)
        settle()
        hum.v += 90
    }

    private func tell() {
        let k = k, now = now
        for cord in cords where !(cord.berry.h == k && cord.berry.i == now) { cord.touched = false }
        roll.target = 0
        follows()
        DispatchQueue.main.async {
            if self.h != k { self.h = k }
            if self.at != now { self.at = now }
        }
    }

    /// The sun was sent somewhere else: the ring turns along, the short way round.
    private func follows() {
        guard turning == nil else { return }
        let off = mod(Double(k) - spin.target + 4.5, 3) - 1.5
        if abs(off) > 0.5 { spin.target += off }
    }

    /// The sun goes to the next thing that needs you, however far off; with nothing left, home.
    func next() {
        let all = left().sorted { ($0.berry.h, $0.berry.i) < ($1.berry.h, $1.berry.i) }
        let next = all.first { $0.berry.h > k || ($0.berry.h == k && $0.berry.i > now) } ?? all.first
        go(next?.berry.h ?? 0, next?.berry.i ?? 0)
    }

    // The ring
    func ringDown() { turning = (.nan, spin.target, 0) }

    func ringMove(_ angle: Double, _ far: Double) {
        guard var g = turning else { return }
        let d = g.last.isNaN ? 0 : mod(angle - g.last + 540, 360) - 180
        g.last = angle
        g.far = max(g.far, far)
        if g.far >= 5 {
            g.raw += d / 120
            spin.target = josMagnet(g.raw)
            look(Int(mod(g.raw.rounded(), 3)))
        }
        turning = g
    }

    func ringUp() {
        guard let g = turning else { return }
        turning = nil
        if g.far >= 5 { spin.target = g.raw.rounded() } else { spin.target = spin.target.rounded() + 1; look(Int(mod(spin.target, 3))) }
    }

    // A finger on the string or on a berry
    func hanging(_ k: Int, _ i: Int) -> [Cord] {
        cords.filter { $0.berry.h == k && $0.berry.i == i }
    }

    /// One or two hang low next to each other, each with its name. More than that hang under each other
    /// as a list, on a cord that comes down from the sun.
    func listed(_ k: Int, _ i: Int, _ gutter: Double) -> Bool {
        let gap = josClamp(w * 0.05, 20, 64), fit = max(1, Int((w - 2 * gutter + gap) / (150 + gap)))
        return hanging(k, i).count > min(2, fit)
    }

    /// The berries that hang low at the sun, next to each other.
    func slots(_ k: Int, _ i: Int, _ gutter: Double) -> [Cord] {
        listed(k, i, gutter) ? [] : hanging(k, i)
    }

    func down(_ p: CGPoint, _ gutter: Double) {
        if began == p, busy { return }
        began = p
        pulled?.g = nil
        pulled = nil
        held = nil
        rolling = nil
        reading = false
        if listed(k, now, gutter) {
            // In the list a tap on a berry is for that berry, a tap on its words opens it. Up and down moves the list.
            guard p.y > MID + 52 else { held = (p.x, p.y, pos.target, false, false); return }
            if let cord = hanging(k, now).first(where: { $0.row.map { p.y >= $0.top && p.y < $0.bottom } ?? false }) {
                pulled = cord
                cord.g = (0, 0, 0, 0, 0, 0)
                reading = cord.open && abs(p.x - cord.x) > 24
            } else {
                rolling = (roll.target, 0, 0, CACurrentMediaTime())
            }
            return
        }
        func words(_ cord: Cord) -> Bool { cord.text.map { $0.insetBy(dx: -10, dy: -8).contains(p) && p.y > cord.y + 20 } ?? false }
        let here = slots(k, now, gutter).filter { (abs(p.x - $0.x) <= 52 && abs(p.y - $0.y) <= 44) || words($0) }
        if let cord = here.first(where: words) ?? here.min(by: { abs(p.x - $0.x) < abs(p.x - $1.x) }) {
            pulled = cord
            cord.g = (0, 0, 0, 0, 0, 0)
            reading = cord.open && words(cord)
        } else {
            held = (p.x, p.y, pos.target, p.y > MID + reach + 22, false)
        }
    }

    func move(_ p: CGPoint, _ far: CGSize) {
        if let cord = pulled, cord.row != nil, abs(far.height) > 8, abs(far.height) > abs(far.width), !cord.aside {
            // Up or down on a row of the list: the list moves, the berry stays as it is.
            cord.g = nil
            pulled = nil
            rolling = (roll.target, 0, 0, CACurrentMediaTime())
        }
        if var g = rolling {
            let t = CACurrentMediaTime(), dt = max(0.004, t - g.at)
            g.v = josMix(g.v, (far.height - g.far) / dt, 0.4)
            g.far = far.height
            g.at = t
            rolling = g
            let to = g.from - far.height
            roll.held()
            roll.target = to < 0 ? josRubber(to, 60) : to > over ? over + josRubber(to - over, 60) : to
        } else if let cord = pulled, var g = cord.g {
            g.vx = josMix(g.vx, (far.width - g.rx) * 60, 0.3)
            g.rx = far.width
            g.ry = far.height
            g.dx = josRubber(g.rx, 110)
            g.dy = cord.row != nil ? 0 : josRubber(g.ry, g.ry > 0 ? 64 : 24)
            g.far = max(g.far, hypot(g.rx, g.ry))
            cord.g = g
            dip.target = max(0, g.dy) * 0.3
        } else if var g = held {
            if hypot(far.width, far.height) > 4 { g.moved = true }
            held = g
            guard g.moved else { return }
            pos.k = 300; pos.d = 26
            set(g.raw + far.width / travel(k))
            dip.target = josRubber(far.height, 46)
        }
    }

    /// Says whether a berry was taken care of, thrown aside or taken back.
    @discardableResult func up(_ p: CGPoint) -> Bool {
        if let g = rolling {
            rolling = nil
            // Let go while it moves and it runs on a little.
            let fresh = CACurrentMediaTime() - g.at < 0.08
            roll.k = 120; roll.d = 20
            roll.target = josClamp(roll.target - (fresh ? g.v * 0.22 : 0), 0, over)
        } else if let cord = pulled, let g = cord.g {
            let away = cord.aside
            pulled = nil
            cord.g = nil
            dip.target = 0
            if g.far >= 5, away {
                toss(cord, (g.rx < 0 ? -1 : 1) * josClamp(abs(g.vx), 420, 1100))
                return true
            }
            // A tap on the words opens the berry. It stays as it is.
            if g.far < 5, reading, cord.open { opens(cord.berry); return false }
            if g.far < 5, cord.row == nil { cord.down.v += 260; cord.side.v -= 60 }
            // A berry that hangs low is done with a pull or a tap. In the list only a tap counts.
            if g.far < 5 || (g.far > 18 && cord.row == nil) { toggle(cord); return true }
        } else if let g = held {
            held = nil
            let aside = g.x - (edge + pos.x * travel(k))
            if !g.moved, !g.low, abs(aside) > R {
                raw = josClamp(raw.rounded() + (aside < 0 ? -1 : 1) * max(1, (abs(aside) / travel(k)).rounded()), 0, last)
            }
            settle()
            hum.v += g.moved ? 170 : 110
            dip.target = 0
        }
        return false
    }

    /// Pull a cord and it is done, throw it aside and it is not needed. Pull the ring to undo.
    func toggle(_ cord: Cord, gone: Bool = false) {
        cord.touched = true
        cord.open.toggle()
        cord.gone = !cord.open && gone
        cord.load.target = cord.open ? 1 : 0
        hum.v += cord.open ? 120 : 300
        click.selectionChanged()
        act(cord.berry, !cord.open, cord.gone)
        turn += 1
        let mine = turn
        if left().isEmpty {                              // nothing left: the sun goes home
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { if self.turn == mine, self.left().isEmpty { self.go(0, 0) } }
        }
    }

    private func toss(_ cord: Cord, _ v: Double) {
        cord.fly = (cord.x, cord.y, v, -260)
        if cord.row == nil { cord.side.x = 0; cord.side.v = 0; cord.down.x = 0 }
        toggle(cord, gone: true)
    }

    /// One step of time for the string and the sun. Says whether the sun came to another stop.
    func step(_ dt: Double, _ still: Bool) {
        for s in [pos, dip, hum, zoom, spin, roll] { s.step(dt, still) }
        if rolling == nil { roll.target = josClamp(roll.target, 0, over) }
        let near = Int(raw.rounded())
        if near != now {
            hum.v += 45
            now = near
            click.selectionChanged()
            tell()
        }
    }
}

// MARK: The radar itself

struct RadarPlace: View {
    /// The room the screen keeps free: for the clock, the cord of the light, and the bar at the bottom.
    var insets = EdgeInsets()
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @StateObject private var sim = RadarSim()
    /// Everything planned on the day is opened, as a list in place of the string.
    @State private var open = false
    /// The berry that is opened, in place of the string: what you can do with it.
    @State private var taken: String?
    /// Where the string is on the screen, so the sun that went out to another app can come back to it.
    @State private var lineAt = CGRect.zero
    @Environment(\.scenePhase) private var phase
    /// Words that go out by the share sheet, when the app for them is not there or the phone is to ask which.
    @State private var sharing: String?
    /// What the phone's model made of the question about an opened berry, while the dial stood there.
    /// Not ready when the cord is pulled: the question goes with the thing alone.
    @State private var shaped: [String: Thinker.Shaped] = [:]

    var body: some View {
        GeometryReader { geo in
            let book = RadarBook(model), all = book.horizons
            let _ = sim.sync(all)
            let high = geo.size.height, short = high < 712, wide = geo.size.width >= 600
            let gutter = (wide ? Jos.s6 : Jos.s4) + insets.leading, clear = 48 + insets.trailing
            let h = min(sim.h, all.count - 1), stop = all[h].stops[min(sim.at, all[h].stops.count - 1)]
            let late = sky.late
            let berry = stop.berries.first(where: { $0.id == taken && !$0.isDone })
            VStack(alignment: .leading, spacing: 0) {
                // The day the sun is on, and beside it the ring that says how far you look. Both keep clear of the top.
                // While a berry is opened they make room: one dial at a time, and the screen is the berry's.
                if berry == nil {
                    HStack(alignment: .top, spacing: Jos.s2) {
                        day(stop, short, late)
                            .padding(.top, short ? Jos.s3 : Jos.s2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id("\(h)-\(sim.at)")
                            .transition(.asymmetric(insertion: .offset(x: 24).combined(with: .opacity), removal: .opacity))
                        RadarRing(sim: sim, name: all[h].name, touch: touch).padding(.top, short ? 0 : Jos.s3).padding(.trailing, clear + 4)
                    }
                    .padding(.leading, gutter)
                    .padding(.top, short ? Jos.s3 : Jos.s4)
                }
                if let berry {
                    // One berry, opened, in place of everything: a dial to choose with, a cord to do it.
                    Launcher(what: berry.what, about: berry.about, choices: choices(berry, all), gutter: gutter, clear: clear, bottom: insets.bottom, wide: wide,
                             fire: { choice, sun in launch(choice, berry, all, sun) }, close: shut)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, short ? Jos.s3 : Jos.s4)
                        .id(berry.id)
                        .transition(.opacity)
                } else if open {
                    // Everything planned on this day, in place of the string.
                    everything(stop, high, late, wide)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.leading, gutter).padding(.trailing, clear)
                        .padding(.bottom, insets.bottom)
                        .transition(.opacity)
                } else {
                    // The string and what hangs on it always get their room. What is planned stands right under
                    // the day and gives way on a short screen: fewer things, the rest as a number you can open.
                    // On a wide screen they stand next to each other first.
                    let most = high <= 712 ? 3 : 4
                    ViewThatFits(in: .vertical) {
                        planned(stop, high, late, most, wide)
                        planned(stop, high, late, min(most, 3), wide)
                        planned(stop, high, late, 2, wide)
                        planned(stop, high, late, 1, wide)
                        planned(stop, high, late, 0, wide)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .id("planned \(h)-\(sim.at)")
                    .transition(.asymmetric(insertion: .offset(x: 24).combined(with: .opacity), removal: .opacity))
                    .padding(.leading, gutter).padding(.trailing, clear)
                    .padding(.bottom, Jos.s2)
                    // A long list may run on under the bar at the bottom, as far as the glass goes.
                    line(all, josClamp((high - insets.top - insets.bottom) * (wide && short ? 0.6 : 0.54), 300, 440) + insets.bottom, gutter, insets.bottom)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { lineAt = $0 }
                }
            }
            .animation(still ? nil : .interpolatingSpring(stiffness: 120, damping: 14), value: "\(h)-\(sim.at)")
            .padding(.top, insets.top)
        }
        // The sky follows the sun: orange today, deep red months away.
        .onChange(of: [sim.h, sim.at]) {
            open = false
            taken = nil
            guard sky.on else { return }
            sky.touch(hue)
            if !sim.busy { sky.rest(1.1) }
        }
        // Back from the app the sun went out to: it draws in again, to the sun on the string.
        .onChange(of: phase) { _, now in
            if now == .active { home() }
            // Gone to the other app, in the middle of the sun's pull. iOS keeps a picture of the screen as it
            // is now, and shows it first when you come back: so it is finished here, with the string under a full sun.
            if now == .background, sky.out != nil { taken = nil; sky.settle() }
        }
        .onChange(of: nav.place) { if taken != nil { shut() } }
        // A berry is opened: the phone's model looks at the question that may go out, before the cord is pulled.
        .task(id: taken) {
            let all = RadarBook(model).horizons
            guard let id = taken, let berry = all.flatMap({ $0.stops.flatMap(\.berries) }).first(where: { $0.id == id }) else { return }
            if let made = await Outward.shape(berry, model, all), !Task.isCancelled { shaped[id] = made }
        }
        .onAppear {
            sim.act = { berry, done, skip in act(berry, done, skip) }
            let far = UserDefaults.standard.integer(forKey: "far"), on = UserDefaults.standard.integer(forKey: "stop")
            if far > 0 || on > 0 { sim.go(min(far, 2), on) }
            // `-all YES` starts with everything planned opened, for a picture.
            if UserDefaults.standard.bool(forKey: "all") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { open = true } }
            sim.opens = { berry in withAnimation(still ? nil : .easeOut(duration: 0.25)) { taken = berry.id } }
            // `-take 2` starts with the second berry under the sun opened, for a picture.
            let take = UserDefaults.standard.integer(forKey: "take")
            if take > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    let hanging = sim.hanging(sim.k, sim.now).filter(\.open)
                    if hanging.count >= take { taken = hanging[take - 1].berry.id }
                }
            }
        }
        .sheet(isPresented: Binding(get: { sharing != nil }, set: { if !$0 { sharing = nil } })) {
            ShareSheet(text: sharing ?? "").presentationDetents([.medium, .large])
        }
    }

    private func touch() { sky.touch(hue) }

    /// Orange today, deep red months away.
    private var hue: Double {
        let band: [(Double, Double)] = [(0, 1.2), (1.4, 2.6), (2.8, 4)]
        return josMix(band[sim.k].0, band[sim.k].1, josClamp(sim.pos.x / max(1, sim.last), 0, 1))
    }

    /// The day the sun is on.
    private func day(_ stop: RadarStop, _ short: Bool, _ late: Bool) -> some View {
        let loud = short ? 48.0 : 64.0
        return VStack(alignment: .leading, spacing: Jos.s2) {
            Text.fact(stop.when).foregroundStyle(late ? Jos.sun : sky.lit ? Jos.nightInk : Jos.muted)
            Text(stop.loud).font(Jos.font(loud)).tracking(-0.055 * loud)
                .foregroundStyle(sky.lit ? Jos.nightInk : Jos.ink).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Up here only what is planned. What still needs you says its own name, on the string.
    @ViewBuilder private func planned(_ stop: RadarStop, _ high: Double, _ late: Bool, _ room: Int, _ wide: Bool) -> some View {
        // On a wide screen two next to each other, each as high as the room allows. Three would be too
        // narrow for a name like "Birthday party at the neighbours" to stay on one line.
        let things = stop.planned, rows = max(1, room)
        let across = wide && room > 0 ? min(2, max(1, (things.count + rows - 1) / rows)) : 1
        let fit = room * across, shown = things.count > fit ? max(0, fit - 1) : things.count
        let size: Double = high <= 712 ? 24 : things.count > 2 || high <= 760 ? 28 : 44
        if things.isEmpty && stop.berries.isEmpty {
            Text(tr("Nothing planned")).font(Jos.font(size)).tracking(-0.035 * size).foregroundStyle(sky.lit ? Jos.nightInk : Jos.ink)
                .padding(.top, high <= 712 ? Jos.s1 : Jos.s3)
        } else if !things.isEmpty {
            HStack(alignment: .top, spacing: Jos.s5) {
                ForEach(0..<across, id: \.self) { k in
                    VStack(alignment: .leading, spacing: high <= 712 ? Jos.s2 : high <= 760 || things.count > 2 ? Jos.s3 : Jos.s4) {
                        ForEach(Array(things.prefix(shown).dropFirst(k * rows).prefix(rows))) { entry($0, size, late) }
                        if k == across - 1, things.count > shown {
                            let more = things.count - shown
                            word(shown > 0 ? tr("And {1} more", more) : more == 1 ? tr("1 thing planned") : tr("{1} things planned", more), late) { open = true }
                        }
                    }
                    .frame(maxWidth: across > 1 ? .infinity : nil, alignment: .leading)
                }
            }
            .padding(.top, high <= 712 ? Jos.s1 : Jos.s3)
        }
    }

    /// One planned thing: what it is and when. What can be opened opens with a tap.
    private func entry(_ thing: RadarThing, _ size: Double, _ late: Bool) -> some View {
        Button {
            guard let opens = thing.opens else { return }
            sky.touch(hue)
            sky.rest()
            nav.open(opens)
        } label: {
            VStack(alignment: .leading, spacing: Jos.s1) {
                Text(thing.what).font(Jos.font(size)).tracking(-0.035 * size).foregroundStyle(sky.lit ? Jos.nightInk : Jos.ink)
                    // A long name takes a second line and keeps its size, so one column reads like the next.
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text.fact(thing.about).foregroundStyle(late ? Jos.sun : sky.lit ? Jos.nightInk : Jos.muted)
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(thing.opens != nil)
    }

    /// A word you can tap, with a bead before it like the ones on the string: there is more here.
    private func word(_ text: String, _ late: Bool, _ act: @escaping () -> Void) -> some View {
        Button {
            withAnimation(still ? nil : .easeOut(duration: 0.25)) { act() }
        } label: {
            HStack(spacing: Jos.s2) {
                Circle().fill(late ? Jos.sun : sky.lit ? Jos.nightInk : Jos.ink).frame(width: 9, height: 9)
                Text.fact(text).foregroundStyle(late ? Jos.sun : sky.lit ? Jos.nightInk : Jos.ink)
            }
            .padding(.vertical, Jos.s3).padding(.trailing, Jos.s4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -Jos.s3)
        .accessibilityLabel(text)
    }

    /// Everything planned on this day, when it does not fit above the string: a list you can read to the end.
    private func everything(_ stop: RadarStop, _ high: Double, _ late: Bool, _ wide: Bool) -> some View {
        let size: Double = high <= 712 ? 24 : 28
        let one = GridItem(.flexible(), spacing: Jos.s5, alignment: .topLeading)
        return VStack(alignment: .leading, spacing: Jos.s4) {
            word(tr("Back to the string"), late) { open = false }
            ScrollView {
                LazyVGrid(columns: wide ? [one, one] : [one], alignment: .leading, spacing: high <= 712 ? Jos.s3 : Jos.s4) {
                    ForEach(stop.planned) { entry($0, size, late).frame(maxWidth: .infinity, alignment: .leading) }
                }
                .padding(.bottom, Jos.s5)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, high <= 712 ? Jos.s3 : Jos.s4)
    }

    /// What the dial of an opened berry offers: more than done. The assistant you picked gets a question about
    /// that one thing, your partner a few words in the messaging app you picked. You send them yourself.
    private func choices(_ berry: Berry, _ all: [Horizon]) -> [Launch] {
        let settings = model.store.settings, partner = settings.partnerName.trimmingCharacters(in: .whitespaces)
        var list: [Launch] = []
        if Outward.question(berry, model) != nil {
            let assistant = Reach.assistant(settings.assistant)
            list.append(Launch(kind: .ask, name: assistant.ask, note: assistant.note))
        }
        if Outward.draft(berry, model) != nil {
            list.append(Launch(kind: .write, name: tr("Write to {1}", partner.isEmpty ? tr("your partner") : partner), note: Reach.messenger(settings.messenger).note))
        }
        list.append(Launch(kind: .done, name: tr("Done"), note: berry.done))
        list.append(Launch(kind: .skip, name: tr("Not needed"), note: berry.skip))
        return list
    }

    /// The opened berry is put away, and the sky goes with it.
    private func shut() {
        withAnimation(still ? nil : .easeOut(duration: 0.25)) { taken = nil }
        sky.rest(0.15)
    }

    /// The cord of an opened berry was pulled. `sun` is where the sun is on the screen by now.
    private func launch(_ choice: Launch, _ berry: Berry, _ all: [Horizon], _ sun: CGPoint) {
        switch choice.kind {
        case .done, .skip:
            guard let cord = sim.cords.first(where: { $0.berry.id == berry.id }) else { return shut() }
            withAnimation(still ? nil : .easeOut(duration: 0.25)) { taken = nil }
            // The sky keeps the color the dial gave it, and goes quiet from there.
            sky.rest()
            sim.toggle(cord, gone: choice.kind == .skip)
        case .ask:
            guard let question = Outward.question(berry, model, shaped[berry.id]) else { return shut() }
            // With no app of its own to open, the sun draws back and the phone asks which app gets the question.
            leave(sun) { Outward.ask(question, model) { taken = nil; home(); sharing = question } }
        case .write:
            guard let draft = Outward.draft(berry, model) else { return shut() }
            // Without the app the sun draws back, and the words go to the share sheet.
            leave(sun) { Outward.write(draft, model) { taken = nil; home(); sharing = draft } }
        }
    }

    /// Out to another app in one movement: the sun grows in the middle of the dial, shoots to the edge and
    /// pulls across. The app is asked for when it takes hold of the edge, so it comes in behind the pull.
    private func leave(_ sun: CGPoint, _ open: @escaping () -> Void) {
        sky.out(from: sun)
        DispatchQueue.main.asyncAfter(deadline: .now() + (still ? 0.1 : Out.ask)) {
            open()
            // Under the sun, once it is over everything, the string is put back: that is what you come home to.
            DispatchQueue.main.asyncAfter(deadline: .now() + (still ? 0.15 : Out.total - Out.ask + 0.05)) { taken = nil }
            // The other app never came: the sun draws back by itself.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if UIApplication.shared.applicationState == .active { home() } }
        }
    }

    /// The sun that went out draws back in, to the sun on the string, and the sky goes quiet.
    private func home() {
        guard sky.flood != nil else { return }
        taken = nil
        sky.ebb(to: CGPoint(x: lineAt.minX + sim.sun.x, y: lineAt.minY + sim.sun.y), radius: R)
        sky.rest(0.5)
    }

    private func act(_ berry: Berry, _ done: Bool, _ skip: Bool) {
        model.store.settle(berry.id, berry.act, done: done, skip: skip)
    }

    // MARK: The string

    private func line(_ all: [Horizon], _ height: Double, _ gutter: Double, _ bar: Double) -> some View {
        Stage(height: height) { g, size, dt, t in
            let lit = sky.lit, pal = Pal(sky), bead = lit ? Jos.nightInk : Jos.dot, late = sky.late
            let W = size.width
            sim.w = W
            sim.edge = gutter + R
            sim.reach = josClamp(height - bar - 214, 90, 140)
            sim.step(dt, still)
            let k = sim.k, at = sim.now, end = sim.last, p = josClamp(sim.pos.x, -0.3, end + 0.3), z = sim.zoom.x
            let sx = sim.edge + p * sim.travel(k)
            let edge = sim.edge, far = all.indices.map { sim.travel($0) }, dip = sim.dip.x, hum = sim.hum.x
            func X(_ h: Int, _ i: Int) -> Double { edge + Double(i) * far[h] * pow(ZOOM, Double(h) - z) }
            let seen = all.indices.map { josClamp(1 - abs(Double($0) - z) * 1.7, 0, 1) }
            let idle = still ? 0 : sin(t * 1.1) * 1.4
            for cord in sim.cords { cord.load.step(dt, still) }
            // What still hangs there pulls the string down a little. Take it off and the string rises.
            let weights = sim.cords.filter { seen[$0.berry.h] > 0 }.map { c in
                (X(c.berry.h, c.berry.i), c.load.x * 9 * min(1, 2 / Double(c.of)) * seen[c.berry.h], josClamp(sim.travel(c.berry.h) * 0.8, 40, 90))
            }
            func bell(_ d: Double, _ w: Double) -> Double { exp(-pow(d / w, 2)) }
            func f(_ x: Double) -> Double {
                var y = MID + (idle + dip) * bell(x - sx, W * 0.2) + hum * sin((x + 20) / (W + 40) * .pi * 5)
                for (wx, w, wide) in weights { y += w * bell(x - wx, wide) }
                return y
            }
            var string = Path()
            let steps = max(80, Int(W / 8))
            for n in 0...steps {
                let x = josMix(-20, W + 20, Double(n) / Double(steps)), point = CGPoint(x: x, y: f(x))
                if n == 0 { string.move(to: point) } else { string.addLine(to: point) }
            }
            g.string(string, pal.ink)
            // A bead on the string is something planned, a speck is an empty moment.
            for (h, horizon) in all.enumerated() where seen[h] > 0 {
                for (i, stop) in horizon.stops.enumerated() {
                    let x = X(h, i), planned = !stop.planned.isEmpty
                    g.ball(x, f(x), planned ? 5.5 : 1.8, pal.ink.opacity(seen[h] * (planned ? 1 : 0.55)))
                }
            }
            let stretch = still ? 0 : josClamp(abs(sim.pos.v) * 0.02, 0, 0.13), rx = R * (1 + stretch), ry = R * (1 - stretch * 0.7)
            g.fill(Path(ellipseIn: CGRect(x: sx - rx, y: f(sx) - ry, width: 2 * rx, height: 2 * ry)), with: .color(pal.glow))
            sim.sun = CGPoint(x: sx, y: f(sx))

            let slots = sim.slots(k, at, gutter), gap = josClamp(W * 0.05, 20, 64)
            let wide = min(slots.count > 1 ? 250 : 320, (W - 2 * gutter - Double(slots.count - 1) * gap) / Double(max(1, slots.count)))
            // The names under the low ones always fit on the screen: with more to say, the cord is shorter.
            func name(_ s: String, _ ink: Color) -> GraphicsContext.ResolvedText { g.resolve(Text(s).font(Jos.font(22)).tracking(-0.66).foregroundColor(ink)) }
            var tall = 0.0
            for c in slots {
                let big = [c.berry.what, c.berry.done, c.berry.skip].map { name($0, pal.ink).measure(in: CGSize(width: wide, height: 120)).height }.max() ?? 0
                tall = max(tall, big + Jos.s1 + g.fact(c.berry.about, pal.muted).measure(in: CGSize(width: wide, height: 60)).height)
            }
            let low = max(50, min(sim.reach, size.height - bar - MID - 14 - 23 - tall - 4))

            // More than fit next to each other hang under each other on one cord from the sun, each with its
            // name beside it: a list. Longer than the room, it moves up and down under a finger.
            let rows = sim.listed(k, at, gutter) ? sim.hanging(k, at) : []
            func faded(_ y: Double) -> Double { josClamp((y - MID - 52) / 20, 0, 1) * josClamp((size.height + 10 - y) / 24, 0, 1) }
            for c in sim.cords { c.row = nil; c.text = nil }
            sim.over = 0
            if !rows.isEmpty {
                let ax = X(k, at), ay = f(ax), want = min(260, W - 2 * gutter - 37), right = ax > W * 0.5 || UserDefaults.standard.bool(forKey: "names-left")
                // The names stand on the side where there is room for them.
                let lx = right ? josClamp(ax, min(W - edge, gutter + want + 26), W - edge) : josClamp(ax, edge, max(edge, W - gutter - 26 - want))
                let room = min(420, right ? lx - 26 - gutter : W - gutter - lx - 26)
                var top = MID + 58.0, through: [CGPoint] = []
                for c in rows {
                    let (what, note) = c.words
                    let big = name(what, c.open ? pal.ink : pal.muted), small = g.fact(note, late ? Jos.sun : pal.muted)
                    let bigSize = big.measure(in: CGSize(width: room, height: 120)), smallSize = small.measure(in: CGSize(width: room, height: 60))
                    c.down.target = top + 14 - MID
                    c.side.target = lx - ax + (c.g?.dx ?? 0)
                    c.size.target = 11
                    c.side.d = 14                        // in a list they hang still, so the names can be read
                    for s in [c.down, c.side, c.size] { s.step(dt, still) }
                    c.x = ax + c.side.x
                    c.y = MID + c.down.x - sim.roll.x
                    c.listed = true
                    c.show = josClamp(c.show + dt * 6, 0, 1)
                    let high = max(48, bigSize.height + Jos.s1 + smallSize.height + Jos.s3), fade = faded(c.y)
                    if fade > 0.5 {
                        c.row = (c.y - 14, c.y - 14 + high)
                        let long = max(bigSize.width, smallSize.width) + 1
                        c.text = CGRect(x: right ? c.x - 26 - long : c.x + 26, y: c.y - 14, width: long, height: bigSize.height + Jos.s1 + smallSize.height)
                    }
                    var words = g
                    words.opacity = c.show * fade * seen[k]
                    words.draw(big, in: CGRect(x: right ? c.x - 26 - bigSize.width : c.x + 26, y: c.y - 14, width: bigSize.width + 1, height: bigSize.height + 1))
                    words.draw(small, in: CGRect(x: right ? c.x - 26 - smallSize.width : c.x + 26, y: c.y - 14 + bigSize.height + Jos.s1, width: smallSize.width + 1, height: smallSize.height + 1))
                    if c.y >= MID + 52 { through.append(CGPoint(x: c.x, y: c.y)) }
                    top += high
                }
                sim.over = max(0, top - (size.height - bar - 4))
                // The cord they hang on comes down from the sun and goes through each of them.
                if through.count < rows.count { through.insert(CGPoint(x: lx, y: MID + 52), at: 0) }
                if let first = through.first {
                    var cord = Path()
                    let drop = first.y - ay
                    cord.move(to: CGPoint(x: ax, y: ay))
                    cord.addCurve(to: first, control1: CGPoint(x: ax, y: ay + drop * 0.6), control2: CGPoint(x: first.x, y: first.y - drop * 0.5))
                    for point in through.dropFirst() { cord.addLine(to: point) }
                    var layer = g
                    layer.opacity = seen[k]
                    layer.string(cord, pal.ink)
                }
            }

            for (n, c) in sim.cords.enumerated() where seen[c.berry.h] > 0 || c.fly != nil {
                let slot = slots.firstIndex { $0 === c }, here = slot != nil, line = rows.contains { $0 === c }
                let ax = X(c.berry.h, c.berry.i), ay = f(ax)
                // Where things hang at the sun: one under it, more next to each other, each with room for its name.
                let lean = ax < W * 0.4 ? 0 : ax > W * 0.6 ? 1 : 0.5
                if !line {
                    if c.listed { c.listed = false; c.show = 0; c.side.d = 4 }
                    var hung = ax
                    if let slot, slots.count > 1 {
                        let whole = wide * Double(slots.count) + gap * Double(slots.count - 1)
                        let from = josClamp(ax - josMix(R, whole - R, lean), gutter, W - gutter - whole)
                        hung = from + Double(slot) * (wide + gap) + josMix(R, wide - R, lean)
                    }
                    // Next to the sun they hang short, and so does everything while a list is open: out of its way.
                    let near = c.berry.h == k && (!rows.isEmpty || abs(Double(c.berry.i - at)) * sim.travel(k) < 64)
                    let fan = c.off * min(18, 64 / Double(max(1, c.of - 1)))
                    // A berry hangs low, a ring a little higher: its weight is off the string.
                    c.down.target = (c.open ? (here ? low : near ? 26 : 44) : here ? min(low, 62) : near ? 22 : 32) + (c.g?.dy ?? 0)
                    c.side.target = (here ? hung - ax : fan) + (c.g?.dx ?? 0)
                    c.size.target = here ? 13 : c.open ? 6 : 5
                    if !still { c.side.v += (-sim.pos.v * 26 + sin(t * 0.9 + Double(n) * 1.7) * 9) * dt }
                    for s in [c.down, c.side, c.size] { s.step(dt, still) }
                    c.x = ax + c.side.x
                    c.y = ay + max(0, c.down.x)
                    c.show = josClamp(c.show + (here ? 1 : -1) * dt * 6, 0, 1)
                }
                let x = c.x, y = c.y
                var layer = g
                layer.opacity = seen[c.berry.h] * (line ? faded(y) : 1)
                if !line, c.open || here || c.down.x > 3 {
                    layer.string(Path { $0.move(to: CGPoint(x: ax, y: ay)); $0.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: ax, y: josMix(ay, y, 0.55))) }, pal.ink)
                }
                let r = max(0, c.size.x)
                if c.open { layer.ball(x, y, r, bead) } else if r > 0.5 { var hole = layer; hole.blendMode = .destinationOut; hole.ball(x, y, r, .black); layer.ring(x, y, r, pal.ink) }
                if var b = c.fly {                       // thrown: the ball leaves, the cord springs back without it
                    b.vy += 2400 * dt
                    b.x += b.vx * dt
                    b.y += b.vy * dt
                    g.ball(b.x, b.y, 13, bead)
                    c.fly = b.y > size.height + 60 || c.open ? nil : b
                }
                if !line, c.show > 0.01 {                // the name goes with the ball but never off the screen
                    let (what, note) = c.words
                    let big = name(what, pal.ink)
                    let small = g.fact(note, late ? Jos.sun : pal.muted)
                    let bigSize = big.measure(in: CGSize(width: wide, height: 120)), smallSize = small.measure(in: CGSize(width: wide, height: 60))
                    let w = max(bigSize.width, smallSize.width) + 1
                    let left = josClamp(x - josMix(R, w - R, lean), gutter, max(gutter, W - gutter - w))
                    if here { c.text = CGRect(x: left, y: y + 23, width: w, height: bigSize.height + Jos.s1 + smallSize.height) }
                    var words = g
                    words.opacity = c.show * seen[c.berry.h]
                    words.draw(big, in: CGRect(x: left + (w - bigSize.width) * lean, y: y + 23, width: bigSize.width + 1, height: bigSize.height + 1))
                    words.draw(small, in: CGRect(x: left + (w - smallSize.width) * lean, y: y + 23 + bigSize.height + Jos.s1, width: smallSize.width + 1, height: smallSize.height + 1))
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                // Moving along the string is quiet, and so is moving the list. The sky comes for a berry
                // in your hand, and in the list for the one you tap or throw aside.
                let fresh = !sim.busy
                sim.down(value.startLocation, gutter)
                if fresh, sim.pulling, !sim.reading, !sim.listed(sim.k, sim.now, gutter) { sky.touch(hue) }
                sim.move(value.location, value.translation)
            }
            .onEnded { value in
                let berry = sim.pulling, list = sim.listed(sim.k, sim.now, gutter)
                let acted = sim.up(value.location)
                if acted, list { sky.touch(hue) }
                if acted || (berry && !list) { sky.rest() }
            })
        // What hangs at the sun, where it hangs. The drawing moves by itself, so this looks again now and then.
        .overlay { TimelineView(.periodic(from: .now, by: 0.4)) { _ in JosParts(name: tr("What needs you"), parts: hanging()) } }
    }

    /// Each berry under the sun and the words beside it, the sun itself, and the stop to either side of it.
    private func hanging() -> [JosPart] {
        var all: [JosPart] = []
        func box(_ x: Double, _ y: Double) -> CGRect { CGRect(x: x - 22, y: y - 22, width: 44, height: 44) }
        for cord in sim.hanging(sim.k, sim.now) where cord.show > 0.5 && !(cord.listed && cord.row == nil) {
            let berry = cord.berry
            all.append(JosPart(id: berry.id, says: cord.open ? "\(berry.what), \(berry.about)" : cord.gone ? berry.skip : berry.done,
                               value: cord.open ? tr("To do") : tr("Done"), frame: box(cord.x, cord.y), act: { sim.toggle(cord) }))
            if cord.open, let text = cord.text { all.append(JosPart(id: "open " + berry.id, says: tr("Open {1}", berry.what), frame: text, act: { sim.opens(berry) })) }
        }
        let far = sim.travel(sim.k)
        if sim.now > 0 { all.append(JosPart(id: "nearer", says: tr("One nearer"), frame: box(sim.sun.x - far, MID), act: { sim.go(sim.k, sim.now - 1) })) }
        if Double(sim.now) < sim.last { all.append(JosPart(id: "further", says: tr("One further"), frame: box(sim.sun.x + far, MID), act: { sim.go(sim.k, sim.now + 1) })) }
        all.append(JosPart(id: "next", says: tr("Next thing"), frame: box(sim.sun.x, sim.sun.y), act: { sim.next() }))
        return all
    }
}

// MARK: The ring: how far you look

/// Turn it and the moon inside fills up: a crescent is days, half is weeks, full is months.
/// Three dots around it show where something still needs you.
struct RadarRing: View {
    @ObservedObject var sim: RadarSim
    var name: String
    var touch: () -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Stage(height: 104) { g, _, _, t in
            let lit = sky.lit, pal = Pal(sky), bead = lit ? Jos.nightInk : Jos.dot
            let phase = [0.17, 0.5, 1.0], x = mod(sim.spin.x, 3), i = Int(x) % 3
            let moon = josClamp(josMix(phase[i], phase[(i + 1) % 3], x - Double(i)), 0.03, 1)
            var face = g
            face.translateBy(x: 44, y: 40)
            var tilt = face
            tilt.rotate(by: .degrees(-24 + (still ? 0 : sin(t * 0.5) * 2) + josClamp(sim.spin.v * 4, -20, 20)))
            tilt.fill(josMoon(18, moon), with: .color(pal.glow))
            tilt.ring(0, 0, 18, pal.ink.opacity(0.4))
            face.ring(0, 0, 29, pal.ink)
            var turn = face
            turn.rotate(by: .degrees(sim.spin.x * 120))
            for n in 1..<40 {
                var tick = turn
                tick.rotate(by: .degrees(Double(n) * 9))
                tick.string(Path { $0.move(to: CGPoint(x: 0, y: -29)); $0.addLine(to: CGPoint(x: 0, y: -25)) }, pal.ink.opacity(0.45))
            }
            turn.string(Path { $0.move(to: CGPoint(x: 0, y: -29)); $0.addLine(to: CGPoint(x: 0, y: -23.5)) }, pal.glow, 4)
            for k in 0..<3 {
                let a = Double(k) * 120 * .pi / 180, on = !sim.left(k).isEmpty
                face.ball(36 * sin(a), -36 * cos(a), 3, on ? bead : pal.ink.opacity(0.35))
            }
            g.put(g.fact(name, sky.late ? Jos.sun : pal.muted), 44, 89, .center)
        }
        .frame(width: 88)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                if sim.turning == nil { sim.ringDown(); touch() }
                let angle = atan2(value.location.x - 44, -(value.location.y - 40)) * 180 / .pi
                sim.ringMove(angle, hypot(value.translation.width, value.translation.height))
            }
            .onEnded { _ in
                sim.ringUp()
                sky.rest(1.3)
            })
        .accessibilityRepresentation {
            Button(tr("How far you look: {1}", name)) { sim.ringDown(); sim.ringUp() }
        }
    }
}
