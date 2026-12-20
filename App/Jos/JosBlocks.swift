import RadarCore
import SwiftUI

// The building blocks of the Joskedemax design system, drawn natively.
// Each one follows its function in components/bundle.js: the same sizes, springs and behaviour.

// MARK: Button: the sun grows until the word stands in it

struct JosButton: View {
    var text: String
    var done: String
    var hue = 3.0
    /// Seconds between the answer and what it does, for something that takes the screen away.
    var wait = 0.0
    var action: () -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        let r = Spring(150, 11, 13), x = Spring(150, 14, 13)
        var isDone = false
    }

    var body: some View {
        Stage(height: 120) { g, size, dt, _ in
            let pal = Pal(sky), mid = size.height / 2
            let word = g.words(sim.isDone ? done : text, .say, sim.isDone ? Jos.nightInk : pal.ink)
            if sim.isDone {
                let wide = word.measure(in: josRoom).width
                sim.r.target = wide / 2 + 22
                sim.x.target = 40 + wide / 2
            }
            sim.r.step(dt, still)
            sim.x.step(dt, still)
            g.ball(sim.x.x, mid, max(2, sim.r.x), pal.glow)
            g.put(word, 40, mid)
        }
        .frame(maxWidth: 340, alignment: .leading)
        .modifier(Finger(hue: hue, down: { _ in if !sim.isDone { sim.r.target = 18 } },
                         up: { _, _, tap in if tap { go() } else if !sim.isDone { sim.r.target = 13 } }))
        .accessibilityRepresentation { Button(text) { go() } }
    }

    private func go() {
        guard !sim.isDone else { return }
        sim.isDone = true
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { action() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) {
            sim.isDone = false
            sim.r.target = 13
            sim.x.target = 13
        }
    }
}

// MARK: Choice: a wheel sunk into the side

struct JosChoice: View {
    var name: String
    var options: [String]
    @Binding var at: Int
    var hue = 0.0
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        let x = Spring(120, 9, 0)
        var at = 0, seen: Int?, from = 0.0, raw = 0.0
    }

    var body: some View {
        let n = options.count
        Stage(height: 144) { g, size, dt, _ in
            let pal = Pal(sky), mid = size.height / 2, cur = min(max(at, 0), n - 1)
            if sim.seen != cur {
                if sim.seen == nil { sim.x.x = Double(cur) }
                sim.seen = cur
                if sim.at != cur || sim.x.target.rounded() != Double(cur) { sim.at = cur; sim.x.target = Double(cur); sim.x.free() }
            }
            sim.x.step(dt, still)
            for i in 0..<15 {
                let a = ((Double(i) * 12 - sim.x.x * 42).truncatingRemainder(dividingBy: 180) + 270).truncatingRemainder(dividingBy: 180) - 90
                let y = 60 * sin(a * .pi / 180), s = cos(a * .pi / 180)
                var c = g
                c.opacity = max(0, s) * 0.8
                c.string(Path { $0.move(to: CGPoint(x: 2, y: mid + y)); $0.addLine(to: CGPoint(x: 2 + 20 * josMix(0.55, 1, s), y: mid + y)) }, pal.ink)
            }
            g.string(Path { $0.move(to: CGPoint(x: 2, y: mid)); $0.addLine(to: CGPoint(x: 22, y: mid)) }, pal.glow, 5)
            for (k, option) in options.enumerated() {
                let a = josClamp((Double(k) - sim.x.x) * 42, -90, 90) * .pi / 180, s = cos(a), see = pow(max(0, s), 3.2)
                if see < 0.01 { continue }
                var c = g
                c.opacity = see
                c.translateBy(x: 44, y: mid + 58 * sin(a))
                c.scaleBy(x: josMix(0.45, 1, s), y: josMix(0.45, 1, s))
                c.put(c.words(option, .say, pal.ink), 0, 0)
            }
        }
        .frame(width: 250, alignment: .leading)
        .modifier(Finger(hue: hue, down: { _ in sim.from = sim.x.target },
                         move: { _, far in
                             var raw = sim.from - far.height / 46
                             let last = Double(n - 1)
                             raw = raw < 0 ? josRubber(raw, 0.35) : raw > last ? last + josRubber(raw - last, 0.35) : raw
                             sim.raw = raw
                             sim.x.held()
                             sim.x.target = josMagnet(raw)
                         },
                         up: { point, _, tap in
                             if tap {
                                 let d = point.y - 72
                                 go(abs(d) > 20 ? Double(sim.at) + (d < 0 ? -1 : 1) : Double((sim.at + 1) % n))
                             } else { go(sim.raw) }
                         }))
        .sensoryFeedback(.selection, trigger: at)
        .accessibilityRepresentation {
            Picker(name, selection: $at) { ForEach(options.indices, id: \.self) { Text(options[$0]).tag($0) } }
        }
    }

    private func go(_ q: Double) {
        let k = Int(josClamp(q.rounded(), 0, Double(options.count - 1)))
        sim.raw = Double(k)
        sim.x.target = Double(k)
        sim.x.free()
        sim.at = k
        if at != k { at = k }
    }
}

