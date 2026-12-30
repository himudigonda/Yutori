# Changelog

Yutori was called SuperZen before 0.2.0. Older entries use the new name.

## [0.2.0] - 2027-01-12

SuperZen is now **Yutori**, with a new bundle ID, data folder, repository and `yutori://` links. macOS treats it as a new app, so set it up once and remove the old copy.

### New

* **Guided breaks**: breaks of 2 minutes or more walk you through stretches, eye rest and paced breathing, each with a small animation. Move back and forth between steps, turn exercises off, reorder them, add your own, or keep to seated ones.
* **Insights**: one plain sentence and three figures first, the rest under Details, an explained quality score and a break heatmap.
* **Daily wrap-up**: an optional notification with the day's focus and breaks.
* **Updates**: signed and notarized releases can be installed from inside the app.
* **Meetings**: with your permission, Yutori reads your calendar, takes a break just before a meeting and holds the others until it ends.
* **Your reminders** shows your own words on a wellness overlay, every so often or at a set time on the days you pick.
* **Focus modes**: a macOS Focus can pause breaks or switch to another preset, and your own settings return when it ends.
* **Shortcuts**: run one of your own shortcuts when a break starts and another when it ends.
* **Long breaks after heavy typing**: when you have typed and clicked a lot, the next break is a long one. Only a count is kept, never which keys.
* **Weekly review**: each week, Insights and the menu show your last week next to the one before, with one suggested change you can apply and undo.
* **Setup** picks a preset, your working hours, what breaks wait for and which reminders you want, shows a test reminder, and resumes where you left it. Open it again from Advanced.
* **Your own words**: replace the affirmations with your own lines, and set the headline on the break screen.
* **Stepping away** can count as a break after 1, 2, 5, 10 or a custom number of minutes.
* **Back up settings** to a file and load them on another Mac, from Advanced.

### Performance

* Fewer menu bar and view redraws, fewer microphone and camera checks, and no stats refresh while the window is hidden.
* The menu no longer keeps redrawing after you close it, which cut idle CPU use by about two thirds once it had been opened.
* The workday bar redraws when it moves, not every second, and the break notice stops tracking a cursor that is not moving.

### Fixes

* The guided step count no longer grows as you skip ahead.
* A break moved earlier for a meeting keeps the focus time you had left.
* A natural break paused by a Focus is recorded at the time it happened.
* A crash, update or restart no longer loses a timed pause, the focus countdown or the long break count, and quitting no longer ends a running break.
* If macOS does not report an unlock or wake, breaks resume once you are back at the keyboard.
* A planned break held by a call or listed app starts when it ends instead of being dropped after 5 minutes.
* Listening on a call without touching the keyboard no longer counts as a break after 2 minutes.
* Stepping away no longer shows up in Insights as both idle time and a break, or lowers the quality score.
* Top apps count only the part of a focus block inside the chosen range.
* If deleting history fails because of a damaged store, your records are kept, as the message says.
* A crash keeps the app usage of the focus block that was running, up to the last 5 minutes.
* A retention length the calendar cannot reach no longer clears your whole history.
* Global shortcuts work at once when an installed copy takes over from one running from the DMG.
* An affirmation is the same on every display, and VoiceOver no longer reads tooltip buttons twice.
* The alert position previews in Appearance show the position they name.
* A skip link that opens the app closes the restored break instead of leaving it on screen.
* On an overnight schedule the forecast counts only the working hours that fall on the current day.
* Today in the menu bar keeps up while the menu stays open.
* Hardcore mentions the call exception only when breaks wait for calls.
* Relaunching no longer resets the typing cap or counts the time the app was closed as rest.
* Loading a settings file skips values the app cannot use.
* If history cannot be saved for a while, for example on a full disk, removing old records no longer discards what is waiting to be saved.

## [0.1.1] - 2026-12-10

### Changes

