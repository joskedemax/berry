import RadarCore
import SwiftUI
import UIKit

// The menu of joskedemax.com, for an app. Shut, it is a small sun on a short line at the side.
// Pull it or tap it and the line becomes a string down the screen, while the page steps back:
// every place turns into a card in a sky that runs from first light to last light.
// Let go, the string snaps back and you step in. The numbers come from main.js of the site.

/// Everything measured from the screen.
struct MenuRoom {
    var w: Double, h: Double, right: Double, last: Double
    var r: Double, s: Double, span: Double, y0: Double, y1: Double, edge: Double, gap: Double
    var rest: Double, shut: Double, held: Double, pull: Double, x: Double

    init(w: Double, h: Double, right: Double, count: Int) {
        self.w = w
        self.h = h
        self.right = right
        last = Double(max(1, count - 1))
        r = josClamp(min(50 + (w - 375) * 0.045, h * 0.1), 40, 84)
        s = w > 700 ? 0.52 : 0.46
        span = h * s + josClamp(h * 0.04, 22, 40)
        y0 = max(64, r + 16, h * 0.12)
        y1 = h - y0
        edge = max(22, h * 0.06)
        gap = (y1 - y0) / last
        rest = h * 0.44                               // the site has it at 0.58; here the string of the radar runs there
        shut = right - 17
        held = right - r * 0.74
        pull = r * 0.9
        x = max(18, (right - r * 2 - 54 - w * s) / 2)
    }

    /// Where the middle of the card in front is, for a place counted from 0.
    func middle(_ p: Double) -> Double { josMix(edge + h * s / 2, h - edge - h * s / 2, p / last) }
}

@MainActor
final class JosMenu: ObservableObject {
    /// Out in the sky, or on the way back. The pages are only cards while this is on.
    @Published private(set) var away = false
    private(set) var isOpen = false
    /// The place you step into when you land.
    var onLand: (Int) -> Void = { _ in }

    let pos = Spring(125, 21), sun = Spring(340, 27), open = Spring(135, 17)
    let bow = Spring(210, 8.5), tug = Spring(260, 10), hum = Spring(1500, 9)
    let pop = Spring(420, 17, 1), lean = Spring(120, 10), warp = Spring(170, 16)
    /// The place the cards fly out from and land on.
    private(set) var base = 0
    var hold = (p: 0.0, y: 1.0)
    var low = 1.0, sunY = 0.0, sunX = 0.0
    /// The number of the last place.
    var last = 1.0
    private var at = 0, before: Date?, turn = 0
    private(set) var t = 0.0
    private let click = UISelectionFeedbackGenerator()

    func stepOut(from place: Int, stay: Bool = false) {
        turn += 1
        guard !isOpen else { return }
        isOpen = true
        if !away {
            base = place
            at = place
            pos.x = Double(place); pos.target = pos.x; pos.v = 0
            sun.x = pos.x; sun.target = pos.x
            before = nil
            away = true
        }
        open.target = 1
        bow.target = 1
        if !stay { closeIn(6) }
    }

    // A finger on the sun or the string.
    private var held: (x: Double, y: Double, moved: Bool, wasOpen: Bool, onSun: Bool, raw: Double, off: Double)?

    func grip(_ point: CGPoint, _ room: MenuRoom) {
        if let g = held, g.x == point.x, g.y == point.y { return }
        keepOpen()
        let near = hypot(point.x - sunX, point.y - sunY) < max(26, room.r + 6)
        held = (point.x, point.y, false, isOpen, near || !isOpen, 0, 0)
    }

    func pull(_ point: CGPoint, _ room: MenuRoom, from place: Int) {
        guard var g = held else { return }
        if !g.moved {
            if hypot(point.x - g.x, point.y - g.y) < 5 { return }
            let wasOpen = isOpen
            stepOut(from: place, stay: true)
            low = wasOpen ? room.y1 : max(room.y1, room.h - 48)
            hold = (wasOpen ? josClamp(sun.x, 0, last) : Double(base), josClamp(sunY, room.y0, low))
            g.moved = true
            g.raw = hold.p
            g.off = hold.y - point.y
            warp.x = 1; warp.target = 1; warp.v = 0
            held = g
            return
        }
        g.raw = under(point.y + g.off, room)
        held = g
        pos.target = josMagnet(g.raw)
        let d = g.x - point.x
        tug.target = (d < 0 ? -1 : 1) * 74 * (1 - exp(-abs(d) / 110))
    }

    func letLoose(_ point: CGPoint, _ room: MenuRoom, from place: Int) {
        guard let g = held else { return }
        held = nil
        if g.moved {                                   // let go: the string snaps back and sings
            go(g.raw.rounded())
            tug.target = 0; warp.target = 0; bow.v -= 5; hum.v += 190
            closeIn(1.5)
        } else if g.onSun {
            if g.wasOpen { stepIn() } else { low = room.y1; stepOut(from: place); hum.v += 120 }
        } else if isOpen {                             // a tap on the string goes to the nearest stop
            hum.v += 150
            go(((g.y - room.y0) / room.gap).rounded())
            closeIn(1.5)
        }
    }

