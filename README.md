<p align="center"><img src="ios/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="MatFamily" width="96"></p>

# MatFamilyMobile

The mobile apps of [MatFamily](https://github.com/Real-TTX/MatFamily): **`ios/`** – native SwiftUI for iPhone and iPad – and `android/` (later).
The shared Swift package is [MatKit](https://github.com/Real-TTX/MatKit).

## Varianten

| | Repo |
|---|---|
| Web (Server, PWA) – das Haupt-Repo | [MatFamily](https://github.com/Real-TTX/MatFamily) |
| Windows, macOS, Linux | [MatFamilyDesktop](https://github.com/Real-TTX/MatFamilyDesktop) |
| iOS, später Android | **MatFamilyMobile** (dieses Repo: `ios/`, `android/`) |

## MatFamily for iOS

The calendar, lists and photos of your family on iOS 17 and later, in German and English. It needs an account at a MatCloud with MatFamily, or a MatFamily of your own (`/api/apps/v1`).

| | |
|---|---|
| **Today** | what is planned, what is there to eat, which tasks are due, the latest from the board |
| **Calendar** | a month with its days; events with members, a series, a reminder, private ones |
| **Lists** | shopping by the sections of the shop, tasks with a day and a person; checking off works without a network |
| **Meals and recipes** | the week, recipes scaled to the servings, what is missing goes to the shopping list |
| **Board** | posts with photos, hearts and comments |
| **Family** | the people and their roles, invitations, the calendar subscription; several circles |
| **Widgets** | today and the shopping list, checked off right there |
| **iPad** | a sidebar instead of the tabs; a narrow window looks like the iPhone |

| Today | Calendar | Recipe | Board |
|---|---|---|---|
| ![Today](docs/images/iphone-today.png) | ![Calendar](docs/images/iphone-calendar.png) | ![Recipe](docs/images/iphone-recipe.png) | ![Board](docs/images/iphone-board.png) |

![The calendar on the iPad](docs/images/ipad-calendar.png)

The sign-in happens in the browser, the app never sees the password. Reminders come from the iPhone itself; there are no push messages in this version.

## Building

It needs a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen); there is no `.xcodeproj` in the repository. In `ios/`:

```bash
scripts/build.sh run           # on the Mac: builds and starts the app in the simulator
scripts/build.sh test          # the unit tests
scripts/mac.sh test            # the same from the PC, on the Mac mini
scripts/mac.sh screenshots     # walks through every screen and keeps pictures
```

The tests and the pictures need no server: the DEBUG build has a family in memory. How the code is laid out is in [CLAUDE.md](CLAUDE.md), how a build gets to
TestFlight in [docs/RELEASE.md](docs/RELEASE.md).
