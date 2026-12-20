import RadarCore
import SwiftUI
import UIKit

// MARK: Kids: the children on a string, and under it the week of the one the sun is on

private func shortDay(_ weekday: Int) -> String { Calendar.current.shortWeekdaySymbols[weekday - 1] }
private func fullDay(_ weekday: Int) -> String { Calendar.current.weekdaySymbols[weekday - 1] }

struct KidsPlace: View {
    /// On an open folding phone the one you opened stands on the other page.
    var wide = false
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @State private var at = UserDefaults.standard.integer(forKey: "child")
    /// A name being written: of a new child, or of the one the sun is on.
    @State private var naming: Naming?
    @State private var draft = ""

    private enum Naming { case new, old }

    private var openID: UUID? { if case .kid(let id) = nav.opened { return id } else { return nil } }

    var body: some View {
        let store = model.store, kids = store.kids
        let k = min(max(at, 0), max(0, kids.count - 1)), child = kids.isEmpty ? nil : kids[k]
        let week = store.week(of: child ?? "")
        let typed = draft.trimmingCharacters(in: .whitespaces)
        let names = naming == .new ? kids + [typed.isEmpty ? tr("Name") : typed] : naming == .old && !typed.isEmpty ? kids.enumerated().map { $0.offset == k ? typed : $0.element } : kids
        VStack(alignment: .leading, spacing: 0) {
            ChildString(names: names, at: naming == .new ? names.count - 1 : k, quiet: openID != nil, adding: naming == .new,
                        pick: { j in pick(j, k, kids) }, add: { begin(.new, "") })
                .padding(.horizontal, -Jos.s4)
            if naming != nil {
                JosWrite(name: tr("Name"), text: $draft, size: 32, fresh: true, onDone: { named(child) })
                HStack(spacing: Jos.s4) {
                    JosWord(tr("Done"), on: true) { named(child) }
                    if naming == .old, let child { JosWord(tr("Take {1} away", child)) { take(child) } }
                }
            }
            Fact(summary(week, kids)).padding(.top, Jos.s2)
            // While a new child gets their name there is no week yet: the one before it is not theirs.
            if naming != .new {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(weekdayOrder.enumerated()), id: \.element) { n, day in
                    let those = week.filter { $0.weekday == day }
                    if those.isEmpty {
                        Button { add(day, child, week) } label: {
                            HStack { Fact(shortDay(day)); Spacer(minLength: 0) }.frame(height: 36).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("{1}, nothing. Add a hobby", fullDay(day)))
                        .modifier(OnString(kind: .speck, centre: 18, last: n == 6))
                    }
                    ForEach(those) { item in
                        let last = n == 6 && item.id == those.last?.id
                        if item.id == openID, !wide {
                            KidEditor(id: item.id).modifier(OnString(kind: .sun, centre: 19, last: last))
                        } else {
                            Button { open(item) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Words(item.title.isEmpty ? tr("New") : item.title).lineLimit(1)
                                    Fact(about(item, child))
                                }
                                .padding(.top, 4).padding(.bottom, 10)
                                .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .modifier(OnString(kind: item.id == openID ? .sun : item.owner != .me && item.fetcher != .me ? .ring : .ball, centre: 19, last: last))
                        }
                    }
                }
            }
            .padding(.top, Jos.s3)
            if openID == nil || wide { JosButton(text: tr("Add a hobby"), done: tr("Added"), wait: 0.3) { add(nil, child, week) } }
            }
        }
        .onChange(of: openID) { _, new in if new != nil { naming = nil } }
    }

    private func summary(_ week: [KidItem], _ kids: [String]) -> String {
        if naming == .new { return tr("Their name, then their week") }
        if week.isEmpty { return kids.isEmpty ? tr("Nobody yet") : tr("An empty week") }
        return tr("{1} a week, you bring {2}, you pick up {3}", week.count, week.filter { $0.owner == .me }.count, week.filter { $0.fetcher == .me }.count)
    }

    /// When it is, who brings, and who picks up when that is someone else.
    private func about(_ item: KidItem, _ child: String?) -> String {
        let name = model.store.settings.partnerName.trimmingCharacters(in: .whitespaces), partner = name.isEmpty ? tr("your partner") : name
        let brings = item.owner == .me ? tr("you bring") : item.owner == .partner ? tr("{1} brings", partner) : tr("someone brings")
        let fetch = item.fetcher == item.owner ? "" : item.fetcher == .me ? tr(", you pick up") : item.fetcher == .partner ? tr(", {1} picks up", partner) : tr(", someone picks up")
        let others = item.names.filter { name in child.map { !KidItem.same($0, name) } ?? true }
        return "\(shortDay(item.weekday)) \(item.times.replacingOccurrences(of: tr(" to "), with: "–")), \(brings)\(fetch)\(others.isEmpty || child == nil ? "" : tr(", with ") + others.joined(separator: " & "))"
    }

    private func pick(_ j: Int, _ k: Int, _ kids: [String]) {
        guard j < kids.count else { return }
        if naming != nil { named(kids.isEmpty ? nil : kids[k]) }
        // A second tap on the child the sun is on opens their name.
        if j == k, openID == nil { begin(.old, kids[k]); return }
        if openID != nil { nav.back() }
        at = j
    }

    private func begin(_ what: Naming, _ name: String) {
        if openID != nil { nav.back() }
        draft = name
        naming = what
    }

    private func named(_ child: String?) {
        let name = draft.trimmingCharacters(in: .whitespaces), what = naming
        naming = nil
        draft = ""
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        guard !name.isEmpty else { return }
        if what == .new { model.store.addChild(name) } else if let child { model.store.renameChild(child, to: name) }
        at = model.store.kids.firstIndex { KidItem.same($0, name) } ?? at
    }

    private func take(_ child: String) {
        naming = nil
        draft = ""
        model.store.removeChild(child)
        at = max(0, min(at, model.store.kids.count - 1))
    }

    private func open(_ item: KidItem) {
        naming = nil
        nav.open(.kid(item.id))
    }

    /// A new one, on the day you tapped or else on the first day that is free.
    private func add(_ day: Int?, _ child: String?, _ week: [KidItem]) {
        let free = day ?? weekdayOrder.first { d in !week.contains { $0.weekday == d } } ?? 2
        let item = KidItem(child: child ?? "", title: "", weekday: free, hour: 16, minute: 0, endHour: 17, endMinute: 0)
        naming = nil
        model.store.kidItems.append(item)
        nav.open(.kid(item.id))
    }
}

