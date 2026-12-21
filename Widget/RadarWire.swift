#if RADAR_WIDGET
import AppIntents
#endif
import RadarCore
import SwiftUI
import WidgetKit

// The widget, after the Family Radar widget made for the Claude app. A ring with a moon in it sets how far
// you look: days, weeks or months. A wire carries what is there: a berry needs you, a ring is taken care of,
// a bead is planned. The panel is quiet; touch it and the sky comes for a moment.
// This file is in the app too, so the app can show the widget for a picture. The taps are the widget's alone:
// what is in both may be carried out by either, and then a tap on the Home Screen depends on the app.

enum WireSize { case small, medium, large }

// MARK: Colors

struct WireLook {
    var ground: Color, ink: Color, gray: Color, berry: Color, light: Color

    private static func pair(_ light: UInt32, _ dark: UInt32, _ darkAlpha: Double = 1) -> Color {
        func color(_ hex: UInt32, _ alpha: Double) -> UIColor {
            UIColor(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? color(dark, darkAlpha) : color(light, 1) })
    }

    static let panel = WireLook(ground: pair(0xE4E6E3, 0x121416), ink: pair(0x14171A, 0xE8EAE7), gray: pair(0x555C60, 0xE8EAE7, 0.7),
                                berry: pair(0xE2531A, 0xF06F35), light: pair(0xE2531A, 0xF06F35))
    /// The sky of days, of weeks and of months. At night the panel stays dark.
    static let sky: [WireLook] = [0xF5AB3F, 0xEF832F, 0xE95C20].map {
        WireLook(ground: pair($0, 0x121416), ink: pair(0x15120F, 0xE8EAE7), gray: pair(0x15120F, 0xE8EAE7, 0.7),
                 berry: pair(0x15120F, 0xF06F35), light: pair(0xFFF6DF, 0xF06F35))
    }
}

// MARK: What is on the wire

/// The rows the app wrote down, hung on today's wire. Nothing is in two of the three ranges.
struct Wire {
    struct Item: Identifiable {
        var row: Snapshot.Row
        /// Days from today to where it hangs, and to the day it is about.
        var at: Int
        var far: Int
        var view: Int
        var stop: Int
        var id: String { row.id }
        var need: Bool { row.kind == .need }
        var open: Bool { need && !row.isDone }
        /// Taken care of today: it keeps its place among what needs you.
        var fresh = false
        /// For how many days it has been waiting.
        var late = 0
        var title: String { need && row.isDone ? (row.skipped ? row.skip : row.done) : row.what }
    }

    static let names = [tr("Days"), tr("Weeks"), tr("Months")], spans = [tr("Next 7 days"), tr("Next 4 weeks"), tr("Further out")], stops = [7, 4, 5]

    var loaded: Bool
    var items: [Item] = []
    /// The next holiday, in a few words, and from which day the rows are when they are old.
    var holiday = ""
    var stale = ""
    private var today: Date
    private var now: Date
    private var calendar: Calendar