    // A finger on the cards: move past them, or tap one to step into it.
    private var slid: Double?

    func slide(_ far: Double, _ room: MenuRoom) {
        guard isOpen else { return }
        keepOpen()
        if slid == nil { slid = pos.target }
        pos.target = josClamp((slid ?? 0) - far / room.span, 0, last)
    }

    func drop(_ point: CGPoint, tap: Bool, _ room: MenuRoom) {
        slid = nil
        guard isOpen else { return }
        if tap {
            go((pos.x + (point.y - room.middle(pos.x)) / room.span).rounded())
            stepIn()
        } else {
            go(pos.target.rounded())
            closeIn(1.5)
        }
    }

    func stepIn() {
        turn += 1
        guard isOpen else { return }
        isOpen = false
        let i = Int(josClamp(pos.target.rounded(), 0, last))
        pos.target = Double(i)
        base = i
        onLand(i)
        open.target = 0
        bow.target = 0
    }

    func go(_ q: Double) { pos.target = josClamp(q, 0, last) }

    func closeIn(_ seconds: Double) {
        turn += 1
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { if self.turn == mine { self.stepIn() } }
    }

    func keepOpen() { turn += 1 }

    /// One step of time. Called for every picture while the menu is away.
    func frame(_ now: Date, _ still: Bool) {
        guard away else { return }
        let dt = before.map { min(0.032, max(0, now.timeIntervalSince($0))) } ?? 1.0 / 60
        if before == now { return }
        before = now
        t += dt
        pos.step(dt, still)
        sun.target = isOpen ? pos.target : Double(base)
        lean.target = josClamp(pos.v * 0.55, -2.6, 2.6)
        for s in [sun, open, bow, tug, pop, lean, warp, hum] { s.step(dt, still) }
        let near = Int(sun.x.rounded())
        if near != at {
            at = near
            if open.x > 0.3 { pop.x = still ? 1 : 0.74; click.selectionChanged() }
        }
        if !isOpen, open.x <= 0.002, abs(open.v) < 0.05 {
            DispatchQueue.main.async { if !self.isOpen { self.open.x = 0; self.open.v = 0; self.away = false } }
        }
    }

    func under(_ y: Double, _ room: MenuRoom) -> Double {
        let q = y < hold.y ? hold.p * (y - room.y0) / max(1, hold.y - room.y0)
            : hold.p + (room.last - hold.p) * (y - hold.y) / max(1, low - hold.y)
        return josClamp(q, 0, room.last)
    }
}

/// The string, its stops and the sun with the name of the place in it.
struct JosMenuDraw: View {
    @ObservedObject var menu: JosMenu
    var room: MenuRoom
    var names: [String]
    var at: Int
    var lit: Bool
    /// The moment of this picture, so it is drawn again every time.
    var now: Date