/// A row of the week hangs on its string: a speck for an empty day, a ball for something, a ring for what
/// is not yours to do, the sun for the one that is open.
struct OnString: ViewModifier {
    enum Kind { case speck, ball, ring, sun }
    var kind: Kind
    var centre: Double
    var last = false
    @EnvironmentObject private var sky: Sky

    func body(content: Content) -> some View {
        let pal = Pal(sky), r = kind == .sun ? 13.0 : kind == .speck ? 2.0 : 4.5, gap = kind == .ring ? r : 0
        content
            .padding(.leading, 44)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .topLeading) {
                GeometryReader { geo in
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(pal.ink).frame(width: 1.25, height: max(0, centre - gap)).offset(x: 13.4)
                        if !last { Rectangle().fill(pal.ink).frame(width: 1.25, height: max(0, geo.size.height - centre - gap)).offset(x: 13.4, y: centre + gap) }
                        Circle().fill(kind == .ring ? Color.clear : kind == .sun ? pal.glow : pal.ink)
                            .overlay { if kind == .ring { Circle().stroke(pal.ink, lineWidth: 1.25) } }
                            .frame(width: 2 * r, height: 2 * r).offset(x: 14 - r, y: centre - r)
                            .animation(.interpolatingSpring(stiffness: 200, damping: 13), value: kind)
                    }
                }
                .allowsHitTesting(false)
            }
    }
}

// MARK: The children: each a ball on one string, the sun on the one you look at

