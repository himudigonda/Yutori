# Yutori guide

Everything Yutori does, and where to change it. To install it, see the [README](../README.md#install). For what it reads and stores, see [Privacy](PRIVACY.md).

## The break cycle

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="site/img/break-schedule-dark.png">
  <img src="site/img/break-schedule-light.png" alt="Break Schedule with four presets and the timings below">
</picture>

* **20-20-20 by default.** 20 minutes of focus, then a 20 second eye break. Every 4th break is a 5 minute long break to stand up and stretch. All lengths are adjustable, and long breaks can be turned off. After a lot of typing and clicking, 8,000 presses unless you change it, the long break comes next instead of on its usual turn.
* **A heads-up first.** A small pill follows your cursor for the last 10 seconds before a break, so nothing jumps at you. An optional reminder card can also appear at the top left, centre or right of the screen with Start, Skip and Snooze.
* **Respectful of your flow.** If you are typing during the heads-up, the countdown holds on every surface until you pause, for at most 2 minutes.
* **Stepping away counts.** If you are idle for at least 2 minutes (adjustable, and never less than the break length), it counts as a natural break and the next focus block starts fresh. Sitting still on a call does not count until the limit you set for waiting.
* **Sleep, lock and user switching pause the timer**, so a closed lid never turns into fake focus time or an instant break on wake.
* **A restart picks up where you were.** If Yutori closes for less than 5 minutes, the countdown, cycle and any running break continue. A pause with an end time is kept until that time.
* **A new day starts fresh.** Focus left over from before a long overnight pause or outside your schedule is not carried into the next block.

## The break screen

A full-screen shield appears on every connected display, above other windows, and rebuilds itself when displays are plugged in or rearranged. For something lighter, set **Break style** to **Banner** in Appearance and breaks show as a small banner that never blocks your work. Hardcore always uses the full screen. Pick a blurred-desktop, gradient or custom-image background, and your own headline. During a break you can add a minute, lock the screen or skip.

**Break skip difficulty**, in Break Schedule, decides how firm skipping is:

* **Casual:** skip any time.
* **Balanced:** skip after a short wait (half the break by default, never more than a fixed cap).
* **Hardcore:** no skipping or snoozing. The two ways out are a skip during a call or meeting, and an emergency exit that waits 10 seconds and records the break as skipped.

## Guided breaks

Breaks of 2 minutes or more walk you through short steps: a stretch, a rest for your eyes, a breathing exercise with a pacer. Pick one kind or a mix, keep to steps you can do sitting down, or move on with **Next step** on the break screen. The steps fill the break exactly, and a lock or restart continues where you were. Switch it off in Break Schedule to see a plain countdown.

## Wellness reminders

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="site/img/wellness-reminders-dark.png">
  <img src="site/img/wellness-reminders-light.png" alt="Wellness Reminders with posture, blink, water and affirmation cards">
</picture>

Short, non-activating pulses for posture, blinking, drinking water and an occasional affirmation. They never take keyboard focus or block clicks, and each has its own interval. You can replace the affirmations with your own. They are timed reminders, not trackers.

**Your reminders** adds up to 20 of your own, in your own words and with a symbol you pick: every so often, or at a set time on the days you choose. A repeating one waits out quiet hours. One at a set time ignores them, and if you are away or on a break it waits up to four hours for you. None appear while Yutori is paused or not running, so do not rely on it alone for medication. Insights counts that one was shown, never its text.

## Scheduling

* **Focus schedule:** choose working hours and weekdays. Outside them Yutori sleeps.
* **Planned breaks:** a break at a set time on the days you choose. It starts right at that time, without the heads-up. A call or listed app holds it for up to the limit you set, like any other break, and time away of more than 5 minutes skips it.
* **Meetings:** with calendar access, a break that would land in a meeting moves to just before it, and any other break waits until the meeting ends, or until the next one ends when the gap is too short. Events with other people or a video link count; all-day, free and declined ones do not. You can leave calendars out or count every busy event.
* **Focus modes:** in System Settings, open a Focus and add Yutori under Focus Filters to pause breaks or switch to another preset while it is on. Your own settings come back when it ends, a running break finishes first, and Resume works at any time.
* **Shortcuts:** run a shortcut you made in Apple's Shortcuts app when a break starts and another when it ends, for every break or only long ones. The second one also runs when you skip, snooze or quit mid-break, so whatever the first one changed is put back.
* **Quiet hours:** silence wellness reminders during a window, including one that crosses midnight.
* **Day progress:** an optional menu bar bar or label showing how much of your workday is done.

## Keyboard shortcuts and links

These work from any app. Change them in **Keyboard Shortcuts**, which flags clashes with macOS, other apps and each other.

| Action | Default |
| --- | --- |
| Start a break | `⌃⌥⌘B` |
| Pause or resume | `⌃⌥⌘P` |
| Skip the break | `⌃⌥⌘S` |

Yutori also has actions in Apple's Shortcuts app, and a URL scheme for scripts and launchers. Links are ignored until setup is finished.

| Link | What it does |
| --- | --- |
| `yutori://start-break` | Starts a break |
| `yutori://skip` | Skips the break |
| `yutori://postpone` | Puts the break off |
| `yutori://pause` | Pauses Yutori |
| `yutori://pause?minutes=30` | Pauses for 1 to 480 minutes |
| `yutori://resume` | Resumes |

## Sounds

**Sound Effects** sets the volume and the sound for a break starting, a break ending, the heads-up and each guided step.

## Moving to another Mac

**Advanced, Backup** saves your settings to a JSON file and loads them again. It leaves out your history, the custom image path, the shortcuts you run with breaks and whether Yutori opens at login.

## Insights

A local dashboard built on Swift Charts:

* Focus against your daily goal, breaks taken and skipped, streak, and a 0 to 100 focus quality score.
* A focus trend for today, the week or the month, compared with the same slice of the previous period.
* A timeline of today's focus, idle time and breaks, and a 7 day heatmap of focus by hour.
* A forecast of when you will reach today's goal, based on your workday hours.
* Which apps you used during each focus block.
* **Your last week**, once a week: your figures next to the week before, with at most one suggested change, such as a planned break at the hour you keep skipping. You can apply it, undo it or say not now. It needs three days of use and ten breaks in the week, and 21 days of kept history to compare weeks. Turn it off in **General, Goals & Analytics**.

**Export** saves breaks, wellness reminders and your activity log as CSV or JSON.

Stats are split by local hour and day, so midnight and daylight saving changes are counted correctly. Deleting history asks first and reports what was removed.

## Accessibility and languages

* Every control has a VoiceOver label, and breaks, the heads-up and wellness reminders are announced.
* Animations respect **Reduce Motion**, including the cursor nudge, which snaps instead of gliding.
* **Increase Contrast** raises the app's contrast profile.
* Times follow your locale, including 24-hour clocks, and weekdays start on your locale's first day.
* Available in English, Spanish, French and German, with proper plurals.

## Reporting a problem

**Diagnostics** in About copies your version, settings and record counts, without file paths or app names. Paste it into a [bug report](https://github.com/himudigonda/Yutori/issues/new/choose).
