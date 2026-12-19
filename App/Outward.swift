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
        var kids: [String] = []
        for child in model.store.kidItems.map(\.child) where !child.isEmpty && !kids.contains(child) { kids.append(child) }
        return Reach.question(Reach.Matter(what: berry.what, about: berry.about, kind: kind, today: Date(),
                                           partner: model.store.settings.partnerName.trimmingCharacters(in: .whitespaces), kids: kids, planned: planned, open: open))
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

    /// Opens Claude with the question in the box. The question is on the clipboard too, for when the box stays empty.
    static func ask(_ question: String) {
        UIPasteboard.general.string = question
        guard let url = Reach.claude(question) else { return }
        // The Claude app when it takes the link, the browser when it does not.
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { taken in
            if !taken { UIApplication.shared.open(url) }
        }
    }

    /// Opens WhatsApp with the words ready. Without WhatsApp, `other` gets them.
    static func write(_ words: String, _ model: AppModel, other: @escaping () -> Void) {
        guard let url = Reach.whatsapp(words, to: model.store.settings.partnerPhone) else { return other() }
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { taken in
            if !taken { other() }
        }
    }

    /// What would go out for every berry that hangs now. For a look without leaving the app: `-reach /tmp/reach.txt`.
    static func report(_ model: AppModel) -> String {
        let all = RadarBook(model).horizons
        var lines = ["language: \(tongue.rawValue)", "number: \(Reach.number(model.store.settings.partnerPhone).isEmpty ? "none" : "set")", ""]
        for berry in all.flatMap({ $0.stops.flatMap(\.berries) }) where !berry.isDone {
            lines.append("== \(berry.what) (\(berry.about))")
            if let draft = draft(berry, model) {
                lines += ["-- for your partner:", draft, Reach.whatsapp(draft, to: model.store.settings.partnerPhone)?.absoluteString ?? "no link"]
            }
            if let question = question(berry, model, all) {
                lines += ["-- for Claude:", question, "link: \(Reach.claude(question)?.absoluteString.count ?? 0) characters"]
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