struct ChildString: View {
    var names: [String]
    var at: Int
    /// Something of theirs is open: that is where the sun is now.
    var quiet = false
    /// The last name is one being written.
    var adding = false
    var pick: (Int) -> Void
    var add: () -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        let x = Spring(120, 13, 0), r = Spring(160, 13, 15), off = Spring(120, 20, 0), hum = Spring(1500, 9, 0)
        var seen: Int?
        /// Where each one stands, and how far its words reach to either side. The last is the one that adds.
        var slots: [(mid: Double, half: Double)] = []
    }

    var body: some View {
        Stage(height: 86) { g, size, dt, _ in
            let pal = Pal(sky), y = 26.0, w = size.width
            func word(_ s: String, _ ink: Color) -> GraphicsContext.ResolvedText { g.resolve(Text(s).font(Jos.font(20)).tracking(-0.6).foregroundColor(ink)) }
            var words = names.enumerated().map { word($0.element, $0.offset == at ? pal.ink : pal.muted) }
            if !adding { words.append(word(names.isEmpty ? tr("Add a child") : tr("Add"), pal.muted)) }
            var slots: [(mid: Double, half: Double)] = [], cursor = Jos.s4
            for text in words {
                let half = max(24, text.measure(in: josRoom).width / 2)
                slots.append((cursor + half, half))
                cursor += 2 * half + 28
            }
            sim.slots = slots
            let cur = min(max(at, 0), slots.count - 1), target = slots.isEmpty ? 0 : slots[cur].mid
            if sim.seen != cur {
                if sim.seen == nil { sim.x.x = target } else { sim.hum.v += 110 }
                sim.seen = cur
            }
            sim.x.target = target
            sim.r.target = quiet ? 4.5 : 15
            sim.off.target = cursor > w ? josClamp(target - w / 2, 0, cursor - w) : 0
            sim.x.step(dt, still); sim.r.step(dt, still); sim.off.step(dt, still); sim.hum.step(dt, still)
            let off = sim.off.x, sun = sim.x.x - off
            func f(_ q: Double) -> Double { y + josBend(q, -Stage.bleed, w + Stage.bleed, sun, 5, sim.hum.x) }
            var line = Path()
            for i in 0...60 {
                let q = josMix(-Stage.bleed, w + Stage.bleed, Double(i) / 60), point = CGPoint(x: q, y: f(q))
                if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            // The one that adds is a ring: the string stops at its rim.
            let ring = adding || slots.isEmpty ? nil : slots[slots.count - 1].mid - off
            g.drawLayer { layer in
                layer.string(line, pal.ink)
                if let ring {
                    layer.blendMode = .destinationOut
                    layer.ball(ring, f(ring), 6, .black)
                }
            }
            for (j, slot) in slots.enumerated() {
                let q = slot.mid - off
                if !adding, j == slots.count - 1 { g.ring(q, f(q), 6, pal.ink) } else { g.ball(q, f(q), 4.5, pal.ink) }
                g.put(words[j], q, y + 40, .center)
            }
            let r = max(2, sim.r.x)
            g.ball(sun, f(sun), r, r < 8 ? pal.ink : pal.glow)
        }
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { point in
            let q = point.x + sim.off.x
            guard let j = sim.slots.firstIndex(where: { abs(q - $0.mid) <= $0.half + 14 }) else { return }
            if !adding, j == sim.slots.count - 1 { add() } else if !(adding && j == sim.slots.count - 1) { pick(j) }
        }
        .sensoryFeedback(.selection, trigger: at)
        .overlay { JosParts(name: tr("Children"), parts: parts) }
    }

    /// Each name where it is drawn, and the ring that adds one.
    private var parts: [JosPart] {
        var all: [JosPart] = [], cursor = Jos.s4
        let words = names + (adding ? [] : [names.isEmpty ? tr("Add a child") : tr("Add")])
        for (j, word) in words.enumerated() {
            let wide = (word as NSString).size(withAttributes: [.font: Jos.uiFont(20), .kern: -0.6]).width, half = max(24, wide / 2)
            let adds = !adding && j == words.count - 1
            all.append(JosPart(id: "\(j) \(word)", says: adds ? tr("Add a child") : word, frame: CGRect(x: cursor - 8, y: 0, width: 2 * half + 16, height: 86),
                               on: !adds && j == at, act: { if adds { add() } else if !(adding && j == words.count - 1) { pick(j) } }))
            cursor += 2 * half + 28
        }
        return all
    }
}

// MARK: One weekly thing, opened

struct KidEditor: View {
    let id: UUID
    /// Under its own row in the week, or on a page of its own.
    var inline = true
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var sky: Sky
    @EnvironmentObject private var keys: Keyboard
    @Environment(\.josScroll) private var scroll
    @FocusState private var writing: Bool