// MARK: Amount: a knob you turn, the number stands in it

/// Turn it with a finger anywhere on it, or tap a side for one step: left is less, right is more.
/// Each step is a click of the same size under the finger, however many there are, and the number
/// you see when you let go is the number you get.
struct JosAmount: View {
    var name: String
    var min: Double
    var max: Double
    var step = 1.0
    @Binding var value: Double
    var unit = ""
    var format: (Double) -> String = { String(Int($0.rounded())) }
    var hue = 2.0
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        let x = Spring(120, 9, 0)
        var at = 0, seen: Int?, raw = 0.0, last = CGPoint.zero
    }

    private let cx = 72.0, cy = 78.0
    private var n: Int { Swift.max(1, Int(((max - min) / step).rounded())) }
    private func place(_ v: Double) -> Int { Int(josClamp(((v - min) / step).rounded(), 0, Double(n))) }
    private func amount(_ k: Int) -> Double { min + Double(k) * step }
    /// Degrees of turning for one step: never so little that a step is hard to hit.
    private var turn: Double { Swift.max(270.0 / Double(n), 15) }

    var body: some View {
        let n = n
        let per = n <= 12 ? Swift.max(1, Int((36.0 / Double(n)).rounded())) : 1, ticks = n <= 60 ? n * per + 1 : 55
        Stage(height: 168) { g, size, dt, _ in
            let pal = Pal(sky), cur = place(value)
            if sim.seen != cur {
                if sim.seen == nil { sim.x.x = Double(cur) }
                sim.seen = cur
                if sim.at != cur { sim.at = cur; sim.raw = Double(cur); sim.x.target = Double(cur); sim.x.free() }
            }
            sim.x.step(dt, still)
            let p = josClamp(sim.x.x / Double(n), -0.04, 1.04)
            func spoke(_ degrees: Double, _ from: Double, _ to: Double) -> Path {
                let a = (degrees - 90) * .pi / 180
                return Path { $0.move(to: CGPoint(x: cx + from * cos(a), y: cy + from * sin(a))); $0.addLine(to: CGPoint(x: cx + to * cos(a), y: cy + to * sin(a))) }
            }
            for i in 0..<ticks {
                let share = Double(i) / Double(ticks - 1), on = share <= p + 0.003
                var c = g
                c.opacity = on ? 1 : 0.5
                c.stroke(spoke(-135 + share * 270, 70, 62), with: .color(on ? pal.glow : pal.ink), lineWidth: on ? 3 : 1.25)
            }
            g.ring(cx, cy, 54, pal.ink)
            g.string(spoke(-135 + p * 270, 54, 44), pal.glow, 5)
            let longest = format(amount(n)).count, letters: CGFloat = longest > 3 ? 32 : longest > 2 ? 40 : 52
            g.put(g.resolve(Text(format(amount(sim.at))).font(Jos.font(letters)).tracking(-0.06 * letters).monospacedDigit().foregroundColor(pal.ink)), cx, cy, .center)
            g.put(g.fact(unit, pal.muted), cx, cy + 67, .center)
            // Less on the left, more on the right: a tap on that side is one step.
            for (sign, side, end) in [("\u{2212}", -1.0, 0), ("+", 1.0, n)] {
                var c = g
                c.opacity = sim.at == end ? 0.25 : 1
                c.put(c.resolve(Text(sign).font(Jos.font(24)).foregroundColor(pal.ink)), cx + side * 50, cy + 65, .center)
            }
        }
        .frame(width: 148, alignment: .leading)
        .modifier(Finger(hue: hue, down: { point in sim.last = point; sim.raw = Double(sim.at) },
                         move: { point, _ in
                             // How far the finger went round the middle. Inside the ring, where the least
                             // movement would be a big turn, it counts as if it were on the ring.
                             let rx = sim.last.x - cx, ry = sim.last.y - cy, r = Swift.max(1, hypot(rx, ry))
                             let across = rx * (point.y - sim.last.y) - ry * (point.x - sim.last.x)
                             let d = across / (r * Swift.max(r, 54)) * 180 / .pi
                             sim.last = point
                             sim.raw = josClamp(sim.raw + d / turn, -0.3, Double(n) + 0.3)
                             // A step holds on a little: the number does not flicker between two.
                             if abs(sim.raw - Double(sim.at)) > 0.6 { set(Int(josClamp(sim.raw.rounded(), 0, Double(n)))) }
                             sim.x.held()
                             sim.x.target = Double(sim.at) + (sim.raw - Double(sim.at)) * 0.4
                         },
                         up: { point, _, tap in
                             if tap, abs(point.x - cx) > 8 {
                                 let to = sim.at + (point.x < cx ? -1 : 1)
                                 if to < 0 || to > n { sim.x.v += point.x < cx ? -4 : 4 } else { set(to) }
                             }
                             sim.raw = Double(sim.at)
                             sim.x.target = sim.raw
                             sim.x.free()
                         }))
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityRepresentation {
            Slider(value: $value, in: min...max, step: step) { Text(name) }
                .accessibilityValue("\(format(value)) \(unit)")
        }
    }

    private func set(_ k: Int) {
        guard k != sim.at else { return }
        sim.at = k
        sim.seen = k
        value = amount(k)
    }
}

