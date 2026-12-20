import SwiftUI
import UIKit

// The Joskedemax design system, for SwiftUI: its tokens, the sky, and how things move.
// The numbers come from tokens.json and components/bundle.js of the system.

extension UIColor {
    convenience init(jos hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Jos {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(jos: dark) : UIColor(jos: light) })
    }

    static let panel = pair(0xE4E6E3, 0x121416)
    static let ink = pair(0x14171A, 0xE8EAE7)
    static let muted = pair(0x555C60, 0x8D9498)
    static let dot = pair(0xE95C20, 0xF06F35)
    static let live = pair(0xD44D12, 0xF06F35)
    static let sun = Color(uiColor: UIColor(jos: 0xFFF6DF))
    static let nightInk = Color(uiColor: UIColor(jos: 0x15120F))
    /// morning, amber, puffin, ember, last light
    static let sky: [UInt32] = [0xF5AB3F, 0xEF832F, 0xE95C20, 0xD9472B, 0xBF3A30]

    static let s1 = 4.0, s2 = 8.0, s3 = 12.0, s4 = 20.0, s5 = 32.0, s6 = 56.0, s7 = 96.0

    /// Bricolage Grotesque, regular, with the optical size that fits the letter size.
    static func uiFont(_ size: CGFloat) -> UIFont {
        let axes: [NSNumber: NSNumber] = [0x6F70_737A: NSNumber(value: Double(min(96, max(12, size)))),
                                          0x7767_6874: 400, 0x7764_7468: 100]
        let descriptor = UIFontDescriptor(fontAttributes: [
            .family: "Bricolage Grotesque",
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes,
        ])
        return UIFont(descriptor: descriptor, size: size)
    }

    static func font(_ size: CGFloat) -> Font { Font(uiFont(size)) }
    static func mono(_ size: CGFloat = 12, medium: Bool = false) -> Font {
        Font.custom(medium ? "DMMono-Medium" : "DMMono-Regular", fixedSize: size)
    }

    static func skyColor(_ hue: Double) -> Color {
        let p = min(3.999, max(0, hue)), i = Int(p), t = p - Double(i)
        func part(_ shift: UInt32) -> Double {
            let a = Double((sky[i] >> shift) & 0xFF), b = Double((sky[i + 1] >> shift) & 0xFF)
            return (a + (b - a) * t) / 255
        }
        return Color(red: part(16), green: part(8), blue: part(0))
    }
}

/// The sizes of words.
enum Letter {
    case loud, title, say, row, text

    var size: CGFloat {
        switch self {
        case .loud: return 68
        case .title: return 44
        case .say: return 32
        case .row: return 24
        case .text: return 17
        }
    }

    var tracking: CGFloat {
        switch self {
        case .loud, .title: return -0.05 * size
        case .say: return -0.035 * size
        case .row: return -0.03 * size
        case .text: return 0
        }
    }
}

extension Text {
    func jos(_ letter: Letter) -> Text { font(Jos.font(letter.size)).tracking(letter.tracking) }
    /// A small fact in capitals. Give it the words in any case.
    static func fact(_ words: String) -> Text { Text(words.uppercased()).font(Jos.mono()).tracking(1.08) }
}

// MARK: The sky

/// Under a finger the whole screen turns into the sunset. A little after you let go it is quiet again.
@MainActor
final class Sky: ObservableObject {
    @Published private(set) var on = false
    @Published private(set) var lit = false
    @Published private(set) var hue = 1.3
    private var turn = 0, turning = false

    var color: Color { Jos.skyColor(hue) }
    /// The deep red end of the sky, where small dark letters get too faint.
    var late: Bool { lit && hue > 3.1 }

    /// For pictures: the sky stays once it is there.
    var stay = false

    /// The hue of this very moment. Under a dial that turns it changes with every picture: far too often
    /// to tell every view. The background reads it by itself (`SkyBack`), and `hue`, which all views hear
    /// of, only moves along when that changes something for them.
    private(set) var live = 1.3