    private var item: Binding<KidItem>? {
        guard let index = model.store.kidItems.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(get: { index < model.store.kidItems.count ? model.store.kidItems[index] : KidItem(child: "", title: "", weekday: 2, hour: 16, minute: 0) },
                       set: { if index < model.store.kidItems.count { model.store.kidItems[index] = $0 } })
    }

    var body: some View {
        if let item {
            let it = item.wrappedValue, pal = Pal(sky), kids = model.store.kids, size: CGFloat = inline ? 24 : 32
            let name = model.store.settings.partnerName.trimmingCharacters(in: .whitespaces), who = [tr("You"), name.isEmpty ? tr("Your partner") : name, tr("Someone else")]
            VStack(alignment: .leading, spacing: 0) {
                TextField("", text: item.title, prompt: Text(tr("What")).foregroundColor(pal.ink.opacity(0.45)))
                    .font(Jos.font(size)).tracking(-0.03 * size)
                    .foregroundStyle(pal.ink).tint(sky.lit ? Jos.nightInk : Jos.dot)
                    .focused($writing).submitLabel(.done).autocorrectionDisabled()
                    .accessibilityLabel(tr("What it is"))
                    .frame(height: 38)
                    .id("kid-title")
                DaySpan(from: it.starts, to: it.ends, inset: inline ? 44 : 0) { from, to in
                    var new = item.wrappedValue
                    (new.hour, new.minute, new.endHour, new.endMinute) = (from / 60, from % 60, to.map { $0 / 60 }, to.map { $0 % 60 })
                    item.wrappedValue = new
                }
                .padding(.leading, inline ? -44 : 0)
                if kids.count > 1 {
                    let mine = Set(kids.indices.filter { j in it.names.contains { KidItem.same($0, kids[j]) } })
                    JosWords(name: tr("For"), options: kids, on: it.names.isEmpty ? Set(kids.indices) : mine) { j in
                        var now = it.names.isEmpty ? kids : it.names
                        if let k = now.firstIndex(where: { KidItem.same($0, kids[j]) }) { if now.count > 1 { now.remove(at: k) } } else { now.append(kids[j]) }
                        item.wrappedValue.child = KidItem.join(kids.filter { name in now.contains { KidItem.same($0, name) } })
                    }
                }
                JosWords(name: tr("Day"), options: weekdayOrder.map { String(shortDay($0).prefix(2)) }, says: weekdayOrder.map(fullDay),
                         on: [weekdayOrder.firstIndex(of: it.weekday) ?? 0], spacing: inline ? 10 : 5) { item.wrappedValue.weekday = weekdayOrder[$0] }
                JosWords(name: tr("Brings"), options: who, on: [Owner.allCases.firstIndex(of: it.owner) ?? 0]) { item.wrappedValue.owner = Owner.allCases[$0] }
                JosWords(name: tr("Picks up"), options: who, on: [Owner.allCases.firstIndex(of: it.fetcher) ?? 0]) { item.wrappedValue.pickup = Owner.allCases[$0] }
                JosWords(name: tr("In school holidays"), options: [tr("Stops"), tr("Goes on")], on: [it.pausedDuringHolidays ? 0 : 1]) { item.wrappedValue.pausedDuringHolidays = $0 == 0 }
                // On a narrow page they go on to the next line, each in one piece.
                JosFlow(spacing: Jos.s4) {
                    JosWord(tr("Done"), on: true) { nav.back() }
                    if it.ends != nil { JosWord(tr("No end time")) { item.wrappedValue.endHour = nil; item.wrappedValue.endMinute = nil } }
                    JosWord(tr("Take away")) {
                        nav.back()
                        model.store.kidItems.removeAll { $0.id == id }
                    }
                }
                .padding(.top, Jos.s3)
            }
            .id("kid-open")
            .onAppear {
                // A new one is ready to write in. One that was there opens without the keyboard.
                let fresh = it.title.isEmpty
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    if fresh { writing = true }
                    // In the week it comes into view. On a page of its own it is the page.
                    if inline { withAnimation(.easeOut(duration: 0.25)) { scroll?.scrollTo("kid-open", anchor: nil) } }
                }
            }
            .onChange(of: keys.height) { _, tall in
                guard tall > 0, writing else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { withAnimation(.easeOut(duration: 0.25)) { scroll?.scrollTo("kid-title", anchor: nil) } }
            }
            // Left without a name: it was never there. Only when you left it: a page that is laid out again
            // while you write must not take away what you are writing.
            .onDisappear {
                guard nav.opened != .kid(id) else { return }
                model.store.kidItems.removeAll { $0.id == id && $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
            }
        } else {
            // It is not there any more: nothing stays open on it.
            Color.clear.frame(height: 1).onAppear { if nav.opened == .kid(id) { nav.back() } }
        }
    }
}