    var body: some View {
        Canvas { g, _ in
            let o = menu.away ? menu.open.x : 0, c = josClamp(o, 0, 1)
            let p = josClamp(menu.away ? menu.sun.x : Double(at), 0, room.last), short = 20.0
            let warp = menu.warp.x, hum = menu.hum.x, hold = menu.hold, low = menu.low
            func around(_ q: Double) -> Double {
                if q < hold.p { return josMix(room.y0, hold.y, q / hold.p) }
                if hold.p > room.last - 0.001 { return hold.y }
                return josMix(hold.y, low, (q - hold.p) / (room.last - hold.p))
            }
            func y(_ q: Double) -> Double {
                josMix(room.rest - short + 2 * short * q / room.last, josMix(room.y0 + q * room.gap, around(q), warp), c)
            }
            let sy = y(p), x0 = josMix(room.shut, room.held, c)
            let bent = (room.pull * (menu.away ? menu.bow.x : 0) + menu.tug.x) * josMix(0.35, 1, c)
            let a = josMix(room.rest - short, -8, c), b = josMix(room.rest + short, room.h + 80, c), soft = room.gap * 1.05
            func pin(_ v: Double) -> Double { josClamp((v - a) / 60, 0, 1) * josClamp((b - v) / 60, 0, 1) }
            func bend(_ v: Double) -> Double {
                x0 - bent * exp(-pow((v - sy) / soft, 2)) * josMix(1, pin(v), c) - hum * sin((v - a) / (b - a) * .pi * 5) * c
            }
            let ink = c > 0.3 || lit ? Jos.nightInk : Jos.ink
            var line = Path()
            for k in 0...90 {
                let v = josMix(a, b, Double(k) / 90), point = CGPoint(x: bend(v), y: v)
                if k == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            g.string(line, ink)
            if c > 0.01 { for i in names.indices { let v = y(Double(i)); g.ball(bend(v), v, 3.4 * c, ink) } }
            let r = max(3, josMix(7, room.r, o)), stretch = josClamp(abs(menu.sun.v) * 0.022, 0, 0.13) * c
            let bx = x0 - bent + sin(menu.t * 1.1) * 1.4 * c
            menu.sunY = sy
            menu.sunX = bx
            let rx = r * (1 - stretch * 0.7), ry = r * (1 + stretch)
            g.fill(Path(ellipseIn: CGRect(x: bx - rx, y: sy - ry, width: 2 * rx, height: 2 * ry)), with: .color(c > 0.3 || lit ? Jos.sun : Jos.dot))
            let see = josClamp(c * 3 - 2, 0, 1)
            if see > 0.01 {
                let size = room.r * 0.45, name = names[min(max(Int(p.rounded()), 0), names.count - 1)]
                var layer = g
                layer.opacity = see
                layer.translateBy(x: bx, y: sy)
                layer.scaleBy(x: menu.pop.x, y: menu.pop.x)
                layer.draw(layer.resolve(Text(name).font(Jos.font(size)).tracking(-0.035 * size).foregroundColor(Jos.nightInk)), at: .zero, anchor: .center)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The places of an app, with the menu over them. Out in the sky every place is a card.
struct JosPlaces<Page: View>: View {
    @ObservedObject var menu: JosMenu
    var names: [String]
    @Binding var at: Int
    /// How far the camera or a bar keeps things from the right edge.
    var trailing = 0.0
    var lit = false
    @ViewBuilder var page: (Int) -> Page
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { geo in
            let room = MenuRoom(w: geo.size.width, h: geo.size.height, right: geo.size.width - trailing, count: names.count)
            TimelineView(.animation(minimumInterval: nil, paused: !menu.away)) { timeline in
                let _ = menu.frame(timeline.date, still)
                let away = menu.away, o = away ? menu.open.x : 0, c = josClamp(o, 0, 1), s = josMix(1, room.s, o)
                let base = away ? menu.base : at, p = away ? menu.pos.x : Double(at)
                ZStack(alignment: .topLeading) {
                    if away { Jos.skyColor(p / room.last * 4).ignoresSafeArea() }
                    ForEach(Array(names.indices), id: \.self) { i in
                        if away || i == at {
                            let slot = room.middle(p) + (Double(i) - p) * room.span - room.h * room.s / 2
                            let y = josMix(Double(i - base) * room.h, slot, o)
                            page(i)
                                .frame(width: room.w, height: room.h)
                                .clipShape(RoundedRectangle(cornerRadius: 34 * c / s, style: .continuous))
                                .allowsHitTesting(!away)
                                .rotationEffect(.degrees(away ? menu.lean.x * c : 0))
                                .scaleEffect(s, anchor: .topLeading)
                                .offset(x: room.x * o, y: y)
                                .opacity(y > room.h + 40 || y + room.h * s < -40 ? 0 : 1)
                                .accessibilityHidden(away)
                        }
                    }
                    if away {
                        Color.clear.contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("jos-menu"))
                                .onChanged { value in if abs(value.translation.height) > 5 { menu.slide(value.translation.height, room) } }
                                .onEnded { value in menu.drop(value.location, tap: hypot(value.translation.width, value.translation.height) < 5, room) })
                            .frame(width: room.w - room.r * 2 - 54)
                    }
                    JosMenuDraw(menu: menu, room: room, names: names, at: at, lit: lit, now: timeline.date)
                    // The string takes a finger anywhere along it; shut, only the sun does.
                    Color.clear.contentShape(Rectangle())
                        .frame(width: away ? room.r * 2 + 54 : 48, height: away ? room.h : 88)
                        .position(x: away ? room.w - room.r - 27 : room.shut - 4, y: away ? room.h / 2 : room.rest)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("jos-menu"))
                            .onChanged { value in
                                menu.grip(value.startLocation, room)
                                menu.pull(value.location, room, from: at)
                            }
                            .onEnded { value in menu.letLoose(value.location, room, from: at) })
                    // Shut, the sun is the menu. Open, every place is a stop on the string.
                    JosParts(name: tr("Places"), parts: !menu.isOpen
                        ? [JosPart(id: "menu", says: tr("Menu"), value: names[min(at, names.count - 1)],
                                   frame: CGRect(x: room.shut - 28, y: room.rest - 44, width: 48, height: 88),
                                   act: { menu.low = room.y1; menu.stepOut(from: at) })]
                        : names.indices.map { k in
                            JosPart(id: names[k], says: names[k], frame: CGRect(x: room.w - room.r - 49, y: room.y0 + Double(k) * room.gap - 22, width: 44, height: 44),
                                    on: k == at, act: { menu.go(Double(k)); menu.closeIn(0.6) })
                        })
                }
            }
            .coordinateSpace(name: "jos-menu")
            .onAppear {
                menu.last = room.last
                menu.onLand = { at = $0 }
            }
        }
        .ignoresSafeArea()
        .sensoryFeedback(.selection, trigger: at)
    }
}