* **Banner breaks**: in Appearance, Break style can show a break as a small banner at the top of the screen instead of covering it. Hardcore always uses the full screen.
* **Snooze** is the one name for putting off a break, on the break screen, the banner, the reminder card and the menu bar. It keeps its place on the break screen and stays dimmed until it can be used.
* **Fewer settings**: the daily wellness goal, goal guideline, scoring profile, forecast switch, interruption threshold and Prune Data button are gone. The quality score always uses the balanced weighting.
* **Check for updates** from About, or turn on a daily automatic check (off by default). The menu bar says when a newer version is out. Yutori does not install it for you.
* **Calls with a muted microphone** now hold breaks too: a running camera counts as a call.
* **Emergency exit** on Hardcore: ask to leave, wait 10 seconds, and the break ends and is recorded as skipped. Press again to stay.
* **Open at login** is on in onboarding unless you switch it off.
* **Insights** sits second in the sidebar, and About links to the issue tracker and the source.
* Wellness reminders stay for 2 seconds (3.5 for affirmations) instead of flashing past, and with **Dim screen** off they show a small card without covering the screen.

### Fixes

* The countdown holds on every surface while you type, snooze limits apply everywhere, and shortcuts and links only act when the action makes sense.
* The menu bar no longer offers to start a break before onboarding is finished.
* Locking and unlocking the screen is noticed at once, and a time zone change applies without a relaunch.
* Fullscreen apps are detected on displays with a notch.
* An idle microphone, a combined audio device or Siri listening no longer counts as a call.
* Opening an installed copy takes over from one still running from the DMG.
* A `yutori://pause` link can no longer dismiss a locked break, and pausing for zero minutes reports failure.
* Snoozing a planned or long break brings the same break back, and changing break lengths leaves a running planned break alone.
* A new day no longer inherits yesterday's focus, and **Until tomorrow** is no longer cut to 24 hours.
* Exporting from Insights keeps tracking app usage for the current block.
* The trend is hidden when your retention window has already removed the period it would compare against.
* Deleting history also removes damaged stores that were set aside.
* Recording a shortcut no longer triggers other shortcuts, and stops when you click away.
* Dialogs keep keyboard focus, sliders show a focus ring, custom durations reject negative numbers, and a planned break cannot be added twice.
* A failure to open at login is now explained.
* Time away from the Mac is no longer counted as time in whichever app was in front.
* The menu bar buttons are no longer cut off in German or French, and German addresses you informally throughout.

## [0.1.0] - 2026-11-03

A ground-up rebuild. The timer, telemetry, overlays, settings, menu bar and Insights were rewritten around a tested core, and the defaults now follow the 20-20-20 rule the app is named for.

### Changes

* **Runs on macOS 15 Sequoia and later**, on Apple silicon and Intel. Launch is checked on both in CI.
* **Pause for a set time** from the menu bar: 15 minutes, 1 hour, 2 hours or until tomorrow.
* **Later** puts off a break a limited number of times without counting it as skipped.
* **Planned breaks** fire at the times and on the days you choose.
* **Breaks wait for what you are doing**: during calls, in apps you list and optionally in fullscreen apps, for no longer than the limit you set. A Hardcore break can be skipped if a call starts.
* **Presets** for 20-20-20, Pomodoro, deep work and a gentle schedule.
* **Break tips** under the timer, a today summary in the menu bar, and a skip pattern card in Insights.
* **Export** breaks, wellness and focus sessions from Insights as CSV or JSON.
* **Automation**: Shortcuts actions and a `yutori://` URL scheme for starting, skipping, pausing and resuming.
* **Reset** any settings section to its defaults, **copy diagnostics** from About, and turn app usage tracking off in Advanced.
* Break and reminder screens stay readable on any wallpaper, with a progress bar and matching actions.
* **Material 3 redesign.** Every screen, popover, overlay, menu, dialog and tooltip now uses Google's Material 3 language: tonal colour roles generated from your accent palette, Google Sans, the M3 type and shape scales, state layers, filled, tonal, outlined and text buttons, M3 switches, chips, sliders and progress indicators.
* The window has a new navigation drawer that collapses to a rail, plus a top app bar. Your accent palette and contrast profile carry over unchanged.
* Wellness reminders use symbols instead of emoji.
* **New timer engine.** All timing decisions now live in `Packages/YutoriCore`, a Foundation-only reducer with absolute deadlines and an injected clock, tested on Linux CI.
* **20-20-20 by default**: 20 minutes of focus, a 20 second eye break, and a 5 minute long break every 4th cycle.
* Typing defers a break by at most 2 minutes. Stepping away for 2 minutes or more counts as a natural break, even when the screen locks or the Mac sleeps partway through.
* Blink reminders now come every 10 minutes and posture every 30, so they no longer land on top of the 20 minute eye break. Anyone still on the old shared 20 minute cadence moves over once. A reminder that comes due during a break waits until the middle of the next focus block.
* Sleep, wake, screen lock and fast user switching pause the timer instead of logging fake focus or firing an instant break.
* Global shortcuts use Carbon hotkeys, so Yutori no longer asks for Accessibility access. Settings flags shortcuts that clash with macOS, another app, or each other.
* Overlays go through one coordinator: break screens and wellness pulses rebuild when displays are plugged in or rearranged.
* **Insights rebuilt on intervals.** Telemetry now stores focus and idle intervals, breaks with an outcome (completed, skipped or natural) and wellness results, in a versioned SwiftData schema. Old history is imported once on first launch.
* Stats come from a pure `InsightsCalculator` that splits time by local hour and day, so midnight and daylight saving changes are counted correctly.
* The streak includes today once the goal is met, the quality score shows a dash until there is data, the forecast uses your workday hours, and the trend compares the same slice of the previous period.
* **New Insights screen** built on Swift Charts: a headline row for focus against goal, breaks, streak and quality, a focus trend per range, a timeline of today's focus, idle time and breaks, and a 7 day heatmap of focus by hour. It refreshes live as telemetry is saved, has empty states and VoiceOver descriptions, and deleting history now asks first and reports what was removed.
* **New menu bar popover** with the next break time, a progress ring, day progress, and Start, Skip, Snooze and Pause actions.
* **Settings save as you change them**, with inline validation for impossible combinations such as a heads-up longer than the focus block. The Save button is gone.
* **New design system**: shared colour, type, spacing, radius, elevation and motion tokens, with one set of cards, rows, pickers and stat tiles across the app.
* **Refreshed onboarding** that explains the 20-20-20 rule and sets your focus block and break style.

