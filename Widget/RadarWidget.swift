import RadarCore
import SwiftUI
import WidgetKit

// The Home Screen and Lock Screen widget. What it shows is in RadarWire.swift.

struct WireEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
    let state: WidgetState
    /// Just touched: the sky is here.
    let sky: Bool
}

struct WireProvider: TimelineProvider {
    /// How long the sky stays after a touch.
    private let stay = 8.0

    func placeholder(in context: Context) -> WireEntry {
        WireEntry(date: Date(), snapshot: nil, state: WidgetState(), sky: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (WireEntry) -> Void) {
        completion(WireEntry(date: Date(), snapshot: Storage.loadSnapshot(), state: Storage.loadWidget(), sky: false))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WireEntry>) -> Void) {
        let snapshot = Storage.loadSnapshot(), state = Storage.loadWidget(), now = Date()
        let calendar = Calendar.current, midnight = calendar.startOfDay(for: now)
        let until = state.touched.map { $0.addingTimeInterval(stay) }
        let lit = until.map { $0 > now } ?? false
        var entries = [WireEntry(date: now, snapshot: snapshot, state: state, sky: lit)]
        // The sky goes again, and at each of the next midnights today moves on by itself.
        if lit, let until { entries.append(WireEntry(date: until, snapshot: snapshot, state: state, sky: false)) }
        for offset in 1...3 {
            if let day = calendar.date(byAdding: .day, value: offset, to: midnight) {
                entries.append(WireEntry(date: day.addingTimeInterval(1), snapshot: snapshot, state: state, sky: false))
            }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// The stand moves on by itself: every quarter of an hour the sun is a little further and the sky a little
/// different, and what comes next changes when something starts and when it ends.
struct StandProvider: TimelineProvider {
    func placeholder(in context: Context) -> WireEntry {
        WireEntry(date: Date(), snapshot: nil, state: WidgetState(), sky: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (WireEntry) -> Void) {
        completion(WireEntry(date: Date(), snapshot: Storage.loadSnapshot(), state: Storage.loadWidget(), sky: false))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WireEntry>) -> Void) {
        let snapshot = Storage.loadSnapshot(), state = Storage.loadWidget(), now = Date(), end = now.addingTimeInterval(86400)
        let quarter = 900.0, first = (now.timeIntervalSinceReferenceDate / quarter).rounded(.down) * quarter + quarter
        var turns = Set((0..<96).map { Date(timeIntervalSinceReferenceDate: first + Double($0) * quarter) })
        for row in snapshot?.rows ?? [] where row.kind != .need && !row.time.isEmpty {
            for turn in [row.date, row.last] where turn > now && turn < end { turns.insert(turn.addingTimeInterval(1)) }
        }
        let entries = ([now] + turns.sorted()).map { WireEntry(date: $0, snapshot: snapshot, state: state, sky: false) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct WireWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WireEntry

    var body: some View {
        let wire = Wire(entry.snapshot, now: entry.date), open = wire.open
        switch family {
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text("\(open.count)").font(.system(size: 22, weight: .semibold)).minimumScaleFactor(0.6).lineLimit(1)
                Text(tr("to do")).font(.system(size: 13)).lineLimit(1)
            }
            .containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(wire.head).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                Text(open.first?.title ?? tr("Nothing needs you")).font(.system(size: 15)).lineLimit(2).privacySensitive()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .containerBackground(.clear, for: .widget)
        case .accessoryInline:
            Text(wire.head)
        case .systemSmall:
            let turn = wire.home + entry.state.spin
            WireView(wire: wire, size: .small, turn: turn, sky: entry.sky).containerBackground(look(turn).ground, for: .widget)
        case .systemMedium:
            WireView(wire: wire, size: .medium, turn: entry.state.turn, sky: entry.sky).containerBackground(look(entry.state.turn).ground, for: .widget)
        default:
            WireView(wire: wire, size: .large, turn: entry.state.turn, sky: entry.sky).containerBackground(look(entry.state.turn).ground, for: .widget)
        }
    }

    private func look(_ turn: Int) -> WireLook { entry.sky ? WireLook.sky[turn % 3] : .panel }
}

/// The face for the stand. What it shows is in BerryStand.swift.
/// Where the sky cannot come, on a tinted stand or in the red of the night stand, it is pale on black.
struct StandWidgetView: View {
    @Environment(\.showsWidgetContainerBackground) private var grounded
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.isLuminanceReduced) private var dim
    let entry: WireEntry

    var body: some View {
        let hour = StandHour(entry.date), plain = !grounded || mode != .fullColor || dim
        StandFace(wire: Wire(entry.snapshot, now: entry.date), hour: hour, plain: plain)
            .containerBackground(for: .widget) {
                if plain { Color.black } else { StandSky(hour: hour) }
            }
    }
}

/// Made for StandBy, where a small widget stands large: on the Duo, half open on a table.
struct StandWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BerryStand", provider: StandProvider()) { entry in
            StandWidgetView(entry: entry)
        }
        .configurationDisplayName(tr("MindBerries, on the stand"))
        .description(tr("Today as a string under the sky. The sun is now."))
        .supportedFamilies([.systemSmall, .systemMedium])
        // The sky belongs to it: StandBy keeps it.
        .containerBackgroundRemovable(false)
        .contentMarginsDisabled()
    }
}

@main
struct BerryWidgets: WidgetBundle {
    var body: some Widget {
        RadarWidget()
        StandWidget()
    }
}

struct RadarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RadarWidget", provider: WireProvider()) { entry in
            WireWidgetView(entry: entry)
        }
        .configurationDisplayName("MindBerries")
        .description(tr("What needs you, what is taken care of and what is planned: in the days, the weeks or the months ahead."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}
