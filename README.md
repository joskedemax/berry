# Berry

An iPhone app and widget that does the noticing for a few areas of family life,
so they stop living in one person's head.

It covers three things:

- **Work trips.** Berry reads your work calendar, picks out the trips, and checks
  each one against the family calendar, your own kid duties and the school
  holidays. Every trip stays on the radar until your partner knows about it and
  each clash has cover.
- **Kids schedule.** The weekly fixtures (school runs, sports, lessons) with who
  does each one. Yours show up on the widget and get a reminder 45 minutes before.
- **Holiday planning.** Each school holiday has a status and a lead time. Berry
  raises it when planning should start and keeps it there until it is booked or
  you decide to stay home.

Every little thing that still needs arranging hangs as a berry on the day to do
it. A tap on the ball says it is done. A tap on its words opens it:

- **Ask Claude** opens the Claude app with a question about that one thing,
  written and ready. You send it yourself.
- **Write to your partner** opens WhatsApp with a draft about a trip or a clash.
  You send it yourself. Berry cannot read WhatsApp.
- **Done** and **Not needed** settle it.

On a full day the string shows what fits, and one word opens the rest as a list.

## Build it

The app is called Berry on the phone. The project and its targets keep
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

To look around first without your calendars, start the app with the launch
argument `-demo` (Product, Scheme, Edit Scheme, Run, Arguments). It shows an
example family, and nothing of it is saved. This works in the simulator too.

Berry was made for one family in Flanders: the school holidays are the Flemish
ones, and the rules read event titles in Dutch and English.

## First use

1. **Settings**: tick your work calendars and your family calendars. Give your
   partner's name, and their WhatsApp number if a draft should open in their chat.
2. **Kids**: add the weekly fixtures and set who does each one.
3. **Holidays**: add the school holidays for the coming year. Long all-day events
   from the family calendar are offered as suggestions.
4. **Trips**: check that the detected trips are right. Mark day trips by hand, or
   add a word to the trip keywords in Settings.
5. Add the **Berry** widget to the Home Screen or Lock Screen.

## How it is put together

| Part | What it holds |
| --- | --- |
| `Packages/RadarCore` | All the logic, with no Apple UI frameworks: trip detection, clash checking, holiday look-ahead, widget snapshot, reminder planning. Has unit tests. |
| `App` | The SwiftUI app. Reads calendars through EventKit and never writes to them. |
| `Widget` | The WidgetKit extension. Reads a two-week snapshot the app saves in the shared app group. |

Run the logic tests with `swift test` inside `Packages/RadarCore`.

Reminders and the widget are refreshed whenever the app is opened or the
calendar changes while it is open. Everything stays on the phone, except what
you send yourself: a question to Claude or a draft in WhatsApp leaves only when
you tap it and then send it there.

## License

MIT, see [LICENSE](LICENSE). The two fonts in `App/Fonts`, Bricolage Grotesque
and DM Mono, come under the SIL Open Font License; their license texts are in
the same folder.