    init(_ snapshot: Snapshot?, now: Date, calendar: Calendar = .current) {
        self.calendar = calendar
        self.now = now
        today = calendar.startOfDay(for: now)
        loaded = snapshot != nil
        guard let snapshot else { return }
        let today = today
        func until(_ date: Date) -> Int { calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0 }
        func month(_ date: Date) -> Date { calendar.dateInterval(of: .month, for: date)?.start ?? date }
        func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }
        for row in snapshot.rows where row.last >= today && row.kind != .school {
            let far = until(row.date)
            // Taken care of on an earlier day: the ring hangs on the day it was for.
            let at = row.kind == .need && row.isDone && row.day < today ? max(0, far) : max(0, until(row.day))
            let place = at < 7 ? (0, at) : at < 35 ? (1, at / 7 - 1) : (2, calendar.dateComponents([.month], from: month(day(35)), to: month(day(at))).month ?? 0)
            let fresh = row.isDone && (row.settledOn.map { calendar.isDate($0, inSameDayAs: today) } ?? false)
            items.append(Item(row: row, at: at, far: far, view: place.0, stop: place.1, fresh: fresh, late: max(0, -until(row.day))))
        }
        if let next = snapshot.rows.filter({ ($0.kind == .holiday || $0.kind == .school) && $0.last >= today }).min(by: { $0.date < $1.date }) {
            holiday = next.what + " " + (until(next.date) <= 0 ? tr("now") : Wire.far(until(next.date)))
        }
        if now.timeIntervalSince(snapshot.generated) > 2 * 86400 { stale = tr("From ") + Wire.short(snapshot.generated) }
    }

    var open: [Item] { items.filter(\.open).sorted { ($0.at, $0.far) < ($1.at, $1.far) } }
    /// Where something still needs you: in the days, the weeks, the months.
    var left: [Bool] { (0..<3).map { k in items.contains { $0.open && $0.view == k } } }
    /// The range the first thing that needs you is in.
    var home: Int { open.first?.view ?? 0 }
    var head: String { !loaded ? "MindBerries" : open.isEmpty ? tr("All clear") : open.count == 1 ? tr("1 needs you") : tr("{1} need you", open.count) }

    /// What needs you comes first, and what you took care of today keeps its place there.
    /// Then what is planned and what was taken care of before, by the day.
    func list(_ view: Int) -> [Item] {
        let here = items.filter { $0.view == view }
        return here.filter { $0.open || $0.fresh }.sorted { ($0.at, $0.far, $0.id) < ($1.at, $1.far, $1.id) }
            + here.filter { !$0.open && !$0.fresh }.sorted { ($0.at, $0.need ? 0 : 1, $0.row.date) < ($1.at, $1.need ? 0 : 1, $1.row.date) }
    }

    func planned(_ view: Int, _ stop: Int) -> Bool { items.contains { !$0.need && $0.view == view && $0.stop == stop } }

    /// For the stand: what is planned next. Something of today counts until it ends, and what has a time
    /// goes before what takes all day.
    var next: Item? {
        let ahead = items.filter { !$0.need && $0.far >= 0 && $0.row.last > now }.sorted { ($0.row.date, $0.id) < ($1.row.date, $1.id) }
        let here = ahead.filter { $0.far == 0 }
        return here.first { !$0.row.time.isEmpty } ?? here.first ?? ahead.first
    }

    /// Something of today with a time: from when to when, in hours of the day, and whether it is over.
    struct Span {
        var from: Double, to: Double
        var over: Bool
    }

    /// For the stand: today's things with a time, the first one first.
    var day: [Span] {
        func hour(_ date: Date) -> Double {
            guard calendar.isDate(date, inSameDayAs: today) else { return 24 }
            let c = calendar.dateComponents([.hour, .minute], from: date)
            return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
        }
        return items.filter { !$0.need && $0.far == 0 && !$0.row.time.isEmpty }.sorted { $0.row.date < $1.row.date }
            .map { Span(from: hour($0.row.date), to: hour($0.row.last), over: $0.row.last <= now) }
    }

    /// For the stand: what hangs on today. What still needs you first, then what you took care of today.
    var hung: [Item] {
        items.filter { $0.need && $0.at == 0 && ($0.open || $0.fresh) }.sorted { ($0.open ? 0 : 1, $0.far, $0.id) < ($1.open ? 0 : 1, $1.far, $1.id) }
    }

    /// For the stand: when it is and, for a kids' thing, whose it is. Once it runs: until when, and who picks up.
    func stand(_ item: Item) -> [String] {
        let row = item.row, times = row.time.split(separator: "–").map(String.init)
        // What is yours goes before what is somebody else's: "you pick up" before "Alex goes".
        let yours = [row.who, row.fetch].compactMap { $0 }.first { $0.hasPrefix("you") } ?? row.who
        if item.far > 0 { return [brief(item)] + (yours.map { [$0] } ?? []) }
        if times.isEmpty { return [tr("Today")] }
        if row.date <= now { return [times.count > 1 ? tr("Until ") + times[1] : tr("Now")] + ((row.fetch ?? row.who).map { [$0] } ?? []) }
        return [row.time] + (yours.map { [$0] } ?? [])
    }

    // MARK: Words

    static func far(_ n: Int) -> String { n == 0 ? tr("today") : n == 1 ? tr("tomorrow") : n > 20 ? tr("in {1} weeks", Int((Double(n) / 7).rounded())) : tr("in {1} days", n) }
    static func short(_ date: Date) -> String { date.formatted(.dateTime.day().month(.abbreviated)) }

    private func name(_ item: Item) -> String {
        item.far > 1 ? item.row.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).replacingOccurrences(of: ",", with: "")
            : item.far == 1 ? tr("Tomorrow") : item.far < 0 ? tr("Now") : tr("Today")
    }

    /// The second line of a row: the day, and the time or how far off it is.
    func line(_ item: Item) -> String {
        let day = name(item)
        if item.need && item.row.isDone { return (item.row.skipped ? tr("Not needed") : tr("Done")) + " · " + day }
        if item.far < 0 { return calendar.startOfDay(for: item.row.last) > today ? tr("Now · until ") + Wire.short(item.row.last) : tr("Now") }
        if !item.row.time.isEmpty && item.far < 7 { return day + " · " + item.row.time }
        return item.far > 1 ? day + " · " + Wire.far(item.far) : day
    }

    /// The same, for where there is little room.
    func brief(_ item: Item) -> String {
        if item.need && item.row.isDone { return item.row.skipped ? tr("Not needed") : tr("Done") }
        let start = item.row.time.split(separator: "–").first.map(String.init) ?? ""
        if !start.isEmpty && item.far > 0 && item.far < 7 { return item.row.date.formatted(.dateTime.weekday(.abbreviated)) + " · " + start }
        if !start.isEmpty && item.far == 0 { return tr("Today · ") + start }
        return name(item)
    }
}

