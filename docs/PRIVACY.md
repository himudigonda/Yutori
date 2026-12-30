# Privacy

Yutori works with **no special permissions**. Two are optional: calendar access, which macOS asks about only after you press **Allow**, and notifications, if you turn on the daily wrap-up.

* **Global shortcuts** use Carbon hotkeys (`RegisterEventHotKey`), so there is no Accessibility prompt.
* **Typing and idle detection** read only how many seconds have passed since your last keyboard or mouse input and how many key presses and clicks there were (`CGEventSource`). Which keys you press is never read, and the count is only kept until your next long break.
* **The cursor nudge** follows the pointer with standard `NSEvent` mouse-move monitors.
* **App usage in Insights** records the name of the frontmost app from `NSWorkspace` while you focus. You can turn it off in Advanced.
* **Waiting during calls** asks Core Audio which processes are using a microphone, and Core Media I/O whether a camera is running. No audio or video is read.
* **Waiting during fullscreen apps** reads the position and size of the frontmost app's windows, never their contents or titles.
* **Planning around meetings** reads the events of the next day through EventKit: their times and attendees, and their link, location and notes to spot a video call. It only works out when you are busy. Event details are never stored or shown; the menu can show when your next meeting starts, and Settings lists your calendars so you can leave some out.

Everything is stored locally with SwiftData. There are no accounts and no analytics service. The only network requests Yutori makes are the update check and, when you choose to install, the download. The check asks GitHub for the latest release and sends nothing about you or your Mac beyond what any web request reveals, such as your IP address.

## Where your data is

| What | Where |
| --- | --- |
| History and the running session | `~/Library/Application Support/Yutori` |
| Settings | The `com.himudigonda.Yutori` preferences domain |

[Uninstall](../README.md#uninstall) shows how to remove both.
