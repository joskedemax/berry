# MindBerries

An iPhone app and widget that does the noticing for a few areas of family life,
so they stop living in one person's head.

It covers three things:

- **Work trips.** MindBerries reads your work calendar, picks out the trips, and checks
  each one against the family calendar, your own kid duties and the school
  holidays. Every trip stays on the radar until your partner knows about it and
  each clash has cover.
- **Kids schedule.** The weekly fixtures (school runs, sports, lessons) with who
  does each one. Yours show up on the widget and get a reminder 45 minutes before.
- **Holiday planning.** Each school holiday has a status and a lead time. MindBerries
  raises it when planning should start and keeps it there until it is booked or
  you decide to stay home.

Every little thing that still needs arranging hangs as a berry on the day to do
it. A tap on the ball says it is done. A tap on its words opens it as a dial
with a cord: turn to choose, pull to do it.

- **Ask Claude** opens the assistant with a question about that one thing,
  written and ready. You send it yourself. Claude is the first choice; ChatGPT,
  Gemini, Copilot, Perplexity, Grok and Le Chat can be picked instead.
- **Write to your partner** opens the messaging app with a draft about a trip or
  a clash. You send it yourself. WhatsApp, Messages or Telegram; MindBerries cannot
  read any of them.
- **Done** and **Not needed** settle it.

On a full day the string shows what fits, and one word opens the rest as a list.

The kids' week is kept per child. The coming year is a ring you turn, with the
school holidays of the country and place you pick on it, looked up at
openholidaysapi.org.

The manual, with pictures: [joskedemax.com/berry/guide](https://joskedemax.com/berry/guide/).
What MindBerries does with your data: [privacy](https://joskedemax.com/berry/privacy/).

## Build it

The app is called MindBerries on the phone. The project and its targets keep
their first name, Family Radar.

You need a Mac with Xcode 15 or newer and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://github.com/joskedemax/berry.git
cd berry
```

The code carries the name `com.joskedemax` in two files, and Apple gives such a
name to one account only. Put your own in its place: everywhere in `project.yml`,
and once in `Packages/RadarCore/Sources/RadarCore/Storage.swift`. Then:

```sh
brew install xcodegen
xcodegen generate
open FamilyRadar.xcodeproj
```

In Xcode:

1. Select the `FamilyRadar` target, open **Signing & Capabilities**, and choose your team.
   Do the same for `FamilyRadarWidget`.
2. Plug in your iPhone, select it as the run destination, and press Run.
3. On the phone, allow calendar access and notifications when asked.

With a free Apple account the app has to be reinstalled from Xcode every 7 days.
A paid developer account removes that limit.

To look around first without your calendars, tap **Example family** under the
first questions, or **Look around with an example family** at the end of Set up.
MindBerries is then filled with a family that is not yours, and nothing of it is kept.
**Leave the example** brings back what is yours. In the simulator the launch
argument `-demo` does the same.

MindBerries speaks English and Dutch: Dutch when it stands before English in the
languages of the phone. Every Dutch word is in
`Packages/RadarCore/Sources/RadarCore/Dutch.swift`, and a test fails when a text
in the code has none. MindBerries began with one family in Flanders, so the rules read
event titles in Dutch and English.

It is for the iPhone only, folding ones included.

MindBerries is free. At the end of Set up it can show a line to thank its maker with a gift (`App/Thanks.swift`).
That line only shows when the App Store has those gifts for the app, so a build of your own never shows it.

## First use

1. **The first questions.** The first time MindBerries opens, the string holds six
   questions: your calendars, who you plan with, how you write to them, where
   questions go, the school holidays of where you live, and reminders. Each one
   can be changed later under **Set up**.
2. **Kids**: add each child, then their hobbies, with when each ends and who
   brings and picks up.
3. **Holidays**: the school holidays are on the ring already. Turn to one and make
   it a plan, or add a holiday of your own on an empty stretch.
4. **Trips**: check that the detected trips are right. Mark day trips by hand, or
   add a word to the trip words under Set up.
5. Add the **MindBerries** widget to the Home Screen or Lock Screen.

## How it is put together

| Part | What it holds |
| --- | --- |
| `Packages/RadarCore` | All the logic, with no Apple UI frameworks: trip detection, clash checking, holiday look-ahead, widget snapshot, reminder planning. Has unit tests. |
| `App` | The SwiftUI app. Reads calendars through EventKit and never writes to them. |
| `Widget` | The WidgetKit extension. Reads a two-week snapshot the app saves in the shared app group. |

Run the logic tests with `swift test` inside `Packages/RadarCore`. Everything
else is checked with `tools/test.sh`: the logic, every flow of the app on a
phone held tall and on an open folding phone, and the touch tests. What each
part covers, and what no test sees, is in [docs/testing.md](docs/testing.md).

Reminders and the widget are refreshed whenever the app is opened or the
calendar changes while it is open. Everything stays on the phone, except two
things: the look-up of school holidays, which sends a country and a stretch of
time and nothing about you, and what you send yourself. A question to an
assistant or a draft in a messaging app leaves only when you pull the cord and
then send it there.

## License

MIT, see [LICENSE](LICENSE). The two fonts in `App/Fonts`, Bricolage Grotesque
and DM Mono, come under the SIL Open Font License; their license texts are in
the same folder.
