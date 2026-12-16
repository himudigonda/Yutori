<div align="center">

# SuperZen

### Your eyes and focus, looked after automatically.

A native macOS menu bar app that paces your screen time with the **20-20-20 rule**: every 20 minutes, look at something 20 feet (about 6 metres) away for 20 seconds. It stays out of your way the rest of the day.

[![Latest release](https://img.shields.io/github/v/release/himudigonda/SuperZen?style=flat-square&label=download&color=2e7bf6)](https://github.com/himudigonda/SuperZen/releases/latest)
[![Platform](https://img.shields.io/badge/platform-macOS%2015%2B-black?style=flat-square&logo=apple)](#requirements)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue?style=flat-square)](LICENSE)
[![CI](https://img.shields.io/github/actions/workflow/status/himudigonda/SuperZen/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/himudigonda/SuperZen/actions/workflows/ci.yml)

**[Download the latest release](https://github.com/himudigonda/SuperZen/releases/latest)** · **[Features](#what-it-does)** · **[Build from source](#build-from-source)**

</div>

---

## Download and install

1. Download `SuperZen-x.y.z.dmg` from the [Releases](https://github.com/himudigonda/SuperZen/releases/latest) page. Each release lists the DMG's SHA-256 checksum.
2. Open the DMG and drag **SuperZen** into **Applications**.
3. Launch it. SuperZen lives in the menu bar and has no Dock icon. A short setup picks your rhythm, how firm breaks are, your working hours and your reminders. You can open it again from **Advanced**.
4. If the release is not notarized, macOS will refuse to open it the first time. Open **System Settings, Privacy & Security**, choose **Open Anyway**, then confirm. The release notes say which kind of build you have.

**About, Updates** checks for a newer version when you ask, or at launch and once a day if you switch on **Check automatically** (off by default), and links to the download. When both your copy and the new release are signed with the same Developer ID and notarized, it can install the update after you click; otherwise it opens the release page, where you quit SuperZen and replace the copy in Applications.

## Uninstall

1. If you turned on **Open at login**, turn it off in SuperZen's General settings.
2. Quit SuperZen from the menu bar and move it from Applications to the Trash.
3. To remove your history and settings as well:

```bash
rm -rf ~/Library/Application\ Support/SuperZen
```

```bash
defaults delete com.himudigonda.SuperZen
```

## Requirements

* macOS 15 (Sequoia) or later.
* Apple Silicon or Intel.

## Permissions and privacy

SuperZen works with **no special permissions**. The one it can use is optional: calendar access, and macOS only asks after you press **Allow**.

* **Global shortcuts** use Carbon hotkeys (`RegisterEventHotKey`), so there is no Accessibility prompt.
* **Typing and idle detection** read only how many seconds have passed since your last keyboard or mouse input and how many key presses and clicks there were (`CGEventSource`). Which keys you press is never read, and the count is only kept until your next long break.
* **The cursor nudge** follows the pointer with standard `NSEvent` mouse-move monitors.
* **App usage in Insights** records the name of the frontmost app from `NSWorkspace` while you focus. You can turn it off in Advanced.
* **Waiting during calls** asks Core Audio which processes are using a microphone, and Core Media I/O whether a camera is running. No audio or video is read.
* **Waiting during fullscreen apps** reads the position and size of the frontmost app's windows, never their contents or titles.
* **Planning around meetings** reads the events of the next day through EventKit: their times and attendees, and their link, location and notes to spot a video call. It only works out when you are busy. Event details are never stored or shown; the menu can show when your next meeting starts, and Settings lists your calendars so you can leave some out.

Everything is stored locally with SwiftData. There are no accounts and no analytics service. The only network requests SuperZen makes are the update check and, when you choose to install, the download. The check asks GitHub for the latest release and sends nothing about you or your Mac beyond what any web request reveals, such as your IP address.

---

## What it does

### The break cycle

* **20-20-20 by default.** 20 minutes of focus, then a 20 second eye break. Every 4th break is a 5 minute long break to stand up and stretch. All lengths are adjustable, and long breaks can be turned off. After a lot of typing and clicking, 8,000 presses unless you change it, the long break comes next instead of on its usual turn.
* **A heads-up first.** A small pill follows your cursor for the last 10 seconds before a break, so nothing jumps at you. An optional reminder card can also appear at the top left, centre or right of the screen with Start, Skip and Snooze.
* **Respectful of your flow.** If you are typing during the heads-up, the countdown holds on every surface until you pause, for at most 2 minutes.
* **Stepping away counts.** If you are idle for at least 2 minutes (adjustable, and never less than the break length), it counts as a natural break and the next focus block starts fresh. Sitting still on a call does not count until the limit you set for waiting.
* **Sleep, lock and user switching pause the timer**, so a closed lid never turns into fake focus time or an instant break on wake.
* **A restart picks up where you were.** If SuperZen closes for less than 5 minutes, the countdown, cycle and any running break continue. A pause with an end time is kept until that time.
* **A new day starts fresh.** Focus left over from before a long overnight pause or outside your schedule is not carried into the next block.

### The break screen

A full-screen shield appears on every connected display, above other windows, and rebuilds itself when displays are plugged in or rearranged. Pick a blurred-desktop, gradient or custom-image background, and your own headline. During a break you can add a minute, lock the screen or skip.

Three break styles decide how firm skipping is:

* **Casual:** skip any time.
* **Balanced:** skip after a short wait (half the break by default, never more than a fixed cap).
* **Hardcore:** no skipping or snoozing. The two ways out are a skip during a call or meeting, and an emergency exit that waits 10 seconds and records the break as skipped.

### Guided breaks

Breaks of 2 minutes or more walk you through short steps: a stretch, a rest for your eyes, a breathing exercise with a pacer. Pick one kind or a mix, keep to steps you can do sitting down, or move on with **Next step** on the break screen. The steps fill the break exactly, and a lock or restart continues where you were. Switch it off in Break Schedule to see a plain countdown.

### Wellness reminders

Short, non-activating pulses for posture, blinking, drinking water and an occasional affirmation. They never take keyboard focus or block clicks, and each has its own interval. You can replace the affirmations with your own. They are timed reminders, not trackers.

**Your reminders** adds up to 20 of your own, in your own words and with a symbol you pick: every so often, or at a set time on the days you choose. A repeating one waits out quiet hours. One at a set time ignores them, and if you are away or on a break it waits up to four hours for you. None appear while SuperZen is paused or not running, so do not rely on it alone for medication. Insights counts that one was shown, never its text.

### Scheduling

* **Focus schedule:** choose working hours and weekdays. Outside them SuperZen sleeps.
* **Planned breaks:** a break at a set time on the days you choose. It starts right at that time, without the heads-up. A call or listed app holds it for up to the limit you set, like any other break, and time away of more than 5 minutes skips it.
* **Meetings:** with calendar access, a break that would land in a meeting moves to just before it, and any other break waits until the meeting ends, or until the next one ends when the gap is too short. Events with other people or a video link count; all-day, free and declined ones do not. You can leave calendars out or count every busy event.
* **Focus modes:** in System Settings, open a Focus and add SuperZen under Focus Filters to pause breaks or switch to another preset while it is on. Your own settings come back when it ends, a running break finishes first, and Resume works at any time.
* **Shortcuts:** run a shortcut you made in Apple's Shortcuts app when a break starts and another when it ends, for every break or only long ones. The second one also runs when you skip, snooze or quit mid-break, so whatever the first one changed is put back.
* **Quiet hours:** silence wellness reminders during a window, including one that crosses midnight.
* **Day progress:** an optional menu bar bar or label showing how much of your workday is done.

### Moving to another Mac

**Advanced, Backup** saves your settings to a JSON file and loads them again. It leaves out your history, the custom image path, the shortcuts you run with breaks and whether SuperZen opens at login.

### Insights

A local dashboard built on Swift Charts:

* Focus against your daily goal, breaks taken and skipped, streak, and a 0 to 100 focus quality score.
* A focus trend for today, the week or the month, compared with the same slice of the previous period.
* A timeline of today's focus, idle time and breaks, and a 7 day heatmap of focus by hour.
* A forecast of when you will reach today's goal, based on your workday hours.
* Which apps you used during each focus block.
* **Your last week**, once a week: your figures next to the week before, with at most one suggested change, such as a planned break at the hour you keep skipping. You can apply it, undo it or say not now. It needs three days of use and ten breaks in the week, and 21 days of kept history to compare weeks. Turn it off in **General, Goals & Analytics**.

Stats are split by local hour and day, so midnight and daylight saving changes are counted correctly. Deleting history asks first and reports what was removed.

### Accessibility and languages

* Every control has a VoiceOver label, and breaks, the heads-up and wellness reminders are announced.
* Animations respect **Reduce Motion**, including the cursor nudge, which snaps instead of gliding.
* **Increase Contrast** raises the app's contrast profile.
* Times follow your locale, including 24-hour clocks, and weekdays start on your locale's first day.
* Available in English, Spanish, French and German, with proper plurals.

---

## How it is built

* **Swift 6 and SwiftUI**, with AppKit for the overlay windows.
* **`Packages/SuperZenCore`**: a Foundation-only Swift package that holds every decision: the session engine (a reducer driven by an injected clock with absolute deadlines), schedules, settings validation, insights math, overlay rules and hotkey parsing. It is tested on Linux in CI.
* **The app target** adapts that core to macOS: activity sampling, Carbon hotkeys, overlay windows, SwiftData telemetry with a versioned schema and migration, and the UI design system in `SuperZen/UI/DesignSystem`.
* A 1 second heartbeat feeds the engine. Deadlines are absolute dates, so timers do not drift.

```
Packages/SuperZenCore/   Pure logic and its tests
SuperZen/                macOS app: platform adapters, services, UI
SuperZenTests/           App unit tests (Swift Testing)
SuperZenUITests/         Launch smoke test
scripts/                 DMG, release and their shell tests
docs/RELEASING.md        How to cut a release
```

---

## Build from source

You need Xcode 26 or later. [Broski](https://github.com/himudigonda/Broski) runs the tasks in `broskifile`; the `justfile` is kept as a fallback.

```bash
git clone https://github.com/himudigonda/SuperZen.git
cd SuperZen

broski run build          # debug build
broski run test           # unit and integration tests through xcodebuild
broski run test-ui        # launch tests; macOS asks to allow UI automation
broski run lint           # swiftlint --strict
broski run test-scripts   # shellcheck and the release script tests
```

Or open `SuperZen.xcodeproj` and press Run.

The core package runs on its own, on macOS or Linux:

```bash
swift test --package-path Packages/SuperZenCore
```

Optional tools: `brew install swiftlint swift-format shellcheck create-dmg`.

## Releasing

`broski run bump X.Y.Z`, add a `## [X.Y.Z]` section to `CHANGELOG.md`, merge, then `broski run ship X.Y.Z` on an up to date `main`. That checks the tree, runs lint and tests, builds the DMG and pushes the tag. The Release workflow then builds, optionally signs and notarizes, and publishes the DMG with its checksum. Full details, including the signing secrets, are in [docs/RELEASING.md](docs/RELEASING.md).

---

## License

Apache License 2.0. See [LICENSE](LICENSE).

The bundled Google Sans typeface is licensed under the SIL Open Font License 1.1. See [OFL-GoogleSans.txt](SuperZen/Resources/Fonts/OFL-GoogleSans.txt).

Copyright © 2026 Himansh Mudigonda.

## Inspiration

SuperZen takes inspiration from **LookAway** by Kushagra Agarwal. SuperZen is an independent project and is not affiliated with Mystical Bits, LLC or Kushagra Agarwal.