// MARK: Switch: a cord you pull, a moon that fills, or a string the sun swings over

struct JosSwitch: View {
    enum Look { case cord, moon, string }
    var look = Look.moon
    var text: String
    var words = (tr("On"), tr("Off"))
    @Binding var on: Bool
    var hue = 2.0
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        let lit = Spring(70, 11, 0), tip = Spring(120, 4, 0), size = Spring(260, 9, 1)
        let x = Spring(120, 9, 0), dip = Spring(260, 9, 10), hum = Spring(1500, 9, 0)
        let down = Spring(260, 9, 0), side = Spring(120, 4, 0)
        var seen: Bool?, from = 0.0
    }

    private let long = 62.0

    var body: some View {
        Stage(height: look == .cord ? 152 : 96) { g, size, dt, t in
            let pal = Pal(sky), mid = size.height / 2
            if sim.seen != on {
                if sim.seen == nil {
                    sim.lit.x = on ? 1 : 0
                    sim.x.x = on ? long : 0
                } else {
                    sim.tip.v += on ? -150 : 150
                    sim.hum.v += 160
                }
                sim.seen = on
                sim.lit.target = on ? 1 : 0
                sim.x.target = on ? long : 0
            }
            for s in [sim.lit, sim.tip, sim.size, sim.x, sim.dip, sim.hum, sim.down, sim.side] { s.step(dt, still) }
            let pad: Double
            if look == .cord {
                // The cord hangs from a stop. The ball is full when it is on, a ring when it is off.
                if !still { sim.side.v += sin(t * 0.9) * 8 * dt }
                let x = 13 + sim.side.x, y = mid + sim.down.x, top = mid - 66, my = josMix(top, y, 0.55)
                let e = 13 / max(1, hypot(x - 13, y - my))
                g.ball(13, top, 2.8, pal.ink)
                g.string(Path { $0.move(to: CGPoint(x: 13, y: top)); $0.addQuadCurve(to: CGPoint(x: x - (x - 13) * e, y: y - (y - my) * e), control: CGPoint(x: 13, y: my)) }, pal.ink)
                if on { g.ball(x, y, 13, pal.glow) } else { g.ring(x, y, 13, pal.ink) }
                g.put(g.words(text, .say, pal.ink), 40 + sim.side.x * 0.5, mid + sim.down.x * 0.5 - 9)
                g.put(g.fact(on ? words.0 : words.1, pal.muted), 40 + sim.side.x * 0.5, mid + sim.down.x * 0.5 + 21)
                return
            }
            if look == .moon {
                pad = 72
                var c = g
                c.translateBy(x: 26, y: mid)
                c.rotate(by: .degrees(-24 + sim.tip.x))
                c.scaleBy(x: sim.size.x, y: sim.size.x)
                if sim.lit.x > 0.01 { c.fill(josMoon(25, sim.lit.x), with: .color(pal.glow)) }
                c.ring(0, 0, 25, pal.ink)
            } else {
                pad = 104
                func f(_ q: Double) -> Double { mid + josBend(q, 0, long, sim.x.x, sim.dip.x, sim.hum.x) }
                var line = Path(), pen = false
                for i in 0...62 {
                    let q = long * Double(i) / 62
                    if abs(q - sim.x.x) < 13 { pen = false; continue }
                    let point = CGPoint(x: q + 13, y: f(q))
                    if pen { line.addLine(to: point) } else { line.move(to: point) }
                    pen = true
                }
                g.string(line, pal.ink)
                for end in [0.0, long] where abs(sim.x.x - end) >= 13 { g.ball(end + 13, mid, 2.8, pal.ink) }
                let bx = sim.x.x + 13, by = f(josClamp(sim.x.x, 0, long))
                if on { g.ball(bx, by, 13, pal.glow) } else { g.ring(bx, by, 13, pal.ink) }
            }
            g.put(g.words(text, .say, pal.ink), pad, mid - 9)
            g.put(g.fact(on ? words.0 : words.1, pal.muted), pad, mid + 21)
        }
        .frame(maxWidth: 340, alignment: .leading)
        .modifier(Finger(hue: hue, down: { _ in sim.from = sim.x.target; sim.size.target = 0.9 },
                         move: { _, far in
                             if look == .cord {
                                 sim.down.target = josRubber(far.height, far.height > 0 ? 60 : 24)
                                 sim.side.target = josRubber(far.width, 90)
                             }
                             guard look == .string else { return }
                             sim.x.target = josClamp(sim.from + far.width, -8, long + 8)
                             sim.dip.target = 10 + Swift.max(0, josRubber(far.height, 30))
                         },
                         up: { _, far, tap in
                             sim.size.target = 1
                             sim.dip.target = 10
                             if look == .cord {
                                 sim.down.target = 0
                                 sim.side.target = 0
                                 if tap { sim.down.v += 260; sim.side.v -= 60 }
                                 if tap || hypot(far.width, far.height) > 18 { on.toggle() }
                                 return
                             }
                             let next = tap ? !on : look == .string ? sim.x.target > long / 2 : on
                             sim.x.target = next ? long : 0
                             if next != on { on = next }
                         }))
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityRepresentation { Toggle(text, isOn: $on) }
    }
}

