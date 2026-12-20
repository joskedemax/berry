import RadarCore
import SwiftUI

/// Whose school holidays count: a country, and the region or kind of school there that has its own.
/// The list is looked up when you ask for it. Only the country goes along.
struct SchoolPicker: View {
    @EnvironmentObject private var model: AppModel
    @State private var step: Step
    @State private var at = 0

    /// `start`: it opens on the list of countries, as in the first run.
    init(start: Bool = false) { _step = State(initialValue: start ? .countries : .rest) }

    private enum Step: Equatable {
        case rest, countries, looking(String), places(String, [SchoolPlace]), nothing(String), silent(String)
    }

    static func name(_ country: String) -> String { Locale.current.localizedString(forRegionCode: country) ?? country }

    /// The countries with school holidays to look up, by name, the one you are in first.
    private var countries: [String] {
        let home = model.store.settings.country
        let all = SchoolYear.countries.sorted { Self.name($0) < Self.name($1) }
        return all.filter { $0 == home } + all.filter { $0 != home }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Jos.s4) {
            switch step {
            case .rest:
                rest
            case .countries:
                JosList(name: tr("Country"), items: countries.map { JosItem(id: $0, text: Self.name($0)) }, at: $at, opens: tr("Pick")) { look(countries[$0]) }
                Fact(tr("Not here: read your school's calendar"))
            case .looking:
                Speck(tr("Looking"))
            case .places(let country, let places):
                JosList(name: tr("Place"), items: places.map { JosItem(id: $0.code, text: $0.name, note: $0.note) }, at: $at,
                        row: places.contains { !$0.note.isEmpty } ? 52 : 44, told: true, opens: tr("Pick")) { k in
                    let place = places[k]
                    model.pickSchool(country: country, region: place.code, name: place.note.isEmpty ? place.name : "\(place.name), \(place.note)")
                    step = .rest
                }
            case .nothing(let country):
                JosWrong(text: tr("Nothing for {1}", Self.name(country)), note: tr("Pick another")) { at = 0; step = .countries }
            case .silent(let country):
                JosWrong(text: tr("No answer"), note: tr("Try again")) { look(country) }
            }
        }
    }

    /// What is picked, where the holidays come from, and the next few of them.
    private var rest: some View {
        let store = model.store, picked = !store.settings.schoolPlace.isEmpty, style = Date.FormatStyle().day().month(.abbreviated)
        let next = Array(model.engine.breaks.filter { $0.end >= Calendar.current.startOfDay(for: Date()) }.prefix(5))
        let source = store.schoolSource == "web" ? tr("Looked up {1}, OpenHolidays", (store.schoolChecked ?? Date()).formatted(style))
            : !next.isEmpty ? tr("Worked out by rule") : model.schoolAsked ? tr("Nothing found") : tr("Looking it up")
        return VStack(alignment: .leading, spacing: Jos.s3) {
            if picked {
                Fact(source)
                ForEach(next) { rest in
                    VStack(alignment: .leading, spacing: 2) {
                        Words(rest.name, quiet: true)
                        Fact(tr("{1} to {2}", rest.start.formatted(style), rest.end.formatted(style)))
                    }
                }
            }
            JosButton(text: picked ? tr("Somewhere else") : tr("Pick where"), done: tr("Pick it"), wait: 0.3) { at = 0; step = .countries }
        }
    }

    private func look(_ country: String) {
        step = .looking(country)
        Task {
            guard let found = await SchoolSearch.places(country: country) else { step = .silent(country); return }
            guard case .looking(country) = step else { return }
            if !found.any {
                step = .nothing(country)
            } else if found.places.isEmpty {
                // One calendar for the whole country.
                model.pickSchool(country: country, region: "", name: Self.name(country))
                step = .rest
            } else {
                at = 0
                step = .places(country, found.places)
            }
        }
    }
}
