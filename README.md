# Hereabouts

Hereabouts remembers where you put things, who borrowed them and what to pack for a trip. You keep your notebook on your iPhone or iPad. When you open the app with automatic backups enabled, Hereabouts checks whether a weekly backup is due. It saves the copy to your iCloud Drive if available, or on your device.

There are no accounts, analytics or ads. When you use Send feedback, you send your name, message, optional email address, language, app version and system version to support through `Server/feedback`. Hereabouts sends no notebook data with your feedback.

The Xcode project and folders still use the working name Localiser. The bundle identifier is `dev.hereabouts.app`.

## Build

The project is generated from `project.yml` with XcodeGen. There are no third-party dependencies.

```sh
xcodegen generate
xcodebuild -project Localiser.xcodeproj -scheme Localiser -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Run the logic tests with `test -only-testing:LocaliserTests` and the UI tests with `test -only-testing:LocaliserUITests`.

The app is `Localiser`, and it has two extensions. `HereaboutsControls` holds the Control Center and Lock Screen button, "Put something away"; it only opens the app. `HereaboutsWidget` holds the "Find and say where" and "Lent out" widgets, and reads the notebook through the App Group set by `HEREABOUTS_APP_GROUP` in `project.yml`.

A build installed straight onto a phone can pass `HEREABOUTS_FREE_THINGS=200`, because it can't buy Hereabouts Unlimited.

## Links and shortcuts

The app opens these links, from the app icon's shortcuts, Siri, box labels and the widgets:

| Link | Opens |
| --- | --- |
| `hereabouts://find` | Find, with the search field focused |
| `hereabouts://new` | The new-thing screen |
| `hereabouts://putaway` | The new-thing screen, camera first |
| `hereabouts://say` | Say where (English only) |
| `hereabouts://lent` | Lent out |
| `hereabouts://item/<id>` | A thing |
| `hereabouts://place/<id>` | A place; box labels carry this as a QR code |

App Shortcuts cover finding a thing, writing one down, putting something away and saying you found something.

## Launch arguments

The UI tests use these, and they help with checks by hand. They work only in Debug builds. Never seed a personal phone.

| Argument | Effect |
| --- | --- |
| `--ui-test-library <UUID>` | Use a new UUID for a fresh library or reuse one to reopen it. Both skip the introduction. |
| `--demo-library` | Fills that library with sample places, things, a loan, a kit and a trip |
| `--second-home` | Adds a second home to it |
| `--store-demo` | Adds what the App Store pictures show |
| `--show-onboarding` | Shows the introduction again |
| `--show-tips` | Shows the sticky-note tips, which UI tests otherwise hide |
| `--open-ritual recap`, `stocktake` or `trip` | Opens the Sunday recap, the monthly check or Trips, as their notifications do |
| `--voice-transcript <words>` | Say where hears these words instead of the microphone |
| `--feedback-stand-in` | Send feedback goes nowhere |
| `--stand-in-shelf-reader` | "Several things in this photo?" returns Drill, Spirit level and Tape measure instead of asking the on-device model |

## Screenshots

`testStoreScreenshots` takes the screens for the App Store pictures from the demo library, and some design-review shots besides. `testIPadStoreScreenshots` does the same on iPad. They run only when given a folder. `Docs/Store/README.md` has the commands, the sizes and the captions, and says which set is in the store.

Both turn reminders on as they go. If notifications were denied on that simulator before, allow them first: in Hereabouts, go to Settings and tap Open notification settings.

## Purchases

The free plan holds 25 things, 1 packing kit and 2 homes. The thing limit is set by `HEREABOUTS_FREE_THINGS` in `project.yml`. Hereabouts Unlimited removes all three with one purchase, `dev.hereabouts.pro.lifetime` at US$9.99, with Family Sharing. The app sells nothing else.

The older plans, `dev.hereabouts.pro.monthly` and `dev.hereabouts.pro.yearly`, aren't offered any more, but an active one still unlocks everything. `ProAccess` decides who has Unlimited.

`LocaliserTests/Localiser.storekit` holds all three for testing, with made-up local prices. The live prices are in App Store Connect. Version 1.0.1, the one in the store, still has 15 free things and sells the older plans; that changes when the Unlimited version is released.

## Notebook data

The Core Data model is at V8. Above places sits `Home`: things, places, kits and trips each belong to one, and a notebook from before V8 lands in one home named as before. The current home lives in `UserDefaults` (`currentHomeID`); the home's name is in the record. `homeName` mirrors the current one, and names the home that a notebook or backup from before homes lands in.

Backups are JSON, format 3 (`LibraryBackup.currentVersion`). Formats 1 and 2 still restore; anything they lack, such as homes or who made a move, is filled in on restore. The spreadsheet export has a `home` column after the name.

## Where things are

- `Docs/RELEASE_PLAN.md` is the plan the releases follow.
- `Docs/AUDIT_AND_LAUNCH_PLAN.md` and `Docs/FEATURE_PLAN.md` are the earlier plans, kept as history. Their prices and free limits are out of date.
- `Docs/BUILD_STATUS.md` records what was built and verified.
- `Docs/HUMAN_BLOCKED.md` lists what only the owner can do.
- `Docs/BETA_AND_RELEASE.md` has the beta script and listing drafts.
- `Docs/Store/` holds the App Store pictures and how to take them.
- `Site/` is the website, hereaboutsapp.com. `Server/feedback` is the worker that emails Send feedback notes.
