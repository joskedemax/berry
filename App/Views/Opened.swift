import RadarCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: Fields on a string

/// One thing you can set: what it is now, its name, and the instrument that sets it.
struct JosField: Identifiable {
    var id: String
    var text: String
    var note: String
    var tool: AnyView?
    /// Words you write in the row itself.
    var write: Binding<String>?
    /// What stands in the row while it is empty.
    var name = ""
    /// Words used before: a tap writes one.
    var hints: [String] = []

    init<Tool: View>(_ id: String, _ text: String, _ note: String, @ViewBuilder tool: () -> Tool) {
        self.id = id
        self.text = text.isEmpty ? note.prefix(1).uppercased() + note.dropFirst() : text
        self.note = text.isEmpty ? "" : note
        self.tool = AnyView(tool())
    }

    /// A row you write in.
    init(_ id: String, write: Binding<String>, _ note: String, hints: [String] = []) {
        let now = write.wrappedValue
        self.id = id
        name = note.prefix(1).uppercased() + note.dropFirst()
        text = now.isEmpty ? name : now
        self.note = now.isEmpty ? "" : note
        self.write = write
        self.hints = hints
    }
}

private struct GapKey: PreferenceKey {
    static var defaultValue = 0.0
    static func reduce(value: inout Double, nextValue: () -> Double) { value = max(value, nextValue()) }
}

/// Everything you can set about one thing hangs on one string. The sun is on the one you are setting,
/// and its instrument opens right under it: the rows below make room. Words are written in the row itself.
/// It works at once, there is nothing to save; `done` is the way out that says so.
struct Fields: View {
    var name: String
    var fields: [JosField]
    /// A thing that was just made: its first row is ready to write in.
    var fresh = false
    var done: (() -> Void)?
    @State private var at = UserDefaults.standard.integer(forKey: "field")
    @State private var gap = 0.0
    /// A tap on the row that is open closes it again.
    @State private var shut = false
    @State private var sim = Sim()
    @FocusState private var focus: String?
    @EnvironmentObject private var sky: Sky
    @EnvironmentObject private var keys: Keyboard
    @Environment(\.josScroll) private var scroll
    @Environment(\.accessibilityReduceMotion) private var still
    private let row = 44.0, top = 8.0, inset = 28.0

    private final class Sim {
        let x = Spring(120, 9, 0), hum = Spring(1500, 9, 0)
        var room: [Spring] = []
        var seen: Int?
    }

