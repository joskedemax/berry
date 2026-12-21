import Foundation

/// The words of MindBerries stand in English in the code, where they are used. `tr` says them in the language of
/// the phone when MindBerries knows it: Dutch so far. "{1}" is where the first thing goes, "{2}" the second.
public enum Lang {
    /// The words in use. Nil is English, as written.
    static var words: [String: String]? = pick(Locale.preferredLanguages)

    public static var dutch: Bool { words != nil }

    /// The first language the phone prefers that MindBerries knows.
    static func pick(_ preferred: [String]) -> [String: String]? {
        for tag in preferred {
            let code = tag.lowercased()
            if code.hasPrefix("nl") { return Dutch.words }
            if code.hasPrefix("en") { return nil }
        }
        return nil
    }

    /// For tests and pictures: "en" or "nl", whatever the phone prefers.
    public static func pin(_ code: String) { words = pick([code]) }
}

public func tr(_ text: String, _ things: Any...) -> String {
    var said = Lang.words?[text] ?? text
    for (k, thing) in things.enumerated() { said = said.replacingOccurrences(of: "{\(k + 1)}", with: "\(thing)") }
    return said
}
