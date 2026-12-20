import RadarCore
import SwiftUI

// MARK: The year as a ring you turn

/// The coming year lies on a ring: it starts at today and runs clockwise. The sun hangs at the top, and what
/// is under it is what you look at. School holidays are thick stretches of the ring, your own plans hang on
/// it as berries: a ball for one that is open, a ring for one that is settled, a speck where nothing is
/// planned yet. In the middle stands how far away it is.
struct YearDial: View {
    var year: Year
    /// How far the ring may reach from its middle. On an open folding phone it has a page to itself and is larger.
    var most = 140.0
    /// The day the sun is on, counted from today.
    @Binding var at: Double
    @EnvironmentObject private var sky: Sky
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sim = Sim()

    private final class Sim {
        let pos = Spring(110, 19, 0), sway = Spring(60, 5, 0), fill = Spring(160, 16, 0)
        var seen = false, last = 0.0, held = false
        var point = CGPoint.zero, time = Date(), v = 0.0
        var size = CGSize(width: 360, height: 392)
        /// The first of every month in sight: days from today, and its name.
        var months: [(Int, String)] = []
    }

    /// A little more than a year goes round, so the end of the ring does not run into today.
    private static let turn = Double(Year.far + 14), far = Double(Year.far), stem = 30.0

    private func radius(_ wide: Double) -> Double { min(most, (wide - 84) / 2) }
    /// The sky goes from morning to last light as the year goes round.
    static func hue(_ day: Double) -> Double { 0.4 + 3.2 * josClamp(day / far, 0, 1) }