    var body: some View {
        let n = fields.count, k = min(max(at, 0), n - 1), total = Double(n) * row + 16 + gap
        VStack(alignment: .leading, spacing: Jos.s2) {
            ZStack(alignment: .topLeading) {
                string(n, k)
                    .frame(height: total, alignment: .top)
                    .modifier(Finger(hue: 1.3, drag: false, up: { point, _, _ in tap(point.y, k) }))
                    .accessibilityRepresentation {
                        VStack {
                            ForEach(Array(fields.enumerated()), id: \.element.id) { j, field in
                                Button([field.text, field.note].filter { !$0.isEmpty }.joined(separator: ", ")) {
                                    if j == k { shut.toggle() } else { at = j; shut = false }
                                }
                            }
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(name)
                    }
                if let tool = tool(k) {
                    tool
                        .padding(.leading, inset)
                        .background(GeometryReader { Color.clear.preference(key: GapKey.self, value: Double($0.size.height)) })
                        .offset(y: top + row * Double(k + 1))
                        .id(fields[k].id)
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.25).delay(0.12)), removal: .identity))
                }
                if let words = fields[k].write {
                    TextField("", text: words, prompt: Text(fields[k].name).foregroundColor((sky.lit ? Jos.nightInk : Jos.ink).opacity(0.45)))
                        .font(Jos.font(Letter.row.size))
                        .tracking(Letter.row.tracking)
                        .foregroundStyle(sky.lit ? Jos.nightInk : Jos.ink)
                        .tint(sky.lit ? Jos.nightInk : Jos.dot)
                        .focused($focus, equals: fields[k].id)
                        .submitLabel(k + 1 < n ? .next : .done)
                        .onSubmit { next(k) }
                        .autocorrectionDisabled()
                        .accessibilityLabel(fields[k].name)
                        .frame(height: row)
                        .padding(.leading, 50)
                        .offset(y: top + row * Double(k))
                        .id("write-" + fields[k].id)
                }
                // What must stay in sight, above the keyboard: the row you are on and what hangs under it.
                VStack(spacing: 0) {
                    Color.clear.frame(height: top + row * Double(k))
                    Color.clear.frame(height: min(row + gap + 8, 340)).id("jos-field")
                }
                .frame(width: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onPreferenceChange(GapKey.self) { gap = $0 }
            if let done { JosButton(text: "Done", done: "Saved", wait: 0.35, action: done) }
        }
        .animation(still ? nil : .interpolatingSpring(stiffness: 170, damping: 26), value: gap)
        .animation(still ? nil : .interpolatingSpring(stiffness: 170, damping: 26), value: k)
        .onChange(of: k) { _, new in
            if fields[new].write == nil {
                // The keyboard leaves at once, so the page is whole again before anything is brought into sight.
                focus = nil
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                reveal(0.5)
            } else {
                focus = fields[new].id
                reveal()
            }
        }
        .onChange(of: gap) { reveal() }
        .onChange(of: keys.height) { reveal() }
        .onAppear {
            guard fresh, fields[k].write != nil else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { focus = fields[k].id }
        }
    }

    /// What hangs under the row you are on: its instrument, or for a row you write in the words used before.
    private func tool(_ k: Int) -> AnyView? {
        guard !shut else { return nil }
        guard let words = fields[k].write else { return fields[k].tool }
        let typed = words.wrappedValue.trimmingCharacters(in: .whitespaces).lowercased()
        let list = Array(fields[k].hints.filter { $0.lowercased() != typed && (typed.isEmpty || $0.lowercased().hasPrefix(typed)) }.prefix(4))
        guard !list.isEmpty else { return nil }
        // As many whole words as fit next to each other; never half a word.
        return AnyView(ViewThatFits(in: .horizontal) {
            ForEach(Array(stride(from: list.count, to: 0, by: -1)), id: \.self) { count in
                HStack(spacing: Jos.s4) {
                    ForEach(list.prefix(count), id: \.self) { word in
                        Button {
                            words.wrappedValue = word
                            next(k)
                        } label: {
                            Text(word).font(Jos.font(20)).tracking(-0.5).lineLimit(1).foregroundStyle(Pal(sky).muted).frame(minHeight: 40)
                                .fixedSize(horizontal: count > 1, vertical: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.leading, 50 - inset))
    }

    /// Return on the keyboard, or a word that was tapped: on to the next row.
    private func next(_ k: Int) {
        shut = false
        if k + 1 < fields.count { at = k + 1 } else { focus = nil }
    }

    private func tap(_ y: Double, _ k: Int) {
        for j in fields.indices {
            let from = top + row * Double(j) + (j > k ? gap : 0)
            guard y >= from, y < from + row else { continue }
            if j != k {
                at = j
                shut = false
            } else if fields[k].write == nil {
                shut.toggle()
            } else if focus == fields[k].id {
                // The row you write in: the keyboard and the words under it go away.
                focus = nil
                shut = true
            } else {
                shut = false
                focus = fields[k].id
            }
            return
        }
    }

    private func reveal(_ after: Double = 0.32) {
        DispatchQueue.main.asyncAfter(deadline: .now() + after) {
            withAnimation(.easeOut(duration: 0.25)) { scroll?.scrollTo("jos-field", anchor: nil) }
        }
    }

    private func string(_ n: Int, _ k: Int) -> some View {
        // The picture is taller than its place, so rows that are still sliding are never cut off.
        Stage(height: Double(n) * row + 16 + gap + 600) { g, size, dt, _ in
            guard n > 0 else { return }
            let pal = Pal(sky)
            if sim.room.count != n { sim.room = (0..<n).map { Spring(170, 26, $0 == k ? gap : 0) } }
            for (j, spring) in sim.room.enumerated() {
                spring.target = j == k ? gap : 0
                spring.step(dt, still)
            }
            if sim.seen != k {
                if sim.seen == nil { sim.x.x = Double(k) } else { sim.hum.v += 130 }
                sim.seen = k
                sim.x.target = Double(k)
            }
            sim.x.step(dt, still)
            sim.hum.step(dt, still)
            var mids: [Double] = [], y = top
            for j in 0..<n {
                mids.append(y + row / 2)
                y += row + max(0, sim.room[j].x)
            }
            let end = y
            func place(_ p: Double) -> Double {
                let c = josClamp(p, 0, Double(n - 1)), i = Int(c)
                return i + 1 < n ? josMix(mids[i], mids[i + 1], c - Double(i)) : mids[i]
            }
            let by = place(sim.x.x)
            func f(_ q: Double) -> Double { 14 + josBend(q, top, end, by, 7, sim.hum.x) }
            var line = Path()
            let steps = max(60, n * 14)
            for i in 0...steps {
                let q = josMix(top, end, Double(i) / Double(steps)), point = CGPoint(x: f(q), y: q)
                if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            g.string(line, pal.ink)
            for q in mids { g.ball(f(q), q, 4.5, pal.ink) }
            g.ball(f(by), by, 13, pal.glow)
            for (j, field) in fields.enumerated() {
                let near = josClamp(1 - abs(sim.x.x - Double(j)), 0, 1), px = 44 + near * 6, q = mids[j], room = size.width - px
                var c = g
                c.opacity = near
                if j == k, let words = field.write {
                    // The words of this row are a place to write, laid over the string. Only its name is drawn.
                    let now = words.wrappedValue
                    guard !now.isEmpty else { continue }
                    let wide = g.words(now, .row, pal.ink).measure(in: josRoom).width, note = g.fact(field.name, pal.muted)
                    if 50 + wide + 14 + note.measure(in: josRoom).width <= size.width { c.put(note, 50 + wide + 14, q + 2) }
                    continue
                }
                var word = g.words(field.text, .row, pal.ink)
                var wide = word.measure(in: josRoom).width
                guard near > 0.01, !field.note.isEmpty else {
                    if wide > room { word = g.fitted(field.text, .row, pal.ink, room) }
                    g.put(word, px, q)
                    continue
                }
                let note = g.fact(field.note, pal.muted), beside = wide + 12 + note.measure(in: josRoom).width <= room
                if wide > room { word = g.fitted(field.text, .row, pal.ink, room); wide = room }
                if beside {
                    g.put(word, px, q)
                    c.put(note, px + wide + 12, q + 2)
                } else {
                    g.put(word, px, q - 8 * near)
                    c.put(note, px, q + 14)
                }
            }
        }
    }
}

// MARK: A trip

private func range(_ start: Date, _ end: Date) -> String {
    let last = end.addingTimeInterval(-1)
    let style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated)
    if Calendar.current.isDate(start, inSameDayAs: last) { return start.formatted(style) }
    return "\(start.formatted(style)) to \(last.formatted(style))"
}

struct TripOpen: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @State private var sharing = false
    let id: String

    var body: some View {
        let engine = model.engine
        if let trip = engine.trips.first(where: { $0.id == id }) {
            let clashes = engine.conflicts(for: trip)
            VStack(alignment: .leading, spacing: Jos.s4) {
                VStack(alignment: .leading, spacing: Jos.s1) {
                    Words(trip.title, .say).lineLimit(2).minimumScaleFactor(0.7)
                    Fact(range(trip.start, trip.end))
                }
                JosSwitch(look: .cord, text: model.store.settings.partnerName, words: ("Knows", "Not told"),
                          on: Binding(get: { trip.told }, set: { model.setTold($0, trip: trip.id) }))
                if !clashes.isEmpty {
                    JosTicks(name: "Clashes", items: clashes.map {
                        JosTick(id: $0.id, text: $0.title, note: $0.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)), done: $0.handled)
                    }) { tick, done in
                        if let clash = clashes.first(where: { $0.id == tick.id }) { model.setHandled(done, conflict: clash, trip: trip.id) }
                    }
                }
                JosButton(text: "Send word", done: "Ready", wait: 0.5) { sharing = true }
                JosButton(text: "Not a trip", done: "Gone", wait: 0.8) {
                    model.setIsTrip(false, event: trip.id)
                    nav.back()
                }
                .padding(.top, Jos.s5)
            }
            .sheet(isPresented: $sharing) { ShareSheet(text: model.message(for: trip)).presentationDetents([.medium, .large]) }
        } else {
            Speck("Gone")
        }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let text: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: One weekly thing of the kids

struct KidOpen: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    let id: UUID

    private var item: Binding<KidItem>? {
        guard let index = model.store.kidItems.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(get: { index < model.store.kidItems.count ? model.store.kidItems[index] : KidItem(child: "", title: "", weekday: 2, hour: 15, minute: 0) },
                       set: { if index < model.store.kidItems.count { model.store.kidItems[index] = $0 } })
    }

    /// The words that were used most come first, each one once.
    private func ranked(_ words: [String]) -> [String] {
        var count: [String: Int] = [:], order: [String] = []
        for word in words.map({ $0.trimmingCharacters(in: .whitespaces) }) where !word.isEmpty {
            if count[word] == nil { order.append(word) }
            count[word, default: 0] += 1
        }
        return order.enumerated().sorted { (count[$0.element] ?? 0, -$0.offset) > (count[$1.element] ?? 0, -$1.offset) }.map(\.element)
    }

    var body: some View {
        if let item {
            let it = item.wrappedValue, partner = model.store.settings.partnerName
            // Until an end is set the dials stand an hour after the start. An end is always after the start.
            let end = it.ends ?? min(23 * 60 + 55, it.starts + 60)
            let setEnd: (Int) -> Void = { at in
                let late = max(at, it.starts + 5)
                item.wrappedValue.endHour = late / 60
                item.wrappedValue.endMinute = late % 60
            }
            // Names used before are one tap away: the children, and what this child does first.
            let others = model.store.kidItems.filter { $0.id != id }
            let children = ranked(others.map(\.child))
            let things = ranked(others.filter { $0.child == it.child }.map(\.title) + others.map(\.title))
            VStack(alignment: .leading, spacing: 0) {
            Fields(name: it.label, fields: [
                JosField("who", write: item.child, "who", hints: children),
                JosField("what", write: item.title, "what", hints: things),
                JosField("day", Calendar.current.weekdaySymbols[it.weekday - 1], "day") {
                    JosChoice(name: "Day", options: weekdayOrder.map { Calendar.current.weekdaySymbols[$0 - 1] },
                              at: Binding(get: { weekdayOrder.firstIndex(of: it.weekday) ?? 0 }, set: { item.wrappedValue.weekday = weekdayOrder[$0] }), hue: 2)
                },
                JosField("time", String(format: "%d:%02d", it.hour, it.minute), "starts") {
                    HStack(spacing: Jos.s3) {
                        JosAmount(name: "Hour", min: 6, max: 22, value: Binding(get: { Double(min(22, max(6, it.hour))) }, set: { item.wrappedValue.hour = Int($0) }), unit: "hour")
                        JosAmount(name: "Minutes", min: 0, max: 55, step: 5, value: Binding(get: { Double(it.minute / 5 * 5) }, set: { item.wrappedValue.minute = Int($0) }),
                                  unit: "min", format: { String(format: "%02d", Int($0.rounded())) })
                    }
                },
                JosField("ends", it.ends.map(KidItem.clock) ?? "No end time", it.ends == nil ? "" : "ends") {
                    VStack(alignment: .leading, spacing: Jos.s4) {
                        HStack(spacing: Jos.s3) {
                            JosAmount(name: "Hour it ends", min: 6, max: 23, value: Binding(get: { Double(end / 60) }, set: { setEnd(Int($0) * 60 + end % 60) }), unit: "hour")
                            JosAmount(name: "Minutes it ends", min: 0, max: 55, step: 5, value: Binding(get: { Double(end % 60 / 5 * 5) }, set: { setEnd(end / 60 * 60 + Int($0)) }),
                                      unit: "min", format: { String(format: "%02d", Int($0.rounded())) })
                        }
                        if it.ends != nil {
                            JosButton(text: "No end time", done: "Gone", wait: 0.5) {
                                item.wrappedValue.endHour = nil
                                item.wrappedValue.endMinute = nil
                            }
                        }
                    }
                },
                JosField("by", it.owner == .me ? "You" : it.owner == .partner ? partner : "Other", "does it") {
                    JosChoice(name: "Who does it", options: ["You", partner, "Other"],
                              at: Binding(get: { Owner.allCases.firstIndex(of: it.owner) ?? 0 }, set: { item.wrappedValue.owner = Owner.allCases[$0] }), hue: 2)
                },
                JosField("pickup", it.fetcher == .me ? "You pick up" : it.fetcher == .partner ? "\(partner) picks up" : "Other picks up", "") {
                    JosChoice(name: "Who picks up", options: ["You", partner, "Other"],
                              at: Binding(get: { Owner.allCases.firstIndex(of: it.fetcher) ?? 0 }, set: { item.wrappedValue.pickup = Owner.allCases[$0] }), hue: 2)
                },
                JosField("pause", it.pausedDuringHolidays ? "Stops" : "Goes on", "in holidays") {
                    JosSwitch(look: .string, text: "Holidays", words: ("Stops", "Goes on"), on: item.pausedDuringHolidays)
                },
            ], fresh: it.child.isEmpty && it.title.isEmpty, done: { nav.back() })
            JosButton(text: "Remove", done: "Gone", wait: 0.8) {
                nav.back()
                model.store.kidItems.removeAll { $0.id == id }
            }
            .padding(.top, Jos.s4)
            }
            // Left without a name: it was never there.
            .onDisappear { model.store.kidItems.removeAll { $0.id == id && $0.child.trimmingCharacters(in: .whitespaces).isEmpty && $0.title.trimmingCharacters(in: .whitespaces).isEmpty } }
        } else {
            Speck("Gone")
        }
    }
}

// MARK: One holiday

struct HolidayOpen: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    let id: UUID
    private let calendar = Calendar.current

    private var holiday: Binding<Holiday>? {
        guard let index = model.store.holidays.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(get: { index < model.store.holidays.count ? model.store.holidays[index] : Holiday(name: "", start: Date(), end: Date()) },
                       set: { if index < model.store.holidays.count { model.store.holidays[index] = $0 } })
    }

    private func days(_ h: Holiday) -> Int {
        (calendar.dateComponents([.day], from: calendar.startOfDay(for: h.start), to: calendar.startOfDay(for: h.end)).day ?? 0) + 1
    }

    /// Moves the first day to this day and month, in the year that comes next, and keeps the length.
    private func move(_ h: Binding<Holiday>, day: Int? = nil, month: Int? = nil) {
        let old = h.wrappedValue, long = days(old)
        var parts = calendar.dateComponents([.day, .month], from: old.start)
        parts.month = month ?? parts.month
        parts.year = calendar.component(.year, from: Date())
        parts.day = 1
        guard let first = calendar.date(from: parts) else { return }
        let most = calendar.range(of: .day, in: .month, for: first)?.count ?? 28
        parts.day = min(day ?? calendar.component(.day, from: old.start), most)
        guard var start = calendar.date(from: parts) else { return }
        if start < calendar.date(byAdding: .day, value: -30, to: Date()) ?? Date() { start = calendar.date(byAdding: .year, value: 1, to: start) ?? start }
        h.wrappedValue.start = start
        h.wrappedValue.end = calendar.date(byAdding: .day, value: long - 1, to: start) ?? start
    }

    var body: some View {
        if let holiday {
            let h = holiday.wrappedValue, long = days(h)
            VStack(alignment: .leading, spacing: 0) {
            Fields(name: h.name, fields: [
                JosField("name", write: holiday.name, "name"),
                JosField("starts", h.start.formatted(.dateTime.day().month(.abbreviated).year()), "starts") {
                    HStack(spacing: Jos.s3) {
                        JosAmount(name: "Day", min: 1, max: 31, value: Binding(get: { Double(calendar.component(.day, from: h.start)) }, set: { move(holiday, day: Int($0)) }), unit: "day")
                        JosAmount(name: "Month", min: 1, max: 12, value: Binding(get: { Double(calendar.component(.month, from: h.start)) }, set: { move(holiday, month: Int($0)) }),
                                  unit: String(calendar.component(.year, from: h.start)), format: { calendar.shortMonthSymbols[Int($0.rounded()) - 1] })
                    }
                },
                JosField("long", "\(long) days", "long") {
                    JosAmount(name: "Days long", min: 1, max: 70, value: Binding(get: { Double(min(70, long)) }, set: {
                        holiday.wrappedValue.end = calendar.date(byAdding: .day, value: Int($0) - 1, to: calendar.startOfDay(for: h.start)) ?? h.start
                    }), unit: "days")
                },
                JosField("status", h.status.word, "status") {
                    JosChoice(name: "Status", options: HolidayStatus.allCases.map(\.word),
                              at: Binding(get: { HolidayStatus.allCases.firstIndex(of: h.status) ?? 0 }, set: { holiday.wrappedValue.status = HolidayStatus.allCases[$0] }), hue: 2)
                },
                JosField("plan", "\(h.leadWeeks) weeks", "plan ahead") {
                    JosAmount(name: "Weeks to plan ahead", min: 2, max: 40, value: Binding(get: { Double(h.leadWeeks) }, set: { holiday.wrappedValue.leadWeeks = Int($0) }), unit: "weeks")
                },
                JosField("notes", write: holiday.notes, "notes"),
            ], fresh: h.name.isEmpty, done: { nav.back() })
            JosButton(text: "Remove", done: "Gone", wait: 0.8) {
                nav.back()
                model.store.holidays.removeAll { $0.id == id }
            }
            .padding(.top, Jos.s4)
            }
        } else {
            Speck("Gone")
        }
    }
}

// MARK: Set up

struct SetupPlace: View {
    @EnvironmentObject private var model: AppModel
    @State private var picking = false

    private var keywords: Binding<String> {
        Binding(get: { model.store.settings.tripKeywords.joined(separator: ", ") },
                set: { text in
                    model.store.settings.tripKeywords = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                })
    }

    var body: some View {
        let settings = model.store.settings
        Fields(name: "Set up", fields: [
            JosField("partner", write: $model.store.settings.partnerName, "partner"),
            JosField("work", "\(settings.workCalendarIDs.count) for work", "calendars") { calendars($model.store.settings.workCalendarIDs) },
            JosField("family", "\(settings.familyCalendarIDs.count) for family", "calendars") { calendars($model.store.settings.familyCalendarIDs) },
            JosField("words", "\(settings.tripKeywords.count) trip words", "in a title") {
                TripWords(text: keywords.wrappedValue) { keywords.wrappedValue = $0 }
            },
            JosField("breaks", settings.schoolHolidays ? "Flanders" : "No school holidays", settings.schoolHolidays ? "school holidays" : "") { breaks },
            JosField("school", model.store.schoolDates.isEmpty ? "" : "\(model.store.schoolDates.filter(\.on).count) school dates",
                     model.store.schoolDates.isEmpty ? "school calendar" : model.store.schoolFile) { school },
            JosField("thinks", "\(Think.rules.count - model.store.thinking.off.count) rules", "thinks ahead") { thinks },
            JosField("remind", settings.notificationsEnabled ? "Reminds you" : "Stays quiet", "reminders") {
                JosSwitch(look: .string, text: "Reminders", on: $model.store.settings.notificationsEnabled)
            },
            JosField("urgent", "\(settings.tellLeadDays) days", "trip is urgent") {
                JosAmount(name: "Days before a trip is urgent to share", min: 3, max: 90,
                          value: Binding(get: { Double(settings.tellLeadDays) }, set: { model.store.settings.tellLeadDays = Int($0) }), unit: "days")
            },
        ])
    }

    /// The school holidays the app knows by itself, and where it has them from.
    private var breaks: some View {
        let on = model.store.settings.schoolHolidays, next = Array(model.engine.breaks.filter { $0.end >= Calendar.current.startOfDay(for: Date()) }.prefix(5))
        let style = Date.FormatStyle().day().month(.abbreviated)
        return VStack(alignment: .leading, spacing: Jos.s4) {
            JosSwitch(look: .string, text: "School holidays", words: ("Flanders", "Off"),
                      on: Binding(get: { on }, set: { model.store.settings.schoolHolidays = $0; model.refreshSchool() }))
            if on {
                VStack(alignment: .leading, spacing: Jos.s3) {
                    Fact(model.store.schoolSource == "web" ? "Looked up \((model.store.schoolChecked ?? Date()).formatted(style))" : "Worked out by rule")
                    ForEach(next) { rest in
                        VStack(alignment: .leading, spacing: 2) {
                            Words(rest.name, quiet: true)
                            Fact("\(rest.start.formatted(style)) to \(rest.end.formatted(style))")
                        }
                    }
                }
            }
        }
    }

    /// The school's own calendar: a PDF is read for its dates, and each date can be left out.
    private var school: some View {
        let dates = model.store.schoolDates, style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated)
        return VStack(alignment: .leading, spacing: Jos.s4) {
            if model.reading {
                Speck("Reading")
            } else if !model.schoolNote.isEmpty {
                JosWrong(text: model.schoolNote, note: "Pick another") { picking = true }
            } else {
                JosButton(text: dates.isEmpty ? "Pick a PDF" : "Read another", done: "Pick it", wait: 0.4) { picking = true }
            }
            if !dates.isEmpty {
                JosTicks(name: "School dates", items: dates.map { date in
                    let when = date.start == date.end ? date.start.formatted(style) : "\(date.start.formatted(style)) to \(date.end.formatted(style))"
                    return JosTick(id: date.id, text: date.title, note: when, done: date.on)
                }) { tick, on in
                    if let k = model.store.schoolDates.firstIndex(where: { $0.id == tick.id }) { model.store.schoolDates[k].on = on }
                }
                JosButton(text: "Forget them", done: "Gone", wait: 0.8) {
                    model.store.schoolDates = []
                    model.store.schoolFile = ""
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf]) { result in
            if case .success(let url) = result { Task { await model.readSchool(url) } }
        }
    }

    /// The rules that think ahead, each on or off, and whether the phone's own model thinks along.
    private var thinks: some View {
        let off = model.store.thinking.off, partner = model.store.settings.partnerName
        return VStack(alignment: .leading, spacing: Jos.s4) {
            JosTicks(name: "Rules", items: Think.rules.map {
                JosTick(id: $0.id, text: $0.id == "partner" && !partner.isEmpty ? "For \(partner)" : $0.name, note: $0.note, done: !off.contains($0.id))
            }) { tick, on in
                if on { model.store.thinking.off.remove(tick.id); model.store.thinking.skips[tick.id] = nil } else { model.store.thinking.off.insert(tick.id) }
            }
            if case .away(let why) = Thinker.state {
                VStack(alignment: .leading, spacing: Jos.s1) {
                    Words("Rules only", quiet: true)
                    Fact("The phone's model: \(why)")
                }
            } else {
                JosSwitch(look: .string, text: "Guesses", words: ("Thinks along", "Rules only"),
                          on: Binding(get: { model.store.thinking.guesses }, set: { model.store.thinking.guesses = $0; if $0 { model.think() } }))
            }
        }
    }

    @ViewBuilder
    private func calendars(_ chosen: Binding<Set<String>>) -> some View {
        if !model.hasCalendarAccess {
            JosWrong(text: "No calendar", note: "Allow it") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        } else if model.calendars.isEmpty {
            Speck("None")
        } else {
            JosTicks(name: "Calendars", items: model.calendars.map {
                JosTick(id: $0.id, text: $0.title, note: $0.source, done: chosen.wrappedValue.contains($0.id))
            }) { tick, done in
                if done { chosen.wrappedValue.insert(tick.id) } else { chosen.wrappedValue.remove(tick.id) }
            }
        }
    }
}

/// The words are kept apart while you write, and saved as a list when you are done.
private struct TripWords: View {
    @State var text: String
    var save: (String) -> Void

    var body: some View {
        JosWrite(name: "Words", text: $text, size: 24)
            .onChange(of: text) { _, new in save(new) }
    }
}