// MARK: Taps

#if RADAR_WIDGET
/// A tap on the ring: it turns, and you look further.
struct TurnRing: AppIntent {
    static let title: LocalizedStringResource = "Turn the ring"
    static let isDiscoverable = false

    @Parameter(title: "Small widget") var small: Bool

    init() {}
    init(small: Bool) { self.small = small }

    func perform() async throws -> some IntentResult {
        Storage.trace("tap ring")
        Storage.tapped("ring")
        var state = Storage.loadWidget()
        if small { state.spin += 1 } else { state.turn += 1 }
        state.touched = Date()
        Storage.save(state)
        return .result()
    }
}

/// A tap on a berry: it is taken care of. The same tap on the ring takes that back.
struct PullBerry: AppIntent {
    static let title: LocalizedStringResource = "Take care of it"
    static let isDiscoverable = false

    @Parameter(title: "What") var id: String

    init() {}
    init(id: String) { self.id = id }

    func perform() async throws -> some IntentResult {
        Storage.trace("tap berry")
        Storage.tapped("berry")
        guard var snapshot = Storage.loadSnapshot(), let k = snapshot.rows.firstIndex(where: { $0.id == id }), let act = snapshot.rows[k].act else { return .result() }
        let done = !snapshot.rows[k].isDone
        // The app reads this when it opens, and takes it from there.
        guard var store = Storage.savedStore() else { return .result() }
        store.settle(id, act, done: done, skip: false)
        Storage.save(store)
        snapshot.rows[k].isDone = done
        snapshot.rows[k].skipped = false
        snapshot.rows[k].settledOn = done ? Date() : nil
        Storage.save(snapshot)
        var state = Storage.loadWidget()
        state.touched = Date()
        Storage.save(state)
        return .result()
    }
}
#endif

// MARK: Shapes

/// The lit part of the moon: a half circle and the edge of the shadow. It leans a little.
struct WireMoon: Shape {
    var lit: Double

    func path(in rect: CGRect) -> Path {
        let k = cos(.pi * lit), lean = -24 * Double.pi / 180, r = min(rect.width, rect.height) / 2
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.midX + (x * cos(lean) - y * sin(lean)) * r, y: rect.midY + (x * sin(lean) + y * cos(lean)) * r)
        }
        var path = Path()
        for i in 0...24 {
            let a = Double(i) / 24 * .pi
            if i == 0 { path.move(to: point(sin(a), -cos(a))) } else { path.addLine(to: point(sin(a), -cos(a))) }
        }
        for i in stride(from: 23, to: 0, by: -1) {
            let a = Double(i) / 24 * .pi
            path.addLine(to: point(k * sin(a), -cos(a)))
        }
        path.closeSubpath()
        return path
    }
}

