import Foundation
import RadarCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The phone's own model thinks along about events no rule knows. Everything stays on the phone.
/// Where the phone has no model, the rules do the thinking alone.
enum Thinker {
    enum State: Equatable {
        case ready
        /// Why not, in a few words.
        case away(String)
    }

    static var state: State {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return .ready
            case .unavailable(.appleIntelligenceNotEnabled): return .away(tr("Apple Intelligence is off"))
            case .unavailable(.modelNotReady): return .away(tr("Still loading"))
            case .unavailable: return .away(tr("Not on this phone"))
            }
        }
        #endif
        return .away(tr("Not on this phone"))
    }

    /// What to arrange before the event. Nil when the model could not be asked; an empty list when
    /// it was asked and there is nothing to do.
    static func ideas(for event: CalEvent, kids: [String]) async -> [Idea]? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), state == .ready {
            let session = LanguageModelSession(instructions: """
                You help a parent think ahead. You get one event from a family calendar. The title can be Dutch or English. \
                Say what a parent has to buy, pack, book or arrange BEFORE the event, like a present for a birthday party \
                or a babysitter for an evening out. Most events need nothing: then give an empty list. Give at most two things, \
                only ones that are clearly needed, and never the event itself. Write short plain English.
                """)
            let day = event.start.formatted(.dateTime.weekday(.wide).hour().minute())
            let who = kids.isEmpty ? "" : " The children are called \(kids.joined(separator: " and "))."
            do {
                let answer = try await session.respond(to: "Event: \"\(event.title)\", \(event.isAllDay ? "all day" : day).\(who)", generating: Guess.self)
                return answer.content.things.prefix(2).compactMap { thing in
                    let what = thing.what.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !what.isEmpty, what.count <= 48 else { return nil }
                    return Idea(what: what, daysAhead: min(30, max(0, thing.daysAhead)),
                                done: String(thing.done.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48)),
                                skip: String(thing.skip.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48)))
                }
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }

    /// What the phone's model makes of a question before it goes out.
    struct Shaped: Equatable {
        /// The other things of the same occasion the question cannot do without. Three at most, often none.
        var around: [String] = []
        /// What you want, in one sentence. Only used for a thing no rule has words for.
        var want = ""
    }

    /// Why the model gave no answer the last time, for the report of `-reach`.
    @MainActor static var trouble = ""

    /// Shapes the question about one thing, on the phone: which of the other things of the same occasion it
    /// cannot do without, and what you want. The other things are only read here. What is not picked does not go out.
    /// Nil when the model could not be asked: then the question goes with the thing alone.
    @MainActor static func shape(what: String, about: String, others: [String], dutch: Bool) async -> Shaped? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), state == .ready {
            let session = LanguageModelSession(instructions: """
                A parent is about to ask an assistant for help with ONE thing from the family planner. You get that thing \
                and a numbered list of other things that belong to the same trip, event or holiday. Texts can be Dutch or English. \
                First: pick the lines the assistant cannot do without to help with this one thing. Leave out a line that \
                only says the same, or that the help does not depend on. When in doubt, leave it out. Pick three at most; \
                none is a good answer. \
                Second: write in one short sentence what help the parent wants with the thing, in the first person, \
                in \(dutch ? "Dutch" : "English"), like: Help me pick a present and tell me where to get it in time.
                """)
            let list = others.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            do {
                let answer = try await session.respond(to: "The thing: \(what) (\(about)).\n\nThe other things:\n\(list.isEmpty ? "none" : list)", generating: QuestionShape.self)
                var seen = Set<Int>()
                let picked = answer.content.lines.filter { $0 >= 1 && $0 <= others.count && seen.insert($0).inserted }.prefix(3)
                let want = answer.content.want.trimmingCharacters(in: .whitespacesAndNewlines)
                // A sentence, not a story and not a list: anything else is left out, and the usual words stand.
                let fits = want.count >= 8 && want.count <= 160 && !want.contains("\n")
                return Shaped(around: picked.map { others[$0 - 1] }, want: fits ? want : "")
            } catch {
                trouble = "\(error)"
                return nil
            }
        }
        #endif
        return nil
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct QuestionShape {
    @Guide(description: "The numbers of the lines the assistant cannot do without for this thing. Empty when none. At most three.")
    var lines: [Int]
    @Guide(description: "One short sentence, first person, that says what help the parent wants with the thing")
    var want: String
}

@available(iOS 26.0, *)
@Generable
struct Guess {
    @Guide(description: "What to arrange before the event. Empty when nothing is needed. At most two.")
    var things: [GuessThing]
}

@available(iOS 26.0, *)
@Generable
struct GuessThing {
    @Guide(description: "The thing to arrange, at most five words, like: A present for the party")
    var what: String
    @Guide(description: "How many days before the event to do it, from 0 to 30")
    var daysAhead: Int
    @Guide(description: "What is true once it is done, at most five words, like: The present is ready")
    var done: String
    @Guide(description: "What is true when it is not needed, at most four words, like: No present needed")
    var skip: String
}
#endif
