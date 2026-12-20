import RadarCore
import SwiftUI
import UIKit

/// The way out of the app for one berry: a question for Claude, a few words for your partner.
/// The words come from `Reach`. Nothing is sent from here: the other app opens with them ready.
@MainActor
enum Outward {
    static var tongue: Reach.Tongue { .of(Locale.preferredLanguages) }

    /// The question for Claude about a berry, with what else is on the radar.
    /// A berry that only asks you to tell your partner has none: there is nothing to work out.
    static func question(_ berry: Berry, _ model: AppModel, _ all: [Horizon]) -> String? {
        let kind: String
        switch berry.act {
        case .tell: return nil
        case .clash: kind = "cover"
        case .holiday(_, let to, _): kind = to == .booked ? "book" : "plan"
        case .think(_, let rule): kind = rule
        }
        let planned = (all.first?.stops ?? []).flatMap { stop in stop.planned.map { "\(stop.loud): \($0.what), \($0.about)" } }
        let open = all.flatMap { $0.stops.flatMap(\.berries) }.filter { !$0.isDone && $0.id != berry.id }.map { "\($0.what) (\($0.about))" }
        let kids = model.store.kids
        let settings = model.store.settings
        return Reach.question(Reach.Matter(what: berry.what, about: berry.about, kind: kind, today: Date(),
                                           partner: settings.partnerName.trimmingCharacters(in: .whitespaces),
                                           country: Locale(identifier: "en_GB").localizedString(forRegionCode: settings.country) ?? "",
                                           kids: kids, planned: planned, open: open))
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
    static func report(_ model: AppModel) -> String {
        let all = RadarBook(model).horizons, settings = model.store.settings, home = Reach.home(settings.country)
        let assistant = Reach.assistant(settings.assistant), messenger = Reach.messenger(settings.messenger)
        var lines = ["language: \(tongue.rawValue)", "number: \(Reach.number(settings.partnerPhone, home: home).isEmpty ? "none" : "set")", ""]
        for berry in all.flatMap({ $0.stops.flatMap(\.berries) }) where !berry.isDone {
            lines.append("== \(berry.what) (\(berry.about))")
            if let draft = draft(berry, model) {
                lines += ["-- for your partner, by \(messenger.name):", draft, messenger.link(draft, to: settings.partnerPhone, home: home)?.absoluteString ?? "no link"]
            }
            if let question = question(berry, model, all) {
                let link = assistant.link(question)?.absoluteString ?? ""
                lines += ["-- for \(assistant.name):", question, assistant.carries ? "link: \(link.count) characters" : "link: \(link.isEmpty ? "none" : link)"]
            }
            lines.append("")
        }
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
