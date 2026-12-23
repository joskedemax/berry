import RadarCore
import SwiftUI
import UIKit

/// The way out of the app for one berry: a question for Claude, a few words for your partner.
/// The words come from `Reach`. Nothing is sent from here: the other app opens with them ready.
@MainActor
enum Outward {
    static var tongue: Reach.Tongue { .of(Locale.preferredLanguages) }

    /// The kind of question a berry asks for. A berry that only asks you to tell your partner has none.
    private static func kind(_ berry: Berry) -> String? {
        switch berry.act {
        case .tell: return nil
        case .clash: return "cover"
        case .holiday(_, let to, _): return to == .booked ? "book" : "plan"
        case .think(_, let rule): return rule
        }
    }

    /// The question for Claude about a berry: the thing itself and what its kind needs, nothing of the rest
    /// of the radar unless it belongs to the same occasion and the phone's model picked it.
    /// A berry that only asks you to tell your partner has none: there is nothing to work out.
    static func question(_ berry: Berry, _ model: AppModel, _ shaped: Thinker.Shaped? = nil) -> String? {
        guard let kind = kind(berry) else { return nil }
        let settings = model.store.settings
        return Reach.question(Reach.Matter(what: berry.what, about: berry.about, kind: kind, today: Date(),
                                           country: Locale(identifier: Lang.dutch ? "nl_BE" : "en_GB").localizedString(forRegionCode: settings.country) ?? "",
                                           kids: model.store.kids.count, want: shaped?.want ?? "", around: shaped?.around ?? []))
    }

    /// What a berry belongs to: a trip, a holiday, or the event it was thought of for.
    private static func occasion(_ berry: Berry) -> String {
        switch berry.act {
        case .tell(let trip), .clash(let trip, _): return trip
        case .holiday(let id, _, _): return id.uuidString
        case .think(let id, _): return id.split(separator: "|").dropFirst(2).first.map(String.init) ?? id
        }
    }

    /// The other things that still need you and belong to the same occasion as this one: the same trip, the same
    /// event, the same holiday, by what they hang on or by the holiday's name. One line each. They are for the
    /// phone's own model to pick from; none of them goes out unless it is picked. The rest of the radar is never offered.
    static func others(_ berry: Berry, _ model: AppModel, _ all: [Horizon]) -> [String] {
        let mine = occasion(berry)
        let names = (model.store.holidays.map(\.name) + model.store.schoolBreaks.map(\.name)).filter { $0.count > 3 }
        let shared = names.filter { berry.what.contains($0) || berry.about.contains($0) }
        var seen = Set<String>()
        return all.flatMap { $0.stops.flatMap(\.berries) }.filter { other in
            guard !other.isDone, other.id != berry.id else { return false }
            return occasion(other) == mine || shared.contains { other.what.contains($0) || other.about.contains($0) }
        }.map { String("\($0.what) (\($0.about))".prefix(90)) }.filter { seen.insert($0).inserted }.prefix(8).map { $0 }
    }

    /// Lets the phone's model shape the question about a berry, when you let it think along and it is there:
    /// it picks which things of the same occasion the question cannot do without, and for a thing no rule has
    /// words for it writes what you want. With neither to do it is not asked. Nothing leaves the phone for this.
    static func shape(_ berry: Berry, _ model: AppModel, _ all: [Horizon]) async -> Thinker.Shaped? {
        guard model.store.thinking.guesses, let kind = kind(berry) else { return nil }
        let near = others(berry, model, all), worded = Reach.hasWords(for: kind)
        guard !near.isEmpty || !worded else { return nil }
        guard var made = await Thinker.shape(what: berry.what, about: berry.about, others: near, dutch: Lang.dutch) else { return nil }
        if worded { made.want = "" }
        return made
    }

    /// A few words for your partner about a berry: a trip to tell about, or something it runs into.
    static func draft(_ berry: Berry, _ model: AppModel) -> String? {
        let engine = model.engine
        switch berry.act {
        case .tell(let id):
            guard let trip = engine.trips.first(where: { $0.id == id }) else { return nil }
            return Reach.word(about: trip, clashes: engine.conflicts(for: trip), in: tongue)
        case .clash(let id, let clash):
            guard let trip = engine.trips.first(where: { $0.id == id }), let it = engine.conflicts(for: trip).first(where: { $0.id == clash }) else { return nil }
            return Reach.word(about: it, during: trip, in: tongue)
        case .holiday, .think:
            return nil
        }
    }

    /// `-dry YES`: nothing is opened and nothing is copied, for a look at the way out without leaving.
    private static var dry: Bool { UserDefaults.standard.bool(forKey: "dry") }

    /// Opens the assistant you picked. The question is on the clipboard: Claude has it in the box as well,
    /// the others get it when you paste. With no app to open, `other` gets it.
    static func ask(_ question: String, _ model: AppModel, other: @escaping () -> Void) {
        guard !dry else { return }
        UIPasteboard.general.string = question
        guard let url = Reach.assistant(model.store.settings.assistant).link(question) else { return other() }
        // Its app when that takes the link, the browser when it does not.
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { taken in
            if !taken { UIApplication.shared.open(url) }
        }
    }

    /// Opens the messaging app you picked with the words ready. Without that app, `other` gets them.
    static func write(_ words: String, _ model: AppModel, other: @escaping () -> Void) {
        guard !dry else { return }
        let settings = model.store.settings
        guard let url = Reach.messenger(settings.messenger).link(words, to: settings.partnerPhone, home: Reach.home(settings.country)) else { return other() }
        // A web link must land in its app, not in the browser. A link of the app's own either opens it or does nothing.
        UIApplication.shared.open(url, options: url.scheme == "https" ? [.universalLinksOnly: true] : [:]) { taken in
            if !taken { other() }
        }
    }

    /// What would go out for every berry that hangs now. For a look without leaving the app: `-reach /tmp/reach.txt`.
    /// Each question is written as it goes when the cord is pulled: shaped by the phone's model where there is one.
    static func report(_ model: AppModel) async -> String {
        let all = RadarBook(model).horizons, settings = model.store.settings, home = Reach.home(settings.country)
        let assistant = Reach.assistant(settings.assistant), messenger = Reach.messenger(settings.messenger)
        var lines = ["language: \(tongue.rawValue)", "the phone's model: \(Thinker.state == .ready ? "ready" : "away")", "number: \(Reach.number(settings.partnerPhone, home: home).isEmpty ? "none" : "set")", ""]
        for berry in all.flatMap({ $0.stops.flatMap(\.berries) }) where !berry.isDone {
            lines.append("== \(berry.what) (\(berry.about))")
            if let draft = draft(berry, model) {
                lines += ["-- for your partner, by \(messenger.name):", draft, messenger.link(draft, to: settings.partnerPhone, home: home)?.absoluteString ?? "no link"]
            }
            let shaped = await shape(berry, model, all)
            let near = others(berry, model, all)
            if !near.isEmpty { lines += ["-- of the same occasion, for the phone's model to pick from:"] + near.map { "   " + $0 } }
            if let question = question(berry, model, shaped) {
                let link = assistant.link(question)?.absoluteString ?? ""
                lines += ["-- for \(assistant.name)\(shaped == nil ? "" : ", shaped on the phone"):", question, assistant.carries ? "link: \(link.count) characters" : "link: \(link.isEmpty ? "none" : link)"]
            }
            lines.append("")
        }
        if !Thinker.trouble.isEmpty { lines += ["the phone's model, last trouble: \(Thinker.trouble)"] }
        return lines.joined(separator: "\n")
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let text: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
