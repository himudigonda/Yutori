# Contributing to Yutori

Bug reports, translations and code are all welcome. For anything larger than a fix, open an issue first so the approach can be agreed before you write it.

## Set up

You need macOS with Xcode 26 or later, and [Broski](https://github.com/himudigonda/Broski) or [just](https://github.com/casey/just) to run the tasks.

```bash
brew install swiftlint shellcheck
```

`create-dmg` is optional. Without it, a local DMG has a plain window.

## Tasks

| Command | Does |
| --- | --- |
| `broski run build` | Debug build |
| `broski run test` | App tests |
| `broski run test-core` | Core package tests, also on Linux with `swift test` |
| `broski run test-scripts` | shellcheck and the release script tests |
| `broski run test-ui` | Launch tests. macOS asks to allow automation |
| `broski run format` | Formats the code |
| `broski run lint` | Checks format and SwiftLint rules |
| `broski run dmg` | Builds a DMG |

With `just`, the names are the same: `just build`.

`nuke` deletes your Yutori history as well as the build. You will rarely want it.

## Making a change

* Put decisions in `Packages/YutoriCore` and keep the app target to macOS work. [Architecture](docs/ARCHITECTURE.md) shows where things live.
* A fix comes with a test that fails without it.
* New text needs a comment for translators, and Spanish, French and German entries in the string catalog.
* New controls need a VoiceOver label, and motion has to respect Reduce Motion.
* If a change is visible, add a line to `CHANGELOG.md` and update the [guide](docs/GUIDE.md).

Before you open a pull request:

```bash
broski run format
broski run lint
broski run test-core
broski run test
```

Contributions are licensed under the [Apache License 2.0](LICENSE). Please follow the [code of conduct](CODE_OF_CONDUCT.md).