/// A wire from one point straight to another, open where a ring hangs on it.
struct WireLine: Shape {
    var from: CGPoint, to: CGPoint
    var gaps: [(at: Double, r: Double)] = []

    func path(in rect: CGRect) -> Path {
        let long = hypot(to.x - from.x, to.y - from.y)
        guard long > 0 else { return Path() }
        func point(_ d: Double) -> CGPoint { CGPoint(x: from.x + (to.x - from.x) * d / long, y: from.y + (to.y - from.y) * d / long) }
        var path = Path(), at = 0.0
        for gap in gaps.sorted(by: { $0.at < $1.at }) {
            if gap.at - gap.r > at { path.move(to: point(at)); path.addLine(to: point(min(long, gap.at - gap.r))) }
            at = max(at, gap.at + gap.r)
        }
        if at < long { path.move(to: point(at)); path.addLine(to: point(long)) }
        return path
    }
}

/// You turn the ring and the moon inside fills up: a crescent is days, half is weeks, full is months.
/// A dot outside is filled where something still needs you. Each tap spins it a turn and a third.
struct WireRing: View {
    var d: Double
    var turn: Int
    var left: [Bool]
    var look: WireLook

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { k in
                let a = Double(k) * 120 * .pi / 180
                Circle().fill(left[k] ? look.berry : look.ink.opacity(0.3)).frame(width: d * 0.08, height: d * 0.08)
                    .offset(x: 0.46 * d * sin(a), y: -0.46 * d * cos(a))
            }
            if d >= 60 { Circle().stroke(look.ink, lineWidth: 1.5).frame(width: d * 0.75, height: d * 0.75) }
            ZStack {
                Circle().stroke(look.ink.opacity(0.55), style: StrokeStyle(lineWidth: d * 0.06, dash: [1.5, d * 0.034])).frame(width: d * 0.67, height: d * 0.67)
                WireLine(from: CGPoint(x: d / 2, y: d * 0.135), to: CGPoint(x: d / 2, y: d * 0.22))
                    .stroke(look.light, style: StrokeStyle(lineWidth: max(3, d * 0.055), lineCap: .round))
            }
            .frame(width: d, height: d)
            .rotationEffect(.degrees(Double(turn) * 480))
            .animation(.bouncy(duration: 0.9), value: turn)
            Circle().stroke(look.ink.opacity(0.4), lineWidth: 1).frame(width: d * 0.46, height: d * 0.46)
            WireMoon(lit: [0.26, 0.5, 1][turn % 3]).fill(look.light).frame(width: d * 0.46, height: d * 0.46)
                .widgetAccentable()
        }
        .frame(width: d, height: d)
    }
}

// MARK: The widget itself

struct WireView: View {
    var wire: Wire
    var size: WireSize
    /// How often the ring was turned.
    var turn: Int
    /// Just touched: the sky is here.
    var sky = false

