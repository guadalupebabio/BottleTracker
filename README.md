# Bottles

An iPhone app and square widget that answer one question: when was the last bottle?

The website is in `docs/index.html`. GitHub Pages can host it from the `docs` folder.

A switch in settings, "Also track", adds a second screen for one more thing, such as medicine. Swipe left on the main screen to reach it.

You need a Mac with Xcode 16.4 or later, and an iPhone with iOS 17 or later.

This copy is already set to run on one iPhone with a free Apple account: `Config/Settings.xcconfig` has `SHARING_MODE = Solo` and the ID `com.nicolas.babybu2026`.

## Run it on your iPhone (free)

1. Open `BottleTracker.xcodeproj`. In Xcode's settings, under Accounts, add your Apple account.
2. If the top bar says an iOS version is not installed, click Get and wait for the download.
3. Click the blue BottleTracker project, then Signing & Capabilities. For **both** targets, BottleTracker and BottleWidget, choose your Personal Team.
4. Connect your iPhone with a cable, unlock it and tap Trust. Choose it in the top bar, next to BottleTracker.
5. Press Run. The first time, the iPhone asks you to turn on Developer Mode (Settings, Privacy & Security). If it says "Untrusted Developer", open Settings, General, VPN & Device Management and trust your Apple account.
6. Add the widget: hold the Home Screen, Edit, Add Widget, Bottles.

The app stops opening after 7 days, until you run it again from Xcode.

## Share it between both parents

This uses the paid Apple Developer Program (99 US dollars a year). Apple only allows iCloud sharing with it. This version starts with an empty list.

1. Join at developer.apple.com/programs with your Apple account.
2. Open `BottleTracker.xcodeproj`. In Xcode's settings, under Accounts, add the same Apple account.
3. Open `Config/Settings.xcconfig`. Change `SHARING_MODE = Solo` to `SHARING_MODE = Shared`, and change `BASE_ID` to a new one that only you would use.
4. Click the blue BottleTracker project, then Signing & Capabilities. For **both** targets, BottleTracker and BottleWidget, choose your paid team (not "Personal Team").
5. On the BottleTracker target, under iCloud, check that the container `iCloud.` + your `BASE_ID` is ticked. If it is missing, press + and add exactly that name. Tick the same one on BottleWidget.
6. Connect your iPhone, choose it at the top of the window, and press Run. The first time, the iPhone asks you to turn on Developer Mode (Settings, Privacy & Security).
7. Connect the other parent's iPhone and press Run again.
8. Add the widget: hold the Home Screen, Edit, Add Widget, Bottles.

Run it again from Xcode about once a year, when the signing expires.

### Share the list

1. Install the app on the other iPhone first.
2. On your iPhone, tap the three dots, then Copy link. The button says "Link copied" for a moment. Paste the link into a message and send it.
3. On the other iPhone, tap the link and accept.

Both iPhones must be signed in to iCloud. Everyone who has the list can add, change and delete entries, change the baby's name, and switch the second screen on, off or to another name. Anyone who gets the link can join, so only send it to people you trust. The app has no button to stop sharing.

With `SHARING_MODE = Solo`, the "Shared with" row is hidden.

## Installing without a cable (TestFlight)

TestFlight uses a separate, "production" iCloud. Before the first upload, run the app from Xcode, type the baby's name, log a bottle, switch on "Also track", log one entry on the second screen, and copy one link. Then open icloud.developer.apple.com, choose the container, and use Deploy Schema Changes. Without this, TestFlight copies can't sync. TestFlight builds stop working after 90 days.

## Where the bottles are kept

- On each iPhone, in a small storage area that only this app and its widget can open. Each bottle is a time, to the minute, and an amount. Each entry on the second screen is a time and the name it was logged under.
- With sharing on, also in the private iCloud of the parent who made the link. The other parent reaches it through the link. There is no other server.
- With sharing off, deleting the app deletes the list.

## How the project is organized

- `App`: the screens, vibrations and sharing. `IntroView` and `WelcomeView` are the first launch, `MainView` is used for both screens, and `RootView` holds them side by side.
- `Widget`: the widget and its log button. It shows bottles only.
- `Shared`: the lists, syncing, times, colors and fonts.
- `Tests/main.swift`: checks for the lists, the time wheel and syncing. The command to run them is at the top of the file.

The settings are in the app: tap the three dots. The baby's name and the second screen's name are shared, and each iPhone keeps its own night mode, hours and units. The colors are in `Shared/Theme.swift`.

## The second screen

- "Also track" works without a name. With a name the screen says it: "last medicine was at". Without one it says "last log was at", and its entries show a star in the history.
- Entries keep the name they were logged under. A new name starts a new, empty list, and the old entries stay in the history with their old name. Going back to an old name brings its entries back.
- The history is one list for both screens. Bottles are plain, and second-screen entries show their name.
- The screen always shows the latest entry by clock time. Logging an earlier time is saved and confirmed with a check, and the screen keeps showing the latest.

## Changing the icon

`Icons` has seven options. Copy the one you like over `App/Assets.xcassets/AppIcon.appiconset/icon.png`, keeping the name `icon.png`. The app uses option 7, the white bottle.

The fonts are Schibsted Grotesk and, for the intro, Instrument Serif. Both are under the SIL Open Font License (`Shared/Fonts/OFL-SchibstedGrotesk.txt` and `OFL-InstrumentSerif.txt`).