// MARK: List: everything on one string, the sun is where you are

struct JosItem: Identifiable, Equatable {
    var id: String
    var text: String
    var note = ""
    /// A hollow ring: nothing here for you.
    var hollow = false
}

struct JosList: View {
    var name: String
    var items: [JosItem]
    @Binding var at: Int
    var row = 44.0
    var hue = 1.3
    /// Every row tells its fact, not only the one the sun is on.
    var told = false
    /// The word on the row the sun is on, that says what a tap there does.
    var opens = ""
    var onOpen: (Int) -> Void = { _ in }
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        let x = Spring(120, 9, 0), hum = Spring(1500, 9, 0)
        var at = 0, seen: Int?, from = 0.0, raw = 0.0
    }

    var body: some View {
        let n = items.count, long = n > 7
        Stage(height: Double(n) * row + 16) { g, size, dt, _ in
            guard n > 0 else { return }
            let pal = Pal(sky), mid = size.height / 2, cur = min(max(at, 0), n - 1)
            if sim.seen != cur {
                if sim.seen == nil { sim.x.x = Double(cur) }
                sim.seen = cur
                if sim.at != cur || sim.x.target.rounded() != Double(cur) { sim.at = cur; sim.x.target = Double(cur); sim.x.free(); sim.hum.v += 130 }
            }
            sim.x.step(dt, still)
            sim.hum.step(dt, still)
            let half = Double(n) * row / 2
            func y(_ k: Double) -> Double { -half + row * (k + 0.5) }
            let by = y(sim.x.x)
            func f(_ q: Double) -> Double { 14 + josBend(q, -half, half, by, 7, sim.hum.x) }
            let holes = items.indices.filter { items[$0].hollow }.map { y(Double($0)) }
            var line = Path(), pen = false
            let steps = max(60, n * 14)
            for i in 0...steps {
                let q = josMix(-half, half, Double(i) / Double(steps))
                if holes.contains(where: { abs(q - $0) < 4.5 }) { pen = false; continue }
                let point = CGPoint(x: f(q), y: mid + q)
                if pen { line.addLine(to: point) } else { line.move(to: point) }
                pen = true
            }
            g.string(line, pal.ink)
            for (k, item) in items.enumerated() {
                let q = y(Double(k))
                if item.hollow { g.ring(f(q), mid + q, 4.5, pal.ink) } else { g.ball(f(q), mid + q, 4.5, pal.ink) }
            }
            g.ball(f(by), mid + by, 13, pal.glow)
            let door = opens.isEmpty ? nil : g.words(opens, .row, pal.ink), doorWide = door.map { $0.measure(in: josRoom).width + 16 } ?? 0
            for (k, item) in items.enumerated() {
                let near = josClamp(1 - abs(sim.x.x - Double(k)), 0, 1), px = 44 + near * 6, q = mid + y(Double(k))
                // The row the sun is on leaves room for the word that opens it.
                let room = size.width - px - (near > 0.5 ? doorWide : 0), show = told ? 1 : near
                var word = g.words(item.text, .row, pal.ink)
                var wide = word.measure(in: josRoom).width
                var c = g
                c.opacity = near
                guard show > 0.01, !item.note.isEmpty else {
                    if wide > room { word = g.fitted(item.text, .row, pal.ink, room) }
                    g.put(word, px, q)
                    if let door, near > 0.01 { c.put(door, size.width, q, .trailing) }
                    continue
                }
                var note = g.fact(item.note, pal.muted)
                // Where every row tells its fact, the fact stands under the words on all of them alike.
                let beside = !told && wide + 12 + note.measure(in: josRoom).width <= room
                if wide > room { word = g.fitted(item.text, .row, pal.ink, room); wide = room }
                if !beside, note.measure(in: josRoom).width > size.width - px { note = g.fittedFact(item.note, pal.muted, size.width - px) }
                var n = g
                n.opacity = show
                if beside {
                    g.put(word, px, q)
                    n.put(note, px + wide + 12, q + 2)
                } else {
                    g.put(word, px, q - 8 * show)
                    n.put(note, px, q + 14)
                }
                if let door, near > 0.01 { c.put(door, size.width, beside ? q : q - 8 * show, .trailing) }
            }
        }
        .modifier(Finger(hue: hue, drag: !long, down: { _ in sim.from = sim.x.target },
                         move: { _, far in
                             sim.raw = josClamp(sim.from + far.height / row, -0.3, Double(n) - 0.7)
                             sim.x.held()
                             sim.x.target = josMagnet(sim.raw)
                             set(Int(josClamp(sim.raw.rounded(), 0, Double(n - 1))))
                         },
                         up: { point, _, tap in
                             guard n > 0 else { return }
                             if tap {
                                 let k = Int(josClamp(((point.y - 8) / row - 0.5).rounded(), 0, Double(n - 1))), same = k == sim.at
                                 go(k)
                                 if same { onOpen(k) }
                             } else { go(Int(josClamp(sim.raw.rounded(), 0, Double(n - 1)))) }
                         }))
        .sensoryFeedback(.selection, trigger: at)
        .overlay {
            GeometryReader { geo in
                JosParts(name: name, parts: items.enumerated().map { k, item in
                    JosPart(id: item.id, says: [item.text, item.note].filter { !$0.isEmpty }.joined(separator: ", "),
                            frame: CGRect(x: 0, y: 8 + Double(k) * row, width: geo.size.width, height: row), on: k == at, act: { go(k); onOpen(k) })
                })
            }
        }
    }

    private func set(_ k: Int) {
        guard k != sim.at else { return }
        sim.at = k
        sim.hum.v += 130
        at = k
    }

    private func go(_ k: Int) {
        sim.raw = Double(k)
        sim.x.target = Double(k)
        sim.x.free()
        set(k)
    }
}