// MARK: From when to when: a stretch on the string of the day, with a ball at each end

/// Drag an end, or the stretch itself. It goes in steps of five minutes, and the day slides along when you
/// reach the edge. Without an end there is a ring where it would be: drag that and it has one.
struct DaySpan: View {
    /// Minutes after midnight.
    var from: Int
    var to: Int?
    /// How far in the words stand, when the string itself runs out to the side.
    var inset = 0.0
    var set: (Int, Int?) -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private enum Part { case start, end, both }
    private final class Sim {
        var win = 0.0, winTo = 0.0, seen = false, wide = 300.0
        var part: Part?, x = 0.0, off = 0.0, long = 60
        /// What it shows while a finger is on it. Let go, and that is what it is.
        var a = 0, b = 0, ends = true
        let ra = Spring(220, 15, 8), rb = Spring(220, 15, 8)
        let tick = UISelectionFeedbackGenerator()
    }
    /// How many minutes of the day are in sight, how near the edge the day starts to slide, and the last minute an end can be.
    private static let window = 300.0, edge = 34.0, latest = 23 * 60 + 55

    private func clampWin(_ m: Double) -> Double { josClamp(m, 0, 1440 - DaySpan.window) }

    var body: some View {
        Stage(height: 128) { g, size, dt, _ in
            let pal = Pal(sky), w = size.width, y = 76.0
            sim.wide = w
            // At rest the stretch is in the middle of what is in sight, so where its ends are follows from its hours alone.
            if sim.part == nil { sim.a = from; sim.b = to ?? min(DaySpan.latest, from + 60); sim.ends = to != nil; sim.winTo = rest(sim.a, sim.b) }
            if !sim.seen { sim.seen = true; sim.win = sim.winTo }
            if sim.part != nil {
                let push = sim.x < DaySpan.edge ? sim.x - DaySpan.edge : sim.x > w - DaySpan.edge ? sim.x - (w - DaySpan.edge) : 0
                if push != 0 { sim.win = clampWin(sim.win + push * 4 * dt); sim.winTo = sim.win; follow() }
            } else {
                sim.win = still ? sim.winTo : josMix(sim.win, sim.winTo, 1 - exp(-dt * 9))
            }
            func x(_ m: Double) -> Double { (m - sim.win) / DaySpan.window * w }
            let held = sim.part
            sim.ra.target = held == .start || held == .both ? 13 : 8
            sim.rb.target = held == .end || held == .both ? 13 : 8
            sim.ra.step(dt, still); sim.rb.step(dt, still)
            let xa = x(Double(sim.a)), xb = x(Double(sim.b)), ra = max(2, sim.ra.x), rb = max(2, sim.rb.x)
            g.drawLayer { layer in
                layer.string(Path { $0.move(to: CGPoint(x: -Stage.bleed, y: y)); $0.addLine(to: CGPoint(x: w + Stage.bleed, y: y)) }, pal.ink)
                // Without an end there is a ring where it would be: the string stops at its rim.
                if !sim.ends {
                    layer.blendMode = .destinationOut
                    layer.ball(xb, y, rb, .black)
                }
            }
            var m = (sim.win / 30).rounded(.up) * 30
            while m <= sim.win + DaySpan.window {
                let hour = m.truncatingRemainder(dividingBy: 60) == 0, q = x(m)
                g.string(Path { $0.move(to: CGPoint(x: q, y: y)); $0.addLine(to: CGPoint(x: q, y: y + (hour ? 9 : 5))) }, hour ? pal.ink : pal.muted)
                if hour, q > 12, q < w - 12 { g.put(g.fact(String(Int(m / 60) % 24), pal.muted), q, y + 24, .center) }
                m += 30
            }
            if sim.ends {
                g.string(Path { $0.move(to: CGPoint(x: xa, y: y)); $0.addLine(to: CGPoint(x: xb, y: y)) }, pal.ink, 5)
                g.ball(xb, y, rb, held == .end || held == .both ? pal.glow : pal.ink)
            } else {
                g.ring(xb, y, rb, pal.ink)
            }
            g.ball(xa, y, ra, held == .start || held == .both ? pal.glow : pal.ink)
            let says = sim.ends ? tr("{1} to {2}", KidItem.clock(sim.a), KidItem.clock(sim.b)) : KidItem.clock(sim.a)
            g.put(g.resolve(Text(says).font(Jos.font(32)).tracking(-1.1).monospacedDigit().foregroundColor(pal.ink)), inset, 30)
        }
        .modifier(Finger(hue: 2, down: { point in
            let w = sim.wide, xa = (Double(sim.a) - sim.win) / DaySpan.window * w, xb = (Double(sim.b) - sim.win) / DaySpan.window * w
            let da = abs(point.x - xa), db = abs(point.x - xb)
            var part: Part?
            if min(da, db) < 26 { part = da < db || (da == db && point.x < xa) ? .start : .end }
            else if point.x > xa, point.x < xb, point.y > 46 { part = sim.ends ? .both : .start }
            guard let part, point.y > 46 else { return }
            sim.part = part
            sim.x = point.x
            sim.off = sim.win + point.x / w * DaySpan.window - Double(sim.a)
            sim.long = sim.b - sim.a
            sim.tick.prepare()
        }, move: { point, _ in
            guard sim.part != nil else { return }
            sim.x = point.x
            follow()
        }, up: { _, _, _ in
            guard sim.part != nil else { return }
            sim.part = nil
            sim.winTo = rest(sim.a, sim.b)
            if sim.a != from || (sim.ends ? sim.b : nil) != to { set(sim.a, sim.ends ? sim.b : nil) }
        }))
        .overlay {
            GeometryReader { geo in
                // The two ends, where they are drawn: each can be set a step at a time.
                let end = to ?? min(DaySpan.latest, from + 60), win = rest(from, end)
                let xa = (Double(from) - win) / DaySpan.window * geo.size.width, xb = (Double(end) - win) / DaySpan.window * geo.size.width
                JosParts(name: tr("From when to when"), parts: [
                    JosPart(id: "start", says: tr("Starts"), value: KidItem.clock(from), frame: CGRect(x: xa - 22, y: 54, width: 44, height: 44),
                            step: { up in if up { if from + 5 < end { set(from + 5, to) } } else if from >= 5 { set(from - 5, to) } }),
                    JosPart(id: "end", says: tr("Ends"), value: to == nil ? tr("No end time") : KidItem.clock(end), frame: CGRect(x: xb - 22, y: 54, width: 44, height: 44),
                            step: { up in if up { set(from, min(DaySpan.latest, end + 5)) } else if end - 5 > from { set(from, end - 5) } }),
                ])
            }
        }
    }

    /// Where the window of hours starts when nothing holds it: with the stretch in its middle.
    private func rest(_ a: Int, _ b: Int) -> Double { clampWin(Double(a + b) / 2 - DaySpan.window / 2) }

    /// The finger is at `sim.x`: what it holds goes there, in steps of five minutes.
    private func follow() {
        guard let part = sim.part else { return }
        let m = sim.win + sim.x / sim.wide * DaySpan.window, was = (sim.a, sim.b)
        func snap(_ v: Double) -> Int { Int((v / 5).rounded()) * 5 }
        switch part {
        case .start:
            if sim.ends { sim.a = min(max(0, snap(m)), sim.b - 10) }
            else { sim.a = min(max(0, snap(m)), DaySpan.latest - 60); sim.b = sim.a + 60 }
        case .end:
            sim.ends = true
            sim.b = min(max(sim.a + 10, snap(m)), DaySpan.latest)
        case .both:
            sim.a = min(max(0, snap(m - sim.off)), DaySpan.latest - sim.long)
            sim.b = sim.a + sim.long
        }
        if was != (sim.a, sim.b) { sim.tick.selectionChanged() }
    }
}
