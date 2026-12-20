import RadarCore
import SwiftUI

// MARK: A berry, opened: a dial that picks what to do with it, and a cord that does it

/// One thing you can do with an opened berry.
struct Launch: Identifiable, Equatable {
    enum Kind { case ask, write, done, skip }

    let kind: Kind
    let name: String
    let note: String
    /// Which one of its kind, where a dial offers several: a messaging app, an assistant.
    var key = ""
    /// Its own hour of the sunset, where the kind does not say enough.
    var tint: Double?

    var id: String { "\(kind) \(key)" }

    /// Each has its own hour of the sunset, so the sky says what the dial stands on.
    var hue: Double {
        if let tint { return tint }
        switch kind {
        case .ask: return 0.5
        case .write: return 1.4
        case .done: return 2.3
        case .skip: return 3.5
        }
    }

    /// It takes you to another app.
    var leaves: Bool { kind == .ask || kind == .write }
}

/// The dial of the first page of joskedemax.com, with a job: its rings turn against each other, and the one
/// with the names is read at the bottom. There a cord is tied to it, with the sun at its end.
/// A finger anywhere turns the dial, a pull on the cord does what it stands on. A tap beside it puts it away.
struct Launcher: View {
    /// What is opened, and a fact about it: a berry, or a question of the first run.
    var what: String
    var about: String
    var choices: [Launch]
    /// The choice the dial stands on when it opens.
    var start = 0
    /// The room the screen keeps free at the sides and at the bottom.
    var gutter: Double
    var clear: Double
    var bottom: Double
    var wide: Bool
    /// The cord was pulled: do this one. With it, where the sun is on the screen at that moment.
    var fire: (Launch, CGPoint) -> Void
    var close: () -> Void
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()
    @State private var at = 0
    @State private var fired = 0

    private enum Hold { case turn, cord }

    private final class Sim {
        /// Which choice is over the cord, counted in choices. It runs on past the last one: the dial has no end.
        let turn = Spring(120, 12, 0)
        let arrive = Spring(70, 12, 0), fade = Spring(200, 22, 1)
        let down = Spring(260, 9, -60), side = Spring(120, 4, 0)
        var raw = 0.0, last = CGPoint.zero, far = 0.0
        /// How fast it turns under the finger, in choices a second, and when the finger last moved.
        var spin = 0.0, stamp = Date()
        var hold: Hold?
        /// The finger came down on the dial itself. Only a tap needs to know.
        var onDial = false
        var ball = CGPoint.zero
        /// Let go: what was chosen, when, and where the sun was.
        var gone: (kind: Launch.Kind, at: Double, from: CGPoint)?
        var t = 0.0
        var began = false
    }

    /// Where everything stands, for a screen of this size.
    private struct Lay {
        var r = 0.0, cx = 0.0, cy = 0.0
        /// Where the words of the berry begin, and how wide the words beside the sun may be.
        var words = CGPoint.zero, label = 0.0
    }

    private let sun = 16.0, cord = 68.0, tip = 4.0
    /// The names turn this much further than the finger: on a dial this large one choice would be a long way.
    /// The outer scale goes exactly as far as the finger does.
    private let gear = 1.8

    private func lay(_ size: CGSize) -> Lay {
        var l = Lay()
        // Under the dial: the cord, the sun, and room for its words and for a pull.
        let under = tip + cord + sun + 72
        if wide {
            // Open: the dial on the left, as high as the page; the words of the berry beside it.
            let room = size.height - bottom - Jos.s3 - under
            l.r = josClamp(room / 2, 92, 250)
            l.cx = gutter + l.r
            l.cy = Jos.s3 + (room - 2 * l.r) * 0.4 + l.r
            l.words = CGPoint(x: l.cx + l.r + Jos.s5, y: Jos.s3)
        } else {
            // Held tall: the words on top, and under them a dial that is larger than the screen is wide.
            // It runs off the left edge, like the one on the first page of the website.
            let head = 92.0 + Jos.s4, room = size.height - bottom - head - under
            l.r = josClamp(min(room / 2, size.width * 0.56), 92, 260)
            // Its rim stays clear of the cord of the menu at the right edge.
            l.cx = min(gutter + l.r * 0.62, size.width - clear + 12 - l.r)
            l.cy = head + max(0, room - 2 * l.r) * 0.4 + l.r
            l.words = CGPoint(x: gutter, y: 0)
        }
        l.label = max(120, size.width - clear - (l.cx + sun + Jos.s3 + 4))
        return l
    }

