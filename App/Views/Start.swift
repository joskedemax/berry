import RadarCore
import SwiftUI

// MARK: The first run: a few questions on the string, each opened like a berry

/// One question of the first run. It opens in the same dial as a berry, and a pull on the cord answers it.
struct StartStep: Identifiable {
    let id: String
    let name: String
    /// What it is for, until it is answered.
    let about: String
    let choices: [Launch]
}

/// Before the string is yours it holds a few questions. Each one answered becomes a ring with what you
/// picked; after the last one the day hangs there. Nothing has to be answered: "Later" starts with what is usual.
struct StartPlace: View {
    var insets = EdgeInsets()
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var sky: Sky
    @EnvironmentObject private var keys: Keyboard
    @Environment(\.accessibilityReduceMotion) private var still
    /// The question that is opened, in place of the string.
    @State private var taken: String?
    /// The question that asks for something more, under its row: a name, which calendars, where you live.
    @State private var more: String?
    @State private var name = ""

    private var settings: RadarCore.Settings { model.store.settings }

    private var steps: [StartStep] {
        /// A dial of names: each gets its own hour of the sunset.
        func each(_ all: [(key: String, name: String, note: String)]) -> [Launch] {
            all.enumerated().map { i, one in
                Launch(kind: .done, name: one.name, note: one.note, key: one.key, tint: 0.5 + 3 * Double(i) / Double(max(1, all.count - 1)))
            }
        }
        var list = [
            StartStep(id: "calendar", name: tr("Your calendars"), about: tr("MindBerries reads them, it never writes"), choices: [
                Launch(kind: .done, name: tr("Let MindBerries read"), note: tr("Your phone asks you once")),
                Launch(kind: .skip, name: tr("Not now"), note: tr("The string stays empty until you do")),
            ]),
            StartStep(id: "partner", name: tr("Who you plan with"), about: tr("Trips get told, pickups get shared"), choices: [
                Launch(kind: .done, name: tr("A partner"), note: tr("Their name comes next")),
                Launch(kind: .skip, name: tr("Just me"), note: tr("Nothing to tell, nothing to send")),
            ]),
        ]
        if !settings.solo {
            list.append(StartStep(id: "writes", name: tr("How you write to them"), about: tr("A draft opens there, you send it"),
                                  choices: each(Reach.messengers.map { ($0.id, $0.name, $0.note) })))
        }
        list.append(StartStep(id: "asks", name: tr("Where questions go"), about: tr("An assistant gets what MindBerries knows"), choices: each(Reach.assistants.map {
            ($0.id, $0.name, $0.carries ? tr("Question ready, you send it") : $0.opens ? tr("Question copied, you paste it") : tr("Your phone asks which app"))
        })))
        list.append(StartStep(id: "school", name: tr("School holidays"), about: tr("So MindBerries knows when school is out"), choices: [
            Launch(kind: .done, name: tr("Pick where"), note: tr("A country, then a place")),
            Launch(kind: .skip, name: tr("No school"), note: tr("MindBerries leaves them out")),
        ]))
        list.append(StartStep(id: "remind", name: tr("Reminders"), about: tr("A word when something needs you"), choices: [
            Launch(kind: .done, name: tr("Remind me"), note: tr("Your phone asks you once")),
            Launch(kind: .skip, name: tr("Stay quiet"), note: tr("You look when you want")),
        ]))
        return list
    }

    private func answered(_ id: String) -> Bool { settings.answered.contains(id) }

    private var left: Int { steps.filter { !answered($0.id) }.count }

    /// What was picked, in a few words.
    private func said(_ id: String) -> String {
        switch id {
        case "calendar":
            let n = settings.workCalendarIDs.union(settings.familyCalendarIDs).count
            return !model.hasCalendarAccess ? tr("Not read yet") : n == 0 ? tr("None picked yet") : n == 1 ? tr("Reads 1 calendar") : tr("Reads {1} calendars", n)
        case "partner":
            let name = settings.partnerName.trimmingCharacters(in: .whitespaces)
            return settings.solo ? tr("Just you") : name.isEmpty ? tr("A partner") : tr("With {1}", name)
        case "writes":
            return settings.messenger == "other" ? tr("Your phone asks which app") : tr("Words go by {1}", Reach.messenger(settings.messenger).name)
        case "asks":
            return settings.assistant == "other" ? tr("Your phone asks which app") : tr("Questions go to {1}", Reach.assistant(settings.assistant).name)
        case "school":
            return !settings.schoolHolidays ? tr("No school holidays") : settings.schoolPlace.isEmpty ? tr("Not picked yet") : settings.schoolPlace
        default:
            return settings.notificationsEnabled ? tr("MindBerries reminds you") : tr("MindBerries stays quiet")
        }
    }

