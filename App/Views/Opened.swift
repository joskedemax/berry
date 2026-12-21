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
                    .overlay {
                        GeometryReader { geo in
                            // Every row where it stands. The one you write in keeps its line to itself: its part is the ball before it.
                            JosParts(name: name, parts: fields.enumerated().map { j, field in
                                JosPart(id: field.id, says: [field.text, field.note].filter { !$0.isEmpty }.joined(separator: ", "),
                                        frame: CGRect(x: 0, y: top + row * Double(j) + (j > k ? gap : 0), width: j == k && field.write != nil ? 44 : geo.size.width, height: row),
                                        on: j == k, act: { if j == k { shut.toggle() } else { at = j; shut = false } })
                            })
                        }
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
            if let done { JosButton(text: tr("Done"), done: tr("Saved"), wait: 0.35, action: done) }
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
    return tr("{1} to {2}", start.formatted(style), last.formatted(style))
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
                JosSwitch(look: .cord, text: model.store.settings.partnerName, words: (tr("Knows"), tr("Not told")),
                          on: Binding(get: { trip.told }, set: { model.setTold($0, trip: trip.id) }))
                if !clashes.isEmpty {
                    JosTicks(name: tr("Clashes"), items: clashes.map {
                        JosTick(id: $0.id, text: $0.title, note: $0.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)), done: $0.handled)
                    }) { tick, done in
                        if let clash = clashes.first(where: { $0.id == tick.id }) { model.setHandled(done, conflict: clash, trip: trip.id) }
                    }
                }
                JosButton(text: tr("Send word"), done: tr("Ready"), wait: 0.5) { sharing = true }
                JosButton(text: tr("Not a trip"), done: tr("Gone"), wait: 0.8) {
                    model.setIsTrip(false, event: trip.id)
                    nav.back()
                }
                .padding(.top, Jos.s5)
            }
            .sheet(isPresented: $sharing) { ShareSheet(text: model.message(for: trip)).presentationDetents([.medium, .large]) }
        } else {
            // It is not there any more: nothing stays open on it.
            Color.clear.frame(height: 1).onAppear { if nav.opened == .trip(id) { nav.back() } }
        }
    }
}

// MARK: One weekly thing of the kids

// It lives with the week it hangs in: see `KidEditor` in Kids.swift.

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
                JosField("name", write: holiday.name, tr("name")),
                JosField("starts", h.start.formatted(.dateTime.day().month(.abbreviated).year()), tr("starts")) {
                    HStack(spacing: Jos.s3) {
                        JosAmount(name: tr("Day"), min: 1, max: 31, value: Binding(get: { Double(calendar.component(.day, from: h.start)) }, set: { move(holiday, day: Int($0)) }), unit: tr("day"))
                        JosAmount(name: tr("Month"), min: 1, max: 12, value: Binding(get: { Double(calendar.component(.month, from: h.start)) }, set: { move(holiday, month: Int($0)) }),
                                  unit: String(calendar.component(.year, from: h.start)), format: { calendar.shortMonthSymbols[Int($0.rounded()) - 1] })
                    }
                },
                JosField("long", tr("{1} days", long), tr("long")) {
                    JosAmount(name: tr("Days long"), min: 1, max: 70, value: Binding(get: { Double(min(70, long)) }, set: {
                        holiday.wrappedValue.end = calendar.date(byAdding: .day, value: Int($0) - 1, to: calendar.startOfDay(for: h.start)) ?? h.start
                    }), unit: tr("days"))
                },
                JosField("status", h.status.word, tr("status")) {
                    JosChoice(name: tr("Status"), options: HolidayStatus.allCases.map(\.word),
                              at: Binding(get: { HolidayStatus.allCases.firstIndex(of: h.status) ?? 0 }, set: { holiday.wrappedValue.status = HolidayStatus.allCases[$0] }), hue: 2)
                },
                JosField("plan", tr("{1} weeks", h.leadWeeks), tr("plan ahead")) {
                    JosAmount(name: tr("Weeks to plan ahead"), min: 2, max: 40, value: Binding(get: { Double(h.leadWeeks) }, set: { holiday.wrappedValue.leadWeeks = Int($0) }), unit: tr("weeks"))
                },
                JosField("notes", write: holiday.notes, tr("notes")),
            ], fresh: h.name.isEmpty, done: { nav.back() })
            JosButton(text: tr("Remove"), done: tr("Gone"), wait: 0.8) {
                nav.back()
                model.store.holidays.removeAll { $0.id == id }
            }
            .padding(.top, Jos.s4)
            }
            // The ring of the year stays on this one, wherever its dates go.
            .onChange(of: h) { if let stop = model.engine.year.stops.first(where: { $0.holiday?.id == id }) { nav.year = stop.mid } }
            .onAppear { if let stop = model.engine.year.stops.first(where: { $0.holiday?.id == id }) { nav.year = stop.mid } }
        } else {
            // Taken away on the other page: nothing stays open on it.
            Color.clear.frame(height: 1).onAppear { if nav.opened == .holiday(id) { nav.back() } }
        }
    }
}