    var body: some View {
        Stage(height: 2 * most + 112) { g, size, dt, _ in
            let pal = Pal(sky), w = size.width, R = radius(w), cx = w / 2, cy = R + 76, far = YearDial.far
            sim.size = size
            if !sim.seen {
                sim.seen = true
                sim.pos.x = at; sim.pos.target = at; sim.last = at
                sim.fill.x = year.on(at)?.isOpen == true ? 1 : 0
                let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
                let month = calendar.dateInterval(of: .month, for: today)?.start ?? today
                sim.months = (0..<14).compactMap { k in
                    guard let first = calendar.date(byAdding: .month, value: k, to: month), let n = calendar.dateComponents([.day], from: today, to: first).day, n >= 0, n <= Year.far else { return nil }
                    return (n, first.formatted(.dateTime.month(.abbreviated)))
                }
            }
            if sim.held {
                sky.follow(YearDial.hue(sim.pos.x))
            } else {
                sim.pos.target = at
                sim.pos.step(dt, still)
            }
            let p = sim.pos.x, sel = year.on(sim.held ? p : sim.pos.target)
            sim.sway.target = josClamp(-(p - sim.last) / max(0.001, dt) * 0.004, -0.5, 0.5)
            sim.last = p
            sim.fill.target = sel?.isOpen == true ? 1 : 0
            sim.sway.step(dt, still); sim.fill.step(dt, still)
            let a = sim.sway.x
            func A(_ d: Double) -> Double { -90 + (d - p) / YearDial.turn * 360 }
            func P(_ d: Double, _ r: Double) -> CGPoint { let t = A(d) * .pi / 180; return CGPoint(x: cx + cos(t) * r, y: cy + sin(t) * r) }
            func arc(_ from: Double, _ to: Double) -> Path {
                Path { $0.addArc(center: CGPoint(x: cx, y: cy), radius: R, startAngle: .degrees(A(from)), endAngle: .degrees(A(to)), clockwise: false) }
            }
            func line(_ from: CGPoint, _ to: CGPoint) -> Path { Path { $0.move(to: from); $0.addLine(to: to) } }

            g.string(arc(0, far), pal.ink)
            g.string(line(P(0, R - 12), P(0, R + 12)), pal.ink)
            g.ball(P(0, R).x, P(0, R).y, 3.2, pal.ink)
            g.draw(g.fact(tr("Today"), pal.ink), at: P(0, R - 52), anchor: .center)
            for (n, name) in sim.months {
                g.string(line(P(Double(n), R), P(Double(n), R - 7)), pal.ink)
                if n + 15 <= Year.far { g.draw(g.fact(name, pal.muted), at: P(Double(n) + 15, R - 24), anchor: .center) }
            }
            // The day to start planning is not drawn on the ring: it stands once, in the words.
            for span in year.spans where !span.isPlan {
                g.string(arc(Double(span.start), min(far, Double(span.end + 1))), pal.ink, span.kind == .school ? 5 : 3)
            }
            for span in year.spans where span.isPlan {
                g.string(arc(Double(span.start), min(far, Double(span.end + 1))), span.isOpen ? pal.glow : pal.ink, span.within == nil ? 3 : 5)
            }
            // What hangs on it. Under the sun a berry draws back: the sun is it now.
            for stop in year.stops {
                let gap = abs(stop.mid - p) / YearDial.turn * 2 * .pi * R, near = josClamp((gap - 8) / 26, 0, 1)
                guard near > 0 else { continue }
                let root = P(stop.mid, R), tip = P(stop.mid + a * 6, R + YearDial.stem), long = hypot(tip.x - root.x, tip.y - root.y)
                if !stop.isPlan {
                    g.string(line(root, tip), pal.ink)
                    g.ball(tip.x, tip.y, 2.6 * near, pal.ink)
                } else if stop.isOpen {
                    g.string(line(root, tip), pal.ink)
                    g.ball(tip.x, tip.y, 8 * near, (stop.planFrom ?? 1) <= 0 ? pal.glow : pal.ink)
                } else {
                    let r = 8 * near, k = max(0, long - r) / max(1, long)
                    g.string(line(root, CGPoint(x: josMix(root.x, tip.x, k), y: josMix(root.y, tip.y, k))), pal.ink)
                    g.ring(tip.x, tip.y, r, pal.ink)
                }
            }
            // The sun: full on what still needs you, a ring on everything else.
            let r = 17.0, top = CGPoint(x: cx, y: cy - R), sun = CGPoint(x: cx + sin(a) * YearDial.stem, y: cy - R - cos(a) * YearDial.stem)
            let k = (YearDial.stem - r) / YearDial.stem
            g.string(line(top, CGPoint(x: josMix(top.x, sun.x, k), y: josMix(top.y, sun.y, k))), pal.ink)
            var disk = Path(ellipseIn: CGRect(x: sun.x - r, y: sun.y - r, width: 2 * r, height: 2 * r))
            let hole = (r - 3.5) * (1 - josClamp(sim.fill.x, 0, 1))
            if hole > 0.5 { disk.addEllipse(in: CGRect(x: sun.x - hole, y: sun.y - hole, width: 2 * hole, height: 2 * hole)) }
            g.fill(disk, with: .color(pal.glow), style: FillStyle(eoFill: true))
            // In the middle: how far away it is.
            let start = sel?.away ?? Int((sim.held ? p : sim.pos.target).rounded())
            let now = sel != nil && start <= 0
            let big = now ? tr("Now") : start < 14 ? String(max(0, start)) : String(Int((Double(start) / 7).rounded()))
            g.draw(g.words(big, R > 110 ? .loud : .title, pal.ink), at: CGPoint(x: cx, y: cy - 4), anchor: .center)
            if !now { g.draw(g.fact(start < 14 ? (start == 1 ? tr("day") : tr("days")) : tr("weeks"), pal.muted), at: CGPoint(x: cx, y: cy + 40), anchor: .center) }
        }
        .modifier(Finger(hue: YearDial.hue(at), down: { point in
            sim.held = true
            sim.point = point
            sim.time = Date()
            sim.v = 0
            sim.pos.target = sim.pos.x
            sim.pos.v = 0
        }, move: { point, _ in
            let c = centre, was = sim.point
            var by = -(point.x - was.x) / 2.2
            // Away from the middle it turns with the finger; in the middle a slide to the side turns it.
            if hypot(was.x - c.x, was.y - c.y) > 34, hypot(point.x - c.x, point.y - c.y) > 34 {
                var d = atan2(point.y - c.y, point.x - c.x) - atan2(was.y - c.y, was.x - c.x)
                if d > .pi { d -= 2 * .pi }
                if d < -.pi { d += 2 * .pi }
                by = -d / (2 * .pi) * YearDial.turn
            }
            let next = josClamp(sim.pos.x + by, -6, YearDial.far + 6), now = Date()
            sim.v = josMix(sim.v, (next - sim.pos.x) / max(0.001, now.timeIntervalSince(sim.time)), 0.5)
            sim.time = now
            sim.point = point
            sim.pos.x = next
            sim.pos.target = next
            let shown = josClamp(next.rounded(), 0, YearDial.far)
            if shown != at { at = shown }
        }, up: { point, _, tap in
            sim.held = false
            let c = centre
            if tap {
                // A tap goes to what you tapped. The middle is not a place on the ring.
                guard hypot(point.x - c.x, point.y - c.y) > radius(sim.size.width) - 46 else { return }
                var turn = atan2(point.y - c.y, point.x - c.x) + .pi / 2
                if turn > .pi { turn -= 2 * .pi }
                let day = sim.pos.x + turn / (2 * .pi) * YearDial.turn
                at = year.nearest(day, reach: 9)?.mid ?? josClamp(day.rounded(), 0, YearDial.far)
            } else {
                // Let go and it rolls on a little, and comes to rest on what is near.
                let coast = josClamp(sim.pos.x + (Date().timeIntervalSince(sim.time) < 0.09 ? sim.v * 0.22 : 0), 0, YearDial.far)
                at = year.nearest(coast, reach: 7)?.mid ?? coast.rounded()
            }
        }))
        .sensoryFeedback(.selection, trigger: year.on(at)?.id)
        .overlay {
            GeometryReader { geo in
                // Each holiday where its berry hangs. The one under the sun is the sun.
                let R = radius(geo.size.width), cx = geo.size.width / 2, cy = R + 76, out = R + YearDial.stem
                JosParts(name: tr("The coming year"), parts: year.stops.map { stop in
                    let under = year.on(at)?.id == stop.id, turn = under ? -.pi / 2 : (-90 + (stop.mid - at) / YearDial.turn * 360) * .pi / 180
                    let days = tr("{1} to {2}", stop.first.formatted(.dateTime.day().month(.abbreviated)), stop.last.formatted(.dateTime.day().month(.abbreviated)))
                    return JosPart(id: stop.id, says: "\(stop.name), \(days)", value: !stop.isPlan ? tr("Nothing planned") : stop.isOpen ? tr("Open") : tr("Settled"),
                                   frame: CGRect(x: cx + cos(turn) * out - 22, y: cy + sin(turn) * out - 22, width: 44, height: 44), on: under, act: { at = stop.mid })
                })
            }
        }
    }

    private var centre: CGPoint { CGPoint(x: sim.size.width / 2, y: radius(sim.size.width) + 76) }
}