    /// The sky is there and a dial turns it. Call it as often as you like, also while drawing.
    func follow(_ hue: Double) {
        live = hue
        // Past 3.1 small letters turn light: that the views must know.
        guard (hue > 3.1) != (self.hue > 3.1) else { return }
        DispatchQueue.main.async { if (self.live > 3.1) != (self.hue > 3.1) { self.hue = self.live } }
    }

    func touch(_ hue: Double = 1.3) {
        turn += 1
        live = hue
        self.hue = hue
        withAnimation(.easeOut(duration: 0.3)) { on = true }
        // The colors of everything on it turn a moment later, when the sky is half there.
        // A finger that keeps moving touches again and again: that must never hold the turn back.
        guard !lit, !turning else { return }
        turning = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            self.turning = false
            if self.on { self.lit = true }
        }
    }

    func rest(_ seconds: Double = 0.9) {
        guard !stay else { return }
        turn += 1
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            guard self.turn == mine else { return }
            withAnimation(.easeInOut(duration: 0.55)) { self.on = false }
            // Half gone is where orange shows again on the panel, and not before.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.29) { if self.turn == mine { self.lit = false } }
        }
    }

    // The sun can go over the whole screen: the way out to another app, and the way back in.

    /// The sun is on its way out, or is out. Nil: it is not.
    @Published private(set) var out: Out?
    /// Where on the screen the sun draws back to. Nil: it is not over the screen.
    @Published private(set) var flood: CGPoint?
    /// 0: as large as the sun it goes back to. 1: over everything.
    @Published private(set) var full = 0.0
    private(set) var floodFrom = 16.0
    private var tide = 0

    /// The sun goes out, from the middle of the dial at `point`.
    func out(from point: CGPoint) {
        tide += 1
        floodFrom = 16
        flood = point
        full = 1
        out = Out(start: Date(), from: point)
    }

    /// The way out is over, whatever was left of it: the sun is over everything.
    func settle() {
        guard let now = out else { return }
        out = Out(start: .distantPast, from: now.from)
    }

    /// The sun draws back: to where it is, or to another sun on the screen.
    func ebb(to point: CGPoint? = nil, radius: Double = 0) {
        guard flood != nil else { return }
        tide += 1
        let mine = tide
        out = nil
        if let point { flood = point }
        floodFrom = radius
        withAnimation(.easeOut(duration: 0.5)) { full = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) { if self.tide == mine { self.flood = nil } }
    }
}

/// The sky itself, behind a page. While it is there it looks up its color for every picture, so a dial can
/// turn it without any other view having to be made again.
struct SkyBack: View {
    @EnvironmentObject private var sky: Sky

    var body: some View {
        TimelineView(.animation(paused: !sky.on)) { _ in Jos.skyColor(sky.live) }
            .opacity(sky.on ? 1 : 0)
    }
}

/// The sun on its way out to another app. It starts in the middle of the dial, grows there, shoots to the
/// right edge, takes hold, and pulls across with the other app behind it. Seconds, counted from `start`.
struct Out: Equatable {
    var start: Date
    var from: CGPoint

    static let grow = 0.2, shot = 0.18, grip = 0.06, pull = 0.52
    /// When the pull begins, and when it is over.
    static let wait = grow + shot + grip, total = grow + shot + grip + pull
    /// The other app is asked for when the sun takes hold of the edge, so it comes in behind the pull.
    static let ask = grow + shot
}

/// The colors of this moment: at rest, or while the sky is there.
/// On the deep red of the late sky small letters are light, dark ones would be too faint there.
struct Pal {
    let ink: Color, muted: Color, glow: Color

    init(_ lit: Bool, late: Bool = false) {
        ink = lit ? Jos.nightInk : Jos.ink
        muted = late ? Jos.sun : lit ? Jos.nightInk : Jos.muted
        glow = lit ? Jos.sun : Jos.dot
    }

    @MainActor init(_ sky: Sky) { self.init(sky.lit, late: sky.late) }
}

// MARK: How everything moves

/// The swing of a light switch on a cord: stiffness and damping.
final class Spring {
    var k: Double, d: Double, x: Double, v = 0.0, target: Double

