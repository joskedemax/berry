#if RADAR_WIDGET
import AppIntents
#endif
import RadarCore
import SwiftUI
import WidgetKit

// The face for the stand: today as a string under the sky.
// The sky is the light outside. Amber around noon, deeper towards the evening, red when the sun goes down,
// then night with stars that turn. The string is the day, from six in the morning on the left to ten at
// night on the right. The sun hangs on it where now is and pulls it down a little. After dark the moon
// hangs there, as full as it is tonight. A ball on the string is something planned, and the string is thick
// for as long as it lasts. Once it is over it is a ring. What needs you today hangs under the sun.
// This file is in the app too, so the app can show the face for a picture.

// MARK: The hour

/// Where the day is: the hour on the clock, the light outside, the moon.
struct StandHour {
    /// Flanders, near enough for the light.
    private static let north = 51.0, east = 4.4

    /// The hour on the clock, 0 up to 24.
    var hour: Double
    /// 0 at night, 1 by day, and in between while it gets light or dark.
    var light: Double
    /// How deep the sky is: 0 is amber, 4 is the red of a sun that goes down.
    var depth: Double
    /// How much of the moon is lit, and whether it grows.
    var moon: Double
    var waxing: Bool
    /// How far the stars have turned, in degrees.
    var turn: Double

    /// Where now is on the string: 0 at six in the morning, 1 at ten at night.
    var at: Double { min(1, max(0, (hour - 6) / 16)) }

    init(_ now: Date, calendar: Calendar = .current) {
        let clock = calendar.dateComponents([.hour, .minute], from: now)
        hour = Double(clock.hour ?? 12) + Double(clock.minute ?? 0) / 60
        // How long the day is, from how the earth leans on this day of the year.
        let day = Double(calendar.ordinality(of: .day, in: .year, for: now) ?? 1)
        let lean = -23.44 * cos(2 * .pi * (day + 10) / 365) * .pi / 180
        let half = acos(min(1, max(-1, -tan(Self.north * .pi / 180) * tan(lean)))) * 180 / .pi / 15
        let noon = 12 + Double(calendar.timeZone.secondsFromGMT(for: now)) / 3600 - Self.east / 15
        // Three quarters of an hour of half light before the sun is up and after it is down.
        let dusk = 0.75, edge = min(1, max(0, min(hour - (noon - half - dusk), noon + half + dusk - hour) / dusk))
        light = edge * edge * (3 - 2 * edge)
        // A short winter day never gets as light as a long summer day.
        let low = min(1.2, max(0, (12 - 2 * half) / 4)), off = min(1, abs(hour - noon) / half)
        depth = low + (4 - low) * off * off
        // The moon is new every 29.53 days. It was new on 6 January 2000, at 18:14 in Greenwich.
        let month = 29.530588853, age = (now.timeIntervalSince1970 - 947_182_440) / 86400
        let phase = (age / month) - (age / month).rounded(.down)
        moon = (1 - cos(2 * .pi * phase)) / 2
        waxing = phase < 0.5
        turn = hour * 15 + day * 0.986
    }
}

// MARK: Colors

private typealias Tint = (r: Double, g: Double, b: Double)

private func tint(_ hex: UInt32) -> Tint { (Double((hex >> 16) & 255) / 255, Double((hex >> 8) & 255) / 255, Double(hex & 255) / 255) }
private func blend(_ a: Tint, _ b: Tint, _ t: Double) -> Tint { (a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t) }
private func color(_ t: Tint) -> Color { Color(red: t.r, green: t.g, blue: t.b) }

/// The five colors of the sky, and all that lies between them.
private func tone(_ depth: Double) -> Tint {
    let sky: [UInt32] = [0xF5AB3F, 0xEF832F, 0xE95C20, 0xD9472B, 0xBF3A30]
    let d = min(4, max(0, depth)), i = min(3, Int(d))
    return blend(tint(sky[i]), tint(sky[i + 1]), d - Double(i))
}

struct StandLook {
    /// The sky: the top, the bottom, and the light around the sun.
    var top: Color, low: Color, glow: Color
    var ink: Color, soft: Color, berry: Color, sun: Color