### Accessibility and localization

* Break screens, the pre-break nudge and wellness reminders are announced to VoiceOver.
* Every control has a label, and the reminder card reads its countdown before its buttons.
* All motion honours Reduce Motion. The cursor nudge snaps to the pointer instead of gliding.
* Increase Contrast raises the app's contrast profile.
* Times follow the locale, including 24-hour clocks, and the weekday picker starts on the locale's first day.
* Spanish, French and German now cover every screen added in this release (211 new strings), picker options are translated, counts use proper plurals, and 78 unused strings were removed. A test keeps every entry translated with matching placeholders.

### Fixes

* The main window no longer opens at login. Opening Yutori again from Finder or Spotlight brings it up.
* Starting a break or opening Yutori from the menu bar closes the popover, and focus returns to the app you were in when the break ends.
* Only one copy of Yutori runs at a time.
* A shortcut held by another app recovers on its own once that app lets go of it.
* Installs from earlier builds that never changed their break settings keep their 25 minute focus and 5 minute break instead of moving to 20-20-20.
* Turning on launch at login during onboarding reflects what is already set, so finishing onboarding cannot remove an existing login item.
* A heads-up as long as the focus block no longer pins the nudge for the whole block. Custom durations have sensible minimums.
* Day progress accepts overnight windows, and the Appearance screen says when a custom break image has gone missing.
* Telemetry lives in its own store, so it can no longer collide with other apps.
* A schedule sleep now closes the focus session, and resuming outside schedule hours is no longer undone on the next tick.
* Skips from the nudge are logged, paused time no longer counts as rest, and an extended break skipped early is not counted as completed.
* The first focus session of each launch is saved, because telemetry is set up at launch instead of when the window opens.
* The Mac can idle sleep again while Yutori runs.
* Wellness pulses never take focus or block clicks, and previewing one in Settings no longer closes a live break.
* The Lock button no longer crashes when the private lock API is missing; it falls back to display sleep and resumes the break if the Mac did not lock.
* After a break, keyboard focus goes back to the app you were using.
* Break time no longer counts toward the app usage of the focus block before it.
* History older than the retention window is pruned every day, not only at launch.
* A damaged telemetry store is moved aside and recreated instead of crashing the app at launch.
* Telemetry saves are batched and logged through `os.Logger`.

### Internals

* CI runs the core package on Linux, the app and UI tests on macOS, and shellcheck plus the release script tests, with coverage summaries.
* Releases are cut by tag. `just ship` checks the tree, version and changelog, runs lint and tests, and the Release workflow builds, optionally signs and notarizes, and publishes the DMG with a checksum.
* The single 2,500 line test file was replaced by focused, parameterized suites that never touch your real settings.

---