    /// Where the dial stands when a question opens: on what was picked before.
    private func first(_ step: StartStep) -> Int {
        switch step.id {
        case "writes": return Reach.messengers.firstIndex { $0.id == settings.messenger } ?? 0
        case "asks": return Reach.assistants.firstIndex { $0.id == settings.assistant } ?? 0
        default: return 0
        }
    }

    private var count: String {
        let all = steps.count, left = left
        if left == all { return tr("A few things first, then it runs by itself") }
        if left == 0 { return tr("That is all") }
        return tr("{1} to go", ["", tr("One"), tr("Two"), tr("Three"), tr("Four"), tr("Five"), tr("Six")][min(left, 6)])
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 600, short = geo.size.height < 712
            let gutter = (wide ? Jos.s6 : Jos.s4) + insets.leading, clear = 48 + insets.trailing
            let steps = steps, open = steps.first { $0.id == taken }
            VStack(alignment: .leading, spacing: 0) {
                if let open {
                    // One question, opened, in place of everything: the same dial and cord as a berry.
                    Launcher(what: open.name, about: open.about, choices: open.choices, start: first(open),
                             gutter: gutter, clear: clear, bottom: insets.bottom, wide: wide,
                             fire: { choice, _ in answer(open, choice) }, close: shut)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, short ? Jos.s3 : Jos.s4)
                        .id(open.id)
                        .transition(.opacity)
                } else {
                    let loud = short ? 48.0 : 64.0
                    VStack(alignment: .leading, spacing: Jos.s2) {
                        Fact("MindBerries")
                        Text(tr("Start")).font(Jos.font(loud)).tracking(-0.055 * loud).foregroundStyle(sky.lit ? Jos.nightInk : Jos.ink)
                            .accessibilityAddTraits(.isHeader)
                        Fact(count)
                    }
                    .padding(.leading, gutter).padding(.trailing, clear)
                    .padding(.top, (short ? Jos.s3 : Jos.s4) + (short ? Jos.s3 : Jos.s2))
                    ScrollViewReader { page in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                rows(steps)
                                if left > 0 {
                                    // Not now, or first a look at how it is with a family that is not yours.
                                    HStack(spacing: Jos.s4) {
                                        JosWord(tr("Later")) { finish() }
                                        JosWord(tr("Example family")) { model.lookAround(true) }
                                    }
                                    .padding(.leading, 44).padding(.top, Jos.s4)
                                }
                            }
                            .padding(.leading, gutter).padding(.trailing, clear)
                            .padding(.top, Jos.s4).padding(.bottom, Jos.s7)
                            .frame(maxWidth: wide ? 560 : .infinity, alignment: .leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .scrollIndicators(.hidden)
                        .scrollDismissesKeyboard(.interactively)
                        .onChange(of: more) { _, now in
                            guard let now else { return }
                            // The question comes to the top, with what it asks next under it: above the keyboard.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { withAnimation(.easeOut(duration: 0.3)) { page.scrollTo(now, anchor: .top) } }
                        }
                    }
                    // What scrolls stays clear of the words on top.
                    .padding(.top, Jos.s3)
                    .padding(.bottom, keys.height)
                    .transition(.opacity)
                }
            }
            .padding(.top, insets.top)
        }
        .onChange(of: settings.schoolPlace) { _, place in
            // A place was picked: that was the question.
            if more == "school", !place.isEmpty { settle("school") }
        }
        .onAppear {
            // `-step asks` starts with that question opened, `-more partner` with what it asks next, for a picture.
            if let step = UserDefaults.standard.string(forKey: "step") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { taken = step } }
            if let step = UserDefaults.standard.string(forKey: "more") {
                if step == "calendar" { Task { await model.allowCalendars(); more = step } } else { more = step }
            }
        }
    }

    // MARK: The string

    private func rows(_ steps: [StartStep]) -> some View {
        let next = steps.first { !answered($0.id) }?.id
        return ForEach(Array(steps.enumerated()), id: \.element.id) { n, step in
            let done = answered(step.id), words = done ? said(step.id) : step.about
            VStack(alignment: .leading, spacing: 0) {
                Button { tap(step) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Words(step.name, quiet: done && more != step.id).lineLimit(1).minimumScaleFactor(0.8)
                        Fact(words)
                    }
                    .padding(.top, 4).padding(.bottom, 10)
                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(step.name), \(words)")
                if more == step.id {
                    follow(step.id).padding(.top, Jos.s2).padding(.bottom, Jos.s5)
                        .transition(.asymmetric(insertion: .offset(y: 16).combined(with: .opacity), removal: .opacity))
                }
            }
            .id(step.id)
            // The sun is on the one you are at. Answered, it is a ring.
            .modifier(OnString(kind: more == step.id || (more == nil && step.id == next) ? .sun : done ? .ring : .ball,
                               centre: 19, last: n == steps.count - 1))
        }
    }

    /// What a question asks after its answer.
    @ViewBuilder
    private func follow(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: Jos.s4) {
            switch id {
            case "partner":
                JosWrite(name: tr("Their name"), text: $name, size: 32, fresh: true, onDone: named)
                JosWord(tr("Done"), on: true) { named() }
            case "calendar":
                if model.calendars.isEmpty {
                    Speck(tr("None"))
                } else {
                    VStack(alignment: .leading, spacing: Jos.s2) { Fact(tr("Where your work trips are")); ticks(tr("Work calendars"), \.workCalendarIDs) }
                    VStack(alignment: .leading, spacing: Jos.s2) { Fact(tr("Where the family's plans are")); ticks(tr("Family calendars"), \.familyCalendarIDs) }
                }
                JosWord(tr("Done"), on: true) { settle("calendar") }
            default:
                SchoolPicker(start: true)
                JosWord(settings.schoolPlace.isEmpty ? tr("Not now") : tr("Done"), on: !settings.schoolPlace.isEmpty) { settle("school") }
            }
        }
    }

    private func ticks(_ name: String, _ chosen: WritableKeyPath<RadarCore.Settings, Set<String>>) -> some View {
        JosTicks(name: name, items: model.calendars.map {
            JosTick(id: $0.id, text: $0.title, note: $0.source, done: settings[keyPath: chosen].contains($0.id))
        }) { tick, done in
            if done { model.store.settings[keyPath: chosen].insert(tick.id) } else { model.store.settings[keyPath: chosen].remove(tick.id) }
        }
    }

    // MARK: What happens

    private func tap(_ step: StartStep) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        // A second tap on the one that asks for more puts that away.
        if more == step.id { return withAnimation(spring) { more = nil } }
        more = nil
        withAnimation(still ? nil : .easeOut(duration: 0.25)) { taken = step.id }
    }

    private var spring: Animation? { still ? nil : .interpolatingSpring(stiffness: 120, damping: 14) }

    /// The opened question is put away unanswered, and the sky goes with it.
    private func shut() {
        withAnimation(still ? nil : .easeOut(duration: 0.25)) { taken = nil }
        sky.rest(0.15)
    }

    /// The cord was pulled on this answer.
    private func answer(_ step: StartStep, _ choice: Launch) {
        withAnimation(still ? nil : .easeOut(duration: 0.25)) { taken = nil }
        sky.rest()
        let yes = choice.kind == .done
        switch step.id {
        case "calendar":
            guard yes else { break }
            // The phone asks. Read, the next question is which ones.
            Task {
                await model.allowCalendars()
                if model.hasCalendarAccess, !model.calendars.isEmpty { withAnimation(spring) { more = "calendar" } } else { settle("calendar") }
            }
            return
        case "partner":
            model.store.settings.alone = !yes
            guard yes else { model.store.settings.partnerName = ""; break }
            name = settings.partnerName
            return withAnimation(spring) { more = "partner" }
        case "writes":
            model.store.settings.messenger = choice.key
        case "asks":
            model.store.settings.assistant = choice.key
        case "school":
            guard yes else { model.store.settings.schoolHolidays = false; break }
            model.store.settings.schoolHolidays = true
            return withAnimation(spring) { more = "school" }
        default:
            guard yes else { model.store.settings.notificationsEnabled = false; break }
            Task { await model.allowReminders(); settle("remind") }
            return
        }
        settle(step.id)
    }

    private func named() {
        model.store.settings.partnerName = name.trimmingCharacters(in: .whitespaces)
        settle("partner")
    }

    /// Answered: it becomes a ring. After the last one the string is yours.
    private func settle(_ id: String) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(spring) {
            more = nil
            if !answered(id) { model.store.settings.answered.append(id) }
        }
        guard left == 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (still ? 0.4 : 1.5)) {
            guard left == 0, more == nil, taken == nil else { return }
            finish()
        }
    }

    private func finish() {
        sky.rest(0.15)
        withAnimation(still ? nil : .easeInOut(duration: 0.5)) { model.begin() }
    }
}