// MARK: A list you tick off: a ring is open, a ball is done, the sun is the one you just did

struct JosTick: Identifiable, Equatable {
    var id: String
    var text: String
    var note = ""
    var done = false
}

struct JosTicks: View {
    var name: String
    var items: [JosTick]
    var row = 44.0
    var hue = 1.8
    var onTick: (JosTick, Bool) -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        var sizes: [String: Spring] = [:]
        let hum = Spring(1500, 9, 0)
        var fresh: String?
    }

    var body: some View {
        let n = items.count
        Stage(height: Double(n) * row + 16) { g, size, dt, _ in
            guard n > 0 else { return }
            let pal = Pal(sky), top = 8.0, end = Double(n) * row
            sim.hum.step(dt, still)
            func f(_ q: Double) -> Double { 14 + sim.hum.x * sin(q / end * .pi * 3) }
            var radius: [Double] = []
            for item in items {
                let target = !item.done ? 11.0 : item.id == sim.fresh ? 13 : 7
                let spring = sim.sizes[item.id] ?? Spring(260, 14, target)
                sim.sizes[item.id] = spring
                spring.target = target
                spring.step(dt, still)
                radius.append(max(0, spring.x))
            }
            var line = Path(), pen = false
            for q in stride(from: 0.0, through: end, by: 2) {
                let hole = items.indices.contains { !items[$0].done && abs(q - (Double($0) + 0.5) * row) < radius[$0] }
                if hole { pen = false; continue }
                let point = CGPoint(x: f(q), y: top + q)
                if pen { line.addLine(to: point) } else { line.move(to: point) }
                pen = true
            }
            g.string(line, pal.ink)
            for (k, item) in items.enumerated() {
                let q = (Double(k) + 0.5) * row
                if item.done { g.ball(f(q), top + q, radius[k], item.id == sim.fresh ? pal.glow : pal.ink) } else { g.ring(f(q), top + q, radius[k], pal.ink) }
                let note = g.fact(item.note, pal.muted), noteWide = item.note.isEmpty ? 0 : note.measure(in: josRoom).width + 12
                let room = size.width - 44 - noteWide
                var word = g.words(item.text, .row, item.done ? pal.muted : pal.ink)
                let wide = word.measure(in: josRoom).width
                if wide <= room {
                    g.put(word, 44, top + q)
                    if !item.note.isEmpty { g.put(note, 44 + wide + 12, top + q + 2) }
                } else {
                    // No room beside it: the fact goes under the word.
                    if wide > size.width - 44 { word = g.fitted(item.text, .row, item.done ? pal.muted : pal.ink, size.width - 44) }
                    g.put(word, 44, top + q - 8)
                    g.put(note, 44, top + q + 14)
                }
            }
        }
        .modifier(Finger(hue: hue, drag: false, up: { point, _, _ in
            guard n > 0 else { return }
            tick(items[Int(josClamp(((point.y - 8) / row).rounded(.down), 0, Double(n - 1)))])
        }))
        .sensoryFeedback(.selection, trigger: items.filter(\.done).count)
        .overlay {
            GeometryReader { geo in
                JosParts(name: name, parts: items.enumerated().map { k, item in
                    JosPart(id: item.id, says: [item.text, item.note].filter { !$0.isEmpty }.joined(separator: ", "), value: item.done ? tr("Ticked") : tr("Not ticked"),
                            frame: CGRect(x: 0, y: 8 + Double(k) * row, width: geo.size.width, height: row), on: item.done, act: { tick(item) })
                })
            }
        }
    }

    private func tick(_ item: JosTick) {
        sim.fresh = item.done ? (sim.fresh == item.id ? nil : sim.fresh) : item.id
        sim.hum.v += 130
        onTick(item, !item.done)
    }
}

// MARK: Chart: each value a stem from the ground, it sways when you pass

