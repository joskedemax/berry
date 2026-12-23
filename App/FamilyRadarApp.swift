import RadarCore
import SwiftUI

@main
struct FamilyRadarApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    /// `-where YES` says where the app and the widget keep what they share, and whether that works, and stops.
    init() {
        if UserDefaults.standard.bool(forKey: "where") {
            print(Storage.report())
            fflush(stdout)
            exit(0)
        }
        // `-wake YES` does once what the phone does when it wakes the app while it is away, says what came of it, and stops.
        if UserDefaults.standard.bool(forKey: "wake") {
            Task { @MainActor in
                let asked = AppModel.askToWake(), read = AppModel.wake()
                print("wake: \(read.map { "\($0) events read" } ?? "left as it was"); the phone: \(asked)")
                fflush(stdout)
                exit(0)
            }
        }
        Thanks.watch()
    }

    var body: some Scene {
        WindowGroup {
            if UserDefaults.standard.bool(forKey: "widget") {
                WidgetLook().environmentObject(model).task { await model.start() }
            } else {
                RootView()
                    .environmentObject(model)
                    .task { await model.start() }
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active { model.reloadEvents() }
                        if phase == .background { AppModel.askToWake() }
                    }
                    .modifier(Fit())
            }
        }
        // While the app is away the phone wakes it now and then, to read the calendar again.
        .backgroundTask(.appRefresh(AppModel.wakeID)) { await AppModel.wake() }
    }
}

/// For a picture of a screen that is not at hand: `-fit 466x678` shows the app as on a screen of that size,
/// shrunk to fit on this one, with room kept free for a clock at the top and a bar at the bottom.
private struct Fit: ViewModifier {
    func body(content: Content) -> some View {
        let size = (UserDefaults.standard.string(forKey: "fit") ?? "").split(separator: "x").compactMap { Double($0) }
        if size.count == 2 {
            GeometryReader { geo in
                let scale = min(1, geo.size.width / size[0], geo.size.height / size[1])
                content
                    .safeAreaPadding(.top, 54).safeAreaPadding(.bottom, 34)
                    .frame(width: size[0], height: size[1])
                    .overlay { Rectangle().stroke(.red.opacity(0.6), lineWidth: 1) }
                    .scaleEffect(scale, anchor: .topLeading)
                    // Away from this screen's own edges, so their room does not count twice.
                    .padding(.top, 12)
            }
        } else {
            content
        }
    }
}

/// The places of the app. The sun on the string at the side takes you from one to the next.
enum Place: Int, CaseIterable {
    case radar, trips, kids, holidays, setup

    var name: String { [tr("Radar"), tr("Trips"), tr("Kids"), tr("Holidays"), tr("Set up")][rawValue] }
}

/// One thing, opened from a place.
enum Opened: Hashable {
    case trip(String), kid(UUID), holiday(UUID)

    var place: Place {
        switch self {
        case .trip: return .trips
        case .kid: return .kids
        case .holiday: return .holidays
        }
    }
}

@MainActor
final class Nav: ObservableObject {
    @Published var place = Place.radar
    @Published var opened: Opened?
    /// Where you came from, when a thing was opened from another place.
    @Published var from: Place?
    /// The day the ring of the holidays stands on, counted from today. Nil until you turn it or change something there.
    @Published var year: Double?

    /// A thing opens in the place it belongs to. The cord takes you back to where you were.
    func open(_ thing: Opened) {
        if place != thing.place {
            from = place
            place = thing.place
        }
        opened = thing
    }

    func back() {
        opened = nil
        if let from { place = from }
        from = nil
    }

