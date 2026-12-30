<div align="center">

# Yutori

### A calm break reminder for your Mac

Yutori lives in the menu bar and keeps the **20-20-20 rule** for you: every 20 minutes, look at something 20 feet (about 6 metres) away for 20 seconds. If you are typing or on a call, the break waits.

[![Latest release](https://img.shields.io/github/v/release/himudigonda/Yutori?style=flat-square&label=download&color=2e7bf6)](https://github.com/himudigonda/Yutori/releases/latest)
[![Platform](https://img.shields.io/badge/platform-macOS%2015%2B-black?style=flat-square&logo=apple)](#requirements)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue?style=flat-square)](LICENSE)
[![CI](https://img.shields.io/github/actions/workflow/status/himudigonda/Yutori/ci.yml?branch=main&style=flat-square&label=CI)](https://github.com/himudigonda/Yutori/actions/workflows/ci.yml)

**[Download](https://github.com/himudigonda/Yutori/releases/latest)** · **[Guide](docs/GUIDE.md)** · **[Privacy](docs/PRIVACY.md)** · **[Contributing](CONTRIBUTING.md)**

<a href="docs/site/media/yutori-launch-1080.mp4"><img src="docs/site/media/yutori-film.png" width="800" alt="Watch the one minute Yutori film"></a>

</div>

## What it looks like

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/site/img/insights-dark.png">
  <img src="docs/site/img/insights-light.png" alt="Insights, with today's focus, breaks and streak above a focus trend">
</picture>

| An eye break | A guided long break |
| --- | --- |
| ![Break screen counting down from 20 seconds](docs/site/img/break.png) | ![Guided break showing a breathing exercise](docs/site/img/guided-break.png) |

| In the menu bar | Break schedule |
| --- | --- |
| <img src="docs/site/img/menu-bar.png" width="280" alt="Menu bar popover with the time to the next break and buttons to start or pause"> | <img src="docs/site/img/break-schedule-light.png" width="560" alt="Break Schedule with four presets and the timings below"> |

The history in these screenshots is sample data.

## What it does

* **A heads-up first.** A small pill follows your cursor for the last 10 seconds before a break, so nothing jumps at you.
* **Breaks that wait.** Typing, calls, meetings, apps you list and fullscreen apps can hold a break, up to a limit you set.
* **Guided long breaks.** Every 4th break is 5 minutes of stretching, resting your eyes and paced breathing.
* **As firm as you want.** Skip any time, skip after a short wait, or no skipping. Full screen, or a small banner.
* **Gentle reminders** for posture, blinking and water, plus up to 20 of your own.
* **Insights** into focus, breaks and streaks, worked out on your Mac.
* **Fits your day.** Working hours, planned breaks, quiet hours, macOS Focus modes, Apple Shortcuts and `yutori://` links.
* **For everyone.** VoiceOver, Reduce Motion and Increase Contrast, in English, Spanish, French and German.

The [guide](docs/GUIDE.md) covers all of it.

## Privacy

There is no account and no analytics service, and Yutori needs no special permissions. Your history stays on your Mac. The only network requests are the update check and, when you choose to install one, the download. [Privacy](docs/PRIVACY.md) lists everything Yutori reads.

## Requirements

* macOS 15 (Sequoia) or later.
* Apple silicon or Intel.

## Install

1. Download `Yutori-x.y.z.dmg` from the [Releases](https://github.com/himudigonda/Yutori/releases/latest) page. Each release lists the DMG's SHA-256 checksum.
2. Open the DMG and drag **Yutori** into **Applications**.
3. Launch it. Yutori lives in the menu bar and has no Dock icon. A short setup picks your rhythm, how firm breaks are, your working hours and your reminders. You can open it again from **Advanced**.
4. If the release is not notarized, macOS refuses to open it the first time. Open **System Settings, Privacy & Security**, choose **Open Anyway**, then confirm. The release notes say which kind of build you have.

**About, Updates** checks for a newer version when you ask, or at launch and once a day if you switch on **Check automatically** (off by default), and links to the download. When both your copy and the new release are signed with the same Developer ID and notarized, it can install the update after you click; otherwise it opens the release page, where you quit Yutori and replace the copy in Applications.

## Uninstall

1. If you turned on **Launch at login**, turn it off in Yutori's General settings.
2. Quit Yutori from the menu bar and move it from Applications to the Trash.
3. To remove your history and settings as well:

```bash
rm -rf ~/Library/Application\ Support/Yutori
```

```bash
defaults delete com.himudigonda.Yutori
```

## Build from source

You need Xcode 26 or later. [Broski](https://github.com/himudigonda/Broski) runs the tasks in `broskifile`; the `justfile` has the same tasks for [just](https://github.com/casey/just).

```bash
git clone https://github.com/himudigonda/Yutori.git
cd Yutori
broski run build
broski run test
```

Or open `Yutori.xcodeproj` and press Run. [CONTRIBUTING](CONTRIBUTING.md) lists the other tasks, [Architecture](docs/ARCHITECTURE.md) explains how the code fits together, and [Releasing](docs/RELEASING.md) covers how a version ships.

## Credits

Yutori takes inspiration from **LookAway** by Kushagra Agarwal. It is an independent project and is not affiliated with Mystical Bits, LLC or Kushagra Agarwal.

Film music: ["Horizon Hills"](https://freemusicarchive.org/music/roy-colwin/single/horizon-hills/) by Roy Colwin, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0), edited. The narration is a synthesized voice.

The bundled Google Sans typeface is licensed under the [SIL Open Font License 1.1](Yutori/Resources/Fonts/OFL-GoogleSans.txt).

## License

[Apache License 2.0](LICENSE). Copyright © 2026 Himansh Mudigonda.