    private func mod(_ i: Int) -> Int { ((i % choices.count) + choices.count) % choices.count }

    /// The color of the sky for a dial that stands between two choices.
    private func hue(_ x: Double) -> Double {
        let i = Int(x.rounded(.down))
        return josMix(choices[mod(i)].hue, choices[mod(i + 1)].hue, x - Double(i))
    }

    private func pick(_ raw: Double) {
        let i = mod(Int(raw.rounded()))
        guard i != at else { return }
        at = i
        sim.fade.x = 0
        sim.fade.target = 1
    }

    var body: some View {
        GeometryReader { geo in
            let lay = lay(geo.size), origin = geo.frame(in: .global).origin
            let middle = CGPoint(x: origin.x + lay.cx, y: origin.y + lay.cy)
            ZStack(alignment: .topLeading) {
                Stage(height: geo.size.height) { g, _, dt, t in draw(&g, lay, dt, t) }
                words(lay)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard sim.gone == nil else { return }
                    if sim.hold == nil {
                        let p = value.startLocation, b = sim.ball
                        // The sun, its cord and the words beside it are one thing to take hold of.
                        let onCord = hypot(p.x - b.x, p.y - b.y) < 44
                            || (abs(p.x - lay.cx) < 30 && p.y > lay.cy + lay.r && p.y < b.y)
                            || (p.x > b.x && p.x < b.x + sun + Jos.s3 + lay.label && abs(p.y - b.y) < 36)
                        // Everywhere else a finger turns the dial. Only a tap tells the dial from what is beside it.
                        sim.hold = onCord ? .cord : .turn
                        sim.onDial = hypot(p.x - lay.cx, p.y - lay.cy) < lay.r + 12
                        sim.last = p
                        sim.far = 0
                        sim.spin = 0
                        sim.stamp = value.time
                        // Caught where it is, also in mid swing.
                        if sim.hold == .turn { sim.raw = sim.turn.x; sim.turn.target = sim.raw; sim.turn.v = 0 }
                    }
                    sim.far = max(sim.far, hypot(value.translation.width, value.translation.height))
                    switch sim.hold {
                    case .cord:
                        guard sim.far > 4 else { return }
                        sim.down.target = josRubber(value.translation.height, value.translation.height > 0 ? 120 : 24)
                        sim.side.target = josRubber(value.translation.width, 70)
                    case .turn:
                        // How far the finger went round the middle, from anywhere on the screen. Close to the middle
                        // it counts as if it were further out, beside the dial as if it were on the rim.
                        let rx = sim.last.x - lay.cx, ry = sim.last.y - lay.cy, r = max(1, hypot(rx, ry))
                        let across = rx * (value.location.y - sim.last.y) - ry * (value.location.x - sim.last.x)
                        let degrees = across / (r * josClamp(r, lay.r * 0.45, lay.r)) * 180 / .pi
                        sim.last = value.location
                        // From the first movement on: a dial that waits feels late. A tap undoes the little it turned.
                        let by = degrees * gear / (360 / Double(choices.count))
                        let dt = max(0.004, value.time.timeIntervalSince(sim.stamp))
                        sim.stamp = value.time
                        sim.raw += by
                        sim.spin = josMix(sim.spin, by / dt, 0.35)
                        // It is in the hand: no spring between the finger and the dial.
                        sim.turn.x = sim.raw
                        sim.turn.target = sim.raw
                        sim.turn.v = 0
                        // Only past a few points it counts as a turn: a tap must not flick the words.
                        if sim.far > 6 { pick(sim.raw) }
                    case nil:
                        break
                    }
                }
                .onEnded { value in
                    let hold = sim.hold
                    sim.hold = nil
                    guard sim.gone == nil else { return }
                    let tap = sim.far < 6
                    switch hold {
                    case .cord:
                        sim.down.target = 0
                        sim.side.target = 0
                        if tap { sim.down.v += 260; sim.side.v -= 60 }
                        if tap || value.translation.height > 22 { launch(choices[at], middle) }
                    case .turn:
                        if tap, !sim.onDial { return close() }
                        if tap {
                            // A tap on the dial is one click on.
                            sim.raw = sim.raw.rounded() + 1
                        } else {
                            // Let go while it moves and it runs on a little, to the choice it was heading for.
                            let go = value.time.timeIntervalSince(sim.stamp) > 0.09 ? 0 : josClamp(sim.spin, -14, 14)
                            sim.raw = (sim.raw + josClamp(go * 0.14, -1.2, 1.2)).rounded()
                            sim.turn.v = go
                        }
                        sim.turn.target = sim.raw
                        pick(sim.raw)
                    case nil:
                        break
                    }
                })
            // The dial and the sun on its cord, where they are: a tap on the dial is one click on,
            // a tap on the sun does what the dial stands on, a tap beside them puts it away.
            .overlay {
                let now = choices[min(at, choices.count - 1)].name
                JosParts(name: "\(what), \(about)", parts: [
                    JosPart(id: "back", says: tr("Back to the string"), frame: CGRect(x: lay.words.x, y: lay.words.y, width: 44, height: 44), act: close),
                    JosPart(id: "dial", says: tr("Turn the dial"), value: now, frame: CGRect(x: lay.cx - 30, y: lay.cy - 30, width: 60, height: 60), act: {
                        sim.raw = sim.raw.rounded() + 1
                        sim.turn.target = sim.raw
                        pick(sim.raw)
                    }),
                    JosPart(id: "cord", says: tr("Pull the cord"), value: now, frame: CGRect(x: lay.cx - 30, y: lay.cy + lay.r + tip + cord - 30, width: 60, height: 60),
                            act: { launch(choices[min(at, choices.count - 1)], middle) }),
                ])
            }
        }
        .sensoryFeedback(.selection, trigger: at)
        .sensoryFeedback(.impact(weight: .medium), trigger: fired)
        .onAppear {
            // `-turn 1` starts with the dial one click on, for a picture.
            let asked = UserDefaults.standard.integer(forKey: "turn"), turned = asked > 0 ? asked : start
            if turned > 0, turned < choices.count {
                at = turned
                sim.raw = Double(turned)
                sim.turn.x = sim.raw
                sim.turn.target = sim.raw
            }
            sky.touch(choices[at].hue)
        }
    }

    /// The sun leaves its cord. A moment later, when it is where it was going, the thing itself happens.
    private func launch(_ choice: Launch, _ middle: CGPoint) {
        guard sim.gone == nil else { return }
        sim.gone = (choice.kind, sim.t, sim.ball)
        // The cord, let go.
        sim.down.v -= 420
        fired += 1
        // Done and not needed are written down, and the string is made again: work that would make the
        // picture falter. So that waits until the ring has gone out over the dial, or the sun is off the screen.
        let wait = choice.leaves ? 0.22 : choice.kind == .done ? 0.6 : 0.42
        DispatchQueue.main.asyncAfter(deadline: .now() + (still ? 0 : wait)) { fire(choice, middle) }
    }

    private func words(_ lay: Lay) -> some View {
        VStack(alignment: .leading, spacing: Jos.s1) {
            Text(what).font(Jos.font(28)).tracking(-0.98).foregroundStyle(sky.lit ? Jos.nightInk : Jos.ink)
                .lineLimit(wide ? 3 : 2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Text.fact(about).foregroundStyle(sky.late ? Jos.sun : sky.lit ? Jos.nightInk : Jos.muted)
                .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, lay.words.x).padding(.trailing, clear).padding(.top, lay.words.y)
        .allowsHitTesting(false)
    }

    // MARK: The picture

    private func draw(_ g: inout GraphicsContext, _ lay: Lay, _ dt: Double, _ t: Double) {
        let pal = Pal(sky), ink = pal.ink, soft = pal.ink.opacity(0.5)
        sim.t = t
        if !sim.began { sim.began = true; sim.arrive.target = 1; sim.down.target = 0 }
        for spring in [sim.turn, sim.arrive, sim.fade, sim.down, sim.side] { spring.step(dt, still) }
        // The sun never hangs quite still.
        if !still, sim.hold != .cord, sim.gone == nil { sim.side.v += sin(t * 0.9) * 8 * dt }
        // The sky is where the dial is, in every picture: under a finger, and while it swings out after.
        sky.follow(hue(sim.turn.x))

        let n = choices.count, step = 360 / Double(n), r = lay.r
        let here = josClamp(sim.arrive.x, 0, 1.1), grow = 0.9 + 0.1 * here
        // It arrives turning: every ring comes round to its place at its own pace.
        let rho = sim.turn.x * step - (1 - here) * 70
        func circle(_ radius: Double) -> Path { Path(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)) }

        var dial = g
        dial.translateBy(x: lay.cx, y: lay.cy)
        dial.scaleBy(x: grow, y: grow)
        let seen = josClamp(here * 1.4, 0, 1)
        dial.opacity = seen

        // The outer ring: a scale of fine lines. This is the one under your finger: it goes as far as you do.
        func ticks(_ pick: (Int) -> Bool, _ long: (Int) -> Double) -> Path {
            Path { p in
                for i in 0..<120 where pick(i) {
                    let a = Double(i) * 3 * .pi / 180, l = long(i)
                    p.move(to: CGPoint(x: r * sin(a), y: -r * cos(a)))
                    p.addLine(to: CGPoint(x: (r - l) * sin(a), y: -(r - l) * cos(a)))
                }
            }
        }
        var scale = dial
        scale.rotate(by: .degrees(rho / gear))
        scale.stroke(ticks({ $0 % 5 == 0 }, { $0 % 10 == 0 ? r * 0.085 : r * 0.05 }), with: .color(ink), lineWidth: 1)
        scale.stroke(ticks({ $0 % 5 != 0 }, { _ in r * 0.026 }), with: .color(soft), lineWidth: 1)

        // The ring with the names. This one is the truth: the name over the cord is what the cord does.
        var names = dial
        names.rotate(by: .degrees(rho))
        names.stroke(circle(r * 0.79), with: .color(soft), lineWidth: 1)
        let rt = r * 0.655, longest = Double(choices.map(\.name.count).max() ?? 1)
        // As large as the longest name allows on its part of the ring.
        let letter = josClamp(0.86 * (2 * .pi * rt / Double(n)) / (longest * 0.74), 9, 17), pace = letter * 0.74 / rt * 180 / .pi
        for (i, choice) in choices.enumerated() {
            let mid = -Double(i) * step, letters = Array(choice.name.uppercased())
            for (j, one) in letters.enumerated() where one != " " {
                var c = names
                // Read from left to right at the bottom, with the feet of the letters outward.
                c.rotate(by: .degrees(mid + (Double(letters.count - 1) / 2 - Double(j)) * pace))
                c.opacity = seen * (i == at ? 1 : 0.72)
                c.draw(c.resolve(Text(String(one)).font(Jos.mono(letter, medium: i == at)).foregroundColor(ink)), at: CGPoint(x: 0, y: rt), anchor: .center)
            }
            var bead = names
            bead.rotate(by: .degrees(mid - step / 2))
            bead.ball(0, rt, 1.6, soft)
        }

        // Three long arcs and a fine dotted track, faster than the names.
        var arcs = dial
        arcs.rotate(by: .degrees(rho * 1.7))
        for k in 0..<3 {
            arcs.stroke(Path { $0.addArc(center: .zero, radius: r * 0.52, startAngle: .degrees(Double(k) * 120), endAngle: .degrees(Double(k) * 120 + 82), clockwise: false) },
                        with: .color(ink), lineWidth: 1)
        }
        arcs.stroke(circle(r * 0.475), with: .color(soft), style: StrokeStyle(lineWidth: 1, dash: [1, 6]))

        // A small orbit with one bead on it, the fastest, and the other way again.
        var orbit = dial
        orbit.rotate(by: .degrees(rho * -3.1))
        orbit.stroke(circle(r * 0.32), with: .color(soft), lineWidth: 1)
        orbit.stroke(Path { $0.move(to: CGPoint(x: 0, y: r * 0.29)); $0.addLine(to: CGPoint(x: 0, y: r * 0.35)) }, with: .color(ink), lineWidth: 1)
        orbit.ball(0, -r * 0.32, max(3, r * 0.022), ink)

        // What stands still: a cross in the middle, and the knot where the cord is tied.
        let arm = r * 0.055
        dial.stroke(Path {
            $0.move(to: CGPoint(x: -arm, y: 0)); $0.addLine(to: CGPoint(x: arm, y: 0))
            $0.move(to: CGPoint(x: 0, y: -arm)); $0.addLine(to: CGPoint(x: 0, y: arm))
        }, with: .color(ink), lineWidth: 1)
        dial.stroke(circle(r * 0.09), with: .color(ink), lineWidth: 1)
        dial.ball(0, r * 0.79, 2.6, ink)

        // The cord: tied to the ring with the names, and the sun at its end.
        let tie = lay.cy + r * 0.79 * grow, hang = lay.cy + (r + tip) * grow, rest = hang + cord
        // The end of the cord. Once the sun has let go it swings on without it.
        let ex = lay.cx + sim.side.x, ey = rest + sim.down.x
        var bx = ex, by = ey, ball = true
        if let gone = sim.gone {
            let s = t - gone.at
            if gone.kind == .skip {
                // Not needed: thrown aside.
                bx = gone.from.x + 760 * s
                by = gone.from.y - 240 * s + 900 * s * s
            } else {
                // Up the cord and into the middle of the dial.
                let u = josClamp(s / 0.22, 0, 1), e = u * u * (3 - 2 * u)
                bx = josMix(gone.from.x, lay.cx, e)
                by = josMix(gone.from.y, lay.cy, e)
                if gone.kind == .done, s > 0.22 {
                    // Done: there it becomes a ring, and the ring goes out over the dial.
                    let w = josClamp((s - 0.22) / 0.45, 0, 1)
                    var c = g
                    c.opacity = 1 - w
                    c.ring(lay.cx, lay.cy, josMix(sun, r * 1.2, 1 - pow(1 - w, 2)), pal.glow)
                    ball = false
                } else if gone.kind != .done, s > 0.22, !still {
                    // On its way out: from here the sun is drawn over the whole screen, see `Flood`.
                    ball = false
                }
            }
        } else {
            sim.ball = CGPoint(x: bx, y: by)
            // A bubble as in a spirit level: it leans with the cord and with the turning.
            let room = r * 0.09 - max(2.5, r * 0.024) - 1.5
            let lean = sim.hold == .turn ? sim.spin : sim.turn.v
            let lx = josClamp(sim.side.x * 0.12 - lean * 1.5, -room, room), ly = josClamp(sim.down.x * 0.1, -room, room)
            dial.ball(lx, ly, max(2.5, r * 0.024), ink)
        }
        do {
            // A cord has a length. Pulled, it is straight. Let up, it bows.
            let reach = hypot(ex - lay.cx, ey - tie), length = hang - tie + cord
            let sag = sqrt(3 * reach * max(0, length - reach) / 8)
            var c = g
            c.opacity = seen
            c.string(Path {
                $0.move(to: CGPoint(x: lay.cx, y: tie))
                $0.addQuadCurve(to: CGPoint(x: ex, y: ey),
                                control: CGPoint(x: (lay.cx + ex) / 2 + 2 * sag * josClamp(0.6 - sim.side.x / 10, -1, 1) - sim.side.v * 0.012,
                                                 y: (tie + ey) / 2))
            }, ink, 1.5)
        }
        if ball {
            var c = g
            c.opacity = seen
            c.ball(bx, by, sun, pal.glow)
        }

        // Beside the sun, in words: what a pull does now.
        if sim.gone == nil {
            let choice = choices[min(at, n - 1)], fresh = josClamp(sim.fade.x, 0, 1)
            let x = lay.cx + sun + Jos.s3 + 4 + sim.side.x * 0.5, y = rest + sim.down.x * 0.5 + (1 - fresh) * 8
            var c = g
            c.opacity = fresh * josClamp(here * 2 - 1, 0, 1)
            var name = c.resolve(Text(choice.name).font(Jos.font(28)).tracking(-0.98).foregroundColor(ink))
            for size in [24.0, 22] where name.measure(in: josRoom).width > lay.label {
                name = c.resolve(Text(choice.name).font(Jos.font(size)).tracking(-0.035 * size).foregroundColor(ink))
            }
            if name.measure(in: josRoom).width > lay.label { name = c.fitted(choice.name, .row, ink, lay.label) }
            c.put(name, x, y - 5)
            c.draw(c.fact(choice.note, pal.muted), in: CGRect(x: x, y: y + 16, width: lay.label, height: 64))
        }
    }
}