    init(_ k: Double, _ d: Double, _ x: Double = 0) {
        self.k = k
        self.d = d
        self.x = x
        target = x
    }

    func step(_ dt: Double, _ still: Bool) {
        if still { x = target; v = 0; return }
        for _ in 0..<4 {
            let h = dt / 4
            v += (-k * (x - target) - d * v) * h
            x += v * h
        }
    }

    /// Under a finger it keeps up.
    func held() { k = 300; d = 26 }
    /// Let go and it swings.
    func free() { k = 120; d = 9 }
}

func josClamp(_ v: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, v)) }
func josMix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func josRubber(_ d: Double, _ m: Double) -> Double { (d < 0 ? -1 : 1) * m * (1 - exp(-abs(d) / (m * 1.4))) }

func josMagnet(_ q: Double) -> Double {
    let i = q.rounded(), d = q - i
    return i + (d < 0 ? -1 : 1) * pow(abs(2 * d), 1.45) / 2
}

/// How far a string hangs at `x` when a ball sits on it at `bx`, with a hum running through it.
func josBend(_ x: Double, _ x0: Double, _ x1: Double, _ bx: Double, _ sag: Double, _ hum: Double) -> Double {
    let u = josClamp((bx - x0) / (x1 - x0), 0.001, 0.999), w = (x - x0) / (x1 - x0)
    return sag * 4 * u * (1 - u) * (w < u ? w / u : (1 - w) / (1 - u)) + hum * sin(w * .pi * 3)
}

/// A moon of radius `r`, lit from 0 (new) to 1 (full), around the origin.
func josMoon(_ r: Double, _ lit: Double) -> Path {
    let rx = r * cos(.pi * josClamp(lit, 0, 1)), side = rx > 0 ? 1.0 : -1.0
    var p = Path()
    p.move(to: CGPoint(x: 0, y: -r))
    p.addArc(center: .zero, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
    for i in 1...24 {
        let a = Double.pi / 2 - Double.pi * Double(i) / 24
        p.addLine(to: CGPoint(x: side * abs(rx) * cos(a), y: r * sin(a)))
    }
    p.closeSubpath()
    return p
}

// MARK: Drawing

private final class Clock {
    var last: Date?
    var t = 0.0

    func tick(_ now: Date) -> Double {
        defer { last = now }
        guard let last else { return 1.0 / 60 }
        let dt = min(0.032, max(0, now.timeIntervalSince(last)))
        t += dt
        return dt
    }
}

/// A place a block draws itself in, sixty or more times a second. The closure gets the seconds
/// since the last picture and since the start.
struct Stage: View {
    var height: Double
    var draw: (inout GraphicsContext, CGSize, Double, Double) -> Void
    @State private var clock = Clock()

    /// Room to draw past the sides, so a ball that hangs at the edge is never cut.
    static let bleed = 16.0

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                var g = context
                g.translateBy(x: Stage.bleed, y: 0)
                let dt = clock.tick(timeline.date)
                draw(&g, CGSize(width: size.width - 2 * Stage.bleed, height: size.height), dt, clock.t)
            }
            .padding(.horizontal, -Stage.bleed)
        }
        .frame(height: height)
    }
}

let josRoom = CGSize(width: 2000, height: 200)

extension GraphicsContext {
    func ball(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }

    func ring(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(color), lineWidth: 1.25)
    }

    func string(_ path: Path, _ color: Color, _ width: Double = 1.25) {
        stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    func words(_ s: String, _ letter: Letter, _ color: Color) -> ResolvedText {
        resolve(Text(s).jos(letter).foregroundColor(color))
    }

    func fact(_ s: String, _ color: Color) -> ResolvedText { resolve(Text.fact(s).foregroundColor(color)) }

    /// The words, cut short with three dots when they are wider than `width`.
    func fitted(_ s: String, _ letter: Letter, _ color: Color, _ width: Double) -> ResolvedText {
        var text = words(s, letter, color)
        var cut = s
        while text.measure(in: josRoom).width > width, cut.count > 1 {
            cut.removeLast()
            text = words(cut.trimmingCharacters(in: .whitespaces) + "…", letter, color)
        }
        return text
    }

    /// A fact, cut short with three dots when it is wider than `width`.
    func fittedFact(_ s: String, _ color: Color, _ width: Double) -> ResolvedText {
        var text = fact(s, color)
        var cut = s
        while text.measure(in: josRoom).width > width, cut.count > 1 {
            cut.removeLast()
            text = fact(cut.trimmingCharacters(in: .whitespaces) + "…", color)
        }
        return text
    }

    func put(_ text: ResolvedText, _ x: Double, _ y: Double, _ anchor: UnitPoint = .leading) {
        draw(text, at: CGPoint(x: x, y: y), anchor: anchor)
    }
}

