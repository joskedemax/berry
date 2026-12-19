import RadarCore
import SwiftUI

/// For a picture of the widget without a Home Screen: start the app with `-widget YES`.
/// `-wturn 1` turns its ring once, `-wsky YES` brings the sky, `-wempty YES` shows it before the app wrote anything,
/// `-wdone 3` takes care of the first three things that need you.
struct WidgetLook: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let defaults = UserDefaults.standard, turn = defaults.integer(forKey: "wturn"), sky = defaults.bool(forKey: "wsky")
        var snapshot = model.engine.snapshot()
        let _ = snapshot.rows = RadarBook(model).rows
        let _ = snapshot.rows.indices.filter { snapshot.rows[$0].kind == .need }.sorted { snapshot.rows[$0].day < snapshot.rows[$1].day }
            .prefix(defaults.integer(forKey: "wdone")).forEach { snapshot.rows[$0].isDone = true; snapshot.rows[$0].settledOn = Date() }
        // `-wstand YES` shows only the face for the stand, through a day: small ones, or wide ones with `-wwide YES`.
        // `-whour 16.5` shows one, at half past four, as large as StandBy shows it. `-wplain YES` is the stand without its sky.
        let hour = defaults.double(forKey: "whour"), midnight = Calendar.current.startOfDay(for: Date())
        let now = hour > 0 ? midnight.addingTimeInterval(hour * 3600) : Date()
        let shown = defaults.bool(forKey: "wempty") ? nil : snapshot
        let wire = Wire(shown, now: now)
        let look = sky ? WireLook.sky[turn % 3] : WireLook.panel
        if defaults.bool(forKey: "wstand") {
            let wide = defaults.bool(forKey: "wwide"), plain = defaults.bool(forKey: "wplain")
            Group {
                if hour > 0 {
                    StandTile(snapshot: shown, now: now, wide: wide, plain: plain).scaleEffect(wide ? 1 : 2)
                } else if wide {
                    VStack(spacing: 12) {
                        ForEach([9.5, 13, 16.25, 19.5], id: \.self) { StandTile(snapshot: shown, now: midnight.addingTimeInterval($0 * 3600), wide: true, plain: plain) }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.fixed(162), spacing: 12), GridItem(.fixed(162))], spacing: 12) {
                        ForEach([8.5, 9.5, 12.75, 15, 16.25, 16.9, 17.25, 23.5], id: \.self) { StandTile(snapshot: shown, now: midnight.addingTimeInterval($0 * 3600), plain: plain) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.ignoresSafeArea())
        } else {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    WireView(wire: wire, size: .small, turn: wire.home + turn, sky: sky)
                        .frame(width: 162, height: 162).background(sky ? WireLook.sky[(wire.home + turn) % 3].ground : look.ground).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    // The face for the stand.
                    StandTile(snapshot: shown, now: now)
                }
                WireView(wire: wire, size: .medium, turn: turn, sky: sky)
                    .frame(width: 342, height: 162).background(look.ground).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                WireView(wire: wire, size: .large, turn: turn, sky: sky)
                    .frame(width: 342, height: 358).background(look.ground).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(white: defaults.bool(forKey: "wdark") ? 0.02 : 0.62).ignoresSafeArea())
        }
    }
}