// MARK: Set up

struct SetupPlace: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @State private var picking = false
    @StateObject private var thanks = Thanks()

    private var keywords: Binding<String> {
        Binding(get: { model.store.settings.tripKeywords.joined(separator: ", ") },
                set: { text in
                    model.store.settings.tripKeywords = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Jos.s5) {
            fields
            // The questions MindBerries started with, once more: on the string, where they were.
            JosWord(tr("Ask the first questions again")) { model.startAgain(); nav.go(.radar) }
            // A look around with a family that is not yours, and the way back to your own.
            JosWord(model.example ? tr("Leave the example") : tr("Look around with an example family")) {
                model.lookAround(!model.example)
                nav.go(.radar)
            }
            // MindBerries is free. A gift to its maker, for whoever wants to.
            ThanksWords(thanks: thanks)
        }
        .task { await thanks.load() }
    }

    private var fields: some View {
        let settings = model.store.settings
        return Fields(name: tr("Set up"), fields: [
            JosField("partner", write: $model.store.settings.partnerName, tr("partner")),
            JosField("work", tr("{1} for work", settings.workCalendarIDs.count), tr("calendars")) { calendars($model.store.settings.workCalendarIDs) },
            JosField("family", tr("{1} for family", settings.familyCalendarIDs.count), tr("calendars")) { calendars($model.store.settings.familyCalendarIDs) },
            JosField("words", tr("{1} trip words", settings.tripKeywords.count), tr("in a title")) {
                TripWords(text: keywords.wrappedValue) { keywords.wrappedValue = $0 }
            },
            JosField("breaks", !settings.schoolHolidays ? tr("No school holidays") : settings.schoolPlace.isEmpty ? tr("School holidays") : settings.schoolPlace,
                     !settings.schoolHolidays ? "" : settings.schoolPlace.isEmpty ? tr("pick where") : tr("school holidays")) { breaks },
            JosField("school", model.store.schoolDates.isEmpty ? "" : tr("{1} school dates", model.store.schoolDates.filter(\.on).count),
                     model.store.schoolDates.isEmpty ? tr("school calendar") : model.store.schoolFile) { school },
            JosField("thinks", tr("{1} rules", Think.rules.count - model.store.thinking.off.count), tr("thinks ahead")) { thinks },
            JosField("remind", settings.notificationsEnabled ? tr("Reminds you") : tr("Stays quiet"), tr("reminders")) {
                // Turned on, the phone asks once whether MindBerries may.
                JosSwitch(look: .string, text: tr("Reminders"), on: Binding(get: { settings.notificationsEnabled }, set: { on in
                    if on { Task { await model.allowReminders() } } else { model.store.settings.notificationsEnabled = false }
                }))
            },
            JosField("urgent", tr("{1} days", settings.tellLeadDays), tr("trip is urgent")) {
                JosAmount(name: tr("Days before a trip is urgent to share"), min: 3, max: 90,
                          value: Binding(get: { Double(settings.tellLeadDays) }, set: { model.store.settings.tellLeadDays = Int($0) }), unit: tr("days"))
            },
            // With a number a draft opens in the chat with them; without one the other app asks which chat.
            JosField("phone", write: $model.store.settings.partnerPhone, tr("their number")),
            JosField("writes", Reach.messenger(settings.messenger).name, tr("writes to them")) {
                JosList(name: tr("Messaging app"), items: Reach.messengers.map {
                    JosItem(id: $0.id, text: $0.name, note: $0.id == "other" ? $0.note : $0.id == "telegram" ? tr("A draft, you pick the chat") : tr("A draft, you send it"))
                }, at: Binding(
                    get: { Reach.messengers.firstIndex { $0.id == settings.messenger } ?? 0 },
                    set: { model.store.settings.messenger = Reach.messengers[$0].id }), row: 52, told: true)
            },
            JosField("asks", Reach.assistant(settings.assistant).name, tr("gets your questions")) {
                JosList(name: tr("Assistant"), items: Reach.assistants.map {
                    JosItem(id: $0.id, text: $0.name, note: $0.carries ? tr("Question ready, you send it") : $0.opens ? tr("Question copied, you paste it") : $0.note)
                }, at: Binding(
                    get: { Reach.assistants.firstIndex { $0.id == settings.assistant } ?? 0 },
                    set: { model.store.settings.assistant = Reach.assistants[$0].id }), row: 52, told: true)
            },
        ])
    }

    /// The school holidays the app knows by itself: whether, and of where.
    private var breaks: some View {
        let on = model.store.settings.schoolHolidays
        return VStack(alignment: .leading, spacing: Jos.s4) {
            JosSwitch(look: .string, text: tr("School holidays"), words: (tr("Known"), tr("Off")),
                      on: Binding(get: { on }, set: { model.store.settings.schoolHolidays = $0; model.refreshSchool() }))
            if on { SchoolPicker() }
        }
    }

    /// The school's own calendar: a PDF is read for its dates, and each date can be left out.
    private var school: some View {
        let dates = model.store.schoolDates, style = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated)
        return VStack(alignment: .leading, spacing: Jos.s4) {
            if model.reading {
                Speck(tr("Reading"))
            } else if !model.schoolNote.isEmpty {
                JosWrong(text: model.schoolNote, note: tr("Pick another")) { picking = true }
            } else {
                JosButton(text: dates.isEmpty ? tr("Pick a PDF") : tr("Read another"), done: tr("Pick it"), wait: 0.4) { picking = true }
            }
            if !dates.isEmpty {
                JosTicks(name: tr("School dates"), items: dates.map { date in
                    let when = date.start == date.end ? date.start.formatted(style) : tr("{1} to {2}", date.start.formatted(style), date.end.formatted(style))
                    return JosTick(id: date.id, text: date.title, note: when, done: date.on)
                }) { tick, on in
                    if let k = model.store.schoolDates.firstIndex(where: { $0.id == tick.id }) { model.store.schoolDates[k].on = on }
                }
                JosButton(text: tr("Forget them"), done: tr("Gone"), wait: 0.8) {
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
            JosTicks(name: tr("Rules"), items: Think.rules.map {
                JosTick(id: $0.id, text: $0.id == "partner" && !partner.isEmpty ? tr("For {1}", partner) : $0.name, note: $0.note, done: !off.contains($0.id))
            }) { tick, on in
                if on { model.store.thinking.off.remove(tick.id); model.store.thinking.skips[tick.id] = nil } else { model.store.thinking.off.insert(tick.id) }
            }
            if case .away(let why) = Thinker.state {
                VStack(alignment: .leading, spacing: Jos.s1) {
                    Words(tr("Rules only"), quiet: true)
                    Fact(tr("The phone's model: {1}", why))
                }
            } else {
                JosSwitch(look: .string, text: tr("Guesses"), words: (tr("Thinks along"), tr("Rules only")),
                          on: Binding(get: { model.store.thinking.guesses }, set: { model.store.thinking.guesses = $0; if $0 { model.think() } }))
            }
        }
    }

    @ViewBuilder
    private func calendars(_ chosen: Binding<Set<String>>) -> some View {
        if !model.hasCalendarAccess {
            JosWrong(text: tr("No calendar"), note: tr("Allow it")) {
                // Never asked: the phone asks now. After a no, only its Settings can.
                if model.calendarUnasked { Task { await model.allowCalendars() } }
                else if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        } else if model.calendars.isEmpty {
            Speck(tr("None"))
        } else {
            JosTicks(name: tr("Calendars"), items: model.calendars.map {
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
        JosWrite(name: tr("Words"), text: $text, size: 24)
            .onChange(of: text) { _, new in save(new) }
    }
}
