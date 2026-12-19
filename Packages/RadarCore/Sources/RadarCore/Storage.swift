import Foundation

/// Files shared between the app and the widget through the app group.
public enum Storage {
    public static let appGroup = "group.com.joskedemax.familyradar"

    public static var directory: URL {
        #if canImport(Darwin)
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) { return url }
        #endif
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    private static func url(_ name: String) -> URL { directory.appendingPathComponent(name) }

    private static func read<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func write<T: Encodable>(_ value: T, _ name: String) {
        do {
            try JSONEncoder().encode(value).write(to: url(name), options: .atomic)
        } catch {
            // Kept where it can be looked up when something does not stick.
            shared.set("\(name): \(error.localizedDescription)", forKey: "trouble")
        }
    }

    /// Small things the app and the widget both know, in the app group's own settings.
    private static var shared: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    public static func loadStore() -> Store { read(Store.self, "store.json") ?? Store() }
    /// What is saved, or nothing when it cannot be read just now. Never a new, empty store: that would be saved over the real one.
    public static func savedStore() -> Store? { read(Store.self, "store.json") }
    public static func save(_ store: Store) { write(store, "store.json") }
    public static func loadSnapshot() -> Snapshot? { read(Snapshot.self, "snapshot.json") }
    public static func save(_ snapshot: Snapshot) { write(snapshot, "snapshot.json") }
    public static func loadWidget() -> WidgetState {
        let shared = shared, touched = shared.double(forKey: "touched")
        var state = WidgetState()
        state.turn = shared.integer(forKey: "turn")
        state.spin = shared.integer(forKey: "spin")
        state.touched = touched > 0 ? Date(timeIntervalSince1970: touched) : nil
        return state
    }

    public static func save(_ state: WidgetState) {
        let shared = shared
        shared.set(state.turn, forKey: "turn")
        shared.set(state.spin, forKey: "spin")
        shared.set(state.touched?.timeIntervalSince1970 ?? 0, forKey: "touched")
    }

    /// For when something does not stick: where the shared files are, what is there, whether writing works,
    /// and what the widget wrote down about its taps.
    public static func report() -> String {
        var lines: [String] = []
        #if canImport(Darwin)
        lines.append("group folder: " + (FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.path ?? "none"))
        #endif
        lines.append("used folder: " + directory.path)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? ["cannot list"]
        for name in names.sorted() {
            let size = (try? FileManager.default.attributesOfItem(atPath: url(name).path)[.size] as? Int) ?? nil
            lines.append("  " + name + (size.map { " \($0)" } ?? ""))
        }
        do {
            try Data("probe".utf8).write(to: url("probe.txt"), options: .atomic)
            lines.append("write: ok")
            try? FileManager.default.removeItem(at: url("probe.txt"))
        } catch {
            lines.append("write: \(error)")
        }
        lines.append("store: " + (savedStore() == nil ? "none" : "read") + ", snapshot: " + (loadSnapshot().map { "\($0.rows.count) rows, \($0.generated.formatted(.iso8601))" } ?? "none"))
        let shared = shared
        for key in ["taps", "tap", "trouble", "turn", "spin", "touched"] {
            lines.append(key + ": " + (shared.object(forKey: key).map { "\($0)" } ?? "-"))
        }
        lines.append("trace:")
        lines.append((try? String(contentsOf: url("trace.txt"), encoding: .utf8)) ?? "  none")
        return lines.joined(separator: "\n")
    }

    /// One line of what the widget did and when, kept in a file both can read. The last sixty stay.
    /// It is there because of 18 December 2026: on the phone the widget took no tap at all, with nothing wrong in it.
    /// The phone had to be restarted once after the app was installed from the Mac.
    public static func trace(_ what: String) {
        let file = url("trace.txt"), old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let line = "  \(Date().formatted(.iso8601)) \(ProcessInfo.processInfo.processName) \(what)"
        let kept = (old.split(separator: "\n").map(String.init) + [line]).suffix(60)
        try? Data((kept.joined(separator: "\n") + "\n").utf8).write(to: file, options: .atomic)
    }

    /// A tap on the widget arrived: how many did, what the last one was, and who carried it out.
    public static func tapped(_ what: String) {
        let shared = shared
        shared.set(shared.integer(forKey: "taps") + 1, forKey: "taps")
        shared.set("\(what), \(ProcessInfo.processInfo.processName), \(Date().formatted(.iso8601))", forKey: "tap")
    }
}

/// What the widget remembers between taps: how often its ring was turned (the small one has its own count),
/// and when it was last touched, so the sky can come for a moment.
public struct WidgetState: Codable, Hashable, Sendable {
    public var turn = 0
    public var spin = 0
    public var touched: Date?

    public init() {}
}
