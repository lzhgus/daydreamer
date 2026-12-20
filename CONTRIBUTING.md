# Contributing

Bug reports and pull requests are welcome. For a larger feature, please open an issue first.

## Set up

Follow [Build from Source](README.md#build-from-source) in the README. `Daydreamer.xcodeproj` is generated and not checked in: change `project.yml`, then run `xcodegen generate` again. Do the same after adding or removing files.

To sign with your own certificate, for example so macOS remembers the Accessibility permission between builds, put this in a file outside the repository and pass it with `xcodebuild -xcconfig <file>`:

```
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = YOURTEAMID
```

## Where things are

| Folder | |
|---|---|
| `Daydreamer/App` | `AppCoordinator` connects everything. |
| `Daydreamer/Core` | Timer, break budget and office hours. |
| `Daydreamer/Modules` | One folder per feature. |
| `Daydreamer/Settings` | Stored settings and the Settings window. |
| `DaydreamerTests` | Mirrors the folders above. |

A new automation command goes into `AppCommandRouter` first. Then expose it in `Daydreamer.sdef` with a class in `AppleScriptCommands.swift`, or as an intent in `DaydreamerIntents.swift`.

## Text and translations

Daydreamer is in six languages: English (`en`), Simplified Chinese (`zh-Hans`), Japanese (`ja`), Korean (`ko`), Spanish (`es`) and French (`fr`). Show text with `L10n.string("English text")` or `L10n.format("%lld breaks", count)`, and add it to `Localizable.strings` in all six `.lproj` folders. The tests fail if a translation is missing.

## Pull requests

- Keep each one to a single change, and follow the style of the code around it.
- Add a test for new logic. Run the [tests](README.md#test) and make sure there are no new warnings; CI runs the tests too.
- Keep Daydreamer local: no analytics, and no network requests other than Sparkle's update check in Release builds.
- Never commit certificates, passwords or team IDs.

## Releases

For maintainers. Push a version tag, always higher than the last one:

```bash
git tag v2.1.0 && git push origin v2.1.0
```

`.github/workflows/build-release.yml` then builds, signs and notarizes the app, publishes the GitHub release, and updates the Homebrew cask and the Sparkle appcast on the `gh-pages` branch. The secrets it needs are listed at the top of that file. GitHub Pages has to serve the `gh-pages` branch for updates to reach users.

To try out the packaging without an Apple developer account or publishing anything:

```bash
./scripts/release.sh --skip-notarize 2.1.0 1
```

The ZIP and DMG end up in `build/releases`. Don't publish with that script: it doesn't update the cask or the appcast.
