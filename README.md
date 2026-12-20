# Daydreamer

A free, open-source macOS menu bar app that reminds you to rest your eyes and helps you focus between breaks.

100% local, zero telemetry. No account and no server.

## Features

| | |
|---|---|
| **Break reminders** | Configurable work and break lengths, long breaks, and a heads-up before each break. Breaks wait until you stop typing or dragging. |
| **Planned breaks** | Breaks at fixed times, such as lunch, on the days you choose. They wait up to 15 minutes for a call or video to end. |
| **Skip policy** | Skip freely, skip after a short wait, or never. |
| **Daily budget** | Optional limits on how often you can snooze or skip breaks. |
| **Smart Pause** | Pauses the countdown during calls, video playback, fullscreen apps, games, or when you step away. Optionally also during calendar meetings and while you use apps you choose. Dictation apps aren't mistaken for calls. |
| **Natural breaks** | Time away from the Mac counts as a break, whether it's asleep, locked or just idle. You can undo it when you return from being idle. |
| **Office hours** | Optionally run only during the hours and days you work. |
| **Focus filter** | Pause or run Daydreamer while a macOS Focus is on. Set it up in System Settings → Focus → Focus Filters. |
| **Nudges** | Optional small reminders to blink, sit up straight, or anything you add, such as drinking water. They stay out of the way during breaks, calls and videos. |
| **Screen Score** | Today's screen time, breaks and longest streak, plus a 7-day trend. |
| **Quick Look** | Click the menu bar icon for the countdown, stats, and paper, lamp and Focus controls. Right-click for a short menu. |
| **Focus On** | Dims everything behind the window or app you are using. |
| **Paper texture** | Lays one of six natively rendered paper grains over the screen, with separate light and dark choices and per-app rules. |
| **Desk lamp** | Adds a warm, adjustable glow from the edge of the screen. |
| **Break screens** | Six animated scenes rendered on the GPU, your wallpaper or your own image, with quotes and music. |
| **Automation** | Global shortcuts, Shortcuts, Siri and AppleScript. |

### Your own music

Drop audio files into `~/Library/Application Support/Daydreamer/Music`. Daydreamer shuffles them together with the built-in tracks.

## Automation

Your skip rules and daily budget apply to automation too. A refused command fails with the reason.

### Global shortcuts

Start or stop Daydreamer, start a break, or toggle Focus On, paper and the desk lamp. Set them in Settings → General.

### Shortcuts and Siri

Search for Daydreamer in the Shortcuts app.

| Action | Siri phrase |
|---|---|
| Start Break Now | "Start a break with Daydreamer" |
| Postpone Break | "Postpone my Daydreamer break" |
| Start or Stop Daydreamer | "Start or stop Daydreamer" |
| Toggle Paper Texture | "Toggle Daydreamer paper texture" |
| Next Paper Texture | |
| Toggle Desk Lamp | "Toggle Daydreamer desk lamp" |
| Toggle Focus Dimming | "Toggle Daydreamer focus dimming" |
| Get Today's Eye Health Summary | "Get my Daydreamer summary" |

### AppleScript

Works from Script Editor, Raycast, Alfred, or the command line:

```bash
osascript -e 'tell application "Daydreamer" to start break'
```

| Command | |
|---|---|
| `start timer`, `stop timer` | Stopping during a break counts as skipping it. |
| `start break` | |
| `postpone break` | By 5 minutes, or 1 to 120 with `postpone break minutes 10`. |
| `skip break` | |
| `toggle paper`, `cycle paper` | |
| `toggle desk lamp` | |
| `toggle focus` | |
| `get status` | Returns JSON, see below. |

```json
{"deskLampEnabled":false,"focusEnabled":true,"isRunning":true,"paperEnabled":true,"paperPreset":"classicMatte","remainingSeconds":840,"timerState":"working","todayActiveSeconds":7260,"todayBreaks":5,"todayScreenScore":92}
```

`timerState` is `stopped`, `working`, `preBreak`, `onBreak` or `paused`. `todayScreenScore` is `null` until there is something to score.

## Privacy

Daydreamer is 100% local with zero telemetry: no analytics, no crash reporting, no account.

- Stats are kept in `~/Library/Application Support/Daydreamer/stats.sqlite`. Clear them at any time from Quick Look.
- Calendar events are only read to spot ongoing meetings, and only if you turn that on.
- The [Sparkle](https://sparkle-project.org) updater is included but stays off unless a distributor adds a feed URL to the app.

## Build

Requires macOS 14 or later, Xcode 16 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
git clone https://github.com/lzhgus/daydreamer.git
cd daydreamer
xcodegen generate
open Daydreamer.xcodeproj
```

Builds are signed ad hoc, so you don't need a developer certificate.

## Test

```bash
xcodebuild test -project Daydreamer.xcodeproj -scheme Daydreamer \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

Want to help? See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE). The bundled Great Vibes font is under the [SIL Open Font License](Daydreamer/Resources/Fonts/OFL.txt).
