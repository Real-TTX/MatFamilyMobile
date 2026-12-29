# CLAUDE.md

Guidance for working in this repository. Keep it in sync with the code. The commands and the paths of code below are relative to `ios/` (`cd ios`); `docs/` is at the
root of the repository.

## What this is

MatFamily for iOS (native SwiftUI, iOS 17+, iPhone and iPad) in `ios/` – the phone and tablet app of [MatFamily](https://github.com/Real-TTX/MatFamily); `android/` is a placeholder.
It has no backend of its own. Bundle `info.schmoldt.matfamily`, device client `matfamily-ios`, app group `group.info.schmoldt.matfamily`, extension
`info.schmoldt.matfamily.widgets`.
Shared code is the Swift package **MatKit** ([github.com/Real-TTX/MatKit](https://github.com/Real-TTX/MatKit)), taken by its tag in `project.yml`;
`MATKIT_LOCAL=1 scripts/mac.sh …` builds with the checkout beside this repository instead.

## The interface

Everything goes over `/api/apps/v1` of MatFamily (there: `docs/APP-API.md`), with the key of the device as a Bearer token. In MatCloud (`Host.cloud`) the same calls are at `/api/v1/family`
and the sign-in is MatCloud's own; `FamilyClient` is the only place that knows the difference. `LiveTests` take both (`MATFAMILY_HOST=cloud`).

- **The app in the store is older or newer than the server.** An unknown word or field breaks nothing (`Role`, `ListKind`, `MealKind` fall back), a missing field is optional.
- **The server decides who may do what.** `Role.canEdit` and `isAdmin` hide the buttons; the server refuses anyway. A refusal comes with a sentence, which is shown as it is and is no
  failure of the connection.
- **Days are days** (`Day`, `ClockTime`), never a `Date`: an event at 17:00 stays there in every zone. A series is a `Rule`; one with a part this app does not know is shown and not changed.
- `FakeFamily` answers as the real one does, filled with answers recorded from a real server (`scripts/record-demo.mjs`, its days moved to today). Change it together with the interface.

## Map

| Where | What |
|---|---|
| `Shared/API` | `FamilyClient` (every question, the sign-in, `live`), the models, `Day`, `Rule` |
| `Shared/Kept.swift` | every answer as a file in the app group: the next start, offline, the widgets |
| `Shared/Outbox.swift` | what was checked off or written down without a network, laid over the list until it is sent |
| `Shared/Connection.swift` | the connections: names and addresses in the defaults, the key of each in the keychain |
| `WidgetShared` | code of the app and its widgets: `WidgetAccess` (what is handed over, the links of a tap), `FamilyBoard` (what the widgets show), the views, `Format` |
| `Widgets` | the extension: "Today" and "Shopping" |
| `Shared/Debug` | the family in memory (`FakeFamily` behind `FakeServer`, chosen by `Demo`); DEBUG only |
| `App/FamilyApp.swift` | `AppModel`: the connections, the one shown, the tab, the pages opened on each |
| `App/FamilyStore.swift` | one MatFamily with what it said last |
| `App/PhotoStore.swift` | the photos, small ones kept; what is uploaded is made smaller first |
| `App/Reminders.swift` | the notifications of the next three weeks, planned on the device |
| `App/Views` | `MainView` (tabs or sidebar), one file per area, `Pieces` (rows, fields, forms), `Bars` |

## How it behaves

- **First what is kept, then the server.** While the app is open it listens to `live` and asks again when somebody changed something; every two minutes otherwise.
- **Only lists work without a network** (check off, write down). Everything else says that the server cannot be reached.
- **Reminders** concern the person: events with them or for everybody, tasks of theirs or of nobody. iOS takes 64 per app, so the nearest ones are planned, again with every start and change.
- **iPad**: `@WideLayout` of MatKit decides between sidebar and tabs. A page that is left empties its path on the way out: `MainView` takes a path only from the page that is shown.
- **The bar of an area** is `areaBar()`: a large title on the iPhone, always a small one beside the sidebar. There the bar keeps the height of the area before; a large title next to small
  ones covered the beginning of the calendar. `IPadScreenshotTests` checks that every area begins below its bar. Everything pushed and every sheet has `solidBar()`.

## The widgets

- They show the circle shown in the app and **ask the server themselves**, every 20 minutes, at the end of an event, at midnight and when the app was left. The app hands over the connection
  (app group) and a copy of the key (keychain of the group); a connection that goes takes both along.
- `MATFAMILY_WIDGET_GALLERY=1` (DEBUG) shows them in the app. A new text of `WidgetShared` goes into both tables.

## Texts

The key is the English text, the German one is in `Resources/de.lproj`, with the words of the web app. One short sentence that says what to do, and a button; no paragraphs that explain.
After a change:

```bash
node scripts/check-strings.mjs     # every text has its German
node scripts/device-strings.mjs    # texts that name the iPhone say "iPad" there
```

The top of the settings shows logo, name and version (`MatAppHeader`), as in every app of the family. "MatFamily iOS" stands under About only.

## Tests

```bash
scripts/mac.sh test                                            # unit tests on the Mac mini
scripts/mac.sh screenshots                                     # the tour of the iPhone, pictures in build/screenshots
SCREENSHOT_CLASS=LayoutTests scripts/mac.sh screenshots        # no two buttons over one another, usual and large letters
SCREENSHOT_CLASS=IPadScreenshotTests SIM_UDID=<an iPad> scripts/mac.sh screenshots
```

- `LiveTests` read and change a real TEST MatFamily (`MATFAMILY_SERVER`, `MATFAMILY_TOKEN`, for `live` also `MATFAMILY_OTHER_TOKEN`); without them they are skipped. Run them after every
  change of the interface.
- The others run against the family in memory (`MATFAMILY_DEMO=1|none|two|guest|nocircle|empty|offline|signedout`). Every `MATFAMILY_*` variable stands inside `#if DEBUG`;
  `scripts/check-release.sh` watches over it.
- **The Mac mini carries two simulators at a time**, everybody's included: look first who else tests there.
- CI (`.github/workflows/ios.yml`) runs by hand on the Mac mini and for pull requests at GitHub. A push starts nothing.

## Git

Commit under the user's name only, never a Claude/Anthropic co-author trailer or a "generated with" line. Branches `main` and `dev`.

## Releasing

`docs/RELEASE.md`. Uploads to TestFlight and everything in the App Store only on the owner's word.