    private var view: Int { turn % 3 }
    private var look: WireLook { sky ? WireLook.sky[view] : .panel }
    private var list: [Wire.Item] { wire.list(view) }
    /// With nothing to show: two calm lines.
    private var calm: (String, String)? {
        !wire.loaded ? (tr("Open MindBerries"), tr("Nothing yet")) : list.isEmpty ? (tr("Nothing planned"), Wire.spans[view]) : nil
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                switch size {
                case .small: small(w, h)
                case .medium: medium(w, h)
                case .large: large(w, h)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
    }

    // MARK: Parts

    private func text(_ s: String, _ size: Double, _ weight: Font.Weight = .regular, gray: Bool = false) -> some View {
        Text(s).font(.system(size: size, weight: weight)).foregroundStyle(gray ? look.gray : look.ink).lineLimit(1)
    }

    /// The ring turns with a tap: on it, close around it, or on the word under it.
    private func ring(_ d: Double, word: Double? = nil, pad: Double = 0) -> some View {
        let face = VStack(spacing: word ?? 0) {
            WireRing(d: d, turn: turn, left: wire.left, look: look)
            if word != nil { text(Wire.names[view], 15, .semibold).frame(width: d, height: 18) }
        }
        .padding(pad)
        .contentShape(Rectangle())
        #if RADAR_WIDGET
        return Button(intent: TurnRing(small: size == .small)) { face }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Turn the ring. Now: {1}", Wire.names[view]))
        #else
        return face
        #endif
    }

    /// On the wire: a berry needs you and is a button. Taken care of, it is an open ring. A bead is planned.
    @ViewBuilder private func mark(_ item: Wire.Item, _ d: Double) -> some View {
        if item.need {
            let face = ZStack {
                if item.row.isDone {
                    Circle().stroke(look.ink, lineWidth: 1.5).frame(width: d - 1.5, height: d - 1.5)
                } else {
                    Circle().fill(look.berry).frame(width: d, height: d).widgetAccentable()
                }
            }
            .frame(width: 32, height: 40)
            .contentShape(Rectangle())
            #if RADAR_WIDGET
            Button(intent: PullBerry(id: item.id)) { face }
                .buttonStyle(.plain)
                .accessibilityLabel(item.row.isDone ? tr("Not done yet, {1}", item.row.what) : tr("Done, {1}", item.row.what))
            #else
            face
            #endif
        } else {
            Circle().fill(look.ink).frame(width: 11, height: 11).frame(width: 32, height: 40).accessibilityHidden(true)
        }
    }

    private func words(_ item: Wire.Item, _ second: String, lines: Int = 1) -> some View {
        VStack(alignment: .leading, spacing: lines > 1 ? 3 : 4) {
            Text(item.title).font(.system(size: 13, weight: item.need ? .semibold : .regular)).foregroundStyle(look.ink)
                .lineLimit(lines).minimumScaleFactor(lines > 1 ? 0.8 : 1).multilineTextAlignment(.leading).privacySensitive()
            text(second, 13, gray: true).privacySensitive()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ item: Wire.Item, _ height: Double) -> some View {
        HStack(spacing: 8) { mark(item, 18); words(item, wire.line(item)) }.frame(height: height)
    }

    /// Nothing in this range, or nothing written down yet: an open ring and two lines.
    private func still(_ calm: (String, String), _ d: Double, _ height: Double, lines: Int = 1) -> some View {
        HStack(spacing: size == .small ? 1 : 8) {
            Circle().stroke(look.ink, lineWidth: 1.5).frame(width: d - 1.5, height: d - 1.5).frame(width: 32, height: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(calm.0).font(.system(size: 13, weight: .semibold)).foregroundStyle(look.ink).lineLimit(lines).minimumScaleFactor(0.8)
                text(calm.1, 13, gray: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
    }

    /// The rows that fit, and how many do not.
    private func shown(_ fit: Int) -> (rows: [Wire.Item], more: Int) {
        list.count > fit ? (Array(list.prefix(fit - 1)), list.count - fit + 1) : (list, 0)
    }

    private func more(_ n: Int, _ height: Double) -> some View {
        HStack(spacing: 8) {
            Circle().fill(look.ink.opacity(0.55)).frame(width: 4, height: 4).frame(width: 32, height: 40)
            text(tr("And {1} more", n), 13, gray: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
    }

    /// Where the wire is open: at the rings of what is taken care of, and at the ring of an empty range.
    private func gaps(_ rows: [Wire.Item], first: Double, pitch: Double, from: Double, r: Double) -> [(at: Double, r: Double)] {
        if calm != nil { return [(first - from, r)] }
        return rows.enumerated().filter { $0.element.need && $0.element.row.isDone }.map { (first + Double($0.offset) * pitch - from, r) }
    }

    // MARK: Small: the count, the ring, and the first thing

    @ViewBuilder private func small(_ w: Double, _ h: Double) -> some View {
        // The first thing that still needs you, or else the first thing there is.
        let first = list.first(where: \.open) ?? list.first, hollow = calm != nil || (first.map { $0.need && $0.row.isDone } ?? false)
        WireLine(from: CGPoint(x: 29.6, y: 0), to: CGPoint(x: 29.6, y: hollow ? 85 : 92)).stroke(look.ink, lineWidth: 1.25)
        VStack(alignment: .leading, spacing: 0) {
            text(wire.loaded ? "\(wire.open.count)" : "–", 28, .bold).frame(height: 32).contentTransition(.numericText()).widgetAccentable()
            text(wire.open.count == 1 ? tr("needs you") : tr("need you"), 13, gray: true).minimumScaleFactor(0.8)
        }
        .frame(width: w - 46 - 62, height: 48, alignment: .topLeading)
        .offset(x: 46, y: 16)
        ring(44, pad: 10).offset(x: w - 70, y: 4)
        Group {
            if let calm { still(calm, 20, 58, lines: 2) }
            else if let first { HStack(spacing: 1) { mark(first, 20); words(first, wire.stale.isEmpty ? wire.brief(first) : wire.stale, lines: 2) }.frame(height: 58) }
        }
        .frame(width: w - 13 - 16, alignment: .leading)
        .offset(x: 13, y: 66)
    }

    // MARK: Medium: the ring on the left, two rows on the wire

    @ViewBuilder private func medium(_ w: Double, _ h: Double) -> some View {
        // The head says how many need you, so both rows are for what is there.
        let pitch = ((h - 66) / 2).rounded(.down), y0 = 48.0, part = (rows: Array(list.prefix(2)), more: 0)
        WireLine(from: CGPoint(x: 120, y: 0), to: CGPoint(x: 120, y: h), gaps: gaps(part.rows, first: y0 + pitch / 2, pitch: pitch, from: 0, r: 9))
            .stroke(look.ink, lineWidth: 1.25)
        ring(84, word: 6).offset(x: 16, y: 16)
        VStack(alignment: .leading, spacing: 0) {
            text(wire.stale.isEmpty ? wire.head : wire.stale, 15, .semibold).minimumScaleFactor(0.7).contentTransition(.numericText()).widgetAccentable()
                .frame(height: 32).padding(.leading, 40)
            if let calm { still(calm, 18, pitch) }
            ForEach(part.rows) { row($0, pitch) }
        }
        .frame(width: w - 124, alignment: .leading)
        .offset(x: 104, y: 16)
    }

    // MARK: Large: the wire comes from the right with what is planned, turns at the sun, and goes down with the rows

    @ViewBuilder private func large(_ w: Double, _ h: Double) -> some View {
        let r = 72.0, y = 114.0, x = 36.0, n = Wire.stops[view], gap = (w - 42 - x) / Double(n - 1)
        let y0 = 128.0, pitch = ((h - y0 - 8) / 5).rounded(.down), part = shown(5)
        WireLine(from: CGPoint(x: x, y: y), to: CGPoint(x: w, y: y)).stroke(look.ink, lineWidth: 1.25)
        WireLine(from: CGPoint(x: x, y: y), to: CGPoint(x: x, y: h), gaps: gaps(part.rows, first: y0 + pitch / 2, pitch: pitch, from: y, r: 9))
            .stroke(look.ink, lineWidth: 1.25)
        ForEach(1..<n, id: \.self) { i in
            let d = wire.planned(view, i) ? 11.0 : 4.0
            Circle().fill(look.ink).frame(width: d, height: d).offset(x: x + Double(i) * gap - d / 2, y: y - d / 2)
        }
        // The sun is now.
        Circle().fill(look.light).frame(width: 28, height: 28).offset(x: x - 14, y: y - 14).widgetAccentable()
        VStack(alignment: .leading, spacing: 6) {
            text(wire.head, 28, .bold).minimumScaleFactor(0.7).contentTransition(.numericText()).widgetAccentable().frame(height: 36)
            text(wire.stale.isEmpty ? wire.holiday : wire.stale, 15, gray: true).minimumScaleFactor(0.7).privacySensitive()
        }
        .frame(width: w - 152, alignment: .leading)
        .offset(x: 20, y: 14)
        // The word stands right under the knob, above the wire, and turns it too.
        ring(r, word: -8).offset(x: w - 16 - r, y: 12)
        VStack(alignment: .leading, spacing: 0) {
            if let calm { still(calm, 18, pitch) }
            ForEach(part.rows) { row($0, pitch) }
            if part.more > 0 { more(part.more, pitch) }
        }
        .frame(width: w - 40, alignment: .leading)
        .offset(x: 20, y: y0)
    }
}