    /// Plain is for where the sky cannot come: a tinted stand, or the red of the night stand.
    init(_ hour: StandHour, plain: Bool) {
        sun = color(tint(0xFFF6DF))
        guard !plain else {
            top = .black; low = .black; glow = .clear
            ink = color(tint(0xE8EAE7)); soft = ink.opacity(0.7); berry = color(tint(0xF06F35))
            return
        }
        func sky(_ depth: Double, _ night: UInt32, _ light: Double) -> Color { color(blend(tint(night), tone(depth), light)) }
        // When the sun is down the night comes from above, and the red stays longest down by the string.
        top = sky(hour.depth + 0.7, 0x0B0D0F, hour.light * hour.light)
        low = sky(hour.depth - 0.1, 0x15181B, hour.light.squareRoot())
        glow = sky(hour.depth - 1.1, 0x272C31, hour.light.squareRoot())
        // Dark words while the sky is light. On the red of the evening and at night they are pale.
        let dark = hour.light >= 0.97 && hour.depth + 0.7 <= 2.9
        ink = color(tint(dark ? 0x15120F : hour.light < 0.5 ? 0xE8EAE7 : 0xFFF6DF))
        soft = ink.opacity(dark ? 0.8 : 0.75)
        // By day the fruit is dark against the light. In the dark it glows.
        berry = color(tint(hour.light < 0.5 ? 0xF06F35 : 0x15120F))
    }
}

// MARK: The string

/// How the string hangs: tight from side to side, a little under its own weight, and more where the sun is.
struct StandLay {
    var w: Double, h: Double
    /// Where now is, 0…1.
    var at: Double

    private let side = 24.0
    private var y0: Double { (h * 0.58).rounded() }
    var sx: Double { side + at * (w - 2 * side) }
    var sy: Double { y(sx) }

    func x(_ hour: Double) -> Double { side + min(1, max(0, (hour - 6) / 16)) * (w - 2 * side) }

    func y(_ x: Double) -> Double {
        let u = sx / w, dip = 8 * 4 * u * (1 - u)
        return y0 + dip * (x < sx ? x / sx : (w - x) / (w - sx)) + 3 * sin(.pi * x / w)
    }
}

/// The string, or a stretch of it, open where a ring hangs on it.
struct StandString: Shape {
    var lay: StandLay
    var from: Double?, to: Double?
    var gaps: [(at: Double, r: Double)] = []

    func path(in rect: CGRect) -> Path {
        var path = Path(), down = false
        let a = from ?? 0, b = to ?? lay.w
        guard b > a else { return path }
        let n = max(1, Int((b - a).rounded(.up)))
        for i in 0...n {
            let x = a + (b - a) * Double(i) / Double(n)
            if gaps.contains(where: { abs(x - $0.at) < $0.r }) { down = false; continue }
            let point = CGPoint(x: x, y: lay.y(x))
            if down { path.addLine(to: point) } else { path.move(to: point); down = true }
        }
        return path
    }
}

/// The stars turn around a point above the face, once a day.
struct StandStars: Shape {
    var lay: StandLay
    var turn: Double
    var bright: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = lay.w, h = lay.h
        for i in 0..<240 where (i % 4 == 0) == bright {
            func part(_ k: Double) -> Double { let v = sin(Double(i + 1) * k) * 43758.5453; return v - v.rounded(.down) }
            let far = (0.25 + 1.4 * part(12.9898)) * max(w, h), a = (part(78.233) * 360 - turn) * .pi / 180
            let x = w * 0.5 + far * cos(a), y = -h * 0.2 + far * sin(a), d = bright ? 1.6 + part(3.7) * 0.9 : 0.9 + part(5.1) * 0.6
            // None is where it could be taken for something else: in the words, on the string, or among the fruit.
            let words = y > 10 && y < 72 && x < w - 26, fruit = abs(x - min(max(lay.sx, 41), w - 41)) < 46 && y > lay.sy - 22 && y < lay.sy + 64
            guard x > 5, x < w - 5, y > 5, y < h - 5, !words, !fruit, abs(y - lay.y(x)) > 9 else { continue }
            path.addEllipse(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
        }
        return path
    }
}

// MARK: The sky