struct JosStem: Equatable {
    var text: String
    var short: String
    var value: Double
    /// Something on this one needs you: its ball is larger.
    var big = false
}

struct JosChart: View {
    var name: String
    var unit: String
    var values: [JosStem]
    @Binding var at: Int
    var hue = 1.0
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        var sway: [Spring] = [], size: [Spring] = []
        var at = 0, seen: Int?, from = 0, gap = 1.0, first = 13.0
    }

    var body: some View {
        let n = values.count
        Stage(height: 232) { g, size, dt, t in
            guard n > 0 else { return }
            let pal = Pal(sky), wide = min(size.width, 440), cur = min(max(at, 0), n - 1)
            while sim.sway.count < n { sim.sway.append(Spring(120, 4, 0)); sim.size.append(Spring(200, 12, 4)) }
            if sim.seen != cur {
                if sim.seen != nil, sim.at != cur { kick(from: sim.at, to: cur) }
                sim.seen = cur
                sim.at = cur
            }
            let top = max((values.map(\.value).max() ?? 0) * 1.03, 1)
            func x(_ p: Double) -> Double { josMix(13, wide - 13, n > 1 ? p / Double(n - 1) : 0.5) }
            let gap = n > 1 ? x(1) - x(0) : 1, ground = size.height - 24, tall = size.height - 100
            sim.gap = gap
            sim.first = x(0)
            var c = g
            c.opacity = 0.4
            c.string(Path { $0.move(to: CGPoint(x: 0, y: ground)); $0.addLine(to: CGPoint(x: wide, y: ground)) }, pal.ink)
            let now = values[sim.at]
            let number = g.resolve((Text(String(Int(now.value))).font(Jos.font(44)).tracking(-0.06 * 44) + Text("  " + unit).font(Jos.font(17))).foregroundColor(pal.ink))
            g.put(number, 0, 4, .topLeading)
            g.put(g.fact(now.text, pal.muted), number.measure(in: josRoom).width + 14, 31)
            let every = Int((15 / gap).rounded(.up))
            for (k, stem) in values.enumerated() {
                let on = k == sim.at, sx = x(Double(k)), sy = ground - stem.value / top * tall
                sim.size[k].target = on ? 11 : stem.big ? 6.5 : gap < 12 ? 2.5 : 4
                if !still { sim.sway[k].v += sin(t * 0.9 - Double(k) * 0.5) * 7 * dt }
                sim.sway[k].step(dt, still)
                sim.size[k].step(dt, still)
                let tx = sx + sim.sway[k].x
                g.string(Path { $0.move(to: CGPoint(x: sx, y: ground)); $0.addQuadCurve(to: CGPoint(x: tx, y: sy), control: CGPoint(x: sx, y: josMix(ground, sy, 0.6))) }, pal.ink)
                g.ball(tx, sy, max(2, sim.size[k].x), on ? pal.glow : pal.ink)
                if k % max(1, every) == 0 { g.put(g.fact(stem.short, on ? pal.ink : pal.muted), sx, ground + 14, .center) }
            }
        }
        .frame(maxWidth: 440, alignment: .leading)
        .modifier(Finger(hue: hue, down: { _ in sim.from = sim.at },
                         move: { _, far in near(Double(sim.from) + far.width / sim.gap) },
                         up: { point, _, tap in if tap { near((point.x - sim.first) / sim.gap) } }))
        .sensoryFeedback(.selection, trigger: at)
        .accessibilityRepresentation {
            Picker(name, selection: $at) { ForEach(values.indices, id: \.self) { Text("\(values[$0].text), \(Int(values[$0].value)) \(unit)").tag($0) } }
        }
    }

    private func kick(from: Int, to: Int) {
        let s = to > from ? 1 : -1
        for i in stride(from: from, through: to, by: s) where i < sim.sway.count { sim.sway[i].v += Double(s) * 110 }
    }

    private func near(_ q: Double) {
        let k = Int(josClamp(q.rounded(), 0, Double(values.count - 1)))
        guard k != sim.at else { return }
        kick(from: sim.at, to: k)
        sim.at = k
        at = k
    }
}

// MARK: Empty: nothing there yet. The horizon waits for the first thing

struct JosEmpty: View {
    var text = tr("Nothing")
    var note = ""
    var hue = 1.3
    var onAdd: (() -> Void)?
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim { let x = Spring(80, 8, 0.2), hum = Spring(1500, 9, 0) }

