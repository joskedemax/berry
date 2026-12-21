import XCTest
@testable import RadarCore

/// The words of MindBerries: English as the code has it, Dutch from one list. The last test reads the code itself,
/// so a new text without its Dutch fails here and not on somebody's phone.
final class WordsTests: XCTestCase {
    override class func setUp() { Lang.pin("en") }
    override func tearDown() { Lang.pin("en") }

    func testEnglishIsWhatTheCodeSays() {
        XCTAssertEqual(tr("Today"), "Today")
        XCTAssertEqual(tr("Tell {1} about {2}", "Alex", "Berlin"), "Tell Alex about Berlin")
        XCTAssertEqual(tr("A text nobody wrote"), "A text nobody wrote")
    }

    func testDutchWhenThePhoneSpeaksIt() {
        Lang.pin("nl")
        XCTAssertTrue(Lang.dutch)
        XCTAssertEqual(tr("Today"), "Vandaag")
        XCTAssertEqual(tr("Tell {1} about {2}", "Alex", "Berlijn"), "Vertel Alex over Berlijn")
        XCTAssertEqual(tr("A text nobody wrote"), "A text nobody wrote", "a text without Dutch is said as written")
        Lang.pin("en")
        XCTAssertFalse(Lang.dutch)
    }

    func testTheFirstKnownLanguageWins() {
        XCTAssertNotNil(Lang.pick(["nl-BE", "en-GB"]))
        XCTAssertNotNil(Lang.pick(["fr-BE", "nl-BE", "en"]), "French is not known, Dutch comes next")
        XCTAssertNil(Lang.pick(["en-GB", "nl-BE"]))
        XCTAssertNil(Lang.pick(["fr-FR", "de-DE"]), "no known language is English")
        XCTAssertNil(Lang.pick([]))
    }

    func testEveryTextInTheCodeHasItsDutch() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let folders = ["App", "Widget", "Packages/RadarCore/Sources"].map { root.appendingPathComponent($0) }
        guard folders.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else {
            throw XCTSkip("the code of the app is not next to this package")
        }
        let call = try NSRegularExpression(pattern: #"\btr\(\s*"((?:[^"\\]|\\.)*)""#)
        let place = try NSRegularExpression(pattern: #"\{\d\}"#)
        func places(_ text: String) -> [String] {
            place.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { String(text[Range($0.range, in: text)!]) }.sorted()
        }
        var said = Set<String>()
        for folder in folders {
            let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift", file.lastPathComponent != "Dutch.swift" else { continue }
                let code = try String(contentsOf: file, encoding: .utf8)
                for found in call.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                    said.insert(String(code[Range(found.range(at: 1), in: code)!]))
                }
            }
        }
        XCTAssertGreaterThan(said.count, 400, "the code was read")
        for text in said.sorted() {
            guard let dutch = Dutch.words[text] else { XCTFail("no Dutch for: \(text)"); continue }
            XCTAssertFalse(dutch.isEmpty, "empty Dutch for: \(text)")
            XCTAssertEqual(places(text), places(dutch), "the same things go into: \(text)")
        }
        for text in Dutch.words.keys.sorted() where !said.contains(text) { XCTFail("Dutch for a text the code no longer says: \(text)") }
    }
}