    func go(_ to: Place) {
        place = to
        opened = nil
        from = nil
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var sky = Sky()
    @StateObject private var nav = Nav()
    @StateObject private var menu = JosMenu()
    @StateObject private var keys = Keyboard()
    @AppStorage("jos-theme") private var theme = ""
    @Environment(\.colorScheme) private var scheme

    /// The clock and the battery at the top follow the screen: dark on the orange sky, light on the deep red one.
    /// Out in the menu, where the cards pass under them, they step aside.
    private func clock() {
        if menu.away { StatusBar.set(nil) }
        else if sky.lit { StatusBar.set(sky.hue > 3.1 ? .lightContent : .darkContent) }
        else { StatusBar.set(scheme == .dark ? .lightContent : .darkContent) }
    }

    var body: some View {
        GeometryReader { geo in
            // An open folding phone has a left and a right page; they meet at the fold.
            let insets = geo.safeAreaInsets
            // The whole screen counts, not what the keyboard leaves of it: a page that turns narrow when you
            // start to write would throw away the line you write in.
            let wide = geo.size.width >= 600 && geo.size.height + insets.top + insets.bottom >= 500
            JosPlaces(menu: menu, names: Place.allCases.map(\.name),
                      at: Binding(get: { nav.place.rawValue }, set: { nav.go(Place(rawValue: $0) ?? .radar) }),
                      trailing: insets.trailing, lit: sky.lit) { i in
                ZStack(alignment: .topLeading) {
                    Jos.panel
                    SkyBack()
                    card(Place(rawValue: i) ?? .radar, insets, wide, geo.size.width + insets.leading + insets.trailing)
                }
            }
            .overlay(alignment: .topTrailing) {
                JosLightSwitch(top: insets.top).ignoresSafeArea(edges: .top)
                    .opacity(menu.away ? 0 : 1).allowsHitTesting(!menu.away)
            }
        }
        .background { Jos.panel.ignoresSafeArea() }
        // On the way out to another app the sun grows over everything, the clock included.
        .overlay { Flood().ignoresSafeArea() }
        .environmentObject(sky)
        .environmentObject(nav)
        .environmentObject(keys)
        .preferredColorScheme(theme == "dark" ? .dark : theme == "light" ? .light : nil)
        .onAppear(perform: arrive)
        .onAppear(perform: clock)
        .onChange(of: [sky.lit, sky.late, menu.away, scheme == .dark]) { clock() }
    }

    /// One place, as it fills the screen. Out in the sky it is a card.
    @ViewBuilder
    private func card(_ place: Place, _ insets: EdgeInsets, _ wide: Bool, _ width: Double) -> some View {
        let opened = nav.place == place ? nav.opened : nil
        if place == .radar {
            // Before the string is yours it holds a few questions.
            if model.store.settings.started { RadarPlace(insets: insets).transition(.opacity) }
            else { StartPlace(insets: insets).transition(.opacity) }
        } else if wide {
            // Open: the list on the left page, the one you opened on the right page.
            let half = width / 2
            HStack(alignment: .top, spacing: 0) {
                column(top: insets.top, lead: Jos.s6 + insets.leading, trail: Jos.s4) {
                    heading(place).padding(.top, Jos.s5).padding(.bottom, Jos.s3)
                } below: { list(place, wide: true) }
                    .frame(width: half)
                // The right page keeps clear of the cord of the menu, and no more than that: words need the room.
                column(top: insets.top, lead: Jos.s5, trail: Jos.s4 + insets.trailing + 48) {
                    if let from = nav.from, opened != nil { JosBack(text: from.name) { nav.back() } } else { Color.clear.frame(height: Jos.s5 + 38 + Jos.s3) }
                } below: {
                    if let opened { thing(opened).id(opened) }
                    // The year has the left page to itself: what the sun is on stands here.
                    else if place == .holidays { HolidaysPlace(part: .words) }
                }
                .frame(width: half)
            }
        } else {
            // What the kids do opens where it hangs, in their week. Everything else opens as a page of its own.
            let page = place == .kids ? nil : opened
            column(top: insets.top, lead: Jos.s4 + insets.leading, trail: Jos.s4 + insets.trailing) {
                if page != nil {
                    JosBack(text: (nav.from ?? place).name) { nav.back() }
                } else {
                    heading(place).padding(.top, Jos.s5).padding(.bottom, Jos.s3)
                }
            } below: {
                if let page { thing(page).id(page) } else { list(place) }
            }
        }
    }

    /// The name of the place. With the example family it says so, so nobody takes it for their own.
    private func heading(_ place: Place) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Jos.s3) {
            Words(place.name, .say)
            if model.example { Fact(tr("Example family")) }
        }
    }

    /// What stands on top stays; what is under it scrolls.
    /// The room at the sides is inside the page, so nothing that swings past its edge is cut.
    private func column<Top: View, Below: View>(top: Double, lead: Double, trail: Double, @ViewBuilder head: () -> Top, @ViewBuilder below: () -> Below) -> some View {
        let under = below()
        return VStack(alignment: .leading, spacing: 0) {
            head().padding(.leading, lead).padding(.trailing, trail)
            ScrollViewReader { page in
                ScrollView {
                    under
                        .transition(.asymmetric(insertion: .offset(y: 36).combined(with: .opacity), removal: .opacity))
                        .padding(.top, Jos.s3).padding(.bottom, Jos.s7)
                        .padding(.leading, lead).padding(.trailing, trail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.josScroll, page)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            // The page ends where the keyboard begins, so what you write is never under it.
            .padding(.bottom, keys.height)
        }
        .padding(.top, top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(.interpolatingSpring(stiffness: 120, damping: 14), value: nav.opened)
    }

    @ViewBuilder
    private func list(_ place: Place, wide: Bool = false) -> some View {
        switch place {
        case .radar: EmptyView()
        case .trips: TripsPlace()
        case .kids: KidsPlace(wide: wide)
        case .holidays: HolidaysPlace(part: wide ? .dial : .all)
        case .setup: SetupPlace()
        }
    }

    @ViewBuilder
    private func thing(_ opened: Opened) -> some View {
        switch opened {
        case .trip(let id): TripOpen(id: id)
        case .kid(let id): KidEditor(id: id, inline: false)
        case .holiday(let id): HolidayOpen(id: id)
        }
    }

    /// For pictures: `-tab 3` starts on a place, `-open trip` (or kid, holiday) opens the first one,
    /// `-sky YES` leaves the sky on (`-hue 4` picks its color), `-menu YES` steps out into the menu, `-far 1 -stop 2` moves the sun on the radar.
    private func arrive() {
        // `-reach /tmp/reach.txt` writes down what would go out to Claude and to WhatsApp for every berry,
        // a moment later, when the calendar has been read. For a look in the simulator.
        if let path = UserDefaults.standard.string(forKey: "reach") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { Task { try? await Outward.report(model).write(toFile: path, atomically: true, encoding: .utf8) } }
        }
        if let place = Place(rawValue: UserDefaults.standard.integer(forKey: "tab")) { nav.place = place }
        if UserDefaults.standard.bool(forKey: "sky") { sky.stay = true; sky.touch(UserDefaults.standard.object(forKey: "hue") == nil ? 1.3 : UserDefaults.standard.double(forKey: "hue")) }
        switch UserDefaults.standard.string(forKey: "open") {
        case "trip":
            // A trip is only there once the calendar has been read, and an opened trip that is not there closes itself.
            Task { @MainActor in
                for _ in 0..<30 {
                    if let trip = model.engine.trips.first { nav.open(.trip(trip.id)); break }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
        case "kid": model.store.kidItems.first.map { nav.open(.kid($0.id)) }
        case "holiday": model.store.holidays.last.map { nav.open(.holiday($0.id)) }
        default: break
        }
        // For a look without the file picker: start with `-school /path/to/calendar.pdf`.
        if let path = UserDefaults.standard.string(forKey: "school") { Task { await model.readSchool(URL(fileURLWithPath: path)) } }
        if UserDefaults.standard.bool(forKey: "menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { menu.stepOut(from: nav.place.rawValue, stay: true) }
        }
    }
}

// MARK: Words on the panel that follow the sky

struct Words: View {
    var text: String
    var letter = Letter.row
    var quiet = false
    @EnvironmentObject private var sky: Sky

    init(_ text: String, _ letter: Letter = .row, quiet: Bool = false) {
        self.text = text
        self.letter = letter
        self.quiet = quiet
    }

    var body: some View {
        Text(text).jos(letter).foregroundStyle(sky.lit ? Jos.nightInk : quiet ? Jos.muted : Jos.ink)
            // Large words name what is under them: VoiceOver can jump from one to the next.
            .accessibilityAddTraits(letter.size >= 32 && !quiet ? .isHeader : [])
    }
}

struct Fact: View {
    var text: String
    @EnvironmentObject private var sky: Sky

    init(_ text: String) { self.text = text }

    var body: some View { Text.fact(text).foregroundStyle(Pal(sky).muted) }
}

/// A speck is an empty moment.
struct Speck: View {
    var text: String
    @EnvironmentObject private var sky: Sky

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 16) {
            Circle().fill(sky.lit ? Jos.nightInk : Jos.ink).frame(width: 5, height: 5).frame(width: 28)
            Words(text, quiet: true)
        }
        .frame(height: 60)
    }
}