    var body: some View {
        Stage(height: 110) { g, size, dt, t in
            let pal = Pal(sky), mid = size.height / 2, long = min(size.width, 300)
            sim.x.step(dt, still)
            sim.hum.step(dt, still)
            var c = g
            c.clip(to: Path(CGRect(x: -60, y: -300, width: 600, height: 300 + mid + 34)))
            c.ball(40, mid + 34 + (1 - sim.x.x) * 38 + (still ? 0 : sin(t * 1.1) * 1.2), 38, pal.glow)
            var line = Path()
            for i in 0...48 {
                let q = long * Double(i) / 48, point = CGPoint(x: q, y: mid + 34 + sim.hum.x * sin(q / long * .pi * 4))
                if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            g.string(line, pal.ink)
            g.put(g.words(text, .say, pal.ink), 96, mid - 4 - (note.isEmpty ? 0 : 9))
            if !note.isEmpty { g.put(g.fact(note, pal.muted), 96, mid + 17) }
        }
        .frame(maxWidth: 300, alignment: .leading)
        .modifier(Finger(hue: hue, down: { _ in if onAdd != nil { sim.x.target = 0.32 } },
                         up: { _, _, tap in
                             sim.x.target = 0.2
                             if tap, let onAdd { sim.hum.v += 200; onAdd() }
                         }))
        .accessibilityRepresentation {
            if let onAdd { Button([text, note].filter { !$0.isEmpty }.joined(separator: ". ")) { onAdd() } } else { Text(text) }
        }
    }
}

// MARK: Wrong: something stands before the sun

struct JosWrong: View {
    var text: String
    var note: String
    var hue = 3.0
    var onRetry: () -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim { let off = Spring(40, 8, 0.09), shake = Spring(120, 4, 0) }

    var body: some View {
        Stage(height: 96) { g, size, dt, t in
            let pal = Pal(sky), mid = size.height / 2
            sim.off.step(dt, still)
            sim.shake.step(dt, still)
            let k = sim.off.x + (still ? 0 : sin(t * 0.8) * 0.02), dx = 36 - k * 46 + sim.shake.x * 0.2, dy = mid + k * 30
            g.drawLayer { layer in
                layer.ball(36, mid, 34, pal.glow)
                layer.blendMode = .destinationOut
                layer.ball(dx, dy, 33, .black)
            }
            var c = g
            c.opacity = josClamp(1.25 - k, 0, 1)
            c.ring(dx, dy, 33, pal.ink)
            g.put(g.words(text, .say, pal.ink), 92, mid - 9)
            g.put(g.fact(note, pal.muted), 92, mid + 21)
        }
        .frame(maxWidth: 300, alignment: .leading)
        .modifier(Finger(hue: hue, up: { _, _, tap in if tap { sim.shake.v += 60; onRetry() } }))
        .accessibilityRepresentation { Button("\(text). \(note)") { onRetry() } }
    }
}

// MARK: Words you pick from: a ball before the one that holds, a speck before the others

struct JosWord: View {
    var text: String
    var on = false
    /// What it is called out loud, when the word itself is cut short.
    var says = ""
    var action: () -> Void
    @EnvironmentObject private var sky: Sky

    init(_ text: String, on: Bool = false, says: String = "", action: @escaping () -> Void) {
        self.text = text
        self.on = on
        self.says = says
        self.action = action
    }

