<p align="right">
  <strong>English</strong> | <a href="README.zh-CN.md">简体中文</a> | <a href="README.ja.md">日本語</a> | <a href="README.ko.md">한국어</a>
</p>

# Daydreamer

**Open-source eye-care breaks and focus for macOS.**

A native menu bar app that reminds you to look away, softens your screen, and keeps distractions dim between breaks. Free, with no account and no telemetry.

[![macOS 14.0+](https://img.shields.io/badge/macOS-14.0%2B-blue)](https://www.apple.com/macos/)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![GitHub stars](https://img.shields.io/github/stars/lzhgus/daydreamer?style=social)](https://github.com/lzhgus/daydreamer/stargazers)

<p align="center">
  <img src=".github/assets/hero.gif" alt="Daydreamer 2.0 demo" width="720">
</p>

<p align="center">
  <a href="https://github.com/lzhgus/daydreamer/releases/latest"><strong>Download &rarr;</strong></a> &nbsp;&bull;&nbsp;
  <a href="#features">Features</a> &nbsp;&bull;&nbsp;
  <a href="https://www.awesomemacapp.com/app/daydreamer">Website</a> &nbsp;&bull;&nbsp;
  <a href="#automation">Automation</a> &nbsp;&bull;&nbsp;
  <a href="#build-from-source">Build from Source</a>
</p>

---

## Download

Get the latest signed and notarized DMG from [**GitHub Releases →**](https://github.com/lzhgus/daydreamer/releases/latest)

Or install it with Homebrew:

```bash
brew install --cask lzhgus/tap/daydreamer
```

Requires macOS 14 Sonoma or later, on Apple silicon or Intel. Daydreamer keeps itself up to date.

### More Mac Apps by the Author

- **[Capso](https://github.com/lzhgus/Capso)**: Open-source screenshot and screen recording
- **[MacQuit](https://www.awesomemacapp.com/app/macquit)**: Quit, force quit, and manage running apps from the menu bar
- **[Shiguang 拾光](https://shiguang.lzhgus.com/)**: Photo viewer that shrinks images with no visible difference
- **[Awesome Mac App](https://www.awesomemacapp.com/)**: All native macOS apps by the author

---

## Visual Showcase

<table>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/quick-look-now.png" alt="Quick Look with the countdown and paper, lamp and focus controls" width="228"><br><strong>Quick Look: Now</strong><br>Countdown, paper, lamp and focus controls</td>
    <td align="center" width="50%"><img src=".github/assets/quick-look-stats.png" alt="Quick Look with the Screen Score and weekly screen time" width="228"><br><strong>Quick Look: Stats</strong><br>Screen Score and your last 7 days</td>
  </tr>
  <tr>
    <td align="center" width="50%"><img src=".github/assets/desk-lamp-grid.png" alt="Settings with six desk lamp presets" width="380"><br><strong>Desk Lamp</strong><br>Six warm glows, previewed live on your screen</td>
    <td align="center" width="50%"><img src=".github/assets/metal-scenes.png" alt="Settings with animated break scenes" width="380"><br><strong>Break Scenes</strong><br>Animated with Metal</td>
  </tr>
</table>

---

## Features

### Breaks

- **Break reminders**: choose how long to work and rest, add long breaks, and get a heads-up before each one. Breaks wait until you stop typing or dragging.
- **Planned breaks**: breaks at fixed times, such as lunch, on the days you choose. They wait up to 15 minutes for a call or video to end.
- **Skip policy and daily budget**: skip freely, after a short wait, or never, with optional daily limits on snoozing and skipping.
- **Break screens**: six animated Metal scenes, your wallpaper or your own image, with quotes and music.

### Knows when to wait

- **Smart Pause**: pauses during calls, videos, fullscreen apps and games. Optionally also during calendar meetings and in apps you choose. Dictation apps aren't mistaken for calls.
- **Natural breaks**: time away from your Mac counts as a break. You can undo it when you return from being idle.
- **Office hours and Focus filter**: run only while you work, or pause while a macOS Focus is on.

### A calmer screen

- **Paper texture**: six natively rendered paper grains, with separate light and dark choices and per-app rules.
- **Desk lamp**: six adjustable warm glows from the edge of the screen. Hover over a preset to preview it.
- **Focus On**: dims everything behind the window or app you are using.

### Healthy habits

- **Nudges**: optional small reminders to blink, sit up straight, or anything you add. They stay out of the way during breaks, calls and videos.
- **Screen Score**: today's screen time, breaks and longest streak, plus a 7-day trend.
- **Six languages**: English, 简体中文, 日本語, 한국어, Español and Français.

**Your own music:** drop audio files into `~/Library/Application Support/Daydreamer/Music`. They are shuffled together with the built-in tracks.

---

## Automation

Your skip rules and daily budget apply to automation too. A refused command fails with the reason.

### Global shortcuts

Start or stop Daydreamer, start a break, or toggle Focus On, paper and the desk lamp. Set them in Settings → General.

### Shortcuts and Siri

Search for Daydreamer in the Shortcuts app.

| Action | Siri phrase |
|---|---|
| Start Break Now | “Start a break with Daydreamer” |
| Postpone Break | “Postpone my Daydreamer break” |
| Start or Stop Daydreamer | “Start or stop Daydreamer” |
| Toggle Paper Texture | “Toggle Daydreamer paper texture” |
| Next Paper Texture |  |
| Toggle Desk Lamp | “Toggle Daydreamer desk lamp” |
| Toggle Focus Dimming | “Toggle Daydreamer focus dimming” |
| Get Today's Eye Health Summary | “Get my Daydreamer summary” |

### Focus filter

Pause or run Daydreamer while a macOS Focus is on. Add it in System Settings → Focus → Focus Filters.

### AppleScript

Works from Script Editor, launchers, or the command line:

```bash
osascript -e 'tell application "Daydreamer" to start break'
```

| Command | |
|---|---|
| `start timer`, `stop timer` | Stopping during a break counts as skipping it. |
| `start break` | Starts a break. |
| `postpone break` | By 5 minutes, or 1 to 120 with `postpone break minutes 10`. |
| `skip break` | Skips the current break. |
| `toggle paper`, `cycle paper` | Turns the paper texture on or off, or switches to the next one. |
| `toggle desk lamp` | Turns the desk lamp on or off. |
| `toggle focus` | Turns focus dimming on or off. |
| `get status` | Returns JSON, see below. |

```json
{"deskLampEnabled":false,"focusEnabled":true,"isRunning":true,"paperEnabled":true,"paperPreset":"classicMatte","remainingSeconds":840,"timerState":"working","todayActiveSeconds":7260,"todayBreaks":5,"todayScreenScore":92}
```

`timerState` is `stopped`, `working`, `preBreak`, `onBreak` or `paused`. `todayScreenScore` is `null` until there is something to score.

---

## Privacy

Everything you do stays on your Mac: no telemetry, no crash reporting, no account.

- Stats are kept in `~/Library/Application Support/Daydreamer/stats.sqlite`. Clear them at any time from Quick Look.
- Calendar events are only read to spot ongoing meetings, and only if you turn that on.
- The only network connection is for updates. Release builds use [Sparkle](https://sparkle-project.org) to check a file on GitHub Pages once a day, and download new versions from GitHub Releases. Debug builds never check.

---

## Build from Source

Requires macOS 14 or later, Xcode 16 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/lzhgus/daydreamer.git
cd daydreamer
xcodegen generate
open Daydreamer.xcodeproj
```

Builds are signed ad hoc, so you don't need a developer certificate.

### Test

```bash
xcodebuild test -project Daydreamer.xcodeproj -scheme Daydreamer \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

Want to help? See [CONTRIBUTING.md](CONTRIBUTING.md).

---

## License

[MIT](LICENSE). The bundled Great Vibes font is under the [SIL Open Font License](Daydreamer/Resources/Fonts/OFL.txt).
