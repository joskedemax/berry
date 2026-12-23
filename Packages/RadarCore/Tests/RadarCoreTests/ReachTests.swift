import XCTest
@testable import RadarCore

final class ReachTests: XCTestCase {
    override class func setUp() { Lang.pin("en") }

    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Brussels")!
        return c
    }()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    /// Tuesday 29 to Thursday 31 December 2026, all day.
    var berlin: Trip { Trip(id: "a", title: "Client visit Berlin", start: date(2026, 12, 29), end: date(2027, 1, 1), isAllDay: true, told: false) }
    var show: Conflict { Conflict(id: "s", kind: .familyEvent, title: "School show", date: date(2026, 12, 30, 18), handled: false) }
    var basket: Conflict { Conflict(id: "b", kind: .kidDuty, title: "Sam: basketball", date: date(2026, 12, 29, 16), handled: false) }
    var winter: Conflict { Conflict(id: "w", kind: .schoolHoliday, title: "During Kerstvakantie", date: date(2026, 12, 29), handled: false) }

    func testATripIsToldInTheLanguageOfThePhone() {
        XCTAssertEqual(Reach.Tongue.of(["en-BE", "nl-BE"]), .dutch)
        XCTAssertEqual(Reach.Tongue.of(["en-GB", "fr-BE"]), .english)

        XCTAssertEqual(Reach.word(about: berlin, clashes: [], in: .english, calendar: cal),
                       "I'm away for Client visit Berlin, Tuesday 29 December to Thursday 31 December. Does that work for you?")
        XCTAssertEqual(Reach.word(about: berlin, clashes: [], in: .dutch, calendar: cal),
                       "Ik ben weg voor Client visit Berlin, van dinsdag 29 december tot en met donderdag 31 december. Past dat voor jou?")

        // One clash is a sentence, more are a list. A holiday is named, and what is sorted is left out.
        XCTAssertEqual(Reach.word(about: berlin, clashes: [show, winter], in: .dutch, calendar: cal),
                       "Ik ben weg voor Client visit Berlin, van dinsdag 29 december tot en met donderdag 31 december. Dat is tijdens Kerstvakantie."
                       + " Dat valt samen met School show op woensdag 30 december. Kan jij dat opvangen, of zoeken we iets anders?")
        var sorted = show
        sorted.handled = true
        XCTAssertEqual(Reach.word(about: berlin, clashes: [basket, show, sorted], in: .english, calendar: cal),
                       "I'm away for Client visit Berlin, Tuesday 29 December to Thursday 31 December. It clashes with:\n"
                       + "- Sam, basketball (Tuesday 29 December)\n- School show (Wednesday 30 December)\nCan you take those, or shall we find something else?")

        // One day away is one day.
        let day = Trip(id: "d", title: "Fair", start: date(2027, 1, 12), end: date(2027, 1, 13), isAllDay: true, told: false)
        XCTAssertEqual(Reach.word(about: day, clashes: [], in: .english, calendar: cal), "I'm away for Fair, on Tuesday 12 January. Does that work for you?")
    }

    func testOneClashAsksOneThing() {
        XCTAssertEqual(Reach.word(about: basket, during: berlin, in: .dutch, calendar: cal),
                       "Ik ben weg op dinsdag 29 december (Client visit Berlin). Kan jij Sam, basketball dan doen, of vragen we iemand?")
        XCTAssertEqual(Reach.word(about: show, during: berlin, in: .english, calendar: cal),
                       "School show on Wednesday 30 December is while I'm away (Client visit Berlin). Are you fine going without me, or shall we move it?")
        XCTAssertEqual(Reach.word(about: winter, during: berlin, in: .english, calendar: cal),
                       "I'm away during Kerstvakantie (Client visit Berlin, Tuesday 29 December to Thursday 31 December). Shall we look at how to cover those days?")
    }

    func testTheQuestionForClaudeHoldsTheThingAndNoMore() {
        let matter = Reach.Matter(what: "A present for Lars", about: "Lars 40, in 6 days", kind: "present", today: date(2026, 12, 19, 9),
                                  country: "Belgium", kids: 2)
        // A present: the thing, what you want and the day. Where you live and the kids do not come into it.
        XCTAssertEqual(Reach.question(matter, calendar: cal), """
            The thing: A present for Lars (Lars 40, in 6 days).
            What I want: Help me pick a present. Ask who it is for and what they like, then give me a few ideas I can still get in time.

            Today is Saturday, 19 December 2026.

            Ask me first what you need to know, then help me get it done.
            """)
        // A holiday to plan: there the country and the number of kids matter. Never their names.
        let plan = Reach.question(Reach.Matter(what: "Plan Spring break", about: "it starts on 15 February", kind: "plan", today: date(2026, 12, 19, 9),
                                               country: "Belgium", kids: 2), calendar: cal)
        XCTAssertTrue(plan.contains("Today is Saturday, 19 December 2026. We live in Belgium. We have 2 kids."))
        XCTAssertTrue(Reach.question(Reach.Matter(what: "A babysitter", about: "Dinner, today", kind: "sitter", today: date(2026, 12, 19, 9), country: "Belgium", kids: 1), calendar: cal)
            .contains("Today is Saturday, 19 December 2026. We have one kid."))
    }

    func testOnlyWhatTouchesTheThingGoesAlong() {
        // What the phone's model picked goes along, three lines at most.
        let matter = Reach.Matter(what: "Plan Spring break", about: "it starts on 15 February", kind: "plan", today: date(2026, 12, 19, 9),
                                  around: ["Conference Lisbon (you leave on 16 February)", "Two", "Three", "Four"])
        let text = Reach.question(matter, calendar: cal)
        XCTAssertTrue(text.contains("Around it:\n- Conference Lisbon (you leave on 16 February)\n- Two\n- Three\n\nAsk me first"))
        XCTAssertFalse(text.contains("Four"))
        // A kind no rule knows asks for something all the same: in the words made for it, or else the usual ones.
        let plain = Reach.question(Reach.Matter(what: "Call the plumber", about: "tomorrow", kind: "model", today: date(2026, 12, 19)), calendar: cal)
        XCTAssertTrue(plain.contains("What I want: Help me get this done"))
        XCTAssertFalse(plain.contains("Around it:"))
        let made = Reach.question(Reach.Matter(what: "Call the plumber", about: "tomorrow", kind: "model", today: date(2026, 12, 19),
                                               want: "Help me find a plumber who can come this week."), calendar: cal)
        XCTAssertTrue(made.contains("What I want: Help me find a plumber who can come this week."))
        // A rule's own words stand, whatever was made beside them.
        let ruled = Reach.question(Reach.Matter(what: "Pack", about: "Camp, in 3 days", kind: "pack", today: date(2026, 12, 19), want: "Something else."), calendar: cal)
        XCTAssertTrue(ruled.contains("What I want: Make me a packing list for it."))
    }

    func testTheHolidayOfAClashHasNoWordInFront() {
        XCTAssertEqual(Reach.holiday(in: "During Winter break"), "Winter break")
        XCTAssertEqual(Reach.holiday(in: "School show"), "School show")
        Lang.pin("nl")
        defer { Lang.pin("en") }
        // In Dutch the word in front is one letter longer: nothing of it stays, and no space either.
        XCTAssertEqual(Reach.holiday(in: "Tijdens Kerstvakantie"), "Kerstvakantie")
        XCTAssertEqual(Reach.holiday(in: "During Winter break"), "Winter break")
    }

    func testTheLinksCarryTheWordsWhole() throws {
        let words = "Kan jij dat opvangen? 50% & meer\n- Sam, basketball #1"
        let claude = try XCTUnwrap(Reach.claude(words))
        XCTAssertTrue(claude.absoluteString.hasPrefix("https://claude.ai/new?q=Kan%20jij%20dat%20opvangen%3F%2050%25%20%26%20meer%0A-%20Sam%2C%20basketball%20%231"))
        XCTAssertEqual(URLComponents(url: claude, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, words)

        // A number is written many ways; WhatsApp wants digits with the country in front.
        XCTAssertEqual(Reach.number("+32 470 12 34 56"), "32470123456")
        XCTAssertEqual(Reach.number("0032 (0)470/12.34.56".replacingOccurrences(of: "(0)", with: "")), "32470123456")
        XCTAssertEqual(Reach.number("0470 12 34 56", home: Reach.home("be")), "32470123456")
        XCTAssertEqual(Reach.number("0612345678", home: Reach.home("NL")), "31612345678")
        XCTAssertEqual(Reach.number("Alex"), "")
        XCTAssertEqual(Reach.number("123"), "")
        // A number written the way it is at home, in a country MindBerries does not know: no guess is made.
        XCTAssertEqual(Reach.number("0470 12 34 56", home: Reach.home("XX")), "")

        XCTAssertEqual(Reach.whatsapp("Past dat?", to: "+32 470 12 34 56")?.absoluteString, "https://wa.me/32470123456?text=Past%20dat%3F")
        // Without a number WhatsApp asks which chat.
        XCTAssertEqual(Reach.whatsapp("Past dat?")?.absoluteString, "https://wa.me/?text=Past%20dat%3F")
    }

    func testAQuestionGoesToTheAssistantYouPicked() throws {
        let words = "Help me plan it: 50% & more"
        // Claude gets the question in the box. Nothing is sent.
        let claude = Reach.assistant("claude")
        XCTAssertEqual(claude.link(words), Reach.claude(words))
        XCTAssertEqual(claude.ask, "Ask Claude")
        XCTAssertEqual(claude.note, "The question is ready, you send it")
        // The others open on a new chat with nothing in the link: the question is copied, and you paste it.
        for id in ["chatgpt", "gemini", "copilot", "perplexity", "grok", "lechat"] {
            let it = Reach.assistant(id), link = try XCTUnwrap(it.link(words))
            XCTAssertEqual(it.id, id)
            XCTAssertEqual(link.scheme, "https")
            XCTAssertNil(link.query, "\(id) gets nothing in its link")
            XCTAssertFalse(link.absoluteString.contains("50"))
            XCTAssertEqual(it.note, "The question is copied, you paste it")
        }
        XCTAssertEqual(Reach.assistant("chatgpt").ask, "Ask ChatGPT")
        // Another one: the phone asks which app.
        XCTAssertNil(Reach.assistant("other").link(words))
        XCTAssertEqual(Reach.assistant("other").ask, "Ask an assistant")
        XCTAssertEqual(Reach.assistant("other").note, "Your phone asks which app")
        // One that is gone from the list falls back on the first.
        XCTAssertEqual(Reach.assistant("gone").id, "claude")
        XCTAssertEqual(Set(Reach.assistants.map(\.id)).count, Reach.assistants.count)
    }

    func testAFewWordsOpenInTheAppYouPicked() {
        let words = "Past dat? 50% & meer"
        XCTAssertEqual(Reach.messenger("whatsapp").link(words, to: "0470 12 34 56", home: "32")?.absoluteString,
                       "https://wa.me/32470123456?text=Past%20dat%3F%2050%25%20%26%20meer")
        // Messages takes the number as it is written, and the words after it.
        XCTAssertEqual(Reach.messenger("messages").link(words, to: "+32 470 12 34 56")?.absoluteString, "sms:+32470123456&body=Past%20dat%3F%2050%25%20%26%20meer")
        XCTAssertEqual(Reach.messenger("messages").link(words, to: "0470 12 34 56")?.absoluteString, "sms:0470123456&body=Past%20dat%3F%2050%25%20%26%20meer")
        XCTAssertEqual(Reach.messenger("messages").link("Hi")?.absoluteString, "sms:&body=Hi")
        // Telegram has no chat by number: you pick it there.
        XCTAssertEqual(Reach.messenger("telegram").link("Hi there", to: "+32 470 12 34 56")?.absoluteString, "tg://msg?text=Hi%20there")
        XCTAssertNil(Reach.messenger("other").link(words))
        XCTAssertEqual(Reach.messenger("gone").id, "whatsapp")
    }

    func testTheQuestionSaysWhereYouLiveWhenItMatters() {
        let matter = Reach.Matter(what: "Are the ID cards still valid?", about: "Summer, in 6 weeks", kind: "ids", today: date(2026, 12, 19, 9), country: "Portugal")
        let text = Reach.question(matter, calendar: cal)
        XCTAssertTrue(text.contains("Today is Saturday, 19 December 2026. We live in Portugal."))
        XCTAssertTrue(text.contains("renew our ID cards and passports"))
        XCTAssertFalse(text.contains("Belgium"))
        // For a present it does not matter.
        let present = Reach.question(Reach.Matter(what: "A present", about: "Party, in 2 days", kind: "present", today: date(2026, 12, 19, 9), country: "Portugal"), calendar: cal)
        XCTAssertFalse(present.contains("Portugal"))
    }

    func testAnOlderSaveHasNoNumber() throws {
        let old = #"{"settings":{"partnerName":"Alex"},"kidItems":[],"holidays":[],"tripStates":{}}"#
        let settings = try JSONDecoder().decode(Store.self, from: Data(old.utf8)).settings
        XCTAssertEqual(settings.partnerPhone, "")
        // What it used before there was a choice is what it keeps using.
        XCTAssertEqual(settings.assistant, "claude")
        XCTAssertEqual(settings.messenger, "whatsapp")
        XCTAssertEqual([settings.country, settings.schoolRegion, settings.schoolPlace], ["BE", "|BE-NL", "Flanders"])
        // A new one starts with nobody's name and no place, and keeps that when saved.
        let fresh = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(Settings()))
        XCTAssertEqual([fresh.partnerName, fresh.country, fresh.schoolRegion, fresh.schoolPlace], ["", "", "", ""])
    }
}