    var body: some View {
        let pal = Pal(sky)
        Button(action: action) {
            HStack(spacing: 8) {
                Circle().fill(on ? pal.ink : pal.muted).frame(width: 9, height: 9).scaleEffect(on ? 1 : 0.45)
                Text.fact(text).foregroundStyle(on ? pal.ink : pal.muted)
            }
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.interpolatingSpring(stiffness: 220, damping: 13), value: on)
        .accessibilityLabel(says.isEmpty ? text : says)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct JosWords: View {
    var name: String
    var options: [String]
    var says: [String] = []
    var on: Set<Int>
    var spacing = 16.0
    var pick: (Int) -> Void
    @EnvironmentObject private var sky: Sky

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !name.isEmpty { Text.fact(name).foregroundStyle(Pal(sky).muted).padding(.top, Jos.s3).padding(.bottom, -6) }
            JosFlow(spacing: spacing) {
                ForEach(options.indices, id: \.self) { k in
                    JosWord(options[k], on: on.contains(k), says: k < says.count ? says[k] : "") { pick(k) }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
}

/// One after the other, and on to the next line when the line is full.
struct JosFlow: Layout {
    var spacing = 16.0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        lay(subviews, proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (k, point) in lay(subviews, bounds.width).points.enumerated() {
            subviews[k].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func lay(_ subviews: Subviews, _ width: Double) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x = 0.0, y = 0.0, tall = 0.0, wide = 0.0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += tall; tall = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            tall = max(tall, size.height)
            wide = max(wide, x - spacing)
        }
        return (points, CGSize(width: wide, height: y + tall))
    }
}

// MARK: Write: big letters, the sun is the full stop

struct JosWrite: View {
    var name: String
    @Binding var text: String
    var size: CGFloat = 44
    var hue = 2.0
    /// It was just put there: ready to write in.
    var fresh = false
    var onDone: (() -> Void)?
    @EnvironmentObject private var sky: Sky
    @FocusState private var focus: Bool

    var body: some View {
        GeometryReader { geo in
            let natural = (shown as NSString).size(withAttributes: [.font: Jos.uiFont(size), .kern: -0.035 * size]).width
            let letters = min(size, max(20, size * (geo.size.width - 34) / max(1, natural)))
            let wide = (shown as NSString).size(withAttributes: [.font: Jos.uiFont(letters), .kern: -0.035 * letters]).width
            ZStack(alignment: .leading) {
                TextField("", text: $text, prompt: Text(name).foregroundColor((sky.lit ? Jos.nightInk : Jos.ink).opacity(0.6)))
                    .font(Jos.font(letters))
                    .tracking(-0.035 * letters)
                    .foregroundStyle(sky.lit ? Jos.nightInk : Jos.ink)
                    .tint(sky.lit ? Jos.nightInk : Jos.ink)
                    .focused($focus)
                    .submitLabel(.done)
                    .onSubmit { onDone?() }
                    .autocorrectionDisabled()
                    .accessibilityLabel(name)
                Circle().fill(sky.lit ? Jos.sun : Jos.dot)
                    .frame(width: focus ? 20 : 16, height: focus ? 20 : 16)
                    .offset(x: min(geo.size.width - 20, wide + 8), y: letters * 0.26)
                    .animation(.interpolatingSpring(stiffness: 120, damping: 9), value: wide)
                    .animation(.interpolatingSpring(stiffness: 200, damping: 12), value: focus)
                    .allowsHitTesting(false)
            }
            .frame(height: geo.size.height)
        }
        .frame(height: size > 40 ? 120 : 96)
        .onChange(of: focus) { _, on in if on, !fresh { sky.touch(hue); sky.rest(1.6) } }
        .onAppear { if fresh { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focus = true } } }
    }

    private var shown: String { text.isEmpty ? name : text }
}

// MARK: The cords: light and dark in the top right corner, and the way back in the top left

struct JosLightSwitch: View {
    @AppStorage("jos-theme") private var theme = ""
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @EnvironmentObject private var sky: Sky
    @State private var sim = Sim()
    var top = 0.0

    private final class Sim { let down = Spring(260, 9, 0), side = Spring(120, 4, 0) }

    var body: some View {
        Stage(height: 104 + top) { g, _, dt, _ in
            let pal = Pal(sky)
            sim.down.step(dt, still)
            sim.side.step(dt, still)
            let a = 24.0, x = min(a + sim.side.x, 39), y = max(9, 54 + top + sim.down.x)
            g.string(Path { $0.move(to: CGPoint(x: a, y: -10)); $0.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: a, y: josMix(-10, y, 0.55))) }, pal.ink)
            g.ball(x, y, 7, pal.glow)
        }
        .frame(width: 48)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                sim.down.target = josRubber(value.translation.height, value.translation.height > 0 ? 110 : 33)
                sim.side.target = josRubber(value.translation.width, value.translation.width > 0 ? 14 : 110)
            }
            .onEnded { value in
                let far = hypot(value.translation.width, value.translation.height)
                sim.down.target = 0
                sim.side.target = 0
                if far < 5 { sim.down.v += 260; sim.side.v -= 60 }
                if far < 5 || far > 18 { theme = scheme == .dark ? "light" : "dark" }
            })
        .accessibilityRepresentation { Button(tr("Light or dark")) { theme = scheme == .dark ? "light" : "dark" } }
    }
}

/// A cord you pull to go back to where you came from. The ring is hollow: you are not there now.
struct JosBack: View {
    var text: String
    var action: () -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim { let down = Spring(260, 9, 0), side = Spring(120, 4, 0) }

    var body: some View {
        Stage(height: 144) { g, size, dt, t in
            let pal = Pal(sky), mid = size.height / 2
            sim.down.step(dt, still)
            sim.side.step(dt, still)
            if !still { sim.side.v += sin(t * 0.9) * 8 * dt }
            let x = 13 + sim.side.x, y = mid + sim.down.x, top = mid - 66, my = josMix(top, y, 0.55)
            let e = 13 / max(1, hypot(x - 13, y - my))
            g.ball(13, top, 2.8, pal.ink)
            g.string(Path { $0.move(to: CGPoint(x: 13, y: top)); $0.addQuadCurve(to: CGPoint(x: x - (x - 13) * e, y: y - (y - my) * e), control: CGPoint(x: 13, y: my)) }, pal.ink)
            g.ring(x, y, 13, pal.ink)
            g.put(g.words(text, .say, pal.ink), 40 + sim.side.x * 0.5, mid + sim.down.x * 0.5 - 9)
            g.put(g.fact(tr("Back"), pal.muted), 40 + sim.side.x * 0.5, mid + sim.down.x * 0.5 + 21)
        }
        .frame(width: 250, alignment: .leading)
        .modifier(Finger(hue: 0, move: { _, far in
            sim.down.target = josRubber(far.height, far.height > 0 ? 60 : 24)
            sim.side.target = josRubber(far.width, 90)
        }, up: { _, far, tap in
            sim.down.target = 0
            sim.side.target = 0
            if tap { sim.down.v += 260; sim.side.v -= 60 }
            if tap || hypot(far.width, far.height) > 18 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { action() } }
        }))
        .accessibilityRepresentation { Button(tr("Back to {1}", text)) { action() } }
    }
}
