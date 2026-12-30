# Architecture

Yutori is two pieces: a Swift package that makes every decision, and a macOS app that observes the Mac and draws the result.

```mermaid
flowchart LR
  Mac["Input, calls, calendar, sleep and lock"] --> Manager["StateManager"]
  Manager -->|"event and time"| Engine["SessionEngine (YutoriCore)"]
  Engine -->|"new state and effects"| Manager
  Manager --> UI["Menu bar and windows"]
  Manager --> Effects["LiveSessionEffects"]
  Effects --> Overlays["Break screens and nudges"]
  Effects --> Sound["Sounds and Apple Shortcuts"]
  Effects --> History["TelemetryService (SwiftData)"]
```

## The core

`Packages/YutoriCore` imports Foundation only, so it builds and is tested on Linux.

* `SessionEngine.reduce(state, event, at: now)` returns the next state and a list of effects. It reads no clock and touches no system API, so a whole day can be tested in milliseconds.
* A session is always in one `Phase`: focus, nudge, natural break, on a break, wellness or paused.
* Deadlines are absolute dates. A late or missed tick changes when something is noticed, not when it was due.
* `SessionReducer+*.swift` splits the rules by topic: breaks, deferral, meetings, pauses, planned breaks and reminders.
* Settings validation, insights, overlay rules, shortcut parsing and `yutori://` links live here too.

## The app

| Folder | Holds |
| --- | --- |
| `Yutori/App` | Entry point, Apple Shortcuts actions, Focus filter and link routing |
| `Yutori/Core` | `StateManager`, which feeds events to the engine and publishes its state |
| `Yutori/Models` | Settings, their defaults, limits and migrations, and the history schema |
| `Yutori/Services` | Effects, history, sounds, updates and break shortcuts |
| `Yutori/Services/Platform` | Everything that talks to macOS: overlays, hotkeys, calendar, activity and displays |
| `Yutori/UI` | SwiftUI screens and the design system |

A one second heartbeat samples activity and sends it to the engine as `.tick`. Sleep, screen lock and user switching arrive as `.suspend` and `.resume`.

macOS keeps the menu bar popover alive after it closes. `PopoverFeed` hands it live state only while it is on screen, so a closed popover does not redraw on every heartbeat. Read per-second state through it, not from `StateManager`.

## Stored data

* **Settings** are in the app's preferences. Defaults are in `SettingsCatalog.swift` and allowed ranges in `SettingLimits.swift`.
* **History** is a SwiftData store with a versioned schema. A store that cannot be opened is set aside and replaced, never deleted without asking.
* **The running session** is saved as a snapshot, so a quick restart carries on where it was.

## Tests

* `Packages/YutoriCore/Tests` covers the rules, with time passed in.
* `YutoriTests` covers the app. It uses an in-memory history store and its own settings.
* `YutoriUITests` launches the app. macOS asks for permission to automate it, so it is not part of `broski run test`.
* `scripts/tests` covers the release scripts.