// MARK: The keyboard

/// How much of the bottom of the screen the keyboard covers. A page keeps what you write above it.
@MainActor
final class Keyboard: ObservableObject {
    @Published private(set) var height = 0.0
    private var watch: NSObjectProtocol?

    init() {
        watch = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let screen = (note.object as? UIScreen)?.bounds.height ?? UIScreen.main.bounds.height
            let covers = max(0, screen - frame.minY)
            Task { @MainActor in
                guard let self, self.height != covers else { return }
                withAnimation(.easeOut(duration: 0.25)) { self.height = covers }
            }
        }
    }
}

private struct JosScrollKey: EnvironmentKey {
    static let defaultValue: ScrollViewProxy? = nil
}

extension EnvironmentValues {
    /// The page something stands on, so it can ask to be brought into sight.
    var josScroll: ScrollViewProxy? {
        get { self[JosScrollKey.self] }
        set { self[JosScrollKey.self] = newValue }
    }
}

// MARK: A finger

/// What a finger does on a block: it brings the sky, and tells the block where it is.
/// With `drag` off only a tap counts, so the page under it can still scroll.
struct Finger: ViewModifier {
    var hue: Double
    var drag = true
    var down: (CGPoint) -> Void = { _ in }
    var move: (CGPoint, CGSize) -> Void = { _, _ in }
    /// Where it left, how far it went, and whether it was a tap.
    var up: (CGPoint, CGSize, Bool) -> Void
    @EnvironmentObject private var sky: Sky
    @State private var far = 0.0
    @State private var isDown = false

    func body(content: Content) -> some View {
        if drag {
            content.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isDown {
                        isDown = true
                        far = 0
                        sky.touch(hue)
                        down(value.startLocation)
                    }
                    far = max(far, hypot(value.translation.width, value.translation.height))
                    if far > 4 { move(value.location, value.translation) }
                }
                .onEnded { value in
                    isDown = false
                    sky.rest()
                    up(value.location, value.translation, far < 5)
                })
        } else {
            content.contentShape(Rectangle()).onTapGesture(coordinateSpace: .local) { point in
                sky.touch(hue)
                sky.rest()
                up(point, .zero, true)
            }
        }
    }
}

// MARK: Parts: what is drawn, found

/// One thing in a drawing: what it says, where it is, and what a tap there does.
struct JosPart: Identifiable {
    var id: String
    var says: String
    var value = ""
    var frame: CGRect
    var on = false
    var act: () -> Void = {}
    /// One step up or down, for something that is set and not tapped.
    var step: ((Bool) -> Void)?
}

/// A drawing has no parts that VoiceOver, or a test, could find. This lays a part over each thing that is
/// drawn, where it is drawn. It is not there for a finger: every touch goes through to the drawing under it.
struct JosParts: View {
    var name: String
    var parts: [JosPart]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(parts) { part in one(part) }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }

    @ViewBuilder
    private func one(_ part: JosPart) -> some View {
        let box = Color.clear.frame(width: max(8, part.frame.width), height: max(8, part.frame.height))
            .accessibilityElement()
            .accessibilityLabel(part.says)
            .accessibilityValue(part.value)
        Group {
            if let step = part.step {
                box.accessibilityAdjustableAction { step($0 == .increment) }
            } else {
                box.accessibilityAddTraits(part.on ? [.isButton, .isSelected] : .isButton).accessibilityAction { part.act() }
            }
        }
        .offset(x: part.frame.minX, y: part.frame.minY)
    }
}