struct StandSky: View {
    var hour: StandHour

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, lay = StandLay(w: w, h: h, at: hour.at), look = StandLook(hour, plain: false)
            ZStack {
                LinearGradient(colors: [look.top, look.low], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [look.glow, look.glow.opacity(0)], center: UnitPoint(x: lay.sx / w, y: lay.sy / h), startRadius: 0, endRadius: max(w, h) * 0.55)
                if hour.light < 0.9 {
                    StandStars(lay: lay, turn: hour.turn, bright: false).fill(look.sun.opacity(0.5 * (1 - hour.light)))
                    StandStars(lay: lay, turn: hour.turn, bright: true).fill(look.sun.opacity(0.85 * (1 - hour.light)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: The face

struct StandFace: View {
    var wire: Wire
    var hour: StandHour
    var plain = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, wide = w > h * 1.5
            let lay = StandLay(w: w, h: h, at: hour.at), look = StandLook(hour, plain: plain)
            let day = wire.day, hung = Array(wire.hung.prefix(5))
            // The sun is larger the lower it stands.
            let sunny = hour.light >= 0.5, r = 13 + 0.9 * hour.depth * hour.light, here = [(at: lay.sx, r: r)]
            ZStack(alignment: .topLeading) {
                StandString(lay: lay, gaps: day.filter(\.over).map { (lay.x($0.from), 5.5) } + here).stroke(look.ink, lineWidth: 1.25)
                // The quiet hours: nine, noon, three, six and nine.
                ForEach([9.0, 12, 15, 18, 21], id: \.self) { mark in
                    if !day.contains(where: { mark > $0.from - 1.3 && mark < $0.to + 0.3 }), abs(lay.x(mark) - lay.sx) > r + 5 {
                        dot(lay.x(mark), lay.y(lay.x(mark)), 3.5, look.ink)
                    }
                }
                ForEach(Array(day.enumerated()), id: \.offset) { _, span in
                    let x = lay.x(span.from)
                    if span.over {
                        Circle().stroke(look.ink, lineWidth: 1.25).frame(width: 8.75, height: 8.75).offset(x: x - 4.375, y: lay.y(x) - 4.375)
                    } else {
                        StandString(lay: lay, from: x, to: lay.x(span.to), gaps: here).stroke(look.ink, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        dot(x, lay.y(x), 10, look.ink)
                    }
                }
                // What needs you today hangs under the sun, like fruit. A ring is taken care of.
                Path { path in
                    for i in hung.indices {
                        let end = spot(i, hung[i], hung.count, lay, r)
                        path.move(to: CGPoint(x: lay.sx, y: lay.sy + r))
                        path.addQuadCurve(to: CGPoint(x: end.x, y: end.y - 6), control: CGPoint(x: end.x, y: lay.sy + r + (end.y - lay.sy - r) * 0.4))
                    }
                }
                .stroke(look.ink, lineWidth: 1)
                ForEach(Array(hung.enumerated()), id: \.element.id) { i, item in
                    let end = spot(i, item, hung.count, lay, r)
                    if item.open {
                        dot(end.x, end.y, 13, look.berry).widgetAccentable()
                    } else {
                        Circle().stroke(look.ink, lineWidth: 1.5).frame(width: 11.5, height: 11.5).offset(x: end.x - 5.75, y: end.y - 5.75)
                    }
                }
                // Now: the sun by day. In the dark it is the moon, as full as it is tonight.
                ZStack {
                    if sunny {
                        Circle().fill(look.sun)
                    } else {
                        Circle().fill(look.sun.opacity(0.1))
                        WireMoon(lit: max(0.05, hour.moon)).fill(look.sun).scaleEffect(x: hour.waxing ? 1 : -1)
                    }
                }
                .frame(width: 2 * r, height: 2 * r).offset(x: lay.sx - r, y: lay.sy - r).widgetAccentable()

                if wide {
                    said(look).frame(width: w / 2 - 24, alignment: .leading).offset(x: 16, y: 14)
                    needs(look).frame(width: w / 2 - 16, alignment: .leading).offset(x: w / 2, y: 14)
                } else {
                    said(look).frame(width: w - 32, alignment: .leading).offset(x: 16, y: 14)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
    }

    private func dot(_ x: Double, _ y: Double, _ d: Double, _ color: Color) -> some View {
        Circle().fill(color).frame(width: d, height: d).offset(x: x - d / 2, y: y - d / 2).accessibilityHidden(true)
    }

    /// Where the fruit hangs: in a bunch under the sun, each on a cord of its own length, and all of it on the face.
    /// What has waited for days hangs lower.
    private func spot(_ i: Int, _ item: Wire.Item, _ n: Int, _ lay: StandLay, _ r: Double) -> CGPoint {
        let gap = 14.0, half = Double(n - 1) / 2 * gap, middle = min(max(lay.sx, 13 + half), lay.w - 13 - half)
        let long = (n == 1 ? 16.0 : [20.0, 11, 24, 14, 18][i % 5]) + min(6, 1.5 * Double(item.late))
        return CGPoint(x: middle + (Double(i) - Double(n - 1) / 2) * gap, y: lay.sy + r + long + 6.5)
    }

    // MARK: Words

    /// When it is and whose it is, on one line.
    private func when(_ item: Wire.Item) -> String {
        var facts = wire.stand(item)
        if facts.count > 1, let start = facts[0].split(separator: "–").first { facts[0] = String(start) }
        return facts.joined(separator: " · ")
    }

    /// The one thing to know now: what is planned next today, else what needs you today, else what comes after.
    private var first: (title: String, fact: String) {
        let next = wire.next, berry = wire.hung.first(where: \.open)
        if let next, next.far <= 0 { return (next.row.what, when(next)) }
        if let berry { return (berry.title, wire.brief(berry)) }
        if let next { return (next.row.what, when(next)) }
        if let berry = wire.open.first { return (berry.title, wire.brief(berry)) }
        return wire.loaded ? (tr("All clear"), wire.holiday) : (tr("Open MindBerries"), tr("Nothing yet"))
    }

    private func lines(_ title: String, _ fact: String, _ look: StandLook) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(look.ink)
                .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading).privacySensitive()
            if !fact.isEmpty {
                Text(wire.stale.isEmpty ? fact : wire.stale).font(.system(size: 13)).foregroundStyle(look.soft)
                    .lineLimit(1).minimumScaleFactor(0.75).privacySensitive()
            }
        }
    }

    private func said(_ look: StandLook) -> some View { lines(first.title, first.fact, look) }

    /// On the wide face: the first thing that needs you, with its berry to tap. Or that nothing does.
    @ViewBuilder private func needs(_ look: StandLook) -> some View {
        // On the left it is already, when nothing is planned today.
        let told = (wire.next.map { $0.far > 0 } ?? true) ? wire.hung.first(where: \.open)?.id : nil
        if let berry = (wire.hung.filter(\.open) + wire.open).first(where: { $0.id != told }) {
            HStack(alignment: .top, spacing: 0) {
                pull(berry, look).offset(y: -11)
                lines(berry.title, wire.brief(berry), look)
            }
        } else if wire.loaded, wire.open.isEmpty, wire.next != nil {
            HStack(alignment: .top, spacing: 0) {
                Circle().stroke(look.ink, lineWidth: 1.5).frame(width: 12.5, height: 12.5).frame(width: 32, height: 40).offset(y: -11)
                lines(tr("All clear"), wire.holiday, look)
            }
        }
    }

    @ViewBuilder private func pull(_ item: Wire.Item, _ look: StandLook) -> some View {
        let face = Circle().fill(look.berry).frame(width: 14, height: 14).frame(width: 32, height: 40).contentShape(Rectangle())
        #if RADAR_WIDGET
        Button(intent: PullBerry(id: item.id)) { face }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Done, {1}", item.row.what))
        #else
        face
        #endif
    }
}

/// The face on its sky, as the widget shows it. For a picture.
struct StandTile: View {
    var snapshot: Snapshot?
    var now: Date
    var wide = false
    var plain = false

    var body: some View {
        let hour = StandHour(now)
        StandFace(wire: Wire(snapshot, now: now), hour: hour, plain: plain)
            .frame(width: wide ? 342 : 162, height: 162)
            .background { if plain { Color.black } else { StandSky(hour: hour) } }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
