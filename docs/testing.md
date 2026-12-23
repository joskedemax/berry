# How MindBerries is checked

One command runs everything:

```
tools/test.sh
```

It takes about half an hour. Parts of it: `tools/test.sh core`, `tools/test.sh flows`, `tools/test.sh flows open`,
`tools/test.sh touch`, `tools/test.sh one testChildren`. What was printed is kept in `build/test-*.log`.

Nothing is ready to go on a phone before `tools/test.sh` says `all passed`, and before the pictures of what
changed were looked at.

## The three layers

| Layer | Where | What it is for | Runs on |
|---|---|---|---|
| Logic | `Packages/RadarCore/Tests` | What counts as a trip, what clashes, what the year holds, what goes out to another app, that an older save still opens, that every text in the code has its Dutch. | The Mac, in seconds |
| Flows | `UITests/FlowTests.swift` | Every flow from start to end the way somebody goes through it: tap, write, change, take away. | iPhone 17 held tall **and** the open iPhone Duo |
| Touch | `UITests/TouchTests.swift` | How things feel and look: pulls, throws, slides, turns, and a picture after each step. | iPhone 17 |

The flows are the ones that have to hold. They find each thing by what it says and touch it where it says it is,
so the same test runs on one page and on two. They write with the keyboard on the screen, and check that the
line that is written in is still there and stands above the keyboard. They save a picture of every step in
`/tmp/radar-flows/tall` and `/tmp/radar-flows/open`.

The touch tests know where things stand on one phone. They are for movement, not for whether a flow works.

Two more are not part of the everyday run. `UITests/HomeScreenTests.swift` puts the widgets on the simulator's Home
Screen. `UITests/StoreTests.swift` gives a gift with the simulator playing the App Store
(`UITests/Thanks.storekit`): the three gifts load, one is bought, the line says thank you, and the store counts one
purchase. Run it by name: `xcodebuild … -only-testing:FamilyRadarUITests/StoreTests test`. The real App Store is
not in any test.

No test sees the reading of the calendar while the app is away: only an iPhone wakes an app for that, and the
simulator refuses the request. `-wake YES` runs by hand, once, what the phone would run, prints what came of it and
what the phone answered to the request, and stops: `xcrun simctl launch --console <simulator>
com.joskedemax.mindberries -wake YES`. Without a set-up app or without the calendar it says `left as it was`.

What leaves the app is read, not tapped: `-demo -reach /tmp/reach.txt` writes down, for every berry that hangs, the
words for your partner and the question for the assistant as they would go out, and which things of the same
occasion the phone's model is offered to pick from. The simulator's model says it is there and fails on every
answer, so the report shows the question as it goes without it, and at the end why the model gave none.

## The flows

Each one runs on both layouts, unless it says so.

| Place | Test | What somebody does |
|---|---|---|
| Menu | `testMenuGoesEverywhere` | Out by the sun at the side, in by a stop on the string: all five places, then light and dark. |
| Radar | `testRadarBerryDoneAndBack` | A berry is done with a tap. A tap on the ring it leaves takes that back. |
| | `testRadarOpenBerry` | The words of a berry open it. The dial turns to Done, the cord does it. Another one is opened and put away by a tap beside the dial. |
| | `testRadarLaunchOut` | The cord is pulled on what goes to another app (kept shut with `-dry`): the string is back under the sun. |
| | `testRadarMoves` | The sun goes a stop on and back. The ring looks further. |
| | `testRadarOpensWhatIsPlanned` | A hobby of today opens in the week of the kids, without the keyboard. Done brings you back to the day. |
| | `testRadarFullDay` | More planned than fits: the number opens the whole day, a word goes back. Skipped where everything fits. |
| Trips | `testTripToldAndSorted` | A trip is opened, told, a clash ticked, word sent by the sheet, then it is not a trip, then a trip again. |
| | `testTripSecondTapOpens` | One tap brings the sun to a trip, the second opens it. On one page the cord goes back. |
| Kids | `testKidsAddOnADay` | A free day, a tap, a name with the keyboard, done: it hangs in the week. Nothing says Gone. |
| | `testKidsUnnamedIsNotKept` | Add a hobby, leave it without a name: it stays open while the keyboard is up, and is not kept. |
| | `testKidsChangeAHobby` | Another day, someone else brings, goes on in holidays, the end dragged an hour on, then no end time. |
| | `testKidsTakeAHobbyAway` | Taken away: gone from the week, nothing stays open on it. |
| | `testChildren` | The other child, a new one with a name, another name for them, and away again. |
| Holidays | `testHolidayAddNameRemove` | An empty stretch: added, the way to take it away is in sight, named with the keyboard, taken away. |
| | `testHolidaySettle` | Booked, Home, Open: the words and the ring follow, and the ring stays on this holiday. |
| | `testHolidayPlanASchoolHoliday` | A tap on a school holiday on the ring turns the ring to it. Made yours, and given back. |
| | `testHolidayDatesAndNotes` | A day longer, another month (the ring goes with it), a note written, done. Then removed. |
| | `testHolidayTurnedAwayWhileOpen` | Two pages only: open on the right, the ring on the left turned to another holiday, the right page lets go and says the other one. |
| Set up | `testSetupWrite` | Another name for your partner, another trip word, a number. |
| | `testSetupPicks` | Another messaging app, another assistant, no reminders, a trip urgent a day later, a rule less, no school holidays. |
| | `testSetupAsksAgain` | The first questions again, and left for later. |
| First run | `testFirstRunAnswered` | Every question with its dial and cord: calendars and which ones, a partner and their name, the apps, school, reminders. Then the day. |
| | `testFirstRunLater` | Nothing has to be answered. |
| | `testExampleFamily` | From the first questions into the example family, its day on the string, and out again under Set up. |
| Set up | `testThanks` | A demo launch has no line for a gift. With three example gifts (`-thanks YES`) the line stands at the end of Set up, and a tap on one says thank you and marks it. |

## How a test finds something that is drawn

Most of MindBerries is drawn: a string, a ring, a dial. A drawing has no parts a test, or VoiceOver, could find.
So every drawn control lays `JosParts` over itself: one part for each thing, where it is drawn, with what it
says and what it stands on. A part takes no touch: a tap at its place goes through to the drawing, which is
what a finger does too.

`tools/test.sh one testTree` writes down what every screen holds, and where, in
`/tmp/radar-flows/<tall or open>/tree-<screen>.txt`. Read that when a test cannot find something.

## When something is added or changed

1. A new flow, or a new step in one, gets a flow test. It has to pass on both layouts.
2. A new drawn control gets parts, or the flow tests cannot reach it and VoiceOver cannot either.
3. Anything that is written in is tested with `write`, which wants the keyboard up and the line above it.
4. Something that was reported broken gets a test that fails before the fix.
5. The pictures of the changed screens are looked at, tall and open, light and dark.

## What these tests do not see

The simulators run on the examples (`-demo`), so this is checked by hand on the phone before a release:

- Your own calendars: the phone asks once, the trips and the family's plans are found.
- Reminders: the phone asks once, and one arrives.
- Out to another app and back: a draft in the messaging app, a question in the assistant.
- The school holidays of where you live, which are asked on the web, and a school calendar from a PDF.
- The widget on the Home Screen and the face for the stand.
- The Duo folded, half open, and turned: the simulator only checks it lying open.
- How it feels in the hand: the dial, the pulls, the sound of the clicks.

In the simulator the keyboard may leave the screen as soon as a test starts to type. So the check that a line
holds with the keyboard up, and its picture (`keys-…`), are taken just before the first letter.