// MARK: The way out, and the way back in

/// The sun over the whole screen. On the way out it grows in the middle of the dial, shoots to the right edge,
/// and big and soft by then pulls across, with the other app coming in behind it: leaving is one movement.
/// When you come back it draws in again, to the sun on the string.
struct Flood: View {
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var soft = Soft()

    /// How soft the sun is once it has grown: it stretches where it goes, and shakes when it stops.
    private final class Soft {
        let jelly = Spring(170, 10)
        var began: Date?, last: Date?
        var at: CGPoint?
        var angle = 0.0
    }

    private func draw(_ g: GraphicsContext, _ size: CGSize, _ out: Out, _ now: Date) {
        let W = size.width, H = size.height, s = now.timeIntervalSince(out.start)
        if still {
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Jos.sun.opacity(josClamp(s / 0.1, 0, 1))))
            return
        }
        if soft.began != out.start {
            soft.began = out.start
            soft.last = nil
            soft.at = nil
            soft.angle = 0
            soft.jelly.x = 0
            soft.jelly.v = 0
        }
        let dt = josClamp(soft.last.map { now.timeIntervalSince($0) } ?? 1.0 / 60, 0.001, 0.032)
        soft.last = now

        // Where it is: in the middle, on its way to the edge, holding on, or pulling across.
        let big = max(W, H) * 0.6, mid = josMix(out.from.y, H / 2, 0.5)
        func haul(_ u: Double) -> Double { josMix(u * u * (3 - 2 * u), 1 - pow(1 - u, 3), 0.6) }
        var x = out.from.x, y = out.from.y
        if s >= Out.wait {
            // The pull: slow to start, as with something that has weight, then all the way across.
            let u = haul(josClamp((s - Out.wait) / Out.pull, 0, 1))
            x = josMix(W + 6, -0.2 * big, u)
            y = josMix(mid, H / 2, u)
        } else if s >= Out.grow + Out.shot {
            x = W + 6 * (s - Out.grow - Out.shot) / Out.grip
            y = mid
        } else if s >= Out.grow {
            let e = pow((s - Out.grow) / Out.shot, 2.2)
            x = josMix(out.from.x, W, e)
            y = josMix(out.from.y, mid, e)
        }
        // It grows all the way, slowly at first.
        let R = josMix(16, big, pow(josClamp(s / Out.total, 0, 1), 1.5))

        var speed = 0.0
        if let was = soft.at {
            let vx = (x - was.x) / dt, vy = (y - was.y) / dt
            speed = hypot(vx, vy)
            if speed > 40 { soft.angle = atan2(vy, vx) }
        }
        soft.at = CGPoint(x: x, y: y)
        soft.jelly.target = josClamp(speed / 2400, 0, 0.6)
        soft.jelly.step(dt, false)
        let j = josClamp(soft.jelly.x, -0.4, 0.8), shake = 0.012 + josClamp(abs(soft.jelly.v) * 0.012, 0, 0.07)

        // What it pulls: a sheet of its own light.
        if s >= Out.wait { g.fill(Path(CGRect(x: x, y: 0, width: W - x + 1, height: H)), with: .color(Jos.sun)) }
        var c = g
        c.translateBy(x: x, y: y)
        c.rotate(by: .radians(soft.angle))
        c.scaleBy(x: 1 + j, y: 1 / sqrt(1 + j))
        c.fill(Path { p in
            for k in 0..<72 {
                let a = Double(k) / 72 * 2 * .pi
                let rr = R * (1 + shake * (0.6 * sin(3 * a + s * 9) + 0.4 * sin(2 * a - s * 7 + 1)))
                let point = CGPoint(x: rr * cos(a), y: rr * sin(a))
                if k == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
            p.closeSubpath()
        }, with: .color(Jos.sun))
    }

    private struct Disc: Shape {
        var at: CGPoint
        var r: Double
        var animatableData: Double {
            get { r }
            set { r = newValue }
        }

        func path(in rect: CGRect) -> Path { Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)) }
    }

    var body: some View {
        GeometryReader { geo in
            if let out = sky.out {
                TimelineView(.animation) { timeline in
                    Canvas { g, size in draw(g, size, out, timeline.date) }
                }
            } else if let at = sky.flood {
                Disc(at: at, r: josMix(sky.floodFrom, hypot(geo.size.width, geo.size.height), sky.full)).fill(Jos.sun)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
